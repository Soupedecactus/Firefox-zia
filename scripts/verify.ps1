#Requires -Version 5.1
<#
.SYNOPSIS
  Verifies a Firefox-Zia installation. Changes nothing. Exit code 1 on failure.
#>
[CmdletBinding()]
param([string]$InstallRoot)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot
$fail = 0
function Check([bool]$Condition, [string]$Message) {
    if ($Condition) { Write-ZiaOk $Message } else { Write-Host "  [X] $Message" -ForegroundColor Red; $script:fail++ }
}
Check (Test-Path -LiteralPath $L.Marker) "Install root marker present ($($L.Root))"
try {
    $info = Get-ZiaFirefoxInfo -Directory $L.App
    Assert-ZiaOfficialFirefox -Info $info
    Check $true "Firefox copy $($info.Version) is an official, validly signed Mozilla build"
} catch { Check $false "Firefox copy: $($_.Exception.Message)" }
foreach ($p in Get-ZiaPayload) {
    $base = if ($p.Target -eq 'app') { $L.App } else { $L.Profile }
    $f = Join-Path $base $p.Relative
    Check ((Test-Path -LiteralPath $f) -and ((Get-ZiaHash $f) -eq (Get-ZiaHash $p.Source))) "$($p.Target)\$($p.Relative) matches the repository"
}
$userJs = Join-Path $L.Profile 'user.js'
Check ((Test-Path -LiteralPath $userJs) -and (Select-String -LiteralPath $userJs -SimpleMatch 'user_pref("local.zia.enabled", true);' -Quiet)) 'Profile opt-in (local.zia.enabled) present'
Check (-not (Test-Path -LiteralPath (Join-Path $L.App 'uninstall\shortcuts_log.ini'))) 'Copy cannot take over the system Firefox shortcuts'
$auto = Join-Path $L.App 'defaults\pref\firefox-zia-autoconfig.js'
Check ((Test-Path -LiteralPath $auto) -and (Select-String -LiteralPath $auto -SimpleMatch '"firefox-zia.cfg"' -Quiet)) 'AutoConfig points to firefox-zia.cfg'
$otherAuto = @(Get-ChildItem -LiteralPath (Join-Path $L.App 'defaults\pref') -Filter *.js -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -ne 'firefox-zia-autoconfig.js' -and (Select-String -LiteralPath $_.FullName -SimpleMatch 'general.config.filename' -Quiet) } | ForEach-Object Name)
Check ($otherAuto.Count -eq 0) ('No competing AutoConfig in the copy' + $(if ($otherAuto.Count) { ': defaults\pref\' + ($otherAuto -join ', ') } else { '' }))
foreach ($sys in Find-ZiaSystemFirefox -ExcludeRoot $L.Root) {
    # Any AutoConfig in the system Firefox (ours or a leftover from older experiments)
    # runs privileged code in every profile of the user's everyday browser.
    $autoconfig = @(Get-ChildItem -LiteralPath (Join-Path $sys 'defaults\pref') -Filter *.js -File -ErrorAction SilentlyContinue |
        Where-Object { Select-String -LiteralPath $_.FullName -SimpleMatch 'general.config.filename' -Quiet } | ForEach-Object Name)
    $cfg = @(Get-ChildItem -LiteralPath $sys -Filter *.cfg -File -ErrorAction SilentlyContinue | ForEach-Object Name)
    Check (-not (Test-Path -LiteralPath (Join-Path $sys 'firefox-zia.cfg'))) "System Firefox untouched by this installer ($sys)"
    # Pre-existing state we did not create: warn (do not fail the install).
    if ($autoconfig.Count -or $cfg.Count) {
        Write-ZiaWarn ("Firefox at $sys loads a privileged AutoConfig not installed by Firefox-Zia: " +
            (($autoconfig + $cfg) -join ', ') + '. If you do not need it, remove these files as administrator.')
    }
}
if ($fail) { Write-Host "$fail check(s) failed." -ForegroundColor Red; exit 1 }
Write-Host 'All checks passed.' -ForegroundColor Green
