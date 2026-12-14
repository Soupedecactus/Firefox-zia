"""Capture comparable screenshots of a Firefox-Zia window (fictitious data only).

Used to compare the sanitized repository payload with another payload (for
example the original local customization) under identical conditions:
same fictitious tabs on FIXED local ports, same window size and position,
caret blinking disabled, Marionette's striped "remote control" URL bar
indicator removed before each capture. Captures use PrintWindow
(tests/tools/Capture-Window.ps1) on the real window.

    python tests/functional/visual_capture.py --install-root <root> --profile <profile> --out <dir> --prefix sanitized
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
sys.path.insert(0, str(HERE))
from marionette_client import free_port, start_firefox, wait  # noqa: E402
from sites import SiteServer  # noqa: E402
from test_firefox_zia import PRELUDE, CTRL, ESC, main_window_pid, wait_exit, ensure_not_running  # noqa: E402

PINNED = ("nimbus", "velours", "orbite", "lumen")
NORMAL = ("pixel", "brume", "sable")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--install-root", required=True)
    ap.add_argument("--profile", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--prefix", required=True)
    ap.add_argument("--base-port", type=int, default=54301)
    ap.add_argument("--width", type=int, default=1440)
    ap.add_argument("--height", type=int, default=900)
    args = ap.parse_args()
    root = Path(args.install_root)
    if not root.name.lower().startswith("firefox-zia-qa"):
        raise SystemExit("Refusing to run: use a dedicated test root named Firefox-Zia-QA*.")
    exe = root / "app" / "firefox.exe"
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    ensure_not_running(exe.parent)
    server = SiteServer(base_port=args.base_port).start()
    url = {s["id"]: s["url"] for s in server.sites}
    proc, c = start_firefox(exe, Path(args.profile), free_port(), log=str(out / (args.prefix + "-firefox.log")))
    info = {}

    def js(body, *a):
        c.set_context("chrome")
        return c.js(PRELUDE + body, *a)

    def toggle_sidebar():
        b = js("const b=$('#sidebar-button'); return b && !b.hidden ? rect(b) : null;")
        c.click_at(b["cx"], b["cy"])

    def capture(name):
        js("document.documentElement.removeAttribute('remotecontrol');")
        time.sleep(0.4)
        pid = main_window_pid(exe.parent)
        f = out / ("%s-%s.png" % (args.prefix, name))
        subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
                        str(REPO / "tests" / "tools" / "Capture-Window.ps1"), "-ProcessId", str(pid), "-OutFile", str(f)],
                       check=True, capture_output=True)
        info[name] = str(f)

    try:
        js("Services.prefs.setIntPref('ui.caretBlinkTime',0);")
        # Size the window BEFORE loading tabs so background pages (hover-card thumbnails) get the same layout size.
        js("window.resizeTo(arguments[0],arguments[1]); window.moveTo(60,30);", args.width, args.height)
        time.sleep(0.8)
        js("""const P=Services.scriptSecurityManager.getSystemPrincipal(); const keep=gBrowser.addTab('about:blank',{triggeringPrincipal:P});
              gBrowser.selectedTab=keep; for (const t of tabs()) if (t!==keep) { if (t.pinned) gBrowser.unpinTab(t); gBrowser.removeTab(t,{animate:false}); }""")
        for sid in PINNED + NORMAL:
            js("""const P=Services.scriptSecurityManager.getSystemPrincipal(); const t=gBrowser.addTab(arguments[0],{triggeringPrincipal:P,inBackground:true});
                  if (arguments[1]) gBrowser.pinTab(t);""", url[sid], sid in PINNED)
        for sid in PINNED + NORMAL:
            wait(lambda: js("const t=tabFor(arguments[0]); return t && !t.hasAttribute('busy') && t.label && !t.label.startsWith('127.');", url[sid]), 20)
        js("const b=tabs().find(t=>!t.pinned && !spec(t).startsWith('http')); if (b) gBrowser.removeTab(b,{animate:false});")
        js("gBrowser.selectedTab=tabFor(arguments[0]);", url["sable"])
        js("window.resizeTo(arguments[0],arguments[1]); window.moveTo(60,30); window.focus(); gBrowser.selectedBrowser.focus();", args.width, args.height)
        if not js("return gBrowser.tabContainer.hasAttribute('expanded');"):
            toggle_sidebar()
            time.sleep(1)
        content = js("return rect(gBrowser.selectedBrowser);")
        c.move(content["x"] + content["w"] - 20, content["y"] + content["h"] - 20)
        time.sleep(5)  # favicons, site colour sampling
        info["state"] = js("""return {version:Services.appinfo.version, ready:document.documentElement.getAttribute('local-zia-ready'),
            tabs:tabs().map(t=>[t.label,t.pinned,t.selected]), outer:[outerWidth,outerHeight], dpr:devicePixelRatio,
            focused:document.hasFocus(), siteBg:document.documentElement.style.getPropertyValue('--fx-site-bg')};""")
        capture("01-main-expanded")
        # search bubble
        c.key(CTRL, "t")
        time.sleep(1.5)
        capture("02-search-bubble")
        c.key(ESC)
        time.sleep(0.6)
        # hover card on an unselected normal tab
        r = js("return rect(tabFor(arguments[0]));", url["brume"])
        c.move(r["cx"], r["cy"])
        time.sleep(2.0)
        info["hover"] = js("return !$('#local-zia-tab-hover').hidden;")
        capture("03-hover-card")
        c.move(content["x"] + content["w"] - 20, content["y"] + content["h"] - 20)
        time.sleep(0.8)
        # collapsed sidebar
        toggle_sidebar()
        time.sleep(1.5)
        c.move(content["x"] + content["w"] - 20, content["y"] + content["h"] - 20)
        time.sleep(0.8)
        info["collapsed"] = not js("return gBrowser.tabContainer.hasAttribute('expanded');")
        capture("04-collapsed")
        toggle_sidebar()
        time.sleep(1.0)
        js("Services.prefs.clearUserPref('ui.caretBlinkTime');")
    finally:
        (out / (args.prefix + "-info.json")).write_text(json.dumps(info, indent=1), encoding="utf-8")
        c.quit()
        wait_exit(proc, exe.parent)
        server.stop()
    print(json.dumps(info, indent=1))


if __name__ == "__main__":
    main()
