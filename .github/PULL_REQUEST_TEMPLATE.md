## What and why / Quoi et pourquoi

<!-- Describe the change and the reason for it. / Décrivez le changement et sa raison. -->

## Checklist

- [ ] Tested on Firefox version: **X** (Windows version: **Y**) / Testé sur Firefox version **X**
- [ ] No personal data anywhere in the diff or the description (names, e-mail addresses, `C:\Users\<name>` paths, tabs, bookmarks, history) / Aucune donnée personnelle
- [ ] Privacy scan ran locally and passes: `./tests/static/Test-PrivacyScan.ps1`
- [ ] Screenshots (if any) show a test profile with fictitious data only, with no PNG metadata / Captures fictives uniquement
- [ ] PSScriptAnalyzer, Pester tests, `npm run check` and gitleaks pass locally (see CONTRIBUTING.md)
- [ ] Scripts stay ASCII-only and Windows PowerShell 5.1 compatible
- [ ] `CHANGELOG.md` updated under **Unreleased** (for user-visible changes)
- [ ] New file types/paths are added to `tests/static/allowed-files.txt` on purpose (and to `release-files.txt` only if they must ship)
- [ ] Documentation updated where behaviour changed (README, docs/, SECURITY.md, PRIVACY.md)

## Notes for the reviewer / Notes pour la relecture

<!-- Risks, follow-ups, how you tested. -->
