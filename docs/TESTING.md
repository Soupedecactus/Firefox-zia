# Testing Firefox-Zia

This page explains how Firefox-Zia is tested and lists the results of the functional QA campaign of
**2026-12-14**. Every result below comes from a test that was actually run. Raw evidence (JSON, logs,
screenshots) was produced by the harness in `tests/functional/`. It is not committed: it contains run-specific
ports and PIDs, and the YouTube screenshots contain third-party content.

## 1. Environment

| Item | Value |
|---|---|
| OS | Windows 11 Pro 25H2, build 10.0.26200, 1 monitor, French UI |
| Shells | Windows PowerShell 5.1, Git Bash |
| Firefox (official, Mozilla-signed) | **161.0.1** (system install, copied by `install.ps1`) and **162.0** (build 20261202184225, copied with `install.ps1 -FirefoxSource`, Authenticode signature of every `.exe`/`.dll` checked first) |
| Python | 3.14.2, standard library only (no Selenium, no PIL) |
| Test roots | `%LOCALAPPDATA%\Firefox-Zia-QA` (Firefox 161), `%LOCALAPPDATA%\Firefox-Zia-QA-162`, `%LOCALAPPDATA%\Firefox-Zia-QA-orig` (original payload, for visual comparison). All were removed at the end |
| Test data | 7 fictitious sites served on `127.0.0.1` by `tests/functional/sites.py` (Atelier Nimbus, Jardin Velours, Orbite Cafe, Studio Lumen, Carnet Pixel, Bibliotheque Brume, Dunes de Sable, each with its own colour and favicon). One public YouTube video (Big Buck Bunny, Blender Foundation), not signed in |
| Payload tested (final runs) | `firefox-zia.cfg` SHA-256 `532D19AF4039…`, `userChrome.css` `8A9A5D747A16…`, `userContent.css` `867952E595A4…`, `user.js` `1E704650A4E7…`, `ZiaYouTubeDockChild.sys.mjs` `42B64C5C0B21…` |

## 2. How to run the tests

Requirements: Windows 10/11, PowerShell 5.1, Python 3.10+ on `PATH` (standard library only) and an official
Firefox 161+, either installed or given with `-FirefoxSource`.

```powershell
# Full run on a dedicated test root (the folder name MUST start with Firefox-Zia-QA):
.\tests\functional\run-functional.ps1 -InstallRoot "$env:LOCALAPPDATA\Firefox-Zia-QA" -Lifecycle

# Another Firefox build, without the YouTube part:
.\tests\functional\run-functional.ps1 -InstallRoot "$env:LOCALAPPDATA\Firefox-Zia-QA-162" `
    -FirefoxSource 'D:\firefox-162' -SkipYouTube
