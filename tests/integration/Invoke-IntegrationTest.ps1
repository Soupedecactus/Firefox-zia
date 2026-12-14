#Requires -Version 5.1
<#
.SYNOPSIS
  End-to-end test of the installer against the Firefox that is installed on this
  machine (GitHub's windows-latest runners ship one). Safe to run locally: all
  Firefox-Zia files go to a throw-away folder, nothing is launched.
.DESCRIPTION
  install -> verify -> install again (idempotence) -> backup -> tamper -> verify
  must fail -> restore -> verify -> uninstall -RemoveProfile -NoBackup, and the
  system Firefox directory must have the exact same file hashes at the end.
  Skips (exit 0, with a notice) when no official Firefox >= the minimum major
  version is installed, unless -RequireFirefox is given.
.PARAMETER InstallRoot
  Where to install for the test. Default: a new folder in the temp directory
  ($env:RUNNER_TEMP\fz on GitHub Actions).
.PARAMETER RequireFirefox
  Fail instead of skip when no suitable Firefox is found.
#>
[CmdletBinding()]
param([string]$InstallRoot, [switch]$RequireFirefox)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$scripts = Join-Path $repo 'scripts'
Import-Module (Join-Path $scripts 'FirefoxZia.psm1') -Force
$psExe = (Get-Process -Id $PID).Path
$minMajor = & (Get-Module FirefoxZia) { $script:MinFirefoxMajor }

$results = New-Object System.Collections.Generic.List[object]
function Add-Result([string]$Name, [bool]$Ok, [string]$Detail = '') {
    $results.Add([pscustomobject]@{ Name = $Name; Ok = $Ok; Detail = $Detail })
    if ($Ok) { Write-Host "  PASS  $Name" -ForegroundColor Green }
    else {
        Write-Host "  FAIL  $Name $Detail" -ForegroundColor Red
        if ($env:GITHUB_ACTIONS) { Write-Host "::error title=Integration test failed::$Name $Detail" }
    }
}
function Write-Summary([string]$Markdown) {
    if ($env:GITHUB_STEP_SUMMARY) { Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Value $Markdown -Encoding UTF8 }
}
function Skip-Test([string]$Reason, [bool]$Fail) {
    Write-Host "SKIPPED: $Reason" -ForegroundColor Yellow
    if ($env:GITHUB_ACTIONS) { Write-Host "::notice title=Integration test skipped::$Reason" }
    Write-Summary "### Integration test skipped`n$Reason"
    if ($Fail) { Write-Host 'A suitable Firefox is required (-RequireFirefox).' -ForegroundColor Red; exit 1 }
    exit 0
}

# Runs one of the repository scripts in its own Windows PowerShell process (like the .cmd launchers
# do) and returns its exit code and combined output.
function Invoke-ZiaScript([string]$Script, [string[]]$Arguments) {
    $argList = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $scripts $Script)) + $Arguments
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & $psExe @argList 2>&1 | ForEach-Object { "$_" } } finally { $ErrorActionPreference = $old }
    $code = $LASTEXITCODE
    [pscustomobject]@{ Code = $code; Output = ($out -join "`n") }
}
function Step([string]$Title, [string]$Script, [string[]]$Arguments, [int]$ExpectedCode = 0) {
    Write-Host "==> $Title" -ForegroundColor Cyan
    $r = Invoke-ZiaScript $Script $Arguments
    $r.Output -split "`n" | ForEach-Object { Write-Host "    $_" }
    Add-Result $Title ($r.Code -eq $ExpectedCode) "(exit code $($r.Code), expected $ExpectedCode)"
    $r
}

