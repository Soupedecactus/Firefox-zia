# Firefox-Zia: security and privacy audit

| | |
|---|---|
| Date | 2026-12-14 |
| Scope revision | `0.1.0` working tree (initial audit on `49e3a9c`, fixes verified on current code) |
| Firefox tested against | Release 161.x / 162.x on Windows 11 (64-bit) |
| Auditor | Automated review agent (Claude), at the maintainer's request |

This is an internal review, not a third-party certification. It records what
the code does, what we found, and the risks that remain by design.

## 1. Scope

Reviewed in full:

| Area | Files |
|---|---|
| Privileged browser code | `firefox/firefox-zia.cfg` (AutoConfig, runs with chrome privileges), `firefox/defaults/pref/firefox-zia-autoconfig.js` |
| Content-process actor | `firefox/zia-media/ZiaYouTubeDockChild.sys.mjs` (JSWindowActor child, YouTube pages only) |
| Profile payload | `profile/user.js`, `profile/customKeys.json`, `profile/chrome/userChrome.css`, `profile/chrome/userContent.css`, `config/user-overrides.example.js` |
| Installer and tooling | `scripts/FirefoxZia.psm1`, `scripts/*.ps1`, root `*.cmd`, `tests/tools/Capture-Window.ps1` |
| CI | `.github/workflows/` (added after the initial audit; verified against section 7) |

Out of scope: Mozilla Firefox itself (used unmodified, as Mozilla signed it),
the test suites under `tests/` (except the capture helper), and a separate
experimental extension that is **not** part of this project (section 8).

## 2. Method

1. Read every in-scope file line by line, following data from untrusted
   sources (web pages, content processes, tab titles and URLs, search
   suggestions, files in the profile) to privileged sinks (DOM, prefs, network,
   navigation, file system, process start).
2. Searched for dangerous sinks: `innerHTML`, `eval`, `Function`,
   `loadSubScript`, dynamic `import()`, `on*=` handlers, string timers,
   `fetch`/XHR/WebSocket, file writes, and pref writes. Only the sinks listed in
   section 4 exist. There is no `innerHTML`, `eval` or remote code.
3. Compared the published payload with the maintainer's original
   (pre-sanitization) payload to confirm that personal and test-only content
   was removed (section 6).
4. Tested the PowerShell behaviours that matter for deletion safety on Windows
   PowerShell 5.1 (build 26100), using throw-away folders:
   - `Remove-Item -Recurse -Force` does **not** follow directory junctions on
     this build. Older 5.1 builds did, so the scripts should not depend on it.
   - `robocopy /MIR` **does** follow a junction in the destination, both at
     the root and in nested folders, and deletes the files in the junction
     target. `/XJ` does not prevent this (finding F-01).
   - The installed `Microsoft.PowerShell.Archive` module checks that
     `Expand-Archive` entries stay inside the destination folder, so it blocks
     zip-slip.
5. Checked that all 50 `.exe`/`.dll` files of an official Firefox install
   carry a valid Authenticode signature from Mozilla Corporation (36) or
   Microsoft Corporation (14). This confirms that the stricter integrity check
   proposed in F-08 is feasible. The proposed check passes on that install.
   Note: `-Include` is silently ignored together with `-LiteralPath` in
   Windows PowerShell 5.1, so the check filters by extension instead.
6. Looked at what copies of Firefox register in the per-user Windows registry
   and Task Scheduler (read-only, F-03).

Personal browser data (Firefox profiles under `%APPDATA%\Mozilla`, logins,
cookies, history, sessions) was **not** opened during this audit.

## 3. Findings

Severity: Critical / High / Medium / Low / Info. Status: **Fixed-in-sanitization**
(already removed before publication), **Proposed-fix** (a patch is proposed;
check the code to see whether it has landed), **Residual-accepted** (a known
risk we keep, explained in section 5).