```

| Script | Purpose | Main parameters |
|---|---|---|
| `run-functional.ps1` | Orchestrator: snapshot outside the root → install (if needed, `-NoShortcut`) → UI tests → optional lifecycle → compare snapshot | `-InstallRoot` (required), `-FirefoxSource`, `-OutDir`, `-SkipYouTube`, `-Lifecycle`, `-Python` |
| `test_firefox_zia.py` | UI tests through Marionette (chrome context). Runs phase A, restarts Firefox, then runs phase B | `--install-root`, `--firefox`, `--profile`, `--out`, `--video`, `--skip-youtube`, `--headless` |
| `Test-Lifecycle.ps1` | Script tests: install, verify, update, backup, restore, launch, shortcuts, uninstall. **Ends with the root uninstalled** | `-InstallRoot` (required), `-OutDir`, `-FirefoxSource`, `-SkipShortcutTest` |
| `visual_capture.py` | 4 reference screenshots at 1440×900 (PrintWindow, real Mica rendering) | `--install-root`, `--profile`, `--out`, `--prefix` |
| `Compare-Png.ps1` | Pixel diff of two PNGs | `-A`, `-B`, `-DiffOut`, `-Tolerance` |
| `Snapshot-System.ps1` | Records what exists **outside** the root: HKCU\Software\Mozilla key and value **names**, `Firefox*` class keys, StartMenuInternet, `.lnk` files in the Start menu and on the Desktop, SHA-256 of the system Firefox files. `-Compare` diffs against a previous snapshot | `-OutFile`, `-Compare` |
| `marionette_client.py`, `sites.py` | Minimal Marionette client and the fictitious web server | — |

Safety built into the harness:

- Every script and the Python tests refuse a root whose name does not start with `Firefox-Zia-QA`.
- Test Firefox is started with `-no-remote -profile <root>\profile`.
- Only `firefox.exe` processes whose **ExecutablePath** is under `<root>\app\` are ever closed, with `CloseMainWindow()` first. A force-stop is used only for those same processes, after a 30 s timeout.
- No hardcoded user names or paths.
- Marionette is enabled only in the test profile's `prefs.js`, never in the shipped `user.js`.

## 3. Results

### 3.1 UI tests (`test_firefox_zia.py`)

Run `run-161-final`: Firefox 161.0.1 with the final payload, **42/42 PASS**. Run `run-162`: Firefox 162.0, **41/42**.
The only failure on 162 was B10 with the old test logic; see the note below the table.

| ID | Test | 161.0.1 | 162.0 | Key evidence |
|---|---|---|---|---|
| S1 | Customization attached to the main window (all elements present) | PASS | PASS | `zia-search-bubble`, `zia-youtube-dock`, `zia-essentials`, `zia-nav-load`, … all present; `ready=true` |
| S2 | No error from the customization in the browser console at startup | PASS | PASS | 0 errors (filtered on `firefox-zia.cfg`, `zia-media`, `zia*` ids) |
| V1 | Page card, glass sidebar, compact location, rounded content | PASS | PASS | radius 16 px, margin `6px 8px 8px 0`, Mica on, location `127.0.0.1 / Dunes de Sable`, site accent `rgb(202,138,4)` |
| T1 | Native vertical tabs, expanded sidebar | PASS | PASS | width 239 px |
| E1 | 4 Essentials visible at once, 2-column grid, no clipping | PASS | PASS | 4 cards 104×45, 2 cols × 2 rows, scrollHeight = clientHeight = 104 |
| E2 | Selected Essential has the coloured glowing outline | PASS | PASS | gradient background + coloured border and shadow |
| H1 | Hover card on a vertical tab: title, host, thumbnail, actions | PASS | PASS | 230 px card; buttons "Épingler", "Afficher côte à côte", "Copier le lien" |
| H2 | Hover card hides when the pointer leaves | PASS | PASS | |
| B1 | Ctrl+T opens the bubble in new-tab mode, input focused | PASS | PASS | context "Nouvel onglet" |
| B2 | Open-tab list with favicons and hosts | PASS | PASS | 7 rows, each with favicon and `127.0.0.1:<port>` |
| B3 | Arrow keys move and wrap the selection | PASS | PASS | Down,Down,Up,Up → 1,0,6 (wraps) |
| B4 | Escape closes the bubble (closing animation) | PASS | PASS | |
| B5 | Ctrl+K opens the bubble in current-tab mode | PASS | PASS | context "Onglet actuel" |
| B6 | Choosing an open tab switches to it, no duplicate | PASS | PASS | tab count 7 → 7 |
| B7 | Ctrl+K + address loads in the current tab | PASS | PASS | `http://127.0.0.1:<port>/page2`, count unchanged |
| B8 | `@wiki` alias | PASS | PASS | `fr.wikipedia.org/w/index.php?search=…` in a new tab |
| B9 | `@ytb` alias | PASS | PASS | `www.youtube.com/results?search_query=…` |
| B10 | Engine suggestions follow Firefox's suggestion settings | PASS | FAIL¹ | off → 0 rows, **0 requests**; on → 5 suggestions, 1 request |
| M1 | Animations present normally, removed with `prefers-reduced-motion` | PASS | PASS | reduce: no animation, immediate close; normal: `zia-search-anchor-in`, `data-closing` |
| L1 | Coloured load line while loading, then done/hidden | PASS | PASS | phases loading → done → none; accent = site colour `rgb(202,138,4)` |
| K1 | Ctrl+N duplicates the tab (`customKeys.json`) | PASS | PASS | no new window |
| W1 | Ctrl+W closes a normal tab | PASS | PASS | |
| W2 | Ctrl+W on a pinned tab unloads it, keeps it pinned | PASS | PASS | pinned=true, pending=true, another tab selected |
| Y0 | YouTube video plays in the test profile | PASS | PASS | not muted, no ad |
| L2 | Load line uses the site colour on YouTube | PASS | PASS | `#ff174c` |
| Y1 | Mini-player appears when leaving the playing YouTube tab | PASS | PASS | title, channel, cover, clock `−9:59` |
| Y2 | Halo colour from the artwork + progress ring | PASS | PASS | accent `hsl(31 83% 72%)`, ring dash set |
| Y3 | Play/pause from the dock | PASS | PASS | real pointer clicks; video state follows |
| Y4 | Mute/unmute from the dock | PASS | PASS | `video.muted` follows (state-aware) |
| Y5 | +10 s / −10 s | PASS | PASS | 40.5 → 52.7 → 44.3 s (playback continues during the test) |
| Y6 | "Return to video" selects the source tab, dock hides | PASS | PASS | video still playing 2 s later |
| Y7 | Close (✕) hides the dock, the tab's playback state is unchanged | PASS | PASS | see note ² |
| N1 | "↓ Nettoyer" closes other tabs, keeps active tab and pinned Essentials | PASS | PASS | 7 tabs → 4 pinned + active; button disabled afterwards |
| C1 | Collapsed sidebar: 50 px rail, Essentials stacked, all visible | PASS | PASS | 1 col × 4 rows inside the rail |
| C2 | Collapsed sidebar: hover card still shown next to the rail | PASS | PASS | card x = 58 (rail 50) |
| C3 | Sidebar expands again | PASS | PASS | |
| R1 | Restart: tabs and pinned Essentials restored | PASS | PASS | |
| E3 | Essentials dormant after restart (pinned, not loaded, not selected) | PASS | PASS | all `pending=true` |
| R2 | Restart: sidebar state and customization persist | PASS | PASS | |
| E4 | Clicking a dormant Essential loads it | PASS | PASS | real pointer click |
| E5 | Loading cue on an Essential while it loads | PASS | PASS | `busy` + `::after` animation `zia-essential-dots` during the 3 s slow page |
| S3 | No customization error after restart | PASS | PASS | 0 errors |

