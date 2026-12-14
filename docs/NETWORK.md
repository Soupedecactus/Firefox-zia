# Network behaviour of Firefox-Zia

Measured on **2026-12-14** (Windows 11 25H2 build 26200, official Firefox **161.0.1** and **162.0**),
in isolated test profiles with fictitious local sites and one public YouTube video. This page lists every
request that the **customization** (`firefox/firefox-zia.cfg` and `firefox/zia-media/ZiaYouTubeDockChild.sys.mjs`)
can cause, and separates it from Firefox's own traffic, which Firefox-Zia does not change.

## Summary

| Domain | Initiated by | When | Data sent | How to disable |
|---|---|---|---|---|
| `i.ytimg.com` (any `*.ytimg.com`), `yt3.ggpht.com`, `yt3.googleusercontent.com` | Customization: mini-player artwork (`loadArt()`, `fetch` from the browser window, system principal) | Only while the YouTube mini-player is visible: a YouTube watch/shorts/live/embed page is playing (or was started) in a tab that is **not** the selected one | One `GET` of the thumbnail/avatar URL that the YouTube page already displays (it contains the video ID or channel avatar ID). No cookies (`credentials:'omit'`), no referrer, no redirects, no cache (`cache:'no-store'`), image types only, max 1.25 MB, 3.5 s timeout | Close the dock (✕) for that tab, or do not leave a playing YouTube tab in the background. There is no dedicated pref |
| Default search engine's suggestion endpoint (Google in the tested fr build: `www.google.com/complete/search`) or the engine selected with an `@alias` | Customization → Firefox's own `SearchSuggestionController` (same code as the address bar) | While typing ≥ 2 characters of plain words in the search bubble (Ctrl+T / Ctrl+K), after 240 ms | The typed words, as the address bar would send them | **Off by default** in the tested builds: the bubble requires both `browser.search.suggest.enabled` **and** `browser.urlbar.suggest.searches` (Settings › Search › "Show search suggestions" and "Show search suggestions in address bar results"). Never sent: URLs, IPs, paths, `@`, `:`, `/`, `\`, < 2 or > 150 characters; private windows only if `browser.search.suggest.enabled.private` |
| The site the user chose: search engine results page, `www.youtube.com/results` (`@ytb`), `fr.wikipedia.org/w/index.php` (`@wiki`), a typed address | User action in the bubble (top-level navigation, **null** triggering principal) | Only when the user presses Enter / clicks a row | A normal page load | — (user action) |
| None | Hover card thumbnails (`PageThumbs.captureTabPreviewThumbnail`), bubble favicons (`page-icon:` = local favicon database), site colour sampling (`drawSnapshot` of the visible page), coloured load line, Essentials | — | Nothing leaves the computer | — |

Nothing else. The customization has no telemetry, analytics, crash reporting, update check or remote
configuration. The PowerShell scripts make no network request (except `git pull` with `Update.cmd -Pull`).

## Method

1. **Attribution run (Marionette, chrome context).** `tests/functional/test_firefox_zia.py` registers an
   observer for `http-on-opening-request` and `http-on-modify-request` before exercising every feature
   (search bubble with typed words, `@ytb`, `@wiki`, typed address; hover card; Essentials; Ctrl+W; Nettoyer;
   collapsed sidebar; mini-player with play/pause, mute, ±10 s, return, close; restart). For each request it
   records host, path prefix, method, `loadInfo.loadingPrincipal` / `triggeringPrincipal` kind
   (system / content / null), content-policy type and, for `http-on-opening-request` (fired synchronously in
   `AsyncOpen`), the **JavaScript stack**. A request is attributed to the customization when
   `firefox-zia.cfg` appears in that stack. Raw logs: `network.json` in each run's output folder.
2. **Background run (no Marionette).** Marionette disables much of Firefox's background activity, so a
   fresh Firefox-Zia profile (Firefox 162 copy) was also started normally with
   `MOZ_LOG=timestamp,nsHttp:3,nsHostResolver:3` and left idle on the first-run screen; the hosts it
   resolved/contacted are listed below.

## Results of the attribution run

Requests whose JS stack contains `firefox-zia.cfg` (identical on 161 and 162; line numbers differ by version
of the file):

| Stack frame | Host | Policy type | Principal | Meaning |
|---|---|---|---|---|
| `loadArt()` → `fetch` | `i.ytimg.com` (`/vi/<id>/hqdefault.jpg`) | 20 (fetch) | system | mini-player cover |
| `loadArt()` → `fetch` | `yt3.ggpht.com` (channel avatar) | 20 (fetch) | system | mini-player cover (avatar preferred) |
| `refreshSuggestions()` → `SearchSuggestionController.fetch` | `www.google.com` `/complete/search` | 11 (XHR/other) | system | bubble suggestions — only when both suggestion prefs are on (see B10 in TESTING.md: 0 requests when off, 1 per typed word when on) |
| form `submit` → `URILoadingHelper.openWebLinkIn` | `www.youtube.com`, `fr.wikipedia.org`, `127.0.0.1` | 6 (document) | **null** | navigations requested by the user in the bubble |

All other requests seen in the run were either page loads and sub-resources of the pages the test opened
(content principal: YouTube, `googlevideo.com`, `ytimg.com`, `gstatic.com`, `fonts.googleapis.com`,
Wikipedia, `accounts.google.com` from YouTube's own scripts, the 127.0.0.1 test sites) or Firefox's own
background traffic (system principal, stack in Firefox modules):

| Firefox module (stack) | Hosts |
|---|---|
| Remote Settings (`services-settings/Utils.sys.mjs`) | `firefox.settings.services.mozilla.com`, `firefox-settings-attachments.cdn.mozilla.net`, `content-signature-2.cdn.mozilla.net` |
| GMP / OpenH264 / Widevine updates (`GMPInstallManager`, `ProductAddonChecker`) | `aus5.mozilla.org`, `ciscobinary.openh264.org`, `dl.google.com`, `update.googleapis.com` |
| Add-on install (`XPIInstall`) | `archive.mozilla.org` (system add-on / language resources) |

## Background traffic without Marionette (first run, idle)

Fresh Firefox-Zia profile on Firefox 162.0, started without Marionette and left idle for about 3.5 minutes.
The Mozilla Terms-of-Use / data-collection welcome dialog was **left unanswered**. All hosts below are
Firefox defaults; none of them come from the customization. `zia`-related hosts (`ytimg`, `ggpht`,
`/complete/search`) did **not** appear.

| Host | Mentions in log (channel + DNS lines) | Firefox feature | How to disable (Firefox setting / pref) |
|---|---|---|---|
| `firefox-settings-attachments.cdn.mozilla.net`, `firefox.settings.services.mozilla.com`, `content-signature-2.cdn.mozilla.net` | 878 / 102 / 96 | Remote Settings (blocklists, certificate revocation, search config, etc.) | Not recommended (security data) |
| `incoming.telemetry.mozilla.org` | 40 | Telemetry / Glean pings (`addons`, `events`, `messaging-system`, …) | Settings › Privacy › "Firefox Data Collection and Use"; `datareporting.healthreport.uploadEnabled=false` |
| `ads.mozilla.org` (`/v1/ads-preflight`), `merino.services.mozilla.com` (`curated-recommendations`) | 10 / 4 | Home page / New Tab sponsored content and recommended stories (preloaded although `browser.newtabpage.enabled=false`) | Settings › Home › uncheck "Sponsored shortcuts", "Recommended stories" |
| `prod.ohttp-gateway.prod.webservices.mozgcp.net`, `mozilla-ohttp.fastly-edge.com` | 8 / 8 | Oblivious-HTTP relay used by Firefox suggestions / ads | Same as above |
| `firefox-portal-detection.com` | 12 | Captive-portal / connectivity detection | `network.captive-portal-service.enabled=false`, `network.connectivity-service.enabled=false` |
| `aus5.mozilla.org`, `ciscobinary.openh264.org`, `edgedl.me.gvt1.com`, `update.googleapis.com` | 8 / 2 / 4 / 2 | Media plugin (OpenH264, Widevine) updates | `media.gmp-gmpopenh264.enabled=false`, `media.eme.enabled=false` (breaks DRM video) |
| `safebrowsing.googleapis.com` | 2 | Safe Browsing list updates (hashed prefixes only) | Settings › Privacy › "Block dangerous and deceptive content" (not recommended) |
| `location.services.mozilla.com` | 2 | Region detection for search defaults (`/v1/country`) | `browser.region.network.url=""` |
| `push.services.mozilla.com` | 2 | Web Push connection | `dom.push.enabled=false` |
| `services.addons.mozilla.org`, `archive.mozilla.org` | 2 / 2 | Add-on metadata / system add-on resources | `extensions.getAddons.cache.enabled=false` |

Firefox-Zia's `profile/user.js` does **not** change these defaults (only `browser.newtabpage.enabled=false`),
so a Firefox-Zia profile has the same background traffic as a fresh official Firefox profile.
The host list is in this file; the raw log is not shipped because it is 30 MB and contains per-installation identifiers.

## Notes

- The artwork fetch runs in the browser window (system principal) because the dock lives in the browser UI;
  it never sends cookies or a referrer and accepts only `https` URLs on the YouTube image hosts listed above
  (`safeImage()`), so a page cannot make it fetch arbitrary URLs.
- The JSWindowActor (`ZiaYouTubeDockChild`) makes no request; it only reads/sets the `<video>` element of
  the YouTube tab when the dock asks.
- Firefox's own traffic (updates, Remote Settings, Safe Browsing, telemetry after the Terms of Use are
  accepted, the Default Browser Agent, GMP plugins) is unchanged by Firefox-Zia and is controlled in Firefox's
  settings (Settings › Privacy & Security › Firefox Data Collection and Use), not by this project.