| ID | Sev. | Location | Description | Status |
|---|---|---|---|---|
| F-01 | Medium | `scripts/install.ps1:62` | `robocopy /MIR` into `app\` follows junctions or symlinks in the destination and **deletes the contents of their targets**. This was reproduced. A junction placed in `%LOCALAPPDATA%\Firefox-Zia\app` by the user, a tool or malware running as the user, or an `app` folder that is itself a junction, would make a first install or `-RefreshFirefox` wipe an unrelated folder. `Remove-Item -Recurse` in `uninstall.ps1` and `restore.ps1` is safe on current Windows PowerShell builds but not on older 5.1 builds. **Fix:** refuse to run if the root, `app`, `profile` or any item inside them is a reparse point (new `Assert-ZiaNoReparsePoint`). | Fixed (landed) |
| F-02 | Medium | `firefox-zia.cfg:285-296`, `userChrome.css:500-510` | **Address-bar spoofing risk.** When the toolbar is not hovered, the compact location overlay replaces the URL with `host / page title`. The host was cut **at the end** with an ellipsis, so `paypal.com.secure-login.example` could show as `paypal.com.secure-lo…`. The page title, which the website controls, is shown next to it. The identity (padlock) icon was also dimmed to 42 % opacity. **Fix:** cut the host at the start (`direction: rtl` + LTR isolate) so the registrable domain stays visible, show the full host in a tooltip, and keep the identity icon at full opacity. | Fixed (landed) |
| F-03 | Medium | `scripts/uninstall.ps1:34` | A running Firefox copy registers itself in the per-user registry (`HKCU\Software\Clients\StartMenuInternet\Firefox-<hash>`, `HKCU\Software\RegisteredApplications`, `HKCU\Software\Classes\Firefox{HTML,URL,PDF}-<hash>`, `HKCU\Software\Mozilla\Firefox\*`). It also creates per-user scheduled tasks (`\Mozilla\Firefox Background Update … <hash>` and `\Mozilla\Firefox Default Browser Agent <hash>`). The uninstaller previously left all of them behind. **Fix:** `Remove-ZiaWindowsIntegration` removes only entries/tasks whose command points inside `app\`. | Fixed (landed) |
| F-26 | Medium | `scripts/verify.ps1:34-46` | `verify.ps1` previously reported "System Firefox untouched" after checking only for `firefox-zia.cfg`. On the maintainer's machine the **system** Firefox (in Program Files) still loads a privileged AutoConfig from earlier experiments (`zia-local.cfg`). The Firefox-Zia installer did not create it and cannot remove it without administrator rights, but the check gave false reassurance. **Fix:** detect any `general.config.filename` pref file or `*.cfg` in the system Firefox and warn. Removing the files (as administrator) is the owner's decision. | Fixed (landed) |
| F-04 | Low | `firefox-zia.cfg:444-461` | Replies from the YouTube actor come from a content process, which is untrusted. The parent checks `playing` (boolean), `duration`/`position` (finite) and `image` (strict host allow-list), and normalizes every field (`rate`, `flowing`, `muted`) in `sanitizeMedia()`. | Fixed (landed) |
| F-05 | Low | `firefox-zia.cfg:536` | The artwork `fetch` runs from the browser window with `credentials:'omit'`, `referrerPolicy:'no-referrer'`, `redirect:'error'`, `cache:'no-store'`, a MIME allow-list, a 1.25 MB cap and a 3.5 s timeout so thumbnail URLs are not stored in the disk cache. | Fixed (landed) |
| F-06 | Low | `firefox-zia.cfg:1315-1317`, `:1394-1399` | The search bubble respects `browser.search.suggest.enabled`, `browser.urlbar.suggest.searches`, the private-window suggestion pref and `browser.formfill.enable`, and never sends URLs, IP addresses, paths, or terms shorter than 2 or longer than 150 characters. The in-memory "recent searches" list (RAM only, at most 20 entries, never in private windows) is cleared on `browser:purge-session-history`. | Fixed (landed) |
| F-07 | Low | `scripts/launch.ps1:15-21` | `Start-Process -ArgumentList` joins elements with spaces without quoting. **Fix:** accept only well-formed absolute `http(s)` URIs without whitespace or quotes, and quote each one. | Fixed (landed) |
| F-08 | Low | `scripts/FirefoxZia.psm1:97-167` | `Find-ZiaSystemFirefox` checks HKLM and Program Files before HKCU and ignores candidates inside the install root; `Assert-ZiaOfficialFirefox` verifies every `.exe`/`.dll` (Mozilla or Microsoft Corporation signer). | Fixed (landed) |
| F-09 | Low | `scripts/FirefoxZia.psm1:15-50` | `Get-ZiaLayout` rejects device/UNC paths (`\\` / `//`) and resolves relative paths against PowerShell's current location (`GetUnresolvedProviderPathFromPSPath`); `Assert-ZiaSafeRoot` checks reparse points. | Fixed (landed) |
| F-10 | Low | `scripts/update.ps1:16-26` | `Update.cmd -Pull` runs `git fetch`, displays `git log --oneline --stat 'HEAD..@{u}'` and asks for explicit confirmation before `git merge --ff-only '@{u}'`. | Fixed (landed) |
| F-11 | Info | `firefox-zia-autoconfig.js:7` | `general.config.sandbox_enabled=false`: the AutoConfig file runs with full chrome privileges. This is required for UI customization. | Residual-accepted (R-1) |
| F-12 | Info | install layout | `%LOCALAPPDATA%\Firefox-Zia\app` is user-writable. Any process running as the user can change `firefox-zia.cfg`, `zia-media\*.sys.mjs` or the Firefox binaries. | Residual-accepted (R-2) |
| F-13 | Info | `firefox-zia.cfg:318-322` | The actor is registered with `safeForUntrustedWebProcess: true`. It is limited to top-level `https://youtube.com` / `*.youtube.com` documents (no `allFrames`), it re-checks the origin and path in the child, and the parent sends only typed commands (`SetPlaying`/`SetMuted`/`Seek`/`Read`). | Residual-accepted (R-3) |
| F-14 | Info | `firefox-zia.cfg:516-555` | YouTube channel avatars and thumbnails (`*.ytimg.com`, `yt3.ggpht.com`, `yt3.googleusercontent.com`) are decoded in the parent process (`createImageBitmap`, `<img src=blob:>`). Favicons have the same exposure. | Residual-accepted (R-4) |
| F-15 | Info | `firefox-zia.cfg:718, 1483-1486` | Prefs are written at runtime: `browser.download.autohideButton=false` and the three `browser.sessionstore.restore_*` prefs are set to `true`. These are UI and performance prefs with no security impact. They are written only in the opted-in profile. | Residual-accepted |
| F-16 | Info | `firefox-zia.cfg:270, 1628` | `loadSheetUsingURIString('data:text/css,…', USER_SHEET)` loads constant style sheets built into the file. No external input reaches them. | Residual-accepted |
| F-17 | Info | `firefox-zia.cfg` (`installSitePalette`, `installTabHoverCard`) | `drawSnapshot` samples the top 30 CSS pixels of the page at 10% scale, yielding three rows for colour selection. `PageThumbs.captureTabPreviewThumbnail` captures the hover preview. The pixels stay in memory and are never saved or sent. Thumbnails honour `browser.tabs.hoverPreview.*`. | Residual-accepted |
| F-18 | Info | `user.js:10, 23` | `toolkit.legacyUserProfileCustomizations.stylesheets=true` lets anyone who can write the profile restyle the browser UI. `browser.tabs.allow_transparent_browser=true` lets pages draw a transparent background over the Mica backdrop. Neither weakens a Firefox security boundary. | Residual-accepted |
| F-19 | Info | `firefox-zia.cfg:7` (original) | The original code contained a guard naming the owner's profile folder. It was replaced by the `local.zia.enabled` pref, which only the installer sets, in the Firefox-Zia profile. | Fixed-in-sanitization |
| F-20 | Info | `firefox-zia.cfg` (original ~692-711) | The original code wrote a diagnostic file (`zia-status.json`) into the profile. Removed. | Fixed-in-sanitization |
| F-21 | Info | `firefox-zia.cfg:967` (original 977) | The original code had a test-only `127.0.0.1` port filter in the Essentials loader. Removed. | Fixed-in-sanitization |
| F-22 | Info | `profile/user.js` (original) | The original file contained test-only prefs: Marionette ports, a dead `127.0.0.1:9` proxy (`proxy.type=0`), and Normandy, health report, captive-portal and connectivity-service toggles, plus `sessionstore.interval`. All were removed. The published `user.js` changes **no** security, update, telemetry or network pref. | Fixed-in-sanitization |
| F-23 | Info | `profile/` (original) | `xulstore.json` (window geometry) and `zia-essentiels.json` (test fixture with local URLs) were not published. | Fixed-in-sanitization |
| F-24 | Info | `scripts/install.ps1:68-71` | The copied `uninstall\shortcuts_log.ini` made Firefox's post-update helper retarget the user's own Start-menu and taskbar "Firefox" shortcuts to the copy. The installer now deletes that file, and `verify.ps1:28` checks that it is gone. | Fixed-in-sanitization |
| F-25 | Info | root `*.cmd` | `-ExecutionPolicy Bypass` applies only to that PowerShell process. `-NoProfile` avoids loading user profile scripts, and the full path `%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe` avoids PATH hijacking. No system policy is changed. | Residual-accepted |

