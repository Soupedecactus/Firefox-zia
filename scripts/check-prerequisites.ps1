#Requires -Version 5.1
<#
.SYNOPSIS
  Checks that this computer can run Firefox-Zia. Changes nothing.
#>
[CmdletBinding()]
param([string]$InstallRoot, [string]$FirefoxSource)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot
$problems = New-Object System.Collections.Generic.List[string]

$os = [Environment]::OSVersion.Version
if ($os.Major -lt 10) { $problems.Add("Windows 10 or 11 is required (found $os).") }
elseif ($os.Build -lt 22000) { Write-ZiaWarn "Windows 10 detected (build $($os.Build)). Works, but the Mica glass backdrop needs Windows 11." }
else { Write-ZiaOk "Windows 11 (build $($os.Build))" }

if ($PSVersionTable.PSVersion.Major -lt 5) { $problems.Add('PowerShell 5.1 or newer is required.') } else { Write-ZiaOk "PowerShell $($PSVersionTable.PSVersion)" }
if (Test-ZiaAdmin) { Write-ZiaWarn 'Running as administrator is not needed. A normal user session is recommended.' } else { Write-ZiaOk 'No administrator rights used' }
if (-not (Get-Command robocopy.exe -ErrorAction SilentlyContinue)) { $problems.Add('robocopy.exe (part of Windows) was not found.') }

# @() outside the if: a one-element array returned by `if` is unrolled to a plain
# string, and $candidates[0] would then be its first character.
$candidates = @(if ($FirefoxSource) { $FirefoxSource } else { Find-ZiaSystemFirefox -ExcludeRoot $L.Root })
if (-not $candidates) {
    $problems.Add('No official Firefox installation found. Install Firefox from https://www.mozilla.org/firefox/ first.')
} else {
    try {
        $info = Get-ZiaFirefoxInfo -Directory $candidates[0]
        Assert-ZiaOfficialFirefox -Info $info
        Write-ZiaOk "Official Firefox $($info.Version) ($($info.Channel)) at $($info.Directory), signature valid"
    } catch { $problems.Add($_.Exception.Message) }
}

$drive = [IO.Path]::GetPathRoot($L.Root)
$free = (Get-PSDrive -Name $drive.Substring(0, 1) -ErrorAction SilentlyContinue).Free
if ($free -and $free -lt 1GB) { $problems.Add("Less than 1 GB free on $drive.") } elseif ($free) { Write-ZiaOk ("{0:N1} GB free on {1}" -f ($free / 1GB), $drive) }

try { Assert-ZiaSafeRoot -Layout $L -AllowCreate; Write-ZiaOk "Install folder: $($L.Root)" } catch { $problems.Add($_.Exception.Message) }

if ($problems.Count) {
    foreach ($p in $problems) { Write-Host "  [X] $p" -ForegroundColor Red }
    throw 'Prerequisites not met.'
}
$true