¹ **B10 on 162** ran with the first version of the test, which assumed that suggestions appear when
typing. In Firefox 161 and 162, `browser.urlbar.suggest.searches` defaults to **false**. Since the
hardening of 2026-12-14, the bubble shows engine suggestions only when **both**
`browser.search.suggest.enabled` and `browser.urlbar.suggest.searches` are true, so nothing was shown.
That is the intended privacy behaviour. The test was rewritten to check both states, and passed on 161
(`run-161-final`). See also §5.

² **Mini-player observation (not reproduced on demand).** In 2 of the 3 complete runs on 161, the YouTube
video was found **paused at 0:00** about 1.5 s after the test returned to the video tab and switched away
again. The source tab and URL were unchanged and only one `<video>` was present. Y6 had confirmed
playback 2 s after the return, and the dock reflected the paused state correctly. It did not happen on 162.
It was not reproduced in 4 focused scenarios with media-event logging. It looks like a YouTube player
reset, not a dock command: the dock sends no seek or pause on "return". Once, in a probe, the dock was
hidden while the video kept playing; that was not reproduced either.

### 3.2 Script / lifecycle tests (`Test-Lifecycle.ps1`, Firefox 161 root)

All **16/16** lifecycle checks passed (`Test-Lifecycle.ps1` on the Firefox 161.0.1 QA root):