### Checked and found sound

- **No dynamic code.** There is no `eval`, `Function`, `innerHTML`, `loadSubScript` or remote script, and no `on*` attributes.
- **Untrusted text uses `textContent`.** Tab titles, URLs, hosts, search suggestions and media metadata all go through `textContent`, `title` or `aria-*`, never HTML.
- **Icons stay local.** Search-bubble icons are either a strict `data:image/...;base64` from the tab or `page-icon:<url>`, which reads Firefox's local favicon database and never touches the network. Essentials icons must match `^data:image/png;base64,…$`.
- **Navigation is constrained.**
  - The search bubble rejects `javascript:`, `data:`, `file:`, `about:`, `chrome:`, `resource:`, `blob:`, `moz-extension:`, `view-source:` and `vbscript:` addresses.
  - It accepts only `http:`/`https:` URLs without credentials.
  - It loads them with a **null principal** (`createNullPrincipal` with the tab's origin attributes) through `URILoadingHelper.openWebLinkIn` / `SearchUIUtils.loadSearch`. A typed address therefore never inherits the current page's or the system principal.
- **Essentials config is validated.** `profile/chrome/zia-essentiels.json` is not shipped. If present, it is capped at 500 kB and must have exactly 5 rows with known IDs. URLs must be http(s) without credentials, and the 5 origins must be distinct.
- **Clipboard is user-triggered only.** Copying requires a click and only covers http(s) URLs (`displaySpec`).
- **Private windows are respected.** No recent-search memory, no form-history suggestions, and remote suggestions only if `browser.search.suggest.enabled.private` is true. The suggestion request carries `inPrivateBrowsing` and the tab's `userContextId`.
- **Mozilla protections are untouched.**
  - No pref weakens TLS, the sandbox, Safe Browsing, Enhanced Tracking Protection, HTTPS-First, updates or extension signing.
  - No extension is shipped, so there are no extension permissions.
  - No enterprise policy (`policies.json`) is installed.
  - Firefox's binaries are copied unchanged.
- **Updates keep their integrity checks.** The copy keeps Mozilla's `updater.exe` and `update-settings.ini` (`ACCEPTED_MAR_CHANNEL_IDS`), so Mozilla's updater verifies the MAR signature as usual. The Mozilla Maintenance Service is not used because the folder is user-writable: updates run with the user's rights, as for a per-user Firefox install.

## 4. Network endpoints that the customization can contact

From reading the code. Firefox's own traffic is unchanged and not listed: updates,
Remote Settings, Safe Browsing, telemetry (if enabled), the Default Browser Agent,
and so on.

| # | Endpoint | When | What is sent | Safeguards |
|---|---|---|---|---|
| N-1 | `https://*.ytimg.com/…`, `https://yt3.ggpht.com/…`, `https://yt3.googleusercontent.com/…` | Only while the YouTube mini-player is visible (a YouTube tab is playing in the background of the same window) | A GET for the artwork URL that the YouTube page already uses | No cookies, no referrer, no redirects, image MIME only, ≤ 1.25 MB, 3.5 s timeout, at most 4 cached artwork promises per window |
| N-2 | The user's default search engine's suggestion URL (or the engine selected by `@alias`) | While typing in the search bubble (Ctrl+T / Ctrl+K), after a 240 ms pause | The typed terms, exactly as the address bar would send them, through Firefox's `SearchSuggestionController` | Respects `browser.search.suggest.enabled`, the private-window pref and container. Never sends URLs, IP addresses, paths, `@`, `:`, `/`, `\`, or terms under 2 or over 150 characters (F-06 adds `browser.urlbar.suggest.searches`) |
| N-3 | Search engine, `https://www.youtube.com/results`, `https://fr.wikipedia.org/w/index.php`, or the typed address | Only when the user submits the bubble | A normal top-level navigation | Null triggering principal, http(s) only |
| N-4 | The URLs in a user-created `zia-essentiels.json` | Only when the user clicks a tile | A normal top-level navigation | http(s) only, no credentials |

Nothing else. The customization has no telemetry, analytics, crash reporting,
update check of its own, or remote configuration. The PowerShell scripts make
no network requests, except `git pull` when the user runs `Update.cmd -Pull`.

## 5. Residual risks (accepted, explained)

- **R-1: privileged AutoConfig.** `firefox-zia.cfg` runs with the same rights
  as Firefox's own UI code. A bug in it is a bug in the browser UI, not in a
  sandboxed extension. We keep it small and dependency-free, we ship no remote
  code, and we review it for the sinks listed above. It only activates in a
  profile where `local.zia.enabled=true`: if the copy is started with another
  profile, the code returns immediately.
- **R-2: user-writable install folder.** Anything running as you can change
  `%LOCALAPPDATA%\Firefox-Zia\app` and gain browser-level code execution the
  next time Firefox-Zia starts. This is the same trust boundary as your
  Firefox **profile**, which malware running as you can already change: it
  can add an extension (in some setups), edit `prefs.js`, or steal cookies
  directly. It is also the same as Mozilla's own per-user Firefox install.
  Firefox-Zia does not raise privileges and needs no administrator rights.
  The system Firefox in `Program Files` stays protected by Windows.
- **R-3: content-process actor.** The child runs in YouTube's content process
  and can only read or control that page's `<video>`. The parent treats its
  replies as untrusted (strengthened by F-04).
- **R-4: image decoding in the parent process.** YouTube avatars and
  thumbnails are decoded in the main process, like favicons. They come from
  a fixed list of Google image hosts.
- **R-5: Firefox system integration of the copy.** A Firefox copy that
  updates itself may register in per-user Windows settings ("Default apps"
  entry, background-update and default-browser-agent scheduled tasks). It
  never becomes the default browser unless you choose it. F-03 makes the
  uninstaller clean this up.

## 6. Personal data excluded from the repository

These categories were present in the maintainer's original working copy and are
**not** in the repository:

- The owner's Firefox profile identifier (it was used as a code guard).
- Window geometry and UI layout state (`xulstore.json`).
- Diagnostic status files written into the profile (`zia-status.json`).
- Test-only prefs revealing local test setups (Marionette ports, local proxy).
- Essentials definitions (personal list of favourite sites, local URLs and
  icons, `zia-essentiels.json`).
- Any Firefox profile data: history, bookmarks, cookies, logins, `key4.db`,
  `cert9.db`, session files, `prefs.js`, form history, extension data. These
  are also blocked by `.gitignore`.
- Backups (`backups/`, `*.zip`) and personal overrides (`config/user-overrides.js`).
- Screenshots of real browsing sessions. Tests and documentation images use
  fictitious or public data only (see [PRIVACY.md](../PRIVACY.md)).
- Usernames, local paths, Windows SIDs, registry install hashes and e-mail
  addresses. This audit document also leaves them out on purpose.

## 7. GitHub Actions

At the time of the initial audit the repository had no `.github/` folder. The `.github/workflows/ci.yml` and `.github/workflows/release.yml` workflows added afterwards enforce these controls:

- declare `permissions: contents: read` at the top level, and grant `contents: write` only on the final `release` publish job;
- pin every third-party action by full commit SHA (and verify SHA-256 checksums for downloaded `gitleaks` and `actionlint` binaries);
- never use `pull_request_target` with a checkout of the PR head;
- never print or upload profile data, screenshots of real sessions, or secrets (no repository secrets are needed to test this project).

## 8. Excluded experimental component

A separate, experimental WebExtension with a native-messaging companion
("download names preview") was developed alongside this project and is
**deliberately excluded**:

- It sends downloaded **file names** to a third-party AI API (Google
  Gemini). That is a data flow Firefox-Zia does not want.
- It needs a stored API key: DPAPI-encrypted per Windows user, but still a
  secret on disk.
- The companion executable can rename files in the Downloads folder.
- It is unsigned, so it can only be loaded temporarily, and it would need a
  native-messaging registration in the per-user registry.

None of its files, keys or registry entries are created by the Firefox-Zia
installer. Anyone who experimented with it should check for leftovers
(native-messaging host key, the companion executable and the encrypted key
file) and remove them by hand if they no longer use it.
