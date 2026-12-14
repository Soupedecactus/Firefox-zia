#Requires -Version 5.1
<#
.SYNOPSIS
  Runs the Firefox-Zia functional test suite against a TEST install root.
.DESCRIPTION
  1. Snapshots state outside the root (HKCU\Software\Mozilla key/value names,
     Firefox* class keys, Start-menu/Desktop .lnk list, system Firefox hashes).
  2. Installs Firefox-Zia into -InstallRoot if it is not installed yet
     (scripts\install.ps1 -NoShortcut [-FirefoxSource ...]).
  3. Runs test_firefox_zia.py (Marionette, chrome context; fictitious sites on
     127.0.0.1 + one public YouTube video unless -SkipYouTube).
  4. With -Lifecycle: runs Test-Lifecycle.ps1 (install twice, verify/update,
     backup/restore, launch with URLs, shortcuts, uninstall). This ENDS with
     the root uninstalled (-RemoveProfile).
  5. Compares the outside-the-root snapshot.

  Requirements: Windows 10/11, PowerShell 5.1, Python 3.10+ on PATH (no extra
  packages), an official Firefox 161+ installed (or -FirefoxSource).
  Never touches any other Firefox process or profile: test Firefox instances
  are started with -no-remote -profile <InstallRoot>\profile.
.EXAMPLE
  .\tests\functional\run-functional.ps1 -InstallRoot "$env:LOCALAPPDATA\Firefox-Zia-QA" -Lifecycle
.EXAMPLE
  .\tests\functional\run-functional.ps1 -InstallRoot "$env:LOCALAPPDATA\Firefox-Zia-QA-162" -FirefoxSource 'D:\firefox-162' -SkipYouTube
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InstallRoot,
    [string]$FirefoxSource,
    [string]$OutDir,
    [switch]$SkipYouTube,
    [switch]$Lifecycle,
    [string]$Python = 'python'
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$repo = Split-Path -Parent (Split-Path -Parent $here)
$InstallRoot = [IO.Path]::GetFullPath($InstallRoot)
if ((Split-Path -Leaf $InstallRoot) -notlike 'Firefox-Zia-QA*') {
    throw 'Use a dedicated test root whose folder name starts with Firefox-Zia-QA (the tests reset its tabs and may uninstall it).'
}
if (-not $OutDir) { $OutDir = Join-Path $here ('out\' + (Get-Date -Format 'yyyyMMdd-HHmmss')) }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$snapBefore = Join-Path $OutDir 'snapshot-before.json'
& (Join-Path $here 'Snapshot-System.ps1') -OutFile $snapBefore

$exit = 0
if (-not (Test-Path -LiteralPath (Join-Path $InstallRoot 'app\firefox.exe'))) {
    $a = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $repo 'scripts\install.ps1'), '-InstallRoot', $InstallRoot, '-NoShortcut')
    if ($FirefoxSource) { $a += @('-FirefoxSource', $FirefoxSource) }
    & powershell.exe @a
    if ($LASTEXITCODE) { throw 'install.ps1 failed' }
}

$py = @((Join-Path $here 'test_firefox_zia.py'), '--install-root', $InstallRoot, '--out', (Join-Path $OutDir 'functional'))
if ($SkipYouTube) { $py += '--skip-youtube' }
& $Python @py
if ($LASTEXITCODE) { $exit = 1 }

if ($Lifecycle) {
    $a = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $here 'Test-Lifecycle.ps1'), '-InstallRoot', $InstallRoot, '-OutDir', (Join-Path $OutDir 'lifecycle'))
    if ($FirefoxSource) { $a += @('-FirefoxSource', $FirefoxSource) }
    & powershell.exe @a
    if ($LASTEXITCODE) { $exit = 1 }
}

Write-Host '==> State outside the install root'
& (Join-Path $here 'Snapshot-System.ps1') -OutFile (Join-Path $OutDir 'snapshot-after.json') -Compare $snapBefore
if ($LASTEXITCODE) { $exit = 1 }
Write-Host "Results: $OutDir"
exit $exit
