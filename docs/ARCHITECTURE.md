# Architecture

Firefox-Zia is **not a fork of Firefox**. It is a small set of text files applied to a
*copy* of the official, Mozilla-signed Firefox that is already installed on the computer.
No Firefox source code is modified, no `omni.ja` is patched and no Firefox binary is
stored in this repository.

```
%LOCALAPPDATA%\Firefox-Zia\
├── .firefox-zia-root            safety marker (uninstall only deletes folders that have it)
├── app\                         copy of the official Firefox (robocopy of C:\Program Files\Mozilla Firefox)
│   ├── firefox-zia.cfg          ◄ firefox/firefox-zia.cfg        (AutoConfig, privileged JS)
│   ├── defaults\pref\firefox-zia-autoconfig.js ◄ firefox/defaults/pref/...
│   └── zia-media\ZiaYouTubeDockChild.sys.mjs   ◄ firefox/zia-media/... (JSWindowActor child)
├── profile\                     separate Firefox profile (never your usual one)
│   ├── user.js                  ◄ profile/user.js (+ config/user-overrides.js)
│   ├── customKeys.json          ◄ profile/customKeys.json (only if absent)
│   └── chrome\userChrome.css, userContent.css ◄ profile/chrome/*
├── backups\<date>-<reason>\     local backups (never committed)
└── install-state.json           hashes of installed files
```

The `Firefox Zia` Start-menu shortcut runs `app\firefox.exe -profile "<root>\profile"`.

## Why a copy of Firefox?

The interactive features (search bubble, mini-player, Essentials behaviour, hover card…)
need JavaScript running in the browser chrome. The only supported way to do that without
modifying Firefox is **AutoConfig** (`general.config.filename`), which must be placed in the
Firefox installation folder. Putting it into `C:\Program Files\Mozilla Firefox` would need
administrator rights and would affect every profile of the user's normal Firefox.
A per-user copy keeps the normal Firefox completely untouched and needs no admin rights.

The copy keeps Mozilla's updater: Firefox-Zia updates itself like any Firefox
(Help ▸ About Firefox). Update packages (MAR) are signature-checked by Mozilla's updater.
The AutoConfig files are not part of Firefox's file list, so updates keep them.

The installer removes `uninstall\shortcuts_log.ini` from the copy: that file lists the
*system* Firefox shortcuts, and Firefox's post-update helper would otherwise retarget them
to the copy.

## Activation guard

`firefox-zia.cfg` only acts in profiles where `local.zia.enabled` is `true`. The installer
writes that preference only into the Firefox-Zia profile's `user.js`.

## Components

| Layer | File | What it does |
| --- | --- | --- |
| Preferences | `profile/user.js` | Native vertical tabs and sidebar revamp, Windows 11 Mica backdrop, transparent pages, session restore with on-demand (dormant) tabs, quiet first run, no default-browser prompt, no extra Windows shortcuts. |
| Keyboard | `profile/customKeys.json` | Firefox's built-in shortcut customization: Ctrl+N duplicates the current tab (new-window shortcut removed). |
| Theme | `profile/chrome/userChrome.css` | Liquid/frosted glass sidebar and toolbar, page card with rounded corners, cool palette, site-coloured edges, Essentials (pinned tabs) as glowing glass cards with a light-pipe rim, dormant Essentials as clear glass, collapsed-rail single-column layout, media card, loading beam, search-field glass. |
| Theme | `profile/chrome/userContent.css` | Transparent background for `about:blank`, `about:newtab`, `about:home`. |
| Chrome JS | `firefox/firefox-zia.cfg` | See the feature map below. Registered on `browser-delayed-startup-finished` for each browser window; extra styles are loaded as user sheets. |
| Content actor | `firefox/zia-media/ZiaYouTubeDockChild.sys.mjs` | Runs in YouTube pages only; answers play/pause, mute, seek and read requests from the mini-player with plain numbers/booleans. |

### Feature map of `firefox-zia.cfg`

| Function | Feature |
| --- | --- |
| `accent()` / `paint()` / `paintTab()` | Per-site accent colour (YouTube, Gmail, Instagram, Netflix, iCloud, Jellyfin, GitHub, Spotify, Discord, Twitch, otherwise colour sampled from the page) for tab edges and UI glow. `paintTab()` repaints a single targeted tab and only writes a CSS variable when its value changes. |
| `button` `local-zia-clean` | "↓ Nettoyer" button: closes other tabs, keeps the active tab, pinned tabs and Essentials (native Undo Close Tab still works). |
| `installTabHoverCard()` | Zen-style hover card on vertical tabs: title, host, live thumbnail, pin/unpin, split view, copy link. |
| `installCompactLocation()` | Compact "domain / page title" label in the toolbar. |
| `installYouTubeDock()` | Persistent mini-player when you leave a playing YouTube tab: play/pause, mute, −10 s/+10 s, seek bar, back to source tab, hide; coloured halo from the artwork, remaining-time progress ring. Uses Firefox's `MediaController` plus the content actor. At rest (hidden, or paused) it runs no timer and does no periodic read; while playing, the position is interpolated locally once a second between actor reads. The artwork cache holds at most 4 images. |
| `installPageCard()` | Moves the navigation toolbox inside the page card (restored during toolbar customization). |
| `installDownloadsButton()` | Keeps the native Downloads button in the toolbar. |
| `installSitePalette()` | Tints the toolbar from a snapshot of the top 30 CSS pixels of the visible page (local only). It is event-driven (tab switch, navigation, window focus) instead of capturing at a regular interval. |
| `installNavigationLine()` | Site-coloured loading line under the toolbar. |
| `command()` | Ctrl+W on a pinned tab (Essential) unloads it instead of closing it. |
| `installSearchBubble()` | Ctrl+T (new tab) and Ctrl+K (current tab) open the central search bubble: open tabs with favicons and addresses, switch to an existing tab instead of duplicating, keyboard navigation, `@ytb` / `@wiki` and Firefox search-engine aliases, suggestions from the default search engine (respects Firefox's suggestion and private-browsing settings). |
| `installAdaptivePinnedTiles()` | Lets the last Essential card span the free columns so the grid never looks clipped. The tiles are laid out in a single pass. |
| `parkSession()` | At start-up, pinned tabs stay dormant and are never selected first; enables on-demand restore. |
| `mount()` / `sites()` | Optional launcher tiles from `profile/chrome/zia-essentiels.json`. **Disabled when the file is absent (default)**; see `docs/CUSTOMIZATION.md`. |

## What is intentionally not included

- The personal profile (bookmarks, history, logins, cookies, sessions, site data, add-on data).
- Add-ons used by the original owner (they are optional and installed by each user from
  addons.mozilla.org, see `THIRD_PARTY_NOTICES.md`).
- An experimental download-renaming add-on that sent file names to an external AI service.
- Firefox binaries, Zen Browser or Zia files, logos or fonts.