| ID | Test | Result | Key evidence |
|---|---|---|---|
| I2 | Re-install (idempotence): succeeds, keeps profile data, backs up first | PASS | `profileFilesBefore: 58`, `missingAfter: []`, pre-install backup created, `stateHashMatchesRepo: true` |
| U1 | `verify.ps1` detects a modified payload; `update.ps1` restores it | PASS | `verifyTampered: 1`, `update: 0`, `verifyAfter: 0` |
| BK1 | `backup.ps1` saves the 5 payload files + `user.js` + `customKeys.json` | PASS | 7 files saved with `backup.json` |
| RS1 | `restore.ps1` (latest backup) restores the customization | PASS | `restored: true`, `exit: 0` |
| RS2 | `restore.ps1 -List` lists backups; `-Backup <name>` restores that backup | PASS | `restored: true`, `exit: 0` |
| RS3 | `restore.ps1` refuses a folder outside the backups folder | PASS | `exit: 1`, refused external path |
| RS4 | Full profile backup (`-IncludeProfileData`) and restore | PASS | `zipMB: 83.4`, `fileCreatedAfterBackupGone: true`, `restoreExit: 0` |
| LN1 | `launch.ps1 <url>` opens link in Firefox-Zia; second link reuses the same instance | PASS | `browserProcesses: 1`, `secondUrlRequested: true`, `secondTabSelected: true`, `otherFirefoxMainProcessesUnchanged: true` |
| G1 | `install` / `uninstall` / `restore` / full `backup` refuse while Firefox-Zia is running | PASS | all 4 exited with code `1` |
| G2 | Test instance closed gracefully (only processes under the test root) | PASS | `remaining: 0` |
| SC1 | An existing `Firefox Zia` shortcut pointing elsewhere is not replaced or deleted | PASS | `decoyKept: true`, `decoyAfterUninstall: true`, `install: 0`, `uninstall: 0` |
| SC2 | `install` creates the Start-menu shortcut to the copy + its profile; `uninstall` removes it | PASS | Target `app\firefox.exe`, args `-profile "<root>\profile"`, `removed: true` |
| UN1 | `uninstall.ps1` (default) removes the Firefox copy, keeps profile and backups | PASS | `appRemoved: true`, `profileKept: true`, `sessionKept: true`, `verifyAfter: 1` |
| UN2 | Re-install reuses the kept profile | PASS | `exit: 0` |
| SF1 | Installer refuses non-empty foreign folders and `%LOCALAPPDATA%` itself | PASS | `installForeign: 1`, `uninstallForeign: 1`, `installLocalAppData: 1`, `foreignFileIntact: true` |
| UN3 | `uninstall.ps1 -RemoveProfile` removes copy and profile after a full backup | PASS | `pre-uninstall` archive created with full profile, `app` and `profile` removed |

### 3.3 Separation from other Firefox installations

- **LN1** compares the PIDs of every main `firefox.exe` **not** under the test root before and after
  `launch.ps1 <url>`. They were unchanged; only the PIDs were compared and nothing was read from those processes.
- The test instance runs from `<root>\app\firefox.exe -profile <root>\profile`. The owner's personal
  Firefox kept running throughout the campaign and was never touched.
- The system Firefox in `C:\Program Files\Mozilla Firefox` was **not launched**. Separation is
  guaranteed by `-profile` plus `-no-remote`/remoting per profile, and was checked through LN1 instead.
- **Outside-the-root snapshot** (`Snapshot-System.ps1`, before vs after the whole campaign): **0 changes** to system Firefox files (84/84 SHA-256 identical), **0 changes** to shortcuts (231/231), **0 changes** to `Firefox*` class keys (7/7), and **0 changes** to `StartMenuInternet`. `uninstall.ps1` also removed all 13 per-path values that the test Firefox copy had written under `HKCU\Software\Mozilla\Firefox\{Default Browser Agent, DllPrefetchExperiment, Launcher, PreXULSkeletonUISettings}`; the only remaining outside artifact from a run is the empty `HKCU\Software\Mozilla\Firefox\Installer\<hash>` key described in §5.

### 3.4 Visual fidelity against the original