# Hash every file below a directory: relative path -> SHA-256.
function Get-TreeHashes([string]$Dir) {
    $map = @{}
    $prefix = $Dir.TrimEnd('\') + '\'
    Get-ChildItem -LiteralPath $Dir -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object {
        $map[$_.FullName.Substring($prefix.Length).ToLowerInvariant()] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
    $map
}
function Compare-TreeHashes($Before, $After) {
    $diff = New-Object System.Collections.Generic.List[string]
    foreach ($k in $Before.Keys) {
        if (-not $After.ContainsKey($k)) { $diff.Add("removed: $k") } elseif ($After[$k] -ne $Before[$k]) { $diff.Add("changed: $k") }
    }
    foreach ($k in $After.Keys) { if (-not $Before.ContainsKey($k)) { $diff.Add("added: $k") } }
    , $diff
}
function Get-RegistrySensitiveFiles([string]$Dir) {
    # Only the files that tell Firefox which profiles exist. Caches and logs
    # that Firefox or Windows update in the background are not compared.
    $names = 'profiles.ini', 'installs.ini'
    $out = @{}
    foreach ($n in $names) {
        $f = Join-Path $Dir $n
        if (Test-Path -LiteralPath $f) { $out[$n] = (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash }
    }
    $out
}

function Get-ListingSignature([string]$Dir) {
    if (-not (Test-Path -LiteralPath $Dir)) { return 'absent' }
    (Get-ChildItem -LiteralPath $Dir -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FullName)|$($_.Length)" } | Sort-Object) -join "`n"
}

# --- Find Firefox ------------------------------------------------------------
$systemDirs = @(Find-ZiaSystemFirefox)
if (-not $systemDirs) { Skip-Test 'No Firefox installation was found on this machine.' $RequireFirefox.IsPresent }
$sysDir = $systemDirs[0]
$sysInfo = Get-ZiaFirefoxInfo -Directory $sysDir
Write-Host "System Firefox: $($sysInfo.Version) ($($sysInfo.Channel)) in $sysDir"
if ($sysInfo.Major -lt $minMajor) { Skip-Test "Firefox $($sysInfo.Version) is older than the minimum supported major version $minMajor." $RequireFirefox.IsPresent }

# --- Install root ------------------------------------------------------------
$createdRoot = $false
if (-not $InstallRoot) {
    $base = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }
    $InstallRoot = Join-Path $base ('fz-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
}
$L = Get-ZiaLayout -InstallRoot $InstallRoot
if (-not (Test-Path -LiteralPath $L.Root)) { $createdRoot = $true }
$sysProfiles = Join-Path $env:APPDATA 'Mozilla'
$shortcutsBefore = @(Get-ZiaShortcutPaths | Where-Object { Test-Path -LiteralPath $_ })

try {
    Write-Host '==> Hashing the system Firefox directory (before)'
    $before = Get-TreeHashes $sysDir
    $profilesBefore = Get-RegistrySensitiveFiles $sysProfiles
    Write-Host "    $($before.Count) files"

    $null = Step 'install' 'install.ps1' @('-InstallRoot', $L.Root, '-NoShortcut')
    $null = Step 'verify after install' 'verify.ps1' @('-InstallRoot', $L.Root)

    $payload = @(Get-ZiaPayload)
    $installedHashes = @{}
    foreach ($p in $payload) {
        $base = if ($p.Target -eq 'app') { $L.App } else { $L.Profile }
        $f = Join-Path $base $p.Relative
        $installedHashes[$f] = if (Test-Path -LiteralPath $f) { Get-ZiaHash $f } else { 'MISSING' }
    }
    $userJs = Join-Path $L.Profile 'user.js'
    $installedHashes[$userJs] = if (Test-Path -LiteralPath $userJs) { Get-ZiaHash $userJs } else { 'MISSING' }
    Add-Result 'payload files were installed' (-not ($installedHashes.Values -contains 'MISSING'))
    Add-Result 'copied Firefox is a separate directory' ((Test-Path -LiteralPath (Join-Path $L.App 'firefox.exe')) -and ($L.App -ne $sysDir))
    Add-Result 'no shortcut was created with -NoShortcut' (@(Get-ZiaShortcutPaths | Where-Object { (Test-Path -LiteralPath $_) -and ($shortcutsBefore -notcontains $_) }).Count -eq 0)

    # A file that stands for the user's own profile data must survive re-installs and restores.
    $sentinel = Join-Path $L.Profile 'zia-test-sentinel.txt'
    Set-Content -LiteralPath $sentinel -Value 'user data' -Encoding ASCII
    $exeHash = Get-ZiaHash (Join-Path $L.App 'firefox.exe')

    $r2 = Step 'second install (idempotence)' 'install.ps1' @('-InstallRoot', $L.Root, '-NoShortcut')
    Add-Result 'second install kept the existing Firefox copy' ($r2.Output -match 'Keeping existing Firefox copy')
    $same = $true
    foreach ($f in $installedHashes.Keys) { if ((Test-Path -LiteralPath $f) -and (Get-ZiaHash $f) -ne $installedHashes[$f]) { $same = $false } }
    Add-Result 'second install produced identical customization files' $same
    Add-Result 'second install left firefox.exe untouched' ((Get-ZiaHash (Join-Path $L.App 'firefox.exe')) -eq $exeHash)
    Add-Result 'second install kept profile data' ((Test-Path -LiteralPath $sentinel) -and ((Get-Content -LiteralPath $sentinel -Raw).Trim() -eq 'user data'))
    $null = Step 'verify after second install' 'verify.ps1' @('-InstallRoot', $L.Root)

    $beforeBackups = @(Get-ChildItem -LiteralPath $L.Backups -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    $null = Step 'backup' 'backup.ps1' @('-InstallRoot', $L.Root)
    $newBackup = @(Get-ChildItem -LiteralPath $L.Backups -Directory | Where-Object { $beforeBackups -notcontains $_.Name -and $_.Name -like '*-manual' })
    Add-Result 'backup folder with backup.json was created' (($newBackup.Count -eq 1) -and (Test-Path -LiteralPath (Join-Path $newBackup[0].FullName 'backup.json')))

    # Break the installation, then prove that verify notices and restore repairs it.
    $chrome = Join-Path $L.Profile 'chrome\userChrome.css'
    Add-Content -LiteralPath $chrome -Value '/* tampered */'
    Remove-Item -LiteralPath (Join-Path $L.App 'firefox-zia.cfg') -Force
    $null = Step 'verify detects a broken installation' 'verify.ps1' @('-InstallRoot', $L.Root) -ExpectedCode 1

    $null = Step 'restore' 'restore.ps1' @('-InstallRoot', $L.Root, '-Backup', $newBackup[0].Name)
    $restored = $true
    foreach ($f in $installedHashes.Keys) { if (-not (Test-Path -LiteralPath $f) -or (Get-ZiaHash $f) -ne $installedHashes[$f]) { $restored = $false } }
    Add-Result 'restore brought every customization file back' $restored
    Add-Result 'restore kept profile data' (Test-Path -LiteralPath $sentinel)
    $null = Step 'verify after restore' 'verify.ps1' @('-InstallRoot', $L.Root)

    $null = Step 'uninstall -RemoveProfile -NoBackup' 'uninstall.ps1' @('-InstallRoot', $L.Root, '-RemoveProfile', '-NoBackup')
    Add-Result 'uninstall removed the Firefox copy' (-not (Test-Path -LiteralPath $L.App))
    Add-Result 'uninstall removed the profile' (-not (Test-Path -LiteralPath $L.Profile))
    Add-Result 'uninstall removed the install state' (-not (Test-Path -LiteralPath $L.State))

    # The system Firefox must be byte-for-byte what it was.
    Write-Host '==> Hashing the system Firefox directory (after)'
    $after = Get-TreeHashes $sysDir
    $diff = Compare-TreeHashes $before $after
    Add-Result "system Firefox directory unchanged ($($after.Count) files)" ($diff.Count -eq 0) (($diff | Select-Object -First 5) -join '; ')
    Add-Result 'system Firefox has no Firefox-Zia files' (-not (Test-Path -LiteralPath (Join-Path $sysDir 'firefox-zia.cfg')) -and -not (Test-Path -LiteralPath (Join-Path $sysDir 'defaults\pref\firefox-zia-autoconfig.js')))
    $profilesAfter = Get-RegistrySensitiveFiles $sysProfiles
    $profilesSame = ($profilesBefore.Keys.Count -eq $profilesAfter.Keys.Count) -and
        -not @($profilesBefore.Keys | Where-Object { $profilesBefore[$_] -ne $profilesAfter[$_] }).Count
    $mentionsCopy = @($profilesAfter.Keys | Where-Object {
        (Get-Content -LiteralPath (Join-Path $sysProfiles $_) -Raw -ErrorAction SilentlyContinue) -match [regex]::Escape($L.Root) }).Count -gt 0
    Add-Result 'system Firefox profile registry (profiles.ini, installs.ini) unchanged and not pointing at Firefox-Zia' ($profilesSame -and -not $mentionsCopy)
}
finally {
    if ($createdRoot -and (Test-Path -LiteralPath $L.Marker)) {
        try { Remove-Item -LiteralPath $L.Root -Recurse -Force } catch { Write-Host "Could not remove $($L.Root): $($_.Exception.Message)" -ForegroundColor Yellow }
    }
}

$failed = @($results | Where-Object { -not $_.Ok })
$summary = "### Integration test (Firefox $($sysInfo.Version))`n$($results.Count - $failed.Count) of $($results.Count) checks passed.`n"
if ($failed) { $summary += ($failed | ForEach-Object { "- FAILED: $($_.Name) $($_.Detail)" }) -join "`n" }
Write-Summary $summary
Write-Host ''
if ($failed) { Write-Host "$($failed.Count) of $($results.Count) checks FAILED." -ForegroundColor Red; exit 1 }
Write-Host "All $($results.Count) checks passed." -ForegroundColor Green
exit 0
