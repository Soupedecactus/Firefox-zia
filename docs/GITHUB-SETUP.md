# GitHub repository setup

Recommended settings for the private Firefox-Zia repository, with what is (and is not) available on a **personal account on the GitHub Free plan**. GitHub changes plan features from time to time: if a setting named here is missing, check the current [plan comparison](https://github.com/pricing).

Everything in `.github/` is written so that it works on that minimum plan: CI needs no GitHub Advanced Security feature (no CodeQL, no GitHub secret scanning, no dependency review).

## 1. Create the repository

1. Create the repository as **Private**. Do not initialise it with a README/licence (the local repository already has files).
2. Before the first push, run every local check (see `CONTRIBUTING.md`) and look at the history you are about to publish:
   ```powershell
   git log --format='%an <%ae> | %cn <%ce>' | Sort-Object -Unique   # should only show noreply addresses
   gitleaks git . --config .gitleaks.toml --redact --no-banner
   ./tests/static/Test-PrivacyScan.ps1
   ```
3. Use your noreply address for commits: GitHub **Settings > Emails**: tick *Keep my email addresses private* and *Block command line pushes that expose my email*, then `git config user.email "<id>+<username>@users.noreply.github.com"`.
4. Turn on two-factor authentication (passkey or authenticator app) for every account with access.

## 2. Settings > General

- **Features**: untick Wikis, Projects and Discussions unless you use them (less surface to keep private).
- **Pull Requests**: allow *squash merging* only; tick *Automatically delete head branches*.
- **Forking**: leave "Allow forking" off for the private repository.

## 3. Branch protection / ruleset for `main`

Target configuration:

- Require a pull request before merging, with **1 approval**; dismiss stale approvals when new commits are pushed; require conversation resolution.
- Require status checks to pass, branch up to date. Add these checks (they are the job names in `ci.yml`): `PowerShell lint and unit tests`, `JavaScript and CSS syntax`, `Secret scan (gitleaks)`, `Privacy scan`, `Installer integration test`, `Workflow lint (actionlint)`.
- Block force pushes and branch deletion; apply to administrators too.
- A second ruleset for tags `v*`: only maintainers may create, update or delete them.

**Plan limitation:** on **GitHub Free, branch protection rules and rulesets are not available for private repositories** (they are for public repositories, and for private ones on Pro, Team and Enterprise Cloud). Options:

| Option | Trade-off |
| --- | --- |
| Upgrade the account to GitHub Pro | Enables protection and rulesets on private repositories. Recommended once other people can push. |
| Keep Free and rely on convention | The CI still runs on every push/PR and the pull request template and `CONTRIBUTING.md` require review, but nothing technically stops a collaborator with write access from pushing to `main`. Only invite people you trust, and review `git log main` regularly. |
| Make the repository public | Not recommended: the project is meant to stay private. |

## 4. Settings > Actions > General

- **Actions permissions**: allow GitHub-authored actions plus the specific third-party ones used (none are used today besides `actions/*`). If the option *Require actions to be pinned to a full-length commit SHA* is shown, enable it: all workflows here already comply.
- **Workflow permissions**: *Read repository contents and packages permissions* (read-only default). Leave *Allow GitHub Actions to create and approve pull requests* off. The workflows also declare `permissions: contents: read` at the top; only the release job in `release.yml` asks for `contents: write`.
- **Fork pull request workflows**: no secrets or write tokens to fork workflows (forking is off, but keep the defaults).
- Minutes: private repositories on Free have a monthly Actions quota (currently 2,000 minutes; Windows runners count double). The CI runs four short Windows jobs per push/PR, so push to a branch with a pull request rather than pushing every small commit.

## 5. Settings > Code security

| Feature | On private + Free? | What to do |
| --- | --- | --- |
| Dependency graph | Yes | Enable |
| Dependabot alerts | Yes | Enable |
| Dependabot security updates | Yes | Enable |
| Dependabot version updates | Yes | Configured in `.github/dependabot.yml` (weekly: GitHub Actions and npm) |
| Secret scanning, push protection | No (paid add-on for private repos) | Replaced by the gitleaks job and the privacy scan |
| Code scanning (CodeQL) | No (paid add-on for private repos) | Not used; PSScriptAnalyzer and the syntax checks run instead |
| Private vulnerability reporting | Check the setting; availability depends on plan | Enable if offered; otherwise follow the contact method in `SECURITY.md` |

## 6. Inviting collaborators

1. Repository **Settings > Collaborators > Add people** (organisations: *Collaborators and teams*).
2. Enter the person's GitHub username, full name or e-mail address and choose the person.
3. Pick a role where the plan offers it. Repositories owned by a **personal account** only have an owner and *collaborators* (write access: push branches, open and merge pull requests, manage issues; no access to settings or deletion). Repositories owned by an **organisation** offer the roles Read, Triage, Write, Maintain and Admin: give contributors *Write* (or *Triage* to only manage issues) and keep *Admin* to maintainers.
4. The invitee must accept the invitation (it expires after seven days). Ask them to read `CONTRIBUTING.md` first and to enable 2FA.
5. Remove access when someone leaves: **Settings > Collaborators** and the *Remove* button.

## 7. Issue templates

`.github/ISSUE_TEMPLATE/` provides bilingual bug and feature forms and disables blank issues. The *Security vulnerability* link in `config.yml` points to GitHub's documentation on private reporting because the repository URL is not known in advance; once the repository exists, you can change that `url` to `https://github.com/<owner>/<repo>/security/policy`. Make sure the labels `bug`, `enhancement` and `dependencies` exist (they do by default, except `dependencies`, which Dependabot creates on first use).

## 8. Releases

1. Update `version` in `package.json` and `package-lock.json`, add a `## [x.y.z]` section to `CHANGELOG.md`, merge through a pull request.
2. Tag the merge commit and push the tag:
   ```powershell
   git tag -a v0.1.0 -m "Firefox-Zia 0.1.0"
   git push origin v0.1.0
   ```
3. `.github/workflows/release.yml` re-runs all checks, then `scripts/build-release.ps1` builds `Firefox-Zia-<version>.zip` from **only** the files listed in `tests/static/release-files.txt` (no tests, CI files or npm tooling), verifies the zip against that list and the privacy scan, and writes `SHA256SUMS.txt`. The release job (the only one with `contents: write`) publishes both files with notes taken from `CHANGELOG.md`.
4. Manual runs (Actions > Release > *Run workflow*) only build the artifact unless *publish* is ticked and the run starts from `main`.
5. Verify a download:
   ```powershell
   (Get-FileHash .\Firefox-Zia-0.1.0.zip -Algorithm SHA256).Hash.ToLower()   # compare with SHA256SUMS.txt
   ```

### Build provenance attestations

Artifact attestations (`actions/attest-build-provenance`) are **not** enabled: for private repositories they require GitHub Enterprise Cloud. If the repository becomes public (or moves to Enterprise Cloud), add to the `release` job in `release.yml`, together with `id-token: write` and `attestations: write` permissions on that job only:

```yaml
      - uses: actions/attest-build-provenance@4d101475d8b20a2381f78447822ac1eab6504dd8 # v4.2.2
        with:
          subject-path: dist/Firefox-Zia-*.zip
```

## 9. Maintaining the pinned tools

- Actions: Dependabot opens weekly pull requests that update both the commit SHA and the version comment.
- gitleaks and actionlint (downloaded in CI) are pinned by version and SHA-256 in the `env:` block of `ci.yml`. To upgrade, change the version and copy the new checksum from the official `*_checksums.txt` of that release.
- PSScriptAnalyzer and Pester versions are pinned in the same `env:` block.
- `windows-latest` and `ubuntu-latest` are floating runner images; the integration test skips itself (with a notice) if the image's Firefox is missing or older than major 161.