The original payload came from the read-only source snapshot: `zia-local.cfg` + autoconfig + `zia-media`,
CSS, `customKeys.json` and `user.js`. Its `user.js` had the test-only lines removed: 2× `marionette.port`
and 12× `network.proxy.*`, leaving 53 statements. It was installed in its own root
(`Firefox-Zia-QA-orig`, profile folder named to match the original guard) on the
same Firefox 161.0.1. `zia-essentiels.json` was **not** copied, so Essentials = pinned tabs in both.
Both were captured with `visual_capture.py` at 1440×900, with the same tabs, the same fictitious sites and
PrintWindow, which keeps the real Mica rendering.

| View | Sanitized payload as shipped vs original | Max channel delta |
|---|---|---|
| `01-main-expanded` (expanded sidebar, 4 Essentials, page card) | **0 px** different | 0 |
| `02-search-bubble` (Ctrl+T) | **0 px** | 0 |
| `03-hover-card` | **0 px** | 0 |
| `04-collapsed` (collapsed rail) | **0 px** | 0 |

The shipped design is pixel-identical to the original in these four views.

An intermediate comparison with the earlier sanitized payload showed 18 px and 16 px differences, max delta 1,
at the edge of the selected tab. The final payload removed them. One earlier hover-card difference (5 623 px)
came from the test itself: the window was resized after the background tabs were loaded, which changed the
thumbnail. The capture now resizes first.

The screenshots in [`screenshots/`](../screenshots) are the sanitized-payload captures (fictitious data
only, PNG written by System.Drawing, no metadata).

## 4. Network

See [NETWORK.md](NETWORK.md). Every request was attributed with an `http-on-opening-request` observer and
the JavaScript stack, plus an idle run with `MOZ_LOG` and no Marionette.

## 5. Limitations and findings not fixed

- **Marionette changes Firefox.** It sets `termsofuse.bypassNotification`, so the UI tests never see
  Mozilla's Terms-of-Use / data-collection welcome dialog. It also reduces background traffic. The dialog
  was checked once without Marionette on 162: it appears over the Firefox-Zia UI and works. It was not
  accepted or bypassed in the shipped `user.js`, on purpose.
- **Engine suggestions are off by default** in a new Firefox-Zia profile on Firefox 161/162: Firefox's own
  default for `browser.urlbar.suggest.searches` is false, and the bubble now also requires that pref.
  The original showed suggestions whenever `browser.search.suggest.enabled` was true. This is a deliberate
  privacy change, but it is a **behaviour difference from the original**. Users turn it on in Settings ›
  Search.
- **The system Firefox contains a foreign AutoConfig** on the test machine: `zia-local-autoconfig.js` +
  `zia-local.cfg`, from an earlier manual customization. `install.ps1` copied them along with Firefox. They
  did not override `firefox-zia.cfg`, which was confirmed with `general.config.filename` in the running
  copy, but they are now removed from the copy by `install.ps1` and reported by `verify.ps1` (see the
  fixes). The system Firefox itself was not modified; `verify.ps1` only warns about it.
- **Empty `HKCU\Software\Mozilla\Firefox\Installer\<hash>` keys** are created by Firefox itself, one per
  install path, when a copy starts. `uninstall.ps1` removes Firefox's per-path **values**
  (Launcher, PreXULSkeletonUISettings, DllPrefetchExperiment, Default Browser Agent). It leaves these empty
  keys because their name is a hash that cannot be safely tied to one copy.
- **YouTube is third-party and changes often.** The mini-player tests depend on the live site: consent
  banner, autoplay, ads. Run with `--skip-youtube` for a deterministic run.
- **Not tested:**
  - multi-monitor and HiDPI scaling other than 100 %;
  - a high-contrast theme;
  - a signed-in YouTube account;
  - Firefox ESR, and Firefox 160 or earlier;
  - Windows 10;
  - an English Firefox (only the French build was used);
  - the `Update.cmd -Pull` path (`git pull`);
  - `profiles.ini` in `%APPDATA%\Mozilla`, which was deliberately **not read** to protect personal profiles. Firefox-Zia never registers its profile there, because it always passes `-profile`;
  - accessibility with a screen reader.
