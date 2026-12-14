"""Firefox-Zia functional tests (Marionette, chrome context).

Runs against an INSTALLED Firefox-Zia (scripts/install.ps1) using its own
profile, with fictitious sites served on 127.0.0.1 and, optionally, one public
YouTube video for the mini-player.

    python tests/functional/test_firefox_zia.py --install-root "%LOCALAPPDATA%\\Firefox-Zia-QA"

Never attaches to a running browser: it starts the copy itself with
-no-remote -marionette and refuses to run if a firefox.exe from the same app
directory is already running. Results go to --out (results.json, results.md,
network.json, screenshots).
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import subprocess
import sys
import time
import traceback
from pathlib import Path

try:  # console output must never break a run (Windows code pages)
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
except Exception:  # noqa: BLE001
    pass

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from marionette_client import Client, free_port, set_profile_pref, start_firefox, wait  # noqa: E402
from sites import SiteServer  # noqa: E402

CTRL, SHIFT, ESC, ENTER = "\ue009", "\ue008", "\ue00c", "\ue007"
UP, DOWN = "\ue013", "\ue015"
DEFAULT_VIDEO = "https://www.youtube.com/watch?v=aqz-KE-bpKQ"  # Big Buck Bunny (Blender Foundation, public)

PRELUDE = r"""
const $ = s => document.querySelector(s);
const tabs = () => [...gBrowser.tabs];
const spec = t => t.linkedBrowser.currentURI.spec;
const tabFor = u => tabs().find(t => spec(t).startsWith(u) && !t.closing);
const rect = e => { if (!e) return null; const b = e.getBoundingClientRect(); return {x:b.x,y:b.y,w:b.width,h:b.height,cx:b.x+b.width/2,cy:b.y+b.height/2}; };
"""


class Run:
    def __init__(self, out: Path):
        self.out = out
        self.results = []

    def record(self, tid, name, status, evidence, phase=""):
        self.results.append(dict(id=tid, name=name, status=status, evidence=evidence, phase=phase))
        print(f"[{status}] {tid} {name}: {evidence}"[:900], flush=True)

    def check(self, tid, name, fn, phase=""):
        try:
            ok, evidence = fn()
            self.record(tid, name, "PASS" if ok else "FAIL", evidence, phase)
            return ok
        except Exception as e:  # noqa: BLE001
            self.record(tid, name, "FAIL", "exception: %s" % (str(e)[:500]), phase)
            traceback.print_exc()
            return False

    def save(self, meta):
        (self.out / "results.json").write_text(json.dumps(dict(meta=meta, results=self.results), indent=1, ensure_ascii=False), encoding="utf-8")
        lines = ["| ID | Test | Result | Evidence |", "|---|---|---|---|"]
        for r in self.results:
            ev = str(r["evidence"]).replace("|", "\\|").replace("\n", " ")
            lines.append(f"| {r['id']} | {r['name']} | {r['status']} | {ev[:400]} |")
        (self.out / "results.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


class Zia:
    """Thin wrapper with test helpers around a Marionette client."""

    def __init__(self, c: Client, sites, shots: Path):
        self.c, self.sites, self.shots = c, sites, shots

    def js(self, body, *args):
        self.c.set_context("chrome")
        return self.c.js(PRELUDE + body, *args)

    def url(self, sid, path=""):
        return next(s["url"] for s in self.sites if s["id"] == sid) + path

    def open_tab(self, url, pinned=False, select=False):
        return self.js("""const P=Services.scriptSecurityManager.getSystemPrincipal();
            const t=gBrowser.addTab(arguments[0],{triggeringPrincipal:P,inBackground:!arguments[2]});
            if (arguments[1]) gBrowser.pinTab(t); if (arguments[2]) gBrowser.selectedTab=t; return t._tPos;""", url, pinned, select)

    def wait_loaded(self, url, timeout=20):
        return wait(lambda: self.js("""const t=tabFor(arguments[0]); return !!t && !t.hasAttribute('busy') &&
            !t.hasAttribute('pending') && t.label && !t.label.startsWith('127.0.0.1') && t.label;""", url), timeout, 0.25, "load " + url)

    def select(self, url):
        self.js("gBrowser.selectedTab=tabFor(arguments[0]);", url)
        time.sleep(0.25)

    def focus(self):
        self.js("window.focus(); gBrowser.selectedBrowser.focus();")

    def key(self, *keys):
        self.c.set_context("chrome")
        self.c.key(*keys)

    def bubble(self):
        return self.js("""const d=$('#zia-search-bubble'); const rows=[...d.querySelectorAll('[role=option]')];
            return {open:d.open, mode:d.dataset.mode, closing:'closing' in d.dataset, focused:document.activeElement?.id,
              input:$('#zia-search-input').value, context:$('#zia-search-context').textContent,
              anims:d.getAnimations({subtree:false}).map(a=>a.animationName),
              rows:rows.map(r=>({kind:r.dataset.kind,title:r.querySelector('.zia-search-result-title')?.textContent,
                 detail:r.querySelector('.zia-search-result-detail')?.textContent||'', sel:r.getAttribute('aria-selected'),
                 icon:r.querySelector('.zia-search-result-icon')?.hasAttribute('data-loaded'),
                 src:(r.querySelector('img')?.src||'').slice(0,40)}))};""")

    def shot(self, name):
        """Marionette chrome screenshot of the browser window (evidence)."""
        try:
            self.c.set_context("chrome")
            data = self.c.call("WebDriver:TakeScreenshot", {"full": False, "hash": False})
            p = self.shots / (name + ".png")
            p.write_bytes(base64.b64decode(data))
            return p.name
        except Exception as e:  # noqa: BLE001
            return "screenshot failed: %s" % e


NETWORK_OBSERVER = r"""
if (!window.__qaNet) {
  window.__qaNet = [];
  const Ci = Components.interfaces;
  const kind = p => !p ? 'none' : p.isSystemPrincipal ? 'system' : p.isNullPrincipal ? 'null' :
    p.isExpandedPrincipal ? 'expanded' : p.isContentPrincipal ? 'content:' + (p.host || p.origin) : 'other';
  const stack = () => { const out=[]; let f=Components.stack; for (let i=0; f && i<40; i++, f=f.caller) if (f.filename) out.push(f.filename.split('/').pop()+':'+f.lineNumber); return out; };
  const obs = { observe(subject, topic) {
    try {
      const ch = subject.QueryInterface(Ci.nsIHttpChannel);
      const li = ch.loadInfo;
      const u = ch.URI;
      window.__qaNet.push({t: Date.now(), topic, scheme:u.scheme, host: u.host, path: u.filePath.slice(0,80), method: ch.requestMethod,
        loading: kind(li?.loadingPrincipal), triggering: kind(li?.triggeringPrincipal),
        type: li?.externalContentPolicyType, internalType: li?.internalContentPolicyType,
        browsingContext: !!li?.browsingContextID, isTopLevel: li?.isTopLevelLoad,
        stack: topic === 'http-on-opening-request' ? stack() : []});
    } catch (e) {}
  }};
  Services.obs.addObserver(obs, 'http-on-opening-request');
  Services.obs.addObserver(obs, 'http-on-modify-request');
  window.__qaNetObs = obs;
}
return true;
"""


def console_errors(z: Zia, root: str):
    """Errors/warnings whose message or source points at the customization files
    (paths of the install root itself are ignored)."""
    return z.js("""const root=arguments[0].toLowerCase().replace(/\\\\/g,'/'); const out=[];
        for (const m of Services.console.getMessageArray()||[]) {
          let e=null; try { e=m.QueryInterface(Components.interfaces.nsIScriptError); } catch(_) {}
          if (!e) continue;
          const text=(e.errorMessage+' @'+e.sourceName+':'+e.lineNumber);
          const clean=text.replace(/\\\\/g,'/').toLowerCase().split(root).join('<root>');
          if (/firefox-zia\\.cfg|zia-media|ziayoutubedock|\\bzia|local-zia/.test(clean)) out.push(text.slice(0,300)); }
        return out;""", root)


# ---------------------------------------------------------------- phase A
def phase_a(run: Run, z: Zia, args):
    P = "A"
    js = z.js
    js(NETWORK_OBSERVER)
    # Start from a single blank tab (this harness owns the TEST profile's tabs).
    js("""const P=Services.scriptSecurityManager.getSystemPrincipal(); const keep=gBrowser.addTab('about:blank',{triggeringPrincipal:P});
          gBrowser.selectedTab=keep; for (const t of tabs()) if (t!==keep) { if (t.pinned) gBrowser.unpinTab(t); gBrowser.removeTab(t,{animate:false}); }""")
    time.sleep(0.5)
    js("window.resizeTo(1440,900); window.moveTo(40,40);")
    time.sleep(0.5)
    z.focus()

    run.check("S1", "Startup: customization attached to the main window", lambda: (lambda r: (
        r["ready"] == "true" and r["tiles"] == "true" and r["card"] == "true" and all(r["ids"].values()), r))(js(
        """return {version:Services.appinfo.version, ready:document.documentElement.getAttribute('local-zia-ready'),
          tiles:document.documentElement.getAttribute('zia-tiles-ready'), card:document.documentElement.getAttribute('local-zia-card'),
          ids:Object.fromEntries(['zia-search-bubble','local-zia-clean','zia-youtube-dock','local-zia-tab-hover','zia-compact-location','zia-nav-load','zia-essentials']
             .map(i=>[i,!!document.getElementById(i)])), enabledPref:Services.prefs.getBoolPref('local.zia.enabled',false)};""")), P)

    # Open fictitious tabs: 4 pinned + 3 normal.
    for sid in ("nimbus", "velours", "orbite", "lumen"):
        z.open_tab(z.url(sid), pinned=True)
    for sid in ("pixel", "brume", "sable"):
        z.open_tab(z.url(sid))
    for s in z.sites:
        z.wait_loaded(s["url"])
    js("const b=tabs().find(t=>!t.pinned && !spec(t).startsWith('http')); if (b && tabs().length>1) gBrowser.removeTab(b);")
    z.select(z.url("sable"))
    z.focus()
    time.sleep(1.5)

    if args.youtube_only:
        youtube(run, z, args)
        return []
    run.check("S2", "Startup: no error from the customization in the browser console", lambda: (lambda e: (not e, e or "0 errors"))(console_errors(z, args.install_root)), P)

    run.check("V1", "Appearance: page card, glass sidebar, compact location, rounded content", lambda: (lambda r: (
        r["card"] and r["radius"] not in ("0px", "") and r["compact"] and r["sheet"], r))(js(
        """const box=$('#tabbrowser-tabbox'), cs=getComputedStyle(box);
           return {card:box.contains($('#navigator-toolbox')), radius:cs.borderTopLeftRadius, margin:cs.margin,
             compact:$('#zia-compact-location')?.textContent, sheet:Services.prefs.getBoolPref('toolkit.legacyUserProfileCustomizations.stylesheets'),
             mica:document.documentElement.getAttribute('windowsmica'), accent:document.documentElement.style.getPropertyValue('--fx-accent'),
             siteBg:document.documentElement.style.getPropertyValue('--fx-site-bg')};""")), P)
    run.record("V1s", "Appearance screenshot (Marionette, chrome)", "INFO", z.shot("A-main-expanded"), P)

    run.check("T1", "Vertical tabs: native vertical tab strip, expanded sidebar", lambda: (lambda r: (
        r["vertical"] and r["expanded"] and r["visible"], r))(js(
        """const tc=gBrowser.tabContainer; return {vertical:tc.verticalMode, expanded:tc.hasAttribute('expanded'),
           visible:$('#vertical-tabs').hasAttribute('visible'), width:Math.round(rect($('#vertical-tabs')).w),
           prefs:['sidebar.verticalTabs','sidebar.revamp'].map(p=>Services.prefs.getBoolPref(p))};""")), P)

    essentials_js = """const host=$('#pinned-tabs-container'); const sb=host.shadowRoot?.querySelector('[part~=scrollbox]')||host;
        const view=rect(sb); const pins=tabs().filter(t=>t.pinned);
        const cards=pins.map(t=>{const r=rect(t.querySelector('.tab-background')||t); return {label:t.label, r,
          inside: r.w>0 && r.h>0 && r.x>=view.x-0.5 && r.y>=view.y-0.5 && r.x+r.w<=view.x+view.w+0.5 && r.y+r.h<=view.y+view.h+0.5,
          pending:t.hasAttribute('pending'), selected:t.selected}});
        return {count:pins.length, view, columns:new Set(cards.map(c=>Math.round(c.r.x))).size, rows:new Set(cards.map(c=>Math.round(c.r.y))).size,
          allInside:cards.every(c=>c.inside), scrollH:sb.scrollHeight, clientH:sb.clientHeight, cards};"""
    run.check("E1", "Essentials: 4 pinned cards visible at once, 2-column grid, no clipping (expanded)", lambda: (lambda r: (
        r["count"] == 4 and r["allInside"] and r["columns"] == 2 and r["scrollH"] <= r["clientH"] + 1,
        {k: r[k] for k in ("count", "columns", "rows", "allInside", "scrollH", "clientH")} | {"sizes": [(round(c["r"]["w"]), round(c["r"]["h"])) for c in r["cards"]]}))(js(essentials_js)), P)

    # Glowing outline on the selected Essential.
    z.select(z.url("velours"))
    time.sleep(0.6)
    run.check("E2", "Essentials: selected card has the coloured glowing outline", lambda: (lambda r: (
        r["sel"]["bgImage"].count("gradient") >= 3 and r["sel"]["bgImage"] != r["other"]["bgImage"], r))(js(
        """const st=t=>{const b=getComputedStyle(t.querySelector('.tab-background'));return {bgImage:b.backgroundImage.slice(0,260),border:b.borderTopColor,shadow:b.boxShadow.slice(0,120),
             accent:t.style.getPropertyValue('--fx-tab-accent')}};
           const sel=gBrowser.selectedTab, other=tabs().find(t=>t.pinned&&!t.selected);
           return {selLabel:sel.label, sel:st(sel), other:st(other)};""")), P)
    run.record("E2s", "Selected Essential screenshot", "INFO", z.shot("A-essential-selected"), P)

    # Hover card on an unselected normal tab.
    z.select(z.url("sable"))
    c = js("return rect(tabFor(arguments[0]));", z.url("brume"))
    content = js("return rect(gBrowser.selectedBrowser);")
    z.c.move(content["cx"], content["cy"])
    time.sleep(0.3)
    z.c.move(c["cx"], c["cy"])
    time.sleep(1.4)
    hover = js("""const h=$('#local-zia-tab-hover'); return {hidden:h.hidden, state:h.dataset.state, title:h.querySelector('.local-zia-hover-title').textContent,
        host:h.querySelector('.local-zia-hover-host').textContent, buttons:[...h.querySelectorAll('button')].filter(b=>!b.hidden).map(b=>b.title),
        thumb:!!h.querySelector('canvas'), r:rect(h)};""")
    run.record("H1", "Hover card appears on a vertical tab with title, host and actions",
               "PASS" if (not hover["hidden"] and hover["title"] == "Bibliotheque Brume" and hover["host"].startswith("127.0.0.1")) else "FAIL", hover, P)
    run.record("H1s", "Hover card screenshot", "INFO", z.shot("A-hover-card"), P)
    z.c.move(content["cx"], content["cy"])
    time.sleep(0.8)
    run.check("H2", "Hover card hides when the pointer leaves", lambda: (lambda r: (r, {"hidden": r}))(js("return $('#local-zia-tab-hover').hidden;")), P)

    # Search bubble ----------------------------------------------------------
    z.focus()
    js("Services.prefs.setIntPref('ui.prefersReducedMotion',0);")
    z.key(CTRL, "t")
    time.sleep(0.5)
    b = z.bubble()
    run.record("B1", "Ctrl+T opens the search bubble (new-tab mode, input focused)",
               "PASS" if b["open"] and b["mode"] == "new" and b["focused"] == "zia-search-input" else "FAIL",
               {k: b[k] for k in ("open", "mode", "focused", "context", "anims")}, P)
    try:
        wait(lambda: all(r["icon"] for r in z.bubble()["rows"]), 6, 0.3, "favicons")
    except TimeoutError:
        pass
    b = z.bubble()
    http_tabs = len(z.sites)
    run.record("B2", "Open-tab list with favicons and host addresses",
               "PASS" if (len(b["rows"]) == min(8, http_tabs) and all(r["kind"] == "tab" for r in b["rows"])
                          and all(r["icon"] for r in b["rows"]) and all(r["detail"].startswith("127.0.0.1:") for r in b["rows"])) else "FAIL",
               {"rows": [(r["title"], r["detail"], r["icon"]) for r in b["rows"]]}, P)
    run.record("B2s", "Search bubble screenshot", "INFO", z.shot("A-search-bubble"), P)
    # Keyboard navigation
    seq = []
    for k in (DOWN, DOWN, UP, UP):
        z.key(k)
        time.sleep(0.15)
        seq.append([i for i, r in enumerate(z.bubble()["rows"]) if r["sel"] == "true"])
    n = len(b["rows"])
    run.record("B3", "Keyboard navigation: arrows move and wrap the selection",
               "PASS" if seq == [[0], [1], [0], [n - 1]] else "FAIL", {"selectedAfter Down,Down,Up,Up": seq, "rows": n}, P)
    z.key(ESC)
    time.sleep(0.05)
    mid = z.bubble()
    time.sleep(0.4)
    run.record("B4", "Escape closes the bubble (animated when motion allowed)",
               "PASS" if not z.bubble()["open"] else "FAIL", {"rightAfterEscape": {"open": mid["open"], "closing": mid["closing"]}, "openingAnimations": b["anims"]}, P)
    # Ctrl+K
    z.key(CTRL, "k")
    time.sleep(0.4)
    b = z.bubble()
    run.record("B5", "Ctrl+K opens the bubble (current-tab mode)", "PASS" if b["open"] and b["mode"] == "current" else "FAIL",
               {k: b[k] for k in ("open", "mode", "focused", "context")}, P)
    # Return to existing tab without duplication
    count_before = js("return gBrowser.tabs.length;")
    z.c.type_text("Velours")
    time.sleep(0.6)
    b = z.bubble()
    tab_rows = [r for r in b["rows"] if r["kind"] == "tab"]
    z.key(DOWN)
    time.sleep(0.1)
    z.key(ENTER)
    time.sleep(0.6)
    r = js("return {sel:gBrowser.selectedTab.label, count:gBrowser.tabs.length, open:$('#zia-search-bubble').open};")
    run.record("B6", "Choosing an open tab switches to it without duplicating",
               "PASS" if (tab_rows and tab_rows[0]["title"] == "Jardin Velours" and r["sel"] == "Jardin Velours" and r["count"] == count_before and not r["open"]) else "FAIL",
               {"filteredRows": [(x["kind"], x["title"]) for x in b["rows"]], "after": r, "countBefore": count_before}, P)
    # Direct address in Ctrl+K (current tab)
    z.select(z.url("sable"))
    z.focus()
    z.key(CTRL, "k")
    time.sleep(0.3)
    target = z.url("sable", "page2").replace("http://", "")
    z.c.type_text(target)
    time.sleep(0.2)
    z.key(ENTER)
    try:
        wait(lambda: js("return spec(gBrowser.selectedTab).endsWith('/page2');"), 8, 0.2, "page2")
    except TimeoutError:
        pass
    r = js("return {url:spec(gBrowser.selectedTab), count:gBrowser.tabs.length};")
    run.record("B7", "Ctrl+K + address loads in the current tab (http for 127.0.0.1)",
               "PASS" if r["url"] == "http://" + target and r["count"] == count_before else "FAIL", r, P)
    # Alias @wiki in Ctrl+T (new tab): verify the URL then close it.
    z.key(CTRL, "t")
    time.sleep(0.3)
    z.c.type_text("@wiki onglets verticaux essai qa")
    time.sleep(0.2)
    z.key(ENTER)
    time.sleep(1.0)
    r = js("return {url:spec(gBrowser.selectedTab), count:gBrowser.tabs.length};")
    ok = r["url"].startswith("https://fr.wikipedia.org/w/index.php?search=onglets+verticaux") and r["count"] == count_before + 1
    run.record("B8", "Alias @wiki opens Wikipedia search in a new tab", "PASS" if ok else "FAIL", r, P)
    if r["count"] == count_before + 1:
        js("gBrowser.removeTab(gBrowser.selectedTab);")
    z.select(z.url("sable"))
    # @ytb only builds the URL; checked without loading the page: open then immediately inspect
    z.key(CTRL, "t")
    time.sleep(0.3)
    z.c.type_text("@ytb big buck bunny")
    time.sleep(0.2)
    z.key(ENTER)
    time.sleep(0.8)
    r = js("return {url:spec(gBrowser.selectedTab), count:gBrowser.tabs.length};")
    run.record("B9", "Alias @ytb opens YouTube search in a new tab",
               "PASS" if r["url"].startswith("https://www.youtube.com/results?search_query=big+buck+bunny") else "FAIL", r, P)
    if r["count"] == count_before + 1:
        js("gBrowser.removeTab(gBrowser.selectedTab);")
    z.select(z.url("sable"))
    # Typing plain words: engine suggestions (network, see NETWORK.md). They must follow
    # Firefox's own settings: browser.search.suggest.enabled AND browser.urlbar.suggest.searches.
    engine = z.c.async_js("""const done=arguments[arguments.length-1]; const {SearchService}=ChromeUtils.importESModule('moz-src:///toolkit/components/search/SearchService.sys.mjs');
                      SearchService.getDefault().then(e=>done(e?.name||''),()=>done('?'));""")
    suggest_count = lambda: js("return (window.__qaNet||[]).filter(n=>n.topic==='http-on-opening-request' && /complete\\/search|suggest/.test(n.path) && n.triggering==='system').length;")

    def typed(word):
        z.focus()
        z.key(CTRL, "k")
        time.sleep(0.3)
        n0 = suggest_count()
        z.c.type_text(word)
        time.sleep(2.5)
        b = z.bubble()
        z.key(ESC)
        time.sleep(0.4)
        return [(r["kind"], r["title"]) for r in b["rows"]], suggest_count() - n0

    prefs = js("return {searchSuggest:Services.prefs.getBoolPref('browser.search.suggest.enabled',true), urlbarSuggest:Services.prefs.getBoolPref('browser.urlbar.suggest.searches',true), urlbarSuggestIsDefault:!Services.prefs.prefHasUserValue('browser.urlbar.suggest.searches')};")
    js("Services.prefs.setBoolPref('browser.urlbar.suggest.searches', false);")
    rows_off, req_off = typed("navigateur")
    js("Services.prefs.setBoolPref('browser.urlbar.suggest.searches', true);")
    rows_on, req_on = typed("navigateur")
    js("Services.prefs.clearUserPref('browser.urlbar.suggest.searches');")
    run.record("B10", "Engine suggestions in the bubble follow Firefox's suggestion settings (off: none, no request; on: shown)",
               "PASS" if (not any(k == "query" for k, _ in rows_off) and req_off == 0 and any(k == "query" for k, _ in rows_on) and req_on > 0) else "FAIL",
               {"profileDefaults": prefs, "engine": engine, "off": {"rows": rows_off, "requests": req_off}, "on": {"rows": rows_on[:6], "requests": req_on}}, P)

    # Reduced motion
    js("Services.prefs.setIntPref('ui.prefersReducedMotion',1);")
    time.sleep(0.3)
    z.key(CTRL, "t")
    time.sleep(0.2)
    b1 = z.bubble()
    z.key(ESC)
    b2 = z.bubble()
    mm = js("return matchMedia('(prefers-reduced-motion: reduce)').matches;")
    js("Services.prefs.setIntPref('ui.prefersReducedMotion',0);")
    time.sleep(0.3)
    z.key(CTRL, "t")
    time.sleep(0.03)
    b3 = z.bubble()
    z.key(ESC)
    b4 = z.bubble()
    time.sleep(0.4)
    js("Services.prefs.clearUserPref('ui.prefersReducedMotion');")
    run.record("M1", "Animations: present normally, removed with prefers-reduced-motion",
               "PASS" if (mm and b1["open"] and not b1["anims"] and not b2["open"] and b3["anims"] and b4["closing"]) else "FAIL",
               {"reduce": {"matches": mm, "openAnims": b1["anims"], "openAfterEsc": b2["open"]},
                "normal": {"openAnims": b3["anims"], "closingAfterEsc": b4["closing"]}}, P)

    # Coloured load line
    z.select(z.url("sable"))
    z.focus()
    time.sleep(3.5)  # let the site colour sampler run (needs window focus)
    js("const P=Services.scriptSecurityManager.getSystemPrincipal(); gBrowser.selectedBrowser.loadURI(Services.io.newURI(arguments[0]),{triggeringPrincipal:P});", z.url("sable", "slow"))
    samples = []
    t0 = time.time()
    while time.time() - t0 < 5.5:
        samples.append(js("""const l=$('#zia-nav-load'); return {phase:l.getAttribute('data-phase'), p:l.style.getPropertyValue('--zia-load-progress'),
            accent:l.style.getPropertyValue('--zia-loading-accent'), opacity:getComputedStyle(l).opacity};"""))
        time.sleep(0.25)
    phases = [s["phase"] for s in samples]
    accents = sorted({s["accent"] for s in samples if s["accent"]})
    run.record("L1", "Coloured load line during a navigation, then done/hidden",
               "PASS" if ("loading" in phases and accents and phases[-1] is None) else "FAIL",
               {"phases": [p for i, p in enumerate(phases) if i == 0 or p != phases[i - 1]],
                "progress": [s["p"] for s in samples if s["phase"] == "loading"][:6], "accent": accents,
                "siteBg": js("return document.documentElement.style.getPropertyValue('--fx-site-bg');"),
                "tabAccent": js("return gBrowser.selectedTab.style.getPropertyValue('--fx-tab-accent');")}, P)

    # Ctrl+N (customKeys.json): duplicate tab
    n0 = js("return gBrowser.tabs.length;")
    z.focus()
    z.key(CTRL, "n")
    time.sleep(1.0)
    r = js("return {count:gBrowser.tabs.length, sel:spec(gBrowser.selectedTab), wins:[...Services.wm.getEnumerator('navigator:browser')].length};")
    run.record("K1", "Ctrl+N duplicates the current tab (customKeys.json)", "PASS" if r["count"] == n0 + 1 and r["wins"] == 1 else "FAIL", r, P)

    # Ctrl+W on a normal tab closes it
    n0 = js("return gBrowser.tabs.length;")
    z.key(CTRL, "w")
    time.sleep(0.8)
    r = js("return {count:gBrowser.tabs.length, sel:gBrowser.selectedTab.label};")
    run.record("W1", "Ctrl+W on a normal tab closes it", "PASS" if r["count"] == n0 - 1 else "FAIL", dict(r, before=n0), P)

    # Ctrl+W on a pinned (loaded) tab unloads it
    z.select(z.url("orbite"))
    z.wait_loaded(z.url("orbite"))
    n0 = js("return gBrowser.tabs.length;")
    z.focus()
    z.key(CTRL, "w")
    time.sleep(1.2)
    r = js("""const t=tabFor(arguments[0]); return {count:gBrowser.tabs.length, exists:!!t, pinned:t?.pinned, pending:t?.hasAttribute('pending'),
        selected:t?.selected, nowSelected:gBrowser.selectedTab.label, linkedPanel:!!t?.linkedPanel};""", z.url("orbite"))
    run.record("W2", "Ctrl+W on a pinned tab unloads it and keeps it pinned",
               "PASS" if r["count"] == n0 and r["exists"] and r["pinned"] and r["pending"] else "FAIL", dict(r, before=n0), P)
    run.record("W2s", "Unloaded Essential screenshot", "INFO", z.shot("A-essential-unloaded"), P)

    # YouTube mini-player
    if not args.skip_youtube:
        youtube(run, z, args)

    # Nettoyer
    for sid in ("pixel", "brume"):
        if not js("return !!tabFor(arguments[0]);", z.url(sid)):
            z.open_tab(z.url(sid))
    z.select(z.url("sable"))
    time.sleep(0.5)
    before = js("return tabs().map(t=>({l:t.label,p:t.pinned,s:t.selected}));")
    btn = js("const b=$('#local-zia-clean'); return Object.assign(rect(b),{disabled:b.disabled,label:b.getAttribute('label')});")
    z.c.click_at(btn["cx"], btn["cy"])
    time.sleep(1.2)
    after = js("return tabs().map(t=>({l:t.label,p:t.pinned,s:t.selected}));")
    keep = [t for t in before if t["p"] or t["s"]]
    run.record("N1", "'Nettoyer' closes other tabs, keeps the active tab and the pinned Essentials",
               "PASS" if (not btn["disabled"] and len(after) == len(keep) and all(t["p"] or t["s"] for t in after)) else "FAIL",
               {"button": btn, "before": len(before), "after": [(t["l"], t["p"], t["s"]) for t in after],
                "disabledNow": js("return $('#local-zia-clean').disabled;")}, P)
    # Restore normal tabs for later phases
    for sid in ("pixel", "brume"):
        z.open_tab(z.url(sid))
    for sid in ("pixel", "brume"):
        z.wait_loaded(z.url(sid))

    # Collapsed sidebar
    def toggle_sidebar():
        b = js("const b=$('#sidebar-button'); return b && !b.hidden ? rect(b) : null;")
        if b and b["w"] > 0:
            z.c.click_at(b["cx"], b["cy"])
            return "click #sidebar-button"
        js("SidebarController.toggleExpanded();")
        return "SidebarController.toggleExpanded()"

    how = toggle_sidebar()
    time.sleep(1.0)
    r = js(essentials_js.replace("return {", "return {expanded:gBrowser.tabContainer.hasAttribute('expanded'), rail:rect($('#vertical-tabs')).w, clean:rect($('#local-zia-clean')), "))
    run.record("C1", "Collapsed sidebar: narrow rail, Essentials stacked and fully visible",
               "PASS" if (not r["expanded"] and r["rail"] < 120 and r["count"] == 4 and r["allInside"]) else "FAIL",
               dict({k: r[k] for k in ("expanded", "rail", "count", "columns", "rows", "allInside", "clean")}, how=how), P)
    run.record("C1s", "Collapsed sidebar screenshot", "INFO", z.shot("A-collapsed"), P)
    z.select(z.url("sable"))
    c = js("return rect(tabFor(arguments[0]));", z.url("pixel"))
    z.c.move(content["cx"], content["cy"])
    time.sleep(0.2)
    z.c.move(c["cx"], c["cy"])
    time.sleep(1.4)
    hover = js("const h=$('#local-zia-tab-hover'); return {hidden:h.hidden, title:h.querySelector('.local-zia-hover-title').textContent, r:rect(h), rail:rect($('#vertical-tabs'))};")
    run.record("C2", "Collapsed sidebar: hover card still shows next to the rail",
               "PASS" if (not hover["hidden"] and hover["title"] == "Carnet Pixel" and hover["r"]["x"] >= hover["rail"]["x"] + hover["rail"]["w"]) else "FAIL", hover, P)
    z.c.move(content["cx"], content["cy"])
    time.sleep(0.5)
    toggle_sidebar()
    time.sleep(1.0)
    run.check("C3", "Sidebar expands again", lambda: (lambda e: (e, {"expanded": e}))(js("return gBrowser.tabContainer.hasAttribute('expanded');")), P)

    # Prepare a slow pinned Essential for the loading-state check after restart
    z.open_tab(z.url("sable", "slow"), pinned=True)
    time.sleep(4)
    js("const t=tabFor(arguments[0]); if (t) gBrowser.moveTabTo(t,{tabIndex:4});", z.url("sable", "slow"))
    z.select(z.url("sable"))
    z.select(z.url("pixel"))
    state = js("return tabs().map(t=>({url:spec(t),pinned:t.pinned,selected:t.selected}));")
    (run.out / "state-before-restart.json").write_text(json.dumps(state, indent=1), encoding="utf-8")
    return state


def youtube(run: Run, z: Zia, args):
    P = "A"
    js = z.js
    z.select(z.url("sable"))
    js("Services.prefs.setIntPref('media.autoplay.default',0);")  # test profile only: allow autoplay
    z.open_tab(args.video, select=True)
    load_accent = set()
    t0 = time.time()
    while time.time() - t0 < 4:
        a = js("return $('#zia-nav-load').style.getPropertyValue('--zia-loading-accent');")
        if a:
            load_accent.add(a)
        time.sleep(0.2)
    # Consent page (EU): reject optional cookies in the TEST profile only.
    # Point Marionette's content context at the YouTube tab (handles are content-context ids).
    z.c.set_context("content")
    found = None
    for h in z.c.call("WebDriver:GetWindowHandles"):
        z.c.call("WebDriver:SwitchToWindow", {"handle": h, "focus": False})
        if "youtube.com" in z.c.call("WebDriver:GetCurrentURL"):
            found = h
            break
    z.c.set_context("chrome")
    z.select("https://www.youtube.com/")
    z.select("https://consent.youtube.com/") if not js("return gBrowser.selectedTab.linkedBrowser.currentURI.host.includes('youtube');") else None

    def content(script):
        z.c.set_context("content")
        try:
            return z.c.js(script)
        finally:
            z.c.set_context("chrome")

    consent = None
    for _ in range(30):
        url = js("return spec(gBrowser.selectedTab);")
        if "consent." in url or True:
            try:
                consent = content("""const b=[...document.querySelectorAll('button, [role=button]')].find(b=>/Tout refuser|Reject all/i.test(b.textContent||b.getAttribute('aria-label')||''));
                    if (b) { b.click(); return 'clicked:'+location.host; } return null;""") or consent
            except Exception:
                pass
        if js("return /youtube\\.com\\/watch/.test(spec(gBrowser.selectedTab)) && !gBrowser.selectedTab.hasAttribute('busy');") and consent:
            break
        time.sleep(1)
    def video():
        try:
            return content("""const v=document.querySelector('#movie_player video') || document.querySelector('video');
                return v ? {paused:v.paused, muted:v.muted, t:Math.round(v.currentTime*10)/10, videos:document.querySelectorAll('video').length, url:location.pathname+location.search} : null;""")
        except Exception as e:  # noqa: BLE001
            return str(e)[:80]

    playing = None
    for _ in range(25):
        try:
            playing = content("""const v=document.querySelector('video'); if(!v) return null;
                if (v.paused) { const p=v.play(); if (p) p.catch(()=>{}); }
                // YouTube may start muted; Firefox only controls audible media, so unmute like a user would.
                const mp=document.querySelector('#movie_player'); if (v.muted) { try { mp.unMute(); mp.setVolume(40); } catch(_) { v.muted=false; } }
                return {paused:v.paused, t:v.currentTime, d:v.duration, muted:v.muted, ad:!!document.querySelector('.ad-showing')};""")
        except Exception as e:  # noqa: BLE001
            playing = str(e)
        if isinstance(playing, dict) and not playing["paused"] and not playing["muted"] and playing["t"] > 1 and not playing["ad"]:
            break
        time.sleep(1)
    try:
        wait(lambda: js("return !!gBrowser.selectedBrowser.browsingContext.mediaController?.isPlaying;"), 10, 0.3, "media controller")
    except TimeoutError:
        pass
    yt_url = js("return spec(gBrowser.selectedTab);")
    run.record("Y0", "YouTube video plays in the test profile", "PASS" if isinstance(playing, dict) and not playing["paused"] else "FAIL",
               {"consent": consent, "video": playing, "url": yt_url, "loadLineAccent": sorted(load_accent)}, P)
    run.record("L2", "Load line uses the site colour (YouTube red #ff174c)", "PASS" if "#ff174c" in load_accent else "FAIL",
               {"accentsSeen": sorted(load_accent)}, P)

    # Switch away: dock appears
    z.select(z.url("sable"))
    time.sleep(2.5)
    dock_js = """const c=$('#zia-youtube-dock'); const yt=tabs().find(t=>/youtube\\.com\\/watch/.test(spec(t)));
        const mc=yt?.linkedBrowser.browsingContext.mediaController;
        return {hidden:c.hidden, playing:c.hasAttribute('data-playing'), muted:c.hasAttribute('data-muted'),
          title:c.querySelector('.zia-ytd-title').textContent, artist:c.querySelector('.zia-ytd-artist').textContent,
          accent:c.style.getPropertyValue('--zia-ytd-accent'), cover:!c.querySelector('.zia-ytd-cover').hidden,
          ringKnown:c.querySelector('.zia-ytd-ring').hasAttribute('data-known'),
          ringDash:c.querySelector('.zia-ytd-ring-time').style.strokeDasharray, clock:c.querySelector('.zia-ytd-clock').textContent,
          elapsed:c.querySelector('.zia-ytd-timeline span').textContent, range:Number(c.querySelector('input[type=range]').value),
          mcPlaying:mc?.isPlaying, mcMuted:mc?.isMuted, r:rect(c), selected:gBrowser.selectedTab.label,
          halo:getComputedStyle(c).boxShadow.slice(0,160)};"""
    d = js(dock_js)
    run.record("Y1", "Mini-player dock appears when leaving the playing YouTube tab", "PASS" if not d["hidden"] and d["playing"] else "FAIL", d, P)
    try:
        wait(lambda: js("return !!$('#zia-youtube-dock').style.getPropertyValue('--zia-ytd-accent');"), 8, 0.5, "artwork colour")
    except TimeoutError:
        pass
    d = js(dock_js)
    run.record("Y2", "Coloured halo from the video artwork + progress ring",
               "PASS" if d["accent"] and d["cover"] and d["ringKnown"] and d["ringDash"] else "FAIL",
               {k: d[k] for k in ("accent", "cover", "ringKnown", "ringDash", "clock", "halo")}, P)
    run.record("Y2s", "Mini-player screenshot", "INFO", z.shot("A-mini-player"), P)

    def press(label_re):
        # Hover the dock (it expands on hover), then click the button with a real pointer.
        cr = js("return rect($('#zia-youtube-dock'));")
        z.c.move(cr["cx"], cr["cy"])
        time.sleep(0.5)
        b = js("""const b=[...$('#zia-youtube-dock').querySelectorAll('button')].find(b=>new RegExp(arguments[0]).test(b.title));
                  const r=rect(b); return r && r.w>0 ? r : null;""", label_re)
        if b:
            z.c.click_at(b["cx"], b["cy"])
            how = "pointer"
        else:
            js("""[...$('#zia-youtube-dock').querySelectorAll('button')].find(b=>new RegExp(arguments[0]).test(b.title)).click();""", label_re)
            how = "element.click() (button not laid out)"
        time.sleep(1.2)
        return how

    how = press("^Pause$")
    d1 = js(dock_js)
    how2 = press("^Lecture$")
    d2 = js(dock_js)
    run.record("Y3", "Dock play/pause controls the source video", "PASS" if (not d1["mcPlaying"] and d2["mcPlaying"]) else "FAIL",
               {"afterPause": {"dock": d1["playing"], "media": d1["mcPlaying"]}, "afterPlay": {"dock": d2["playing"], "media": d2["mcPlaying"]}, "how": [how, how2]}, P)
    d0 = js(dock_js)
    first, second = ("^Rétablir le son$", "^Couper le son$") if d0["muted"] else ("^Couper le son$", "^Rétablir le son$")
    how = press(first)
    d1 = js(dock_js)
    v1 = video()
    how2 = press(second)
    d2 = js(dock_js)
    v2 = video()
    run.record("Y4", "Dock mute/unmute (volume) controls the source video",
               "PASS" if (d1["muted"] != d0["muted"] and d2["muted"] == d0["muted"] and isinstance(v1, dict) and v1["muted"] == d1["muted"]
                          and isinstance(v2, dict) and v2["muted"] == d2["muted"]) else "FAIL",
               {"initialMuted": d0["muted"], "afterFirst": {"dock": d1["muted"], "video": v1},
                "afterSecond": {"dock": d2["muted"], "video": v2}, "how": [how, how2]}, P)
    t_a = js(dock_js)["range"]
    press("^Avancer de 10")
    t_b = js(dock_js)["range"]
    press("^Reculer de 10")
    t_c = js(dock_js)["range"]
    run.record("Y5", "Dock +10 s / -10 s", "PASS" if (t_b - t_a >= 8 and t_b - t_c >= 7) else "FAIL",
               {"before": t_a, "after+10": t_b, "after-10": t_c}, P)
    v_before = video()
    press("^Revenir à la vidéo$")
    r = js("return {sel:spec(gBrowser.selectedTab), dockHidden:$('#zia-youtube-dock').hidden};")
    r.update(videoBefore=v_before, videoAfter=video())
    time.sleep(2)
    r.update(videoAfter2s=video())
    run.record("Y6", "Dock 'return to video' selects the source tab", "PASS" if "youtube.com/watch" in r["sel"] and r["dockHidden"] else "FAIL", r, P)
    z.select(z.url("sable"))
    time.sleep(1.5)
    r6b = video()
    before_close = dict(dock=not js("return $('#zia-youtube-dock').hidden;"), dockPlaying=js("return $('#zia-youtube-dock').hasAttribute('data-playing');"),
                        mcPlaying=js("return tabs().find(t=>/youtube\\.com\\/watch/.test(spec(t)))?.linkedBrowser.browsingContext.mediaController.isPlaying;"), video=video())
    press("^Masquer le lecteur$")
    time.sleep(0.6)
    r = js("return {dockHidden:$('#zia-youtube-dock').hidden, mcPlayingAfter:tabs().find(t=>/youtube\\.com\\/watch/.test(spec(t)))?.linkedBrowser.browsingContext.mediaController.isPlaying};")
    r.update(beforeClose=before_close, videoAfterClose=video(), videoAfterLeaving=r6b)
    run.record("Y7", "Dock close button hides the player (playback state of the tab unchanged)",
               "PASS" if r["dockHidden"] and before_close["dock"] and isinstance(r["videoAfterClose"], dict)
               and isinstance(before_close["video"], dict) and r["videoAfterClose"]["paused"] == before_close["video"]["paused"] else "FAIL", r, P)
    # Clean up: close the YouTube tab
    js("const t=tabs().find(t=>/youtube\\.com/.test(spec(t))); if (t) gBrowser.removeTab(t);")
    js("Services.prefs.clearUserPref('media.autoplay.default');")
    time.sleep(0.5)


# ---------------------------------------------------------------- phase B
def phase_b(run: Run, z: Zia, before, args):
    P = "B"
    js = z.js
    js(NETWORK_OBSERVER)
    time.sleep(2)
    now = js("return tabs().map(t=>({url:spec(t),pinned:t.pinned,selected:t.selected,pending:t.hasAttribute('pending'),label:t.label}));")
    pinned_now = [t for t in now if t["pinned"]]
    # Restored pinned tabs are lazy: their currentURI may still be about:blank, so compare by count/labels.
    run.record("R1", "Restart: tabs and pinned Essentials restored", "PASS" if (len(now) == len(before) and len(pinned_now) == len([t for t in before if t["pinned"]])) else "FAIL",
               {"before": [(t["url"], t["pinned"]) for t in before], "after": [(t["label"], t["pinned"], t["pending"]) for t in now]}, P)
    run.record("E3", "Essentials dormant after restart (pinned tabs not loaded, not selected)",
               "PASS" if (pinned_now and all(t["pending"] and not t["selected"] for t in pinned_now)) else "FAIL",
               [(t["label"], t["pending"], t["selected"]) for t in pinned_now], P)
    r = js("return {expanded:gBrowser.tabContainer.hasAttribute('expanded'), ready:document.documentElement.getAttribute('local-zia-ready')};")
    run.record("R2", "Restart: sidebar state and customization persist", "PASS" if r["expanded"] and r["ready"] == "true" else "FAIL", r, P)
    run.record("E3s", "Dormant Essentials screenshot after restart", "INFO", z.shot("B-dormant"), P)
    # Reactivation on click (real pointer)
    t = js("const t=tabs().find(t=>t.pinned && t.label==='Atelier Nimbus'); return rect(t);")
    z.c.click_at(t["cx"], t["cy"])
    try:
        wait(lambda: js("const t=tabs().find(t=>t.pinned && t.label==='Atelier Nimbus'); return t.selected && !t.hasAttribute('pending') && !t.hasAttribute('busy') && spec(t).startsWith('http');"), 10, 0.2, "reactivation")
    except TimeoutError:
        pass
    r = js("const t=tabs().find(t=>t.pinned && t.label==='Atelier Nimbus'); return {selected:t.selected, pending:t.hasAttribute('pending'), url:spec(t)};")
    run.record("E4", "Essential reactivates (loads) on click", "PASS" if r["selected"] and not r["pending"] and r["url"].startswith("http://127.0.0.1") else "FAIL", r, P)
    # Loading state on the slow Essential
    t = js("const t=tabs().find(t=>t.pinned && spec(t).includes('/slow') || t.pinned && /lent/.test(t.label)); return t ? rect(t) : null;")
    if t:
        z.c.click_at(t["cx"], t["cy"])
        seen = []
        t0 = time.time()
        while time.time() - t0 < 4:
            seen.append(js("""const t=gBrowser.selectedTab; const bg=t.querySelector('.tab-background');
                return {busy:t.hasAttribute('busy'), after:getComputedStyle(bg,'::after').content, anim:getComputedStyle(bg,'::after').animationName};"""))
            if seen[-1]["busy"]:
                z.shot("B-essential-loading")
            time.sleep(0.3)
        busy = [s for s in seen if s["busy"]]
        run.record("E5", "Essential shows the loading cue while loading", "PASS" if busy and busy[0]["after"] != "none" else "FAIL",
                   {"busySamples": len(busy), "first": busy[0] if busy else None, "last": seen[-1]}, P)
    else:
        run.record("E5", "Essential shows the loading cue while loading", "NOT TESTED", "slow pinned tab not found after restart", P)
    run.check("S3", "Restart: no error from the customization", lambda: (lambda e: (not e, e or "0 errors"))(console_errors(z, args.install_root)), P)


def _ps(script):
    return subprocess.run(["powershell", "-NoProfile", "-Command", script], capture_output=True, text=True).stdout.strip()


def _ours(app_dir: Path):
    # Processes whose executable lives under OUR app directory only.
    return ("$p=[IO.Path]::GetFullPath('" + str(app_dir) + "').TrimEnd('\\')+'\\'; "
            "$x=@(Get-CimInstance Win32_Process -Filter \"Name='firefox.exe'\" | Where-Object { $_.ExecutablePath -and "
            "$_.ExecutablePath.StartsWith($p,[StringComparison]::OrdinalIgnoreCase) }); ")


def main_window_pid(app_dir: Path):
    """PID of the visible main window of the test copy (for PrintWindow captures)."""
    out = _ps(_ours(app_dir) + "$x | ForEach-Object { Get-Process -Id $_.ProcessId -EA 0 } | "
              "Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1 -ExpandProperty Id")
    return int(out) if out else None


def count_running(app_dir: Path):
    out = _ps(_ours(app_dir) + "$x.Count")
    return int(out or 0)


def ensure_not_running(app_dir: Path):
    if count_running(app_dir):
        raise SystemExit("A firefox.exe from %s is already running; close it first." % app_dir)


def wait_exit(proc, app_dir, timeout=30):
    end = time.time() + timeout
    while time.time() < end:
        if count_running(app_dir) == 0:
            return True
        time.sleep(1)
    return False


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--install-root", default=os.path.join(os.environ.get("LOCALAPPDATA", ""), "Firefox-Zia-QA"),
                    help="TEST install root (folder name must start with Firefox-Zia-QA; its tabs are reset)")
    ap.add_argument("--firefox", help="firefox.exe to run (default: <install-root>\\app\\firefox.exe)")
    ap.add_argument("--profile", help="profile folder (default: <install-root>\\profile)")
    ap.add_argument("--out", default=str(HERE / "out"))
    ap.add_argument("--video", default=DEFAULT_VIDEO)
    ap.add_argument("--skip-youtube", action="store_true")
    ap.add_argument("--headless", action="store_true")
    ap.add_argument("--youtube-only", action="store_true", help="debug: open the fictitious tabs, run only the mini-player checks")
    args = ap.parse_args()

    root = Path(args.install_root)
    if not root.name.lower().startswith("firefox-zia-qa"):
        raise SystemExit("Refusing to run: the test closes/resets tabs of %s. Use a dedicated root named Firefox-Zia-QA*." % root)
    exe =Path(args.firefox) if args.firefox else root / "app" / "firefox.exe"
    profile = Path(args.profile) if args.profile else root / "profile"
    out = Path(args.out)
    shots = out / "shots"
    shots.mkdir(parents=True, exist_ok=True)
    if not exe.exists() or not profile.exists():
        raise SystemExit("Firefox-Zia not installed in %s" % root)
    ensure_not_running(exe.parent)

    run = Run(out)
    server = SiteServer().start()
    meta = dict(installRoot=str(root), exe=str(exe), profile=str(profile), started=time.strftime("%Y-%m-%d %H:%M:%S"),
                sites=[(s["id"], s["url"]) for s in server.sites])
    net = []
    try:
        port = free_port()
        proc, c = start_firefox(exe, profile, port, log=str(out / "firefox-A.log"), headless=args.headless)
        z = Zia(c, server.sites, shots)
        meta["firefox"] = z.js("return Services.appinfo.version + ' (' + Services.appinfo.appBuildID + ')';")
        try:
            before = phase_a(run, z, args)
            if args.youtube_only:
                return
        finally:
            try:
                net += z.js("return window.__qaNet || [];")
            except Exception:
                pass
            c.quit()
            wait_exit(proc, exe.parent)
        time.sleep(1)
        port = free_port()
        proc, c = start_firefox(exe, profile, port, log=str(out / "firefox-B.log"), headless=args.headless)
        z = Zia(c, server.sites, shots)
        try:
            phase_b(run, z, before, args)
        finally:
            try:
                net += z.js("return window.__qaNet || [];")
            except Exception:
                pass
            c.quit()
            wait_exit(proc, exe.parent)
    finally:
        server.stop()
        (out / "network.json").write_text(json.dumps(net, indent=0), encoding="utf-8")
        run.save(meta)
        try:
            set_profile_pref(profile, "marionette.port", 2828)
        except Exception:
            pass
    fails = [r for r in run.results if r["status"] == "FAIL"]
    print("\n%d checks, %d failed" % (len([r for r in run.results if r["status"] in ("PASS", "FAIL")]), len(fails)))
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
