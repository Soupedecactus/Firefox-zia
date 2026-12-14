#Requires -Version 5.1
<#
.SYNOPSIS
  Restores a Firefox-Zia backup (latest by default). Use -List to see backups.
.PARAMETER Backup
  Folder name (or full path) of the backup to restore.
.PARAMETER IncludeProfileData
  Also restore the full profile from profile-full.zip, if the backup has one.
  The current profile is backed up first.
#>
[CmdletBinding()]
param([string]$InstallRoot, [string]$Backup, [switch]$List, [switch]$IncludeProfileData)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot
Assert-ZiaSafeRoot -Layout $L
$all = @(Get-ChildItem -LiteralPath $L.Backups -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'backup.json') } | Sort-Object Name)
if ($List -or -not $all) {
    if (-not $all) { Write-ZiaWarn 'No backup found.'; return }
    $all | ForEach-Object { $_.Name }
    return
}
$chosen = if ($Backup) { if (Test-Path -LiteralPath $Backup) { Get-Item -LiteralPath $Backup } else { Get-Item -LiteralPath (Join-Path $L.Backups $Backup) } } else { $all[-1] }
$full = [IO.Path]::GetFullPath($chosen.FullName)
if (-not $full.StartsWith($L.Backups.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Backups can only be restored from the Firefox-Zia backups folder.' }
if (Test-ZiaAppRunning -AppDir $L.App) { throw 'Close Firefox-Zia before restoring.' }

Write-ZiaStep "Saving the current state before restoring $($chosen.Name)"
$pre = New-ZiaBackup -Layout $L -Reason 'pre-restore' -IncludeProfileData:$IncludeProfileData
Write-ZiaOk "Current state saved in $pre"

$zip = Join-Path $full 'profile-full.zip'
if ($IncludeProfileData) {
    if (-not (Test-Path -LiteralPath $zip)) { throw 'This backup has no full profile copy.' }
    Write-ZiaStep 'Restoring the full Firefox-Zia profile'
    Assert-ZiaNoReparsePoint -Path $L.Profile, $full
    if (Test-Path -LiteralPath $L.Profile) { Remove-Item -LiteralPath $L.Profile -Recurse -Force }
    Expand-Archive -LiteralPath $zip -DestinationPath $L.Profile
}
foreach ($part in 'app', 'profile') {
    $from = Join-Path $full $part
    if (-not (Test-Path -LiteralPath $from)) { continue }
    $to = if ($part -eq 'app') { $L.App } else { $L.Profile }
    Get-ChildItem -LiteralPath $from -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($from.Length).TrimStart('\')
        $target = Join-Path $to $rel
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
        Copy-Item -LiteralPath $_.FullName -Destination $target -Force
        Write-ZiaOk "Restored $part\$rel"
    }
}
Write-Host "Restored backup $($chosen.Name)." -ForegroundColor Green
