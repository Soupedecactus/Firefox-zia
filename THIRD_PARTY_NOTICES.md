# Third-party notices

Last verified: **2026-12-14**. Licenses were read from each project's actual `LICENSE` file (GitHub raw files), from the GitHub repository metadata, from the Mozilla website, or from the add-on's listing on addons.mozilla.org (AMO). Where something could not be verified, this document says **"not verified"** and gives the reason.

This is an information document, not legal advice. See [`docs/LICENSING.md`](docs/LICENSING.md) for the obligations that follow from it.

## What this repository contains, and what it does not

Firefox-Zia is a set of customizations (`userChrome.css`, `userContent.css`, an AutoConfig `.cfg` file, one JSWindowActor child module, `user.js` preferences, and installer scripts) that is applied on top of an **official, unmodified Mozilla Firefox Release build already installed on the user's computer**.

- **No Firefox binaries or Firefox source files are stored in or distributed by this repository.**
- **No code, CSS, or image files from Zia, Sine, or Zen Browser are included.** A local provenance check found no substantial copied blocks from Zia; the code is original work written for the owner with AI assistance (see "Provenance of the original code" below).
- **No fonts are shipped.**
- **No icon files from third parties are shipped.** The only graphics are (a) a small number of inline SVG path icons drawn by hand in CSS/JS, and (b) a generic "FZ" project icon (`assets/icon.svg`).
- **No Mozilla, Firefox, Zen Browser, or Zia logos or other brand assets are included.** The project icon is not the Firefox logo and is not derived from it.
- **No browser add-ons are bundled or redistributed.** The add-ons listed in section 3 are ones the owner used personally; they are listed for information only.

## 1. Projects this work relates to

| Project | Role for Firefox-Zia | License (verified 2026-12-14) | Included in this repo? | Link |
|---|---|---|---|---|
| **Mozilla Firefox** | The browser the customizations are applied to. The installer copies it from the user's own Firefox installation. | **MPL-2.0** for most Firefox code. Source-tree `LICENSE` file additionally states: "You are not granted rights or licenses to the trademarks of the Mozilla Foundation or any party, including without limitation the Firefox name or logo." (GitHub's license detector reports `NOASSERTION` for this repo because of that custom `LICENSE` file; the Mozilla distribution policy confirms "most Firefox code is released under the Mozilla Public License version 2.0".) | **No.** Binaries and source are never stored or distributed here. | <https://github.com/mozilla-firefox/firefox/blob/main/LICENSE> · <https://www.mozilla.org/MPL/2.0/> · <https://www.mozilla.org/foundation/trademarks/distribution-policy/> |
| **Mozilla trademarks** ("Firefox" name and Firefox logo) | The name "Firefox" is used only in words, to say what the customizations work with. | **Not a software license.** Governed by the Mozilla Trademark Policy. The MPL-2.0 does not grant trademark rights (MPL-2.0 §2.1 excludes "patent or trademark"). | The word "Firefox" appears in text. **No Mozilla/Firefox logo is included.** | <https://www.mozilla.org/foundation/trademarks/policy/> · <https://www.mozilla.org/foundation/trademarks/list/> |
| **Zia** (by z1nk) | Visual inspiration: a mod that gives Zen Browser a Dia-like look, originally used with Sine. Not a dependency; nothing is copied. | **MIT** (`LICENSE`: "Copyright (c) 2026 z1nk"). The Zia repository also contains separately-licensed parts; see the note below the table. | **No.** | <https://github.com/z1n-k/zia> · <https://github.com/z1n-k/zia/blob/main/LICENSE> |
| **Sine** (by CosmoCreeper) | Theme/mod manager for Firefox-based browsers; the owner originally used Zia through it. Not used or required by Firefox-Zia. | **MPL-2.0** (`LICENSE` file is the full MPL-2.0 text; README: "Licensed under Mozilla Public License v2.0"). | **No.** | <https://github.com/CosmoCreeper/Sine> · <https://github.com/CosmoCreeper/Sine/blob/main/LICENSE> |
| **Zen Browser** (zen-browser/desktop) | Design inspiration only (sidebar/"spaces" look). A separate Firefox-based browser; not used or required. | **MPL-2.0** (`LICENSE` file is the full MPL-2.0 text; GitHub reports `MPL-2.0`). Zen's **name and logo**: no trademark or brand-usage policy was found. **Not verified** (see below). | **No.** | <https://github.com/zen-browser/desktop> · <https://github.com/zen-browser/desktop/blob/dev/LICENSE> · <https://zen-browser.app/> |

