# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-12-14

First clean reconstruction of Firefox-Zia, rebuilt from scratch as a private, reviewable repository.

### Added

- Firefox customization: AutoConfig file (`firefox/firefox-zia.cfg`) with its preference loader, a media child module for the YouTube dock, `userChrome.css` and `userContent.css`, a managed `user.js` and the keyboard-shortcut customization. Everything is opt-in per profile through `local.zia.enabled`.
- Windows PowerShell 5.1 installer set (`Install`, `Update`, `Launch`, `Backup`, `Restore`, `Uninstall` launchers and `scripts/*.ps1`): installs a separate copy of the official, signature-checked Firefox and a separate profile; never touches the system Firefox, its profiles or the default browser; refuses unsafe install roots; idempotent; backups before every change.
- Personal preference overrides through the git-ignored `config/user-overrides.js` (example provided).
- Documentation: bilingual README (`README.md`, `README.fr.md`), customization guide (`docs/CUSTOMIZATION.md`), architecture notes, security audit, testing report, network report, security policy, privacy statement, licensing and third-party notices.
- Quality and safety tooling: Pester 5 unit tests, PSScriptAnalyzer settings, JavaScript and CSS syntax checks, a privacy scan with an explicit file allow-list, gitleaks configuration, and an end-to-end installer integration test.
- GitHub setup: CI workflow (pinned actions, read-only permissions, no GitHub Advanced Security needed), release workflow building a whitelisted, verified zip with SHA-256 checksums, Dependabot, issue forms (English/French) and a pull request template, contributing guide and repository setup guide.
