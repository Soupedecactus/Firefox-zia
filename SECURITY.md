# Security policy

## Supported versions

| Firefox-Zia | Firefox | Supported |
|---|---|---|
| Latest commit on `main` / latest release | Current Firefox Release (161 or newer), Windows 10/11 64-bit | Yes |
| Older commits or releases | any | No. Update with `Update.cmd` first |
| Firefox ESR, Beta, Nightly, or non-Mozilla builds | | No (the installer refuses builds that are not signed by Mozilla) |

Firefox itself is updated by Mozilla's built-in updater, which Firefox-Zia
never disables. Firefox security bugs should go to
[Mozilla](https://www.mozilla.org/security/), not here.

## Reporting a vulnerability

Please **do not** open a public issue for a security problem.

1. Use GitHub's **private vulnerability reporting**: on the repository page,
   open **Security → Report a vulnerability**.
2. If that button is not available, open a short public issue titled
   "Security contact request" **without any details**, and the maintainer
   will reply with a private channel.

Please include:

- the affected file and line, or the steps to reproduce;
- the Firefox version and the Firefox-Zia commit;
- the impact you expect.

Do **not** include personal data: no real browsing history, cookies,
screenshots of your own sessions or profile files.

We aim to acknowledge reports within 7 days and to publish a fix, or explain
why none is needed, within 30 days. Reporters are credited unless they prefer
not to be.

## Security design summary

- **Your Firefox is never modified.** The installer copies the official,
  Mozilla-signed Firefox into `%LOCALAPPDATA%\Firefox-Zia\app` and uses its own
  profile in `%LOCALAPPDATA%\Firefox-Zia\profile`. It checks Mozilla's
  Authenticode signature, needs no administrator rights, does not change the
  default browser, and stops the copy from taking over your Firefox shortcuts.
- **No downloaded code.** Everything that runs is in this repository. The
  customization has no telemetry, analytics or self-update channel.
- **Opt-in per profile.** The privileged script (`firefox-zia.cfg`) does
  nothing unless the profile contains `local.zia.enabled=true`, which only the
  installer writes, and only into the Firefox-Zia profile.
- **Mozilla protections unchanged.** No pref weakens TLS, the content sandbox,
  Safe Browsing, tracking protection, HTTPS-First, extension signing or
  updates. Mozilla's updater still verifies signed update packages (MAR).
- **Untrusted data stays data.**
  - Page titles, URLs and search suggestions are shown with `textContent`,
    never as HTML.
  - Addresses typed in the search bubble are limited to http(s).
  - They are opened with a null principal.
  - Replies from web pages' processes are type-checked.
- **Careful file operations.** Scripts only delete inside a folder marked as
  created by Firefox-Zia. They back up before changing anything, and they
  never touch `%APPDATA%\Mozilla`.

The full audit, including findings, network endpoints and the data excluded
from the repository, is in [docs/SECURITY-AUDIT.md](docs/SECURITY-AUDIT.md).

## Residual risks

These are accepted by design. Details are in the audit.

1. **Privileged customization.** Firefox's AutoConfig sandbox is turned off
   for the Firefox-Zia copy (`general.config.sandbox_enabled=false`), so
   `firefox-zia.cfg` runs with the same rights as Firefox's own interface code.
   Review changes to that file the way you would review browser code.
2. **User-writable install folder.** Any program running under your Windows
   account can modify `%LOCALAPPDATA%\Firefox-Zia\app`, and therefore the
   browser. Such a program can already modify your Firefox profile, so this
   does not cross a new security boundary. It is the same model as a per-user
   Firefox install. Keep your account free of untrusted software.
3. **Updating from Git.** `Update.cmd -Pull` installs whatever the repository
   contains. Only pull from the official repository, and look at what changed.
4. **Windows integration of the copy.** After it updates itself, the copy may
   appear as an extra "Firefox" in Windows *Default apps* and register
   per-user scheduled tasks (background update, default-browser agent). It never
   becomes your default browser unless you select it.