### Notes on the table

- **Zia's repository has several licenses.** The top-level `LICENSE` is MIT (z1nk). In addition, the Zia repository ships files with their own notices, all MIT as read on 2026-12-14:
  - `icons/tabler-LICENSE`: MIT, "Copyright (c) 2020-2026 Paweł Kuna" (the Tabler Icons set, bundled in Zia; Zia's README links <https://tabler.io/icons>).
  - `libraries-dev-LICENSE`: MIT, "Copyright (c) 2026 Jakub Antalik" (code from Libraries.dev used in Zia, per Zia's changelog).
  - `pip-tuck-away-LICENSE`: MIT, "Copyright (c) 2026 Apostol Apostolov" (code from the "PiP Tuck Away" mod, per Zia's changelog).
  - `icons/zia-slot-arrow.ttf` is a font file in the Zia repo; **its license is not verified** (no separate license file for it was found).
  None of these files are included in Firefox-Zia, so none of these notices need to be reproduced here. They matter only if Zia files were ever copied in the future. If so, Zia's copyright notice and the MIT permission text (and the applicable sub-license) must be kept with the copied files.
- **Zia's design target.** Zia's repo description reads "A Sine mod that makes Zen Browser look like Dia." Dia is a product of a third party. Whether any trade dress or design rights exist in its appearance is **not verified** and was out of scope; Firefox-Zia reproduces no assets of Dia.
- **Zen Browser name/logo.** Zen's code is MPL-2.0, but I found no statement in the repository or on the home page covering its name or logo. **Not verified**, so treat "Zen" and the Zen logo as third-party brand assets. Firefox-Zia uses neither the logo nor the name in its own name; "Zen" is mentioned in text only, as inspiration.
- **Only MPL-2.0 text for Sine and Zen was checked by reading the license file header and the GitHub license metadata**; the full text was not diffed against the canonical MPL-2.0 text. Because the MPL is file-level, Firefox-Zia is not affected as long as none of their source files are copied.

## 2. Mozilla trademark attribution

> Firefox is a trademark of Mozilla.org in the U.S. and other countries.
>
> Firefox-Zia is an independent project. It is not published by, affiliated with, or endorsed by Mozilla. Firefox-Zia is not officially associated with Mozilla or its products.

The first sentence follows the sample attribution notice on Mozilla's Trademarks List (<https://www.mozilla.org/foundation/trademarks/list/>). The second part follows the disclaimer wording in the "Open Source Project Guidelines" of the Mozilla Trademark Policy. See [`docs/LICENSING.md`](docs/LICENSING.md) for the analysis, including why the working name "Firefox-Zia" is a risk.

## 3. Optional browser add-ons (used by the owner, NOT shipped)

These add-ons are **not included, bundled, patched, or redistributed** by Firefox-Zia. Users install them themselves from addons.mozilla.org, under each add-on's own license. The license shown is **the one declared on the AMO listing for the current version** (retrieved from the AMO public API on 2026-12-14). A listing is not the same as the license file in the add-on's source repository; those were not checked, and the add-on may bundle third-party components under other licenses.

| Add-on | License declared on AMO | Author as shown on AMO | AMO listing |
|---|---|---|---|
| Bonjourr · Minimalist New Tab Page | GPL-3.0-only | Victor Azevedo, Tahoe | <https://addons.mozilla.org/en-US/firefox/addon/bonjourr-startpage/> |
| Zen Internet | MIT | sameerasw.com | <https://addons.mozilla.org/en-US/firefox/addon/zen-internet/> |
| Auto Tab Discard | MPL-2.0 | tlintspr | <https://addons.mozilla.org/en-US/firefox/addon/auto-tab-discard/> |
| uBlock Origin | GPL-3.0-only | Raymond Hill | <https://addons.mozilla.org/en-US/firefox/addon/ublock-origin/> |
| SponsorBlock - Skip Sponsorships on YouTube | LGPL-3.0-only | Ajay (SponsorBlock) | <https://addons.mozilla.org/en-US/firefox/addon/sponsorblock/> |
| Tampermonkey | **All Rights Reserved** (proprietary) | Jan Biniok | <https://addons.mozilla.org/en-US/firefox/addon/tampermonkey/> |
| I don't care about cookies | GPL-3.0-only | Gen Digital Inc. | <https://addons.mozilla.org/en-US/firefox/addon/i-dont-care-about-cookies/> |
| Close Other Tabs Button | GPL-3.0-only | Button Guy | <https://addons.mozilla.org/en-US/firefox/addon/close-other-tabs-button/> |

Important points:

- Because nothing from these add-ons is shipped, their licenses (including the GPL-3.0 and the proprietary Tampermonkey terms) do **not** impose obligations on Firefox-Zia's own code.
- Firefox-Zia should not copy code or artwork from these add-ons. In particular, Tampermonkey is "All Rights Reserved"; nothing may be copied from it.
- Add-on identification was done by AMO slug; each returned name matches the name requested. The authors listed are those shown by AMO at the time of checking and may change.

## 4. Fonts, icons, and graphics

- **Fonts:** none are shipped. The customizations rely on fonts already installed on the user's system or Firefox's defaults.
- **Icons:** the in-browser icons are simple SVG paths drawn by hand and written inline in CSS/JS. They are not copied from Tabler, Phosphor, Zia, Zen, or Firefox.
- **Project icon:** `assets/icon.svg` is a generic "FZ" monogram created for this project. It does not use or imitate the Firefox, Mozilla, Zen, or Zia logos.
- **Logos:** **no Mozilla, Firefox, Zen Browser, Zia, or Sine logos are included** anywhere in this repository.

## 5. Provenance of the original code

The CSS, JavaScript, and preference files in this repository were written as original work with AI assistance (ChatGPT/Codex) for the owner. A local provenance check against Zia's published source found no substantial copied blocks. That check is a point-in-time review by the project; it is not a legal clearance. Design resemblance to Zen or Zia (rounded cards, sidebar layout, a glass look) concerns ideas and general appearance, not copied expression.

Note: whether AI-generated output is copyrightable, and by whom, depends on jurisdiction and is **not verified** here. See [`docs/LICENSING.md`](docs/LICENSING.md), section 3.

## 6. Sources checked (2026-12-14)

- Zia: <https://github.com/z1n-k/zia> (`LICENSE`, `icons/tabler-LICENSE`, `libraries-dev-LICENSE`, `pip-tuck-away-LICENSE`, `README.md`, `CHANGELOG.md`)
- Sine: <https://github.com/CosmoCreeper/Sine> (`LICENSE`, `README.md`)
- Zen Browser: <https://github.com/zen-browser/desktop> (`LICENSE`, `README.md`), <https://zen-browser.app/>
- Firefox source: <https://github.com/mozilla-firefox/firefox> (`LICENSE`)
- Mozilla policies: <https://www.mozilla.org/foundation/trademarks/policy/>, <https://www.mozilla.org/foundation/trademarks/distribution-policy/>, <https://www.mozilla.org/foundation/trademarks/list/>
- Add-on listings: addons.mozilla.org (links in section 3)
