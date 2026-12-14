#Requires -Version 5.1
<#
.SYNOPSIS
  Installs Firefox-Zia: a separate copy of your official Firefox, a separate
  profile, the Zia customizations and a "Firefox Zia" shortcut.
.DESCRIPTION
  - Never modifies the system Firefox installation, its profiles, the default
    browser setting, Windows security settings or other browsers.
  - Does not need administrator rights.
  - Idempotent: running it again updates the customizations and keeps the
    Firefox-Zia profile data (a backup of the customization files is taken first).
.PARAMETER InstallRoot
  Where Firefox-Zia lives. Default: %LOCALAPPDATA%\Firefox-Zia
.PARAMETER FirefoxSource
  Official Firefox install directory to copy. Default: auto-detected.
.PARAMETER RefreshFirefox
  Re-copy Firefox from FirefoxSource even if the Firefox-Zia copy exists.
.PARAMETER DesktopShortcut
  Also create a desktop shortcut.
.PARAMETER NoShortcut
  Do not create any shortcut (used by automated tests).
.PARAMETER Launch
  Start Firefox-Zia when done.
#>
[CmdletBinding()]
param(
    [string]$InstallRoot,
    [string]$FirefoxSource,
    [switch]$RefreshFirefox,
    [switch]$DesktopShortcut,
    [switch]$NoShortcut,
    [switch]$Launch
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot

Write-ZiaStep 'Checking prerequisites'
& (Join-Path $PSScriptRoot 'check-prerequisites.ps1') -InstallRoot $L.Root -FirefoxSource $FirefoxSource | Out-Null
Assert-ZiaSafeRoot -Layout $L -AllowCreate
if (Test-ZiaAppRunning -AppDir $L.App) { throw 'Firefox-Zia is running. Close it and run the installer again.' }

if (-not $FirefoxSource) { $FirefoxSource = @(Find-ZiaSystemFirefox -ExcludeRoot $L.Root)[0] }
if (-not $FirefoxSource) { throw 'No official Firefox installation found.' }
$srcFull = [IO.Path]::GetFullPath($FirefoxSource).TrimEnd('\') + '\'
if ($srcFull.StartsWith($L.Root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'FirefoxSource must be the official Firefox installation, not the Firefox-Zia copy.' }
$src = Get-ZiaFirefoxInfo -Directory $FirefoxSource
Assert-ZiaOfficialFirefox -Info $src

New-Item -ItemType Directory -Force -Path $L.Root | Out-Null
if (-not (Test-Path -LiteralPath $L.Marker)) { Write-ZiaTextFile $L.Marker "Created by Firefox-Zia. Safe-delete guard.`n" }

$existing = Test-Path -LiteralPath (Join-Path $L.App 'firefox.exe')
if ($existing -or (Test-Path -LiteralPath $L.Profile)) {
    Write-ZiaStep 'Backing up current Firefox-Zia customization files'
    $b = New-ZiaBackup -Layout $L -Reason 'pre-install'
    Write-ZiaOk "Backup: $b"
}

if (-not $existing -or $RefreshFirefox) {
    Write-ZiaStep "Copying official Firefox $($src.Version) from $($src.Directory)"
    Assert-ZiaNoReparsePoint -Path $L.Root, $L.App
    New-Item -ItemType Directory -Force -Path $L.App | Out-Null
    # Robocopy keeps the copy identical to the official build (signed files untouched).
    $null = & robocopy.exe $src.Directory $L.App /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP /XD 'tobedeleted' 'updated'
    if ($LASTEXITCODE -ge 8) { throw "robocopy failed with code $LASTEXITCODE" }
    $global:LASTEXITCODE = 0
} else {
    Write-ZiaOk "Keeping existing Firefox copy (it updates itself through Mozilla's updater)"
}

# The copied uninstall\shortcuts_log.ini lists the *system* Firefox shortcuts.
# Firefox's post-update helper would otherwise retarget them to this copy.
$shortcutLog = Join-Path $L.App 'uninstall\shortcuts_log.ini'
if (Test-Path -LiteralPath $shortcutLog) { Remove-Item -LiteralPath $shortcutLog -Force; Write-ZiaOk 'Disabled shortcut takeover (shortcuts_log.ini removed from the copy)' }

# A source Firefox that carries its own AutoConfig (older customization, enterprise
# mozilla.cfg...) is mirrored too; its pref file would compete with ours for
# general.config.filename. Remove foreign AutoConfig files from the COPY only.
foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $L.App 'defaults\pref') -Filter *.js -File -ErrorAction SilentlyContinue)) {
    if ($f.Name -ne 'firefox-zia-autoconfig.js' -and (Select-String -LiteralPath $f.FullName -SimpleMatch 'general.config.filename' -Quiet)) {
        Remove-Item -LiteralPath $f.FullName -Force; Write-ZiaWarn "Removed a foreign AutoConfig from the copy: defaults\pref\$($f.Name)"
    }
}
foreach ($f in @(Get-ChildItem -LiteralPath $L.App -Filter *.cfg -File -ErrorAction SilentlyContinue | Where-Object Name -ne 'firefox-zia.cfg')) {
    Remove-Item -LiteralPath $f.FullName -Force; Write-ZiaWarn "Removed a foreign AutoConfig script from the copy: $($f.Name)"
}

