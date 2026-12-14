#Requires -Version 5.1
<#
.SYNOPSIS
  Backs up the Firefox-Zia customization files (and optionally the whole
  Firefox-Zia profile) into %LOCALAPPDATA%\Firefox-Zia\backups.
.DESCRIPTION
  Backups are personal and stay on this computer. They are never committed.
  Your system Firefox profiles are not included.
.PARAMETER IncludeProfileData
  Also zip the complete Firefox-Zia profile (bookmarks, history, logins...).
  Firefox-Zia must be closed.
#>
[CmdletBinding()]
param([string]$InstallRoot, [switch]$IncludeProfileData)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot
Assert-ZiaSafeRoot -Layout $L
$dest = New-ZiaBackup -Layout $L -Reason 'manual' -IncludeProfileData:$IncludeProfileData
Write-ZiaOk "Backup created: $dest"
$dest
