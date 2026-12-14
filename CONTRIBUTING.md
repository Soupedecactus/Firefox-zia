# Contributing to Firefox-Zia

Thank you for helping. This repository is **private**; contributions come from invited collaborators. The rules below keep it safe and its history clean. A short French section follows the English one.

## Ground rules

- **No personal data, ever.** Not in code, docs, commit messages, issues, pull requests or screenshots: no real names, e-mail addresses, user-profile paths (write `C:\Users\<you>` or `%USERPROFILE%`), tabs, bookmarks, history, cookies or profile files. Git history is permanent; a leaked value cannot be "unpushed".
- Use your GitHub **noreply** address for commits (`git config user.email <id>+<username>@users.noreply.github.com`) and enable *Keep my email addresses private* in your GitHub e-mail settings.
- Screenshots come from a throw-away test profile with fictitious data, and must carry **no PNG metadata** (the privacy scan rejects `tEXt`, `iTXt`, `zTXt`, `eXIf` and `tIME` chunks).
- Never commit Firefox profile data, backups, builds or binaries (`*.sqlite`, `*.db`, `*.jsonlz4`, `*.xpi`, `*.exe`, `*.dll`, `*.zip`). `.gitignore` covers the usual suspects; the privacy scan is the safety net.
- Scripts target **Windows PowerShell 5.1** and must stay **ASCII only** (5.1 reads BOM-less files as ANSI). Never modify the system Firefox, its profiles or the default-browser setting.

## Workflow: branch + pull request

1. Create a branch from `main` (`feature/short-name`, `fix/short-name`). Do not push to `main` directly.
2. Make focused commits with clear messages.
3. Run the local checks below.
4. Open a pull request using the template. Add a line to `CHANGELOG.md` under **Unreleased** for user-visible changes.
5. All required checks must pass and **at least one review from another collaborator is required before merging**. There is deliberately no `CODEOWNERS` file; the reviewer is chosen per pull request. (Branch protection can enforce this automatically on plans that support it, see `docs/GITHUB-SETUP.md`; on GitHub Free private repositories it is a team agreement.)
6. Squash-merge, then delete the branch.

## Required checks (`.github/workflows/ci.yml`)

| Check | What it verifies |
| --- | --- |
| PowerShell lint and unit tests | PSScriptAnalyzer (Error/Warning fail) and the Pester 5 tests in `tests/static` |
| JavaScript and CSS syntax | `node --check` on the AutoConfig files and the ES module; PostCSS parses both stylesheets |
| Secret scan (gitleaks) | gitleaks over the complete Git history |
| Privacy scan | `tests/static/Test-PrivacyScan.ps1`: personal identifiers, user paths, e-mail/IP addresses, binaries, oversized files, PNG metadata, and the file allow-list |
| Installer integration test | install, verify, re-install, backup, restore, uninstall against the runner's Firefox; system Firefox must stay byte-identical |
| Workflow lint (actionlint) | syntax and common mistakes in `.github/workflows` |

New third-party actions must be pinned to a **full commit SHA** with the version in a comment. Dependabot keeps them updated.

## Running the checks locally

From the repository root, in Windows PowerShell 5.1 or PowerShell 7:

```powershell
# One-time setup (CurrentUser scope, no admin rights needed)
Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser -Force -SkipPublisherCheck
Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope CurrentUser -Force
npm ci                                   # Node.js 20+ ; installs PostCSS only

# Lint (must print nothing)
Invoke-ScriptAnalyzer -Path scripts -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
Invoke-ScriptAnalyzer -Path tests   -Recurse -Settings ./PSScriptAnalyzerSettings.psd1

# Unit tests
Import-Module Pester -RequiredVersion 5.7.1
Invoke-Pester -Path tests/static -Output Detailed

# JavaScript syntax + CSS parse
npm run check

# Privacy scan and file allow-list
./tests/static/Test-PrivacyScan.ps1

# Secrets (install the gitleaks binary from its official release page and verify its checksum)
gitleaks dir . --config .gitleaks.toml --redact --no-banner

# Installer end-to-end test (uses a temp folder; needs an official Firefox 161 or newer)
./tests/integration/Invoke-IntegrationTest.ps1

# Dry-run of the release build (writes to dist/, which is git-ignored)
./scripts/build-release.ps1 -FromWorkingTree
```

Once commits exist you can also scan history with `gitleaks git . --config .gitleaks.toml --redact --no-banner`.

## Adding files

Every path in the repository must match `tests/static/allowed-files.txt`. Add a new file type there deliberately in the same pull request. Only files matched by `tests/static/release-files.txt` end up in the release zip.

## Releases

Maintainers only: bump `version` in `package.json` (and `package-lock.json`), add a `## [x.y.z]` section to `CHANGELOG.md`, merge, then push an annotated tag `vX.Y.Z`. The release workflow re-runs every check, builds and verifies the zip and publishes it with `SHA256SUMS.txt`. See `docs/GITHUB-SETUP.md`.

---

## Français (résumé)

Ce dépôt est **privé**. Pour contribuer :

- **Aucune donnée personnelle**, jamais : ni noms, ni adresses e-mail, ni chemins de profil (écrivez `C:\Users\<vous>`), ni onglets, favoris, historique ou fichiers de profil Firefox. L'historique Git est définitif. Utilisez votre adresse **noreply** GitHub pour les commits.
- Les captures d'écran viennent d'un profil de test avec des données fictives et **sans métadonnées PNG**.
- Les scripts visent **Windows PowerShell 5.1** et restent en **ASCII**. Ne modifiez jamais le Firefox du système, ses profils ni le navigateur par défaut.
- **Flux de travail** : une branche depuis `main`, puis une *pull request* (modèle fourni). Pas de poussée directe sur `main`. Tous les contrôles CI doivent réussir et **une relecture par un autre collaborateur est obligatoire** avant la fusion.
- **Contrôles en local** : voir la section « Running the checks locally » ci-dessus (PSScriptAnalyzer, Pester, `npm run check`, `Test-PrivacyScan.ps1`, gitleaks, test d'intégration).
- Les nouveaux types de fichiers doivent être ajoutés volontairement à `tests/static/allowed-files.txt`.
