#Requires -Version 5.1
<#
.SYNOPSIS
  Updates the Firefox-Zia customizations from this folder (optionally pulling
  the latest version with Git first). Firefox itself is updated by Mozilla's
  built-in updater (Menu > Help > About Firefox) and is never disabled.
.PARAMETER Pull
  Run "git pull --ff-only" in the repository before updating.
#>
[CmdletBinding()]
param([string]$InstallRoot, [switch]$Pull)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot
Assert-ZiaSafeRoot -Layout $L
if ($Pull) {
    Write-ZiaStep 'Fetching the latest version with Git'
    & git -C (Get-ZiaRepoRoot) fetch
    if ($LASTEXITCODE) { throw 'git fetch failed.' }
    # firefox-zia.cfg runs with full browser privileges: show what will be installed.
    & git -C (Get-ZiaRepoRoot) log --oneline --stat 'HEAD..@{u}'
    $answer = Read-Host 'Install these changes into Firefox-Zia? (y/N)'
    if ($answer -notmatch '^(y|yes|o|oui)$') { Write-ZiaWarn 'Update cancelled.'; return }
    & git -C (Get-ZiaRepoRoot) merge --ff-only '@{u}'
    if ($LASTEXITCODE) { throw 'git merge --ff-only failed. Resolve it, then run update again.' }
}
& (Join-Path $PSScriptRoot 'install.ps1') -InstallRoot $L.Root -NoShortcut
Write-ZiaOk 'Customizations updated. Restart Firefox-Zia to apply them.'