$copy = Get-ZiaFirefoxInfo -Directory $L.App
Assert-ZiaOfficialFirefox -Info $copy

Write-ZiaStep 'Installing customization files'
$state = [ordered]@{ project = 'Firefox-Zia'; installedAt = (Get-Date).ToString('o'); firefoxVersion = $copy.Version; files = [ordered]@{} }
New-Item -ItemType Directory -Force -Path $L.Profile | Out-Null
foreach ($p in Get-ZiaPayload) {
    $base = if ($p.Target -eq 'app') { $L.App } else { $L.Profile }
    $dest = Join-Path $base $p.Relative
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
    Copy-Item -LiteralPath $p.Source -Destination $dest -Force
    $state.files["$($p.Target)\$($p.Relative)"] = Get-ZiaHash $dest
}
$userJs = Join-Path $L.Profile 'user.js'
Write-ZiaTextFile $userJs (Get-ZiaUserJs)
$state.files['profile\user.js'] = Get-ZiaHash $userJs
$keys = Join-Path $L.Profile 'customKeys.json'
if (-not (Test-Path -LiteralPath $keys)) {
    Copy-Item -LiteralPath (Join-Path (Get-ZiaRepoRoot) 'profile\customKeys.json') -Destination $keys
    Write-ZiaOk 'Keyboard shortcut customization installed (Ctrl+N duplicates the tab)'
} else { Write-ZiaOk 'Existing keyboard shortcut customization kept' }
Write-ZiaOk 'Customizations installed'

if (-not $NoShortcut) {
    Write-ZiaStep 'Creating shortcuts'
    $paths = Get-ZiaShortcutPaths
    $wanted = @(, @('Start menu', $paths[0]))
    if ($DesktopShortcut) { $wanted += , @('Desktop', $paths[1]) }
    foreach ($w in $wanted) {
        # Never replace a shortcut with the same name that points somewhere else.
        if ((Test-Path -LiteralPath $w[1]) -and -not (Test-ZiaShortcutIsOurs -Path $w[1] -Layout $L)) {
            Write-ZiaWarn "Kept existing shortcut (it does not point to this installation): $($w[1])"
            continue
        }
        New-ZiaShortcut -Path $w[1] -Layout $L; Write-ZiaOk "$($w[0]): $($w[1])"
    }
}

Write-ZiaTextFile $L.State ($state | ConvertTo-Json -Depth 4)

Write-ZiaStep 'Verifying installation'
& (Join-Path $PSScriptRoot 'verify.ps1') -InstallRoot $L.Root
if (-not $?) { throw 'Post-install verification failed.' }

Write-Host ''
Write-Host "Firefox-Zia $($copy.Version) is installed in $($L.Root)" -ForegroundColor Green
Write-Host 'Your usual Firefox, its profiles and your default browser were not changed.'
if ($Launch) { & (Join-Path $PSScriptRoot 'launch.ps1') -InstallRoot $L.Root }
