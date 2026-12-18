"""Count Firefox-Zia work in a disposable, headless Firefox with local pages.

    python tests/functional/test_performance.py
    python tests/functional/test_performance.py --baseline HEAD

Only compare trusted revisions. Their AutoConfig runs with browser privileges.
The reference run reports counts, the working tree must meet the budgets.
"""
import argparse
import json
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

from marionette_client import free_port, set_profile_pref, start_firefox, wait
from sites import SiteServer
from test_firefox_zia import Zia

REPO = Path(__file__).resolve().parents[2]
IDLE_SECONDS = 6.1  # More than two cycles of the old three-second poll.

# Observe real calls in this test window only. Counting DOM mutations would
# miss setProperty calls that rewrite the same value.
HOOKS = """
const w = window.wrappedJSObject;
const stats = w.ziaTestCounts = {sizes: [], writes: 0};
const globals = Object.getPrototypeOf(w.gBrowser.selectedBrowser.browsingContext.currentWindowGlobal);
const styles = Object.getPrototypeOf(w.gBrowser.selectedTab.style);
const draw = globals.drawSnapshot, set = styles.setProperty;
globals.drawSnapshot = function(...args) {
    const result = draw.apply(this, args);
    if (this === w.gBrowser.selectedBrowser.browsingContext.currentWindowGlobal)
        result.then(b => stats.sizes.push([b.width, b.height]), () => {});
    return result;
};
styles.setProperty = function(name, ...args) {
    if (name === '--fx-tab-accent') stats.writes++;
    return set.call(this, name, ...args);
};
"""


def measure(z):
    js = z.js
    wait(lambda: js("""return document.documentElement.hasAttribute('local-zia-ready') &&
                        !!gBrowser.selectedBrowser.browsingContext?.currentWindowGlobal;"""), label="Zia")
    js(HOOKS)
    for site in z.sites:
        z.open_tab(site["url"], select=site is z.sites[0])
    for site in z.sites:
        z.wait_loaded(site["url"])
    js("""const fixtures = new Set(arguments[0]);
          for (const tab of tabs()) if (!fixtures.has(spec(tab)))
              gBrowser.removeTab(tab, {animate: false});""", [s["url"] for s in z.sites])
    wait(lambda: js("return tabs().length;") == len(z.sites), label="fixture tabs only")
    z.focus()
    route = (z.sites[0], z.sites[1], z.sites[0])
    for site in route:
        z.select(site["url"])
        wait(lambda: js(r"""
            const root = document.documentElement.style;
            const rgb = root.getPropertyValue('--fx-site-popup').match(/\d+/g);
            const accent = gBrowser.selectedTab.style.getPropertyValue('--fx-tab-accent');
            return accent && accent === root.getPropertyValue('--fx-accent') && rgb &&
                   arguments[0].every((v,i) => Math.abs(v - Number(rgb[i])) <= 3);
        """, site["rgb"]), label="toolbar color for " + site["id"])
    time.sleep(3)  # Allow deferred paint and initial page loads to settle.
    initial = js("return window.wrappedJSObject.ziaTestCounts;")
    if not initial["sizes"] or not initial["writes"]:
        raise AssertionError(f"Expected both palette and tab updates, observed {initial}")
    js("window.wrappedJSObject.ziaTestCounts.sizes.length = 0;")
    time.sleep(IDLE_SECONDS)
    idle = js("""if (!document.hasFocus() || document.hidden) throw Error('Window lost focus');
                 return window.wrappedJSObject.ziaTestCounts.sizes;""")
    writes = z.c.async_js("""
        const done = arguments[arguments.length - 1], w = window.wrappedJSObject;
        const target = [...w.gBrowser.tabs].find(tab => !tab.selected), stats = w.ziaTestCounts;
        stats.writes = 0;
        for (let i = 0; i < 100; ++i)
            target.dispatchEvent(new w.CustomEvent('TabAttrModified',
                {bubbles: true, detail: {changed: ['label']}}));
        w.requestAnimationFrame(() => w.requestAnimationFrame(() => done(stats.writes)));
    """)
    return dict(firefox=js("return Services.appinfo.version;"), tabs=js("return tabs().length;"),
                palette=[s["id"] for s in route], snapshot_sizes=sorted({tuple(s) for s in initial["sizes"]}),
                idle_seconds=IDLE_SECONDS, idle_snapshots=len(idle), idle_pixels=sum(x*y for x, y in idle),
                accent_writes_for_100_title_events=writes)


def run(app, profile, sites, revision=None):
    for file in ("firefox/firefox-zia.cfg", "firefox/defaults/pref/firefox-zia-autoconfig.js",
                 "firefox/zia-media/ZiaYouTubeDockChild.sys.mjs", "profile/user.js",
                 "profile/chrome/userChrome.css", "profile/chrome/userContent.css"):
        folder, path = file.split("/", 1)
        dest = (app if folder == "firefox" else profile) / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(subprocess.check_output(["git", "show", revision + ":" + file], cwd=REPO)
                         if revision else (REPO / file).read_bytes())

    # Block background requests outside the local fixture in the test profile.
    for key, value in {"network.proxy.type": 1, "network.proxy.no_proxies_on": "127.0.0.1",
                       "network.proxy.http": "127.0.0.1", "network.proxy.http_port": 9,
                       "network.proxy.ssl": "127.0.0.1", "network.proxy.ssl_port": 9,
                       "network.proxy.failover_direct": False, "network.dns.disablePrefetch": True,
                       "network.connectivity-service.enabled": False,
                       "network.captive-portal-service.enabled": False}.items():
        set_profile_pref(profile, key, value)
    proc, client = start_firefox(app / "firefox.exe", profile, free_port(), headless=True)
    try:
        counts = measure(Zia(client, sites, profile))
        print(json.dumps({revision or "working_tree": counts}), flush=True)
        return counts
    finally:
        client.quit()
        proc.wait(timeout=30)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    default = Path(os.environ.get("ProgramW6432", os.environ.get("ProgramFiles", ""))) / "Mozilla Firefox"
    parser.add_argument("--firefox-dir", type=Path, default=default)
    parser.add_argument("--baseline", help="Compare against a trusted Git revision before testing local edits")
    args = parser.parse_args()
    if not (args.firefox_dir / "firefox.exe").is_file():
        parser.error("Pass --firefox-dir pointing to a Firefox installation")
    os.environ["MOZ_DISABLE_NONLOCAL_CONNECTIONS"] = "1"
    with tempfile.TemporaryDirectory(prefix="Firefox-Zia-QA-") as tmp:
        app = Path(tmp) / "app"
        shutil.copytree(args.firefox_dir, app, ignore=shutil.ignore_patterns(
            "uninstall", "tobedeleted", "*.cfg*", "*autoconfig*.js", "zia-media"))
        server = SiteServer().start()
        try:
            if args.baseline:
                commit = subprocess.check_output(["git", "rev-parse", "--verify", "--end-of-options",
                                                   args.baseline + "^{commit}"], cwd=REPO, text=True).strip()
                run(app, Path(tmp) / "reference", server.sites, commit)
            current = run(app, Path(tmp) / "current", server.sites)
        finally:
            server.stop()
    if current["idle_snapshots"] or current["accent_writes_for_100_title_events"]:
        raise SystemExit("Unexpected palette activity at rest or on a background title change")
    # Viewport snapshots at 10% scale: a 1920x1080 window stays under 200x110 pixels.
    if any(w * h > 200 * 120 for w, h in current["snapshot_sizes"]):
        raise SystemExit("Expected scaled-down viewport snapshots only")


if __name__ == "__main__":
    main()
