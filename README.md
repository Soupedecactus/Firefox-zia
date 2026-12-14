<div align="center">

<img src="assets/logo.svg" width="128" height="128" alt="Firefox-Zia logo">

# Firefox-Zia

**Frosted-glass, vertical-tab Firefox for Windows 11, built as a clean and auditable customization pack.**

[![Windows 11](https://img.shields.io/badge/Windows-11-0078D4?style=flat-square)](#requirements)
[![Firefox 161+](https://img.shields.io/badge/Firefox-161%2B%20Release-9caeff?style=flat-square&labelColor=121118)](#requirements)
[![No admin rights](https://img.shields.io/badge/Admin%20rights-not%20needed-61b697?style=flat-square&labelColor=121118)](#installation)
[![Status](https://img.shields.io/badge/Status-private%20alpha-a88afa?style=flat-square&labelColor=121118)](#known-limitations)

**English** · [Français](README.fr.md)

[Features](#features) · [Installation](#installation) · [Shortcuts](#keyboard-shortcuts) · [Updates & restore](#updates-backup-and-restore) · [Privacy](#privacy-and-security) · [How it works](#how-it-works) · [Limitations](#known-limitations)

</div>

---

## What it is

Firefox-Zia gives your Firefox the look and feel of a Zen-style browser: a glass sidebar with vertical tabs,
pinned **Essentials** shown as glowing cards, a central search bubble, a floating media player for YouTube,
and a site-aware colour system. It is made of plain text files applied to **a copy of your official Firefox**.

- **Your Firefox stays yours.** The installer copies the official, Mozilla-signed Firefox that is already on your PC into
  `%LOCALAPPDATA%\Firefox-Zia`, with its own profile. Your usual Firefox, its profiles, bookmarks, logins, history,
  other browsers and default-browser setting are never modified.
- **No Firefox binaries in this repository.** It contains only configuration, CSS, a small AutoConfig script and PowerShell scripts.
- **No admin rights, no system changes**, and no protection of Windows or Firefox is turned off.
- **Reversible.** Every install, update, restore and uninstall backs up first and refuses to touch folders it did not create.

## Features

| Area | What you get |
|---|---|
| **Look** | Liquid-glass sidebar and toolbar, Windows 11 Mica backdrop, cool palette, squircle corners, soft halos, smooth transitions. Respects *reduce motion* and *forced colors*. |
| **Vertical tabs** | Native Firefox vertical tabs in a rounded page card; a single-column collapsed rail. |
| **Essentials** | Pinned tabs become glass cards in a 2×2 grid. Dormant Essentials stay clear and load on click, with a loading cue. |
| **Search bubble** | `Ctrl+T` or `Ctrl+K` opens a central bubble listing your open tabs with their icons and addresses. Selecting an open tab switches to it instead of duplicating it. Supports `@ytb` and `@wiki` aliases and your default search engine. |
| **Tab hover card** | Hover a vertical tab for its title, address, live thumbnail, and quick pin, split-view and copy-link buttons. |
| **Clean up** | `↓ Nettoyer` closes every other tab, keeping the current tab, pinned tabs and Essentials. Undo Close Tab still works. |
| **Media player** | When you leave a playing YouTube video, a persistent player stays in the sidebar: play/pause, mute, ±10 s, seek bar, back to the source tab, a halo taken from the artwork and a progress ring. |
| **Site colours** | Tab edges and the toolbar take the colour of the site (YouTube, Gmail, Instagram, Netflix, GitHub…), or a colour sampled from the page. A coloured loading line shows page progress. |
| **Compact address** | The toolbar shows the domain and page title in a compact label; the full address is one click away. |

## Screenshots

> Screenshots are produced with a **test profile containing only fictitious sites**. The images are added to
> `screenshots/` once they have been captured with that profile.

| Main window | Search bubble | Collapsed rail |
|---|---|---|
| *coming soon* | *coming soon* | *coming soon* |

## Requirements

- **Windows 11** (64-bit). Windows 10 has not been tested; the Mica backdrop needs Windows 11.
- **Firefox 161 or newer, Release channel**, installed from [mozilla.org](https://www.mozilla.org/firefox/).
  Tested with **161.0.1** and **162.0** (see [docs/TESTING.md](docs/TESTING.md)).
- **Windows PowerShell 5.1** (included in Windows 11).
- About 1 GB of free disk space.

## Installation

1. Download the latest release, or clone this repository, and extract it to any folder.
2. Double-click **`Install.cmd`**.
   - The installer checks the prerequisites, verifies the Mozilla signature of Firefox, copies it,
     installs the customization, creates a **Firefox Zia** Start-menu shortcut and runs a self-check.
3. Start **Firefox Zia** from the Start menu, or double-click **`Launch.cmd`**.

Want a desktop shortcut too? Run `scripts\install.ps1 -DesktopShortcut` from PowerShell.

Your normal Firefox is not changed. Firefox-Zia has its own profile, so your bookmarks and logins are separate.
Sign in to the sites you use in Firefox-Zia separately, if you want them there.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| `Ctrl+T` | Open the search bubble for a **new tab** |
| `Ctrl+K` | Open the search bubble for the **current tab** |
| `↑` / `↓`, `Enter`, `Esc` | Navigate suggestions, open, close the bubble |
| `Ctrl+N` | Duplicate the current tab |
| `Ctrl+W` on a pinned tab | Put the Essential to sleep (it stays in place) instead of closing it |

Search aliases in the bubble: `@ytb <terms>` (YouTube), `@wiki <terms>` (Wikipedia). Firefox search-engine
keywords work too. Shortcuts can be changed in Firefox's own *Settings ▸ Keyboard shortcuts*.

## Updates, backup and restore

| Task | Command |
|---|---|
| Update the customization (after pulling a new version) | `Update.cmd` (or `Update.cmd -Pull` to fetch with Git first) |
| Update Firefox itself | Firefox's own updater: *Menu ▸ Help ▸ About Firefox*. Firefox-Zia never disables it. |
| Back up the customization | `Backup.cmd` (add `-IncludeProfileData` to include the whole Firefox-Zia profile) |
| List and restore backups | `Restore.cmd -List`, then `Restore.cmd -Backup <name>` |
| Start the browser | `Launch.cmd` |
| Remove Firefox-Zia | `Uninstall.cmd` (keeps your profile and backups) or `Uninstall.cmd -RemoveProfile` |
| Check an installation | `scripts\verify.ps1` |

Backups are stored in `%LOCALAPPDATA%\Firefox-Zia\backups` and never leave your computer.

## Privacy and security

- **Nothing personal is shipped.** No profile, bookmarks, history, cookies, logins, sessions, add-on data or
  personal settings are in this repository or in its releases. A privacy scanner runs on every change.
- **Network use is limited and documented.** The customization itself only loads YouTube artwork for the mini-player
  and uses Firefox's own search suggestions. See [docs/NETWORK.md](docs/NETWORK.md).
- **Local-only features.** Colour sampling and tab thumbnails are computed in memory and never saved or sent.
- **Read the audit.** [docs/SECURITY-AUDIT.md](docs/SECURITY-AUDIT.md) lists every finding, the fixes applied and the risks that remain.
- **Report problems privately.** See [SECURITY.md](SECURITY.md).

## How it works

```
%LOCALAPPDATA%\Firefox-Zia\
├── app\      copy of your official Firefox + the AutoConfig script and YouTube helper
├── profile\  its own profile: user.js, chrome\userChrome.css, userContent.css
└── backups\  local backups
```

Firefox-Zia loads a small privileged script (AutoConfig) into that copy only. The script activates only in
profiles where `local.zia.enabled` is `true`, which the installer sets in the Firefox-Zia profile alone.
Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Your own tweaks: [docs/CUSTOMIZATION.md](docs/CUSTOMIZATION.md)
(`config/user-overrides.js`, which is ignored by Git).

## Testing

Automatic checks run on every push: PowerShell lint (PSScriptAnalyzer), unit tests (Pester), JavaScript and CSS syntax,
a privacy scan, secret scanning (gitleaks), workflow lint (actionlint) and an installer integration test.
The functional test campaign (UI, lifecycle, visual comparison) is described with its raw results in [docs/TESTING.md](docs/TESTING.md).

## Known limitations

- **Unsigned privileged script.** The AutoConfig script runs with browser privileges, and Firefox's AutoConfig sandbox is turned
  off for this copy (`general.config.sandbox_enabled=false`), because the interface needs it. Read the code before you install it.
- **Windows only**, with PowerShell 5.1 for the installer.
- **Mica requires Windows 11.**
- **Firefox updates** replace the copy's binaries through Mozilla's updater. If a major Firefox update breaks the look, run
  `Update.cmd` and report the version in an issue.
- **Essentials launcher tiles** (fixed sites in `profile\chrome\zia-essentiels.json`) are off by default; the Essentials feature
  itself is the pinned-tab cards.
- **Not a Zen Browser or Zia build.** It is an independent, unofficial adaptation inspired by them.
- **Pre-release.** Only the scenarios in [docs/TESTING.md](docs/TESTING.md) are verified.

## Credits, trademarks and licensing

Firefox-Zia is an **unofficial** customization. It is not affiliated with, maintained by, or endorsed by Mozilla,
Zen Browser or the Zia authors. *Firefox* is a trademark of the Mozilla Foundation. Its name is used only to describe
compatibility. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for upstream projects and optional add-ons.

**License:** no license has been chosen for the original code yet, so all rights are reserved. See
[docs/LICENSING.md](docs/LICENSING.md). The repository is private; a private repository does not grant
redistribution rights to anyone else.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md). Never include personal data, screenshots of private browsing, or real
account information in an issue or pull request.
