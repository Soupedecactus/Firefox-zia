#Requires -Version 5.1
<#
.SYNOPSIS
  Removes Firefox-Zia (its Firefox copy and its shortcuts). Keeps the
  Firefox-Zia profile and backups unless -RemoveProfile is given.
.DESCRIPTION
  Never touches the system Firefox, its profiles, other browsers or the
  default browser. Only deletes folders created by the installer.
.PARAMETER RemoveProfile
  Also delete the Firefox-Zia profile. A full profile backup is made first
  unless -NoBackup is given.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param([string]$InstallRoot, [switch]$RemoveProfile, [switch]$NoBackup)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot
Assert-ZiaSafeRoot -Layout $L
if (-not (Test-Path -LiteralPath $L.Marker)) { throw "No Firefox-Zia installation in $($L.Root)." }
if (Test-ZiaAppRunning -AppDir $L.App) { throw 'Firefox-Zia is running. Close it first.' }
Assert-ZiaNoReparsePoint -Path $L.App
if ($RemoveProfile) { Assert-ZiaNoReparsePoint -Path $L.Profile }

if (-not $NoBackup) {
    Write-ZiaStep 'Backing up before uninstalling'
    $b = New-ZiaBackup -Layout $L -Reason 'pre-uninstall' -IncludeProfileData:$RemoveProfile
    Write-ZiaOk "Backup: $b"
}
foreach ($s in Get-ZiaShortcutPaths) {
    if (Test-ZiaShortcutIsOurs -Path $s -Layout $L) {
        if ($PSCmdlet.ShouldProcess($s, 'Remove shortcut')) { Remove-Item -LiteralPath $s -Force; Write-ZiaOk "Removed $s" }
    }
}
Remove-ZiaWindowsIntegration -Layout $L
if ((Test-Path -LiteralPath $L.App) -and $PSCmdlet.ShouldProcess($L.App, 'Remove Firefox-Zia copy')) {
    Remove-Item -LiteralPath $L.App -Recurse -Force; Write-ZiaOk "Removed $($L.App)"
}
if ($RemoveProfile -and (Test-Path -LiteralPath $L.Profile) -and $PSCmdlet.ShouldProcess($L.Profile, 'Remove Firefox-Zia profile')) {
    Remove-Item -LiteralPath $L.Profile -Recurse -Force; Write-ZiaOk "Removed $($L.Profile)"
}
if (Test-Path -LiteralPath $L.State) { Remove-Item -LiteralPath $L.State -Force }
Write-Host 'Firefox-Zia was uninstalled.' -ForegroundColor Green
if (-not $RemoveProfile) { Write-Host "Profile kept in $($L.Profile). Backups kept in $($L.Backups)." }
Write-Host 'Your usual Firefox was not changed.'
