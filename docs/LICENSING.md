# Licensing and trademark notes for Firefox-Zia

Last verified: **2026-12-14**. This is a research summary, not legal advice. Quotes come from the pages linked next to them. Anything not verified is marked **"not verified"**. For the per-project license table, see [`../THIRD_PARTY_NOTICES.md`](../THIRD_PARTY_NOTICES.md).

> **Status in one line:** the owner has **not yet chosen a license** for the original code in this repository. Until one is chosen, it is **"All rights reserved"**. The name **"Firefox-Zia" is risky** under Mozilla's trademark policy and should be changed before any public release.

## 1. Obligations when distributing these customizations

What is distributed: `userChrome.css`, `userContent.css`, an AutoConfig `.cfg` file, one JSWindowActor module, `user.js` preferences, installer scripts, and documentation. Not distributed: Firefox itself, fonts, third-party icons, add-ons, or any Mozilla/Zen/Zia logo.

| # | Obligation | Applies? | Basis |
|---|---|---|---|
| 1 | **Do not bundle or redistribute Firefox.** The installer must keep copying from the user's own existing installation. | Yes, and the repo already follows it | Mozilla's [Distribution Policy](https://www.mozilla.org/foundation/trademarks/distribution-policy/): redistribution of *unaltered* Firefox is allowed only under strict rules (no fee, no added extensions, no changed default settings, no modified installer). "Modified Versions Require Prior Written Permission": "you may not distribute a modified form of Firefox and continue to call it Firefox." Adding extensions, changing the home page, or modifying installer content are listed as changes needing written permission. A pre-configured Firefox package would be exactly that, so don't ship one. |
| 2 | **Keep third-party code out, or carry its license.** Currently none is included. If any Zia, Sine, Zen, or Firefox source file is later copied in, keep its copyright notice and license text with it (MIT for Zia, MPL-2.0 for Sine, Zen, and Firefox). | Only if something is copied | MIT: the copyright notice and permission text must be included in "all copies or substantial portions". MPL-2.0 is file-level: modified/copied MPL files must stay under MPL-2.0 with their notices, and their source must be available. |
| 3 | **MPL-2.0 header check.** Files adapted from Firefox's own source (for example a JSWindowActor modeled on a Firefox actor) can carry an MPL-2.0 header. Original code needs none. Check that no file was adapted from Firefox source. If one was, keep its MPL header and make that file available under MPL-2.0. | Verify once | MPL-2.0 file-level copyleft ([text](https://www.mozilla.org/MPL/2.0/)). |
| 4 | **Trademark attribution** wherever "Firefox" is mentioned: "Firefox is a trademark of Mozilla.org in the U.S. and other countries." plus a statement that the project is not officially associated with Mozilla. | Yes | Mozilla [Trademarks List](https://www.mozilla.org/foundation/trademarks/list/) (sample notices) and [Trademark Policy](https://www.mozilla.org/foundation/trademarks/policy/), "Open Source Project Guidelines". Already in `THIRD_PARTY_NOTICES.md`; repeat it in the README. |
| 5 | **No logos** of Mozilla/Firefox/Zen/Zia/Sine in the repo, the installer, or release assets. | Yes, currently satisfied | Policy: "Don't use marks, logos … or designs that are confusingly similar to Mozilla trademarks." The generic "FZ" icon must not resemble the Firefox fox/globe. |
| 6 | **Be honest about modifications.** Make clear to users that these files change settings of their own Firefox (AutoConfig runs privileged JavaScript), and that the result is not a Mozilla product. | Recommended | Policy: choose branding that "clearly signal[s] to users that there is no affiliation with or endorsement by Mozilla." |
| 7 | **Add-ons:** do not bundle or relicense them; link to their AMO pages. | Yes | Each add-on keeps its own license (GPL-3.0, LGPL-3.0, MPL-2.0, MIT, or the proprietary "All Rights Reserved" terms of Tampermonkey). See `THIRD_PARTY_NOTICES.md` §3. |
| 8 | **Choose a license for your own code** and put it in a `LICENSE` file (see section 3). Until then no one else has any right to reuse it. | Yes | Copyright law default. |

**Open point, not verified:** I found no Mozilla statement that explicitly covers third-party "customization packs" that only drop `user.js`/`userChrome.css`/AutoConfig files into a user's own installation (as opposed to redistributing a modified browser). The Distribution Policy addresses *distribution of Firefox itself*. The safest reading is that a package which contains none of Firefox and is applied by the user to their own copy is outside that policy, but the project should not describe the result as "Firefox" in its own branding (see section 2). If you want certainty, write to `trademark-permissions@mozilla.com`, the address Mozilla gives for questions.

## 2. Mozilla trademark analysis of the name "Firefox-Zia"

### Relevant passages

From the [Mozilla Trademark Policy](https://www.mozilla.org/foundation/trademarks/policy/) (read 2026-12-14):

1. General Guidelines, "Don't": *"Don't use Mozilla trademarks in the name of your business, product, service, app, domain name, publication, or other offering."*
2. Same list: *"Don't modify Mozilla's trademarks, abbreviate them, or combine them with any other symbols, words, or images, or incorporate them into a tagline or slogan."*
3. Same list: *"Don't use marks, logos, company names, slogans, domain names, or designs that are confusingly similar to Mozilla trademarks."*
4. "When do I need specific permission": *"All other uses of a Mozilla trademark require our prior written permission. This includes any use of a Mozilla trademark in a domain name."* Allowed without permission: *"Use Mozilla wordmarks in text to truthfully refer to and/or link to unmodified Mozilla programs…"* and *"…to explain that your software is based on Mozilla's open source code, or is compatible with Mozilla's software, in accordance with the Open Source Project Guidelines."*
5. Open Source Project Guidelines, "You Must NOT": *"Use any Mozilla trademark in connection with the user-facing name or branding of your project."* and *"For example, please do not name your project, [Something]-fox, Moz-[Something], or [Something]-zilla."*
6. Open Source Project Guidelines, "You May": *"State in words (not using logos or images) that your product 'works with' or 'is compatible' with certain Mozilla software products, if that is true."*
7. Firefox Add-on Guidelines (the closest published analogy): *"you cannot name your add-on 'Firefox NewGadget Extension'. However, it would be acceptable to name your add-on 'NewGadget Extension for Firefox'."*
8. Cloud-based Services example: *"Acceptable: [Your Product Name] featuring Mozilla's Firefox browser. Incorrect: Firefox [Your Product Name]."*

The same policy also says the open-source license "does not give permission to use Mozilla's trademarks", and the Firefox source `LICENSE` says: "You are not granted rights or licenses to the trademarks of the Mozilla Foundation or any party, including without limitation the Firefox name or logo." ([source](https://github.com/mozilla-firefox/firefox/blob/main/LICENSE))

### Assessment

- **"Firefox-Zia" is risky.** It puts the Mozilla trademark "Firefox" **at the start of the project's own name**, joined to another word by a hyphen. That matches passages 1, 2, and 7 (the "Firefox NewGadget" pattern Mozilla gives as the incorrect form). The "do not name your project … [Something]-fox" example in passage 5 concerns names built *from* a part of the mark; a name that starts with the full mark is closer still to what the policy forbids. A repository, installer, or release called "Firefox-Zia" would also give an impression of official affiliation, which the policy prohibits.
- **Using the word in descriptive text is fine** if truthful and attributed: for example "customizations for Mozilla Firefox" (passages 4 and 6), with the attribution notice from section 1.
- **Domains and handles:** do not register or use "firefox" in a domain name; permission is required (passage 4). Avoid social handles that begin with "Firefox" (the Social Media Guidelines say "cannot begin with a Mozilla trademark").
- **Is a private repo a way around this?** A private repo carries less visibility, but the policy is about the name of your "product, service, app … or other offering"; it does not exempt private use in naming. The risk grows the moment it is shared or published. Rename **before** publishing, not after.
- **Practical risk level:** Mozilla is generally open about such name rules and the policy gives a clear compliant pattern, so the realistic consequence is a request to rename. That is a judgment, not something Mozilla states; **not verified**.

### Compliant alternatives (suggestions only; nothing in the repo was renamed)

Pattern from the policy: **[Your Name] for Firefox** or **[Your Name] featuring Mozilla's Firefox browser**.

| Suggestion | Note |
|---|---|
| **Zia Glass for Firefox** | Follows the "NewGadget Extension for Firefox" pattern. "Zia" is the name of a third-party mod (MIT); check the name is not a source of confusion with z1nk's project (see below). |
| **Glassline for Firefox** (or any new coined word) | Safest: a name with no link to Zia, Zen, or Mozilla. |
| **FZ Glass, a customization pack for Firefox** | Reuses the generic "FZ" icon. Using "Firefox" in the tagline only, not in the name. |
| **[Name], a Firefox theme and tweak pack** | Descriptive use of the wordmark after the project name. |

Also, whichever name is used:

- **"Zia" is another person's project name.** It is MIT-licensed code, but the MIT license covers code, not naming rights. Using "Zia" for a *different* project could confuse people into thinking it is the same or an official port. Whether z1nk holds any trademark in "Zia" is **not verified** (no trademark policy was found in the repository). A neutral, original name avoids the question; at minimum, state "inspired by Zia, not affiliated".
- Put the disclaimer from `THIRD_PARTY_NOTICES.md` §2 in the README: "[Name] is not officially associated with Mozilla or its products."
- Keep the full word "Firefox" unmodified and used only as an adjective ("for Firefox"), never abbreviated or fused into the product name.

## 3. License for the owner's original code: **not yet chosen**

- **No license has been chosen.** No `LICENSE` file for the original code exists in this repository (as of this document). **The owner must decide.**
- **Until then, the original contributions are "All rights reserved."** Others may view the code if they have access, but have no right to copy, modify, or redistribute it.
- Rights questions about AI-assisted authorship are **not verified** here. Practically: the owner commissioned and directed the code, and no third-party code was found in it, so choosing a license is the owner's call. If worried about authorship, get local legal advice before applying a license.
- A third-party license from this repository's upstream projects does **not** apply to the owner's code automatically, because none of their files are included. The owner is free to pick any license.

### Options

| Option | Pros | Cons | Fit |
|---|---|---|---|
| **MIT** (matches Zia) | Short, widely understood, permissive; maximum reuse; compatible with everything listed here; easy for others to adopt the CSS. | No protection against someone relicensing/closing derivatives; no patent grant; no trademark language. | Good default for small CSS/JS customizations. |
| **MPL-2.0** (matches Firefox, Sine, Zen) | File-level copyleft: changes to your files stay open, but they can be combined with other code under other licenses. Ecosystem consistency with Mozilla. Explicit patent grant. | More text for contributors to read; header notices per file are customary; slightly less simple than MIT. | Good if you want improvements to your files to flow back. |
| **All rights reserved** (no license, the current state) | Full control; can choose later. | No one can legally reuse, fork, or contribute; GitHub forks of a public repo are possible only through GitHub's terms. | Fine while private or still undecided. |
| *(Alternative)* **Apache-2.0 / Unlicense / CC0** | Apache-2.0 adds an explicit patent grant; Unlicense/CC0 give up all rights. | More text (Apache) or irrevocable surrender (CC0). | Optional; not recommended unless you have a specific reason. |

**A license does not cover the name.** Whatever you choose, state that the license does not grant rights to the project name or any logo (especially the "FZ" icon, if you want to keep it as a mark).

**Not covered by your license:** Firefox (MPL-2.0 and Mozilla trademarks), Zia (MIT), Sine and Zen (MPL-2.0), and the add-ons (various). Your `LICENSE` should apply only to your own files.

## 4. A private GitHub repository does not grant redistribution rights

- Making a repo private does **not** give anyone a license, and it does not remove the need for one. Reuse rights come only from a license you publish (or an agreement), not from the visibility setting.
- Under GitHub's [Terms of Service](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service), people you invite as collaborators can see the repo, but you grant GitHub only the limited rights it needs to run the service. This is not a license to your collaborators to redistribute your code. (I did not re-verify the current ToS wording for this note; **not verified**.)
- If the repo is later made public with no license, others may view it and, under GitHub's ToS, fork it **on GitHub**, but no further reuse is permitted. So adding a license is a decision to make *before* flipping the repo to public.
- Conversely, a private repo does not hide third-party obligations: if you ever shared the files with anyone, the trademark and attribution points in sections 1 and 2 apply from that point.

## 5. Checklist before publishing

- [ ] Rename the project (section 2); update README, repo name, installer name, scripts, and window titles.
- [ ] Add a `LICENSE` file for your own code after deciding (section 3).
- [ ] Keep `THIRD_PARTY_NOTICES.md` and the Mozilla attribution + non-affiliation sentence in the README.
- [ ] Confirm no Firefox binary, no logo, no font, no third-party icon is in the repo or release assets.
- [ ] Check that no file was adapted from Firefox source with an MPL header (section 1, item 3).
- [ ] Re-run a provenance check against Zia and any other inspiration before each release.
- [ ] Re-verify the Mozilla policy pages; they can change ("Mozilla reserves the right to change" its distribution policy).

## Sources (read 2026-12-14)

- Mozilla Trademark Policy: <https://www.mozilla.org/foundation/trademarks/policy/>
- Mozilla Distribution Policy: <https://www.mozilla.org/foundation/trademarks/distribution-policy/>
- Mozilla Trademarks List (sample attribution notices): <https://www.mozilla.org/foundation/trademarks/list/>
- MPL-2.0 text: <https://www.mozilla.org/MPL/2.0/>
- Firefox source `LICENSE`: <https://github.com/mozilla-firefox/firefox/blob/main/LICENSE>
- Zia (MIT): <https://github.com/z1n-k/zia/blob/main/LICENSE>
- Sine (MPL-2.0): <https://github.com/CosmoCreeper/Sine/blob/main/LICENSE>
- Zen Browser (MPL-2.0): <https://github.com/zen-browser/desktop/blob/dev/LICENSE>

---

## Résumé en français

- **Aucune licence n'a encore été choisie** pour le code original. Tant que le propriétaire n'en choisit pas, le dépôt est en **« tous droits réservés »** : personne d'autre ne peut légalement le copier, le modifier ou le redistribuer. Le choix revient au propriétaire (options : **MIT** comme Zia, simple et permissive ; **MPL-2.0** comme Firefox, copyleft par fichier avec licence de brevets).
- **Le nom « Firefox-Zia » est risqué** : la politique de marques de Mozilla interdit d'utiliser une marque Mozilla dans le nom d'un produit ou d'un projet (« Firefox NewGadget Extension » est donné comme exemple incorrect ; « NewGadget Extension for Firefox » est acceptable). Alternatives conformes : **« Zia Glass for Firefox »**, ou un nom entièrement original, avec la mention « non officiellement associé à Mozilla ». Aucun renommage n'a été fait ici.
- **Distribution** : ne jamais distribuer Firefox lui-même (l'installateur copie l'installation locale de l'utilisateur), n'inclure aucun logo Mozilla/Firefox/Zen/Zia, conserver `THIRD_PARTY_NOTICES.md` et la mention « Firefox est une marque de Mozilla.org aux États-Unis et dans d'autres pays ».
- **Dépôt GitHub privé** : un dépôt privé n'accorde **aucun droit de redistribution** par lui-même ; seule une licence publiée (ou un accord) le fait. Choisir la licence avant toute publication.
- **Non vérifié** : politique de marque de Zen et de Zia ; licence de la police `zia-slot-arrow.ttf` ; position explicite de Mozilla sur les « packs de personnalisation » appliqués à l'installation locale ; statut d'auteur du code généré par IA selon la juridiction. Ce document n'est pas un avis juridique.
