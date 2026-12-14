#Requires -Version 5.1
<#
.SYNOPSIS
  Starts Firefox-Zia with its own profile. Extra arguments (URLs) are passed on.
#>
[CmdletBinding()]
param([string]$InstallRoot, [Parameter(ValueFromRemainingArguments)][string[]]$Urls)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot
$exe = Join-Path $L.App 'firefox.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw 'Firefox-Zia is not installed. Run Install.cmd first.' }
# Start-Process joins arguments with spaces and does not quote them: accept only
# well-formed absolute http(s) URLs without whitespace or quotes, and quote each.
$Urls = @($Urls | Where-Object { $_ })
$safe = @($Urls | Where-Object {
    $u = $null
    $_ -match '^https?://[^\s"]+$' -and [Uri]::TryCreate($_, [UriKind]::Absolute, [ref]$u) -and $u.Scheme -in 'http', 'https'
} | ForEach-Object { '"' + $_ + '"' })
if (@($Urls).Count -ne $safe.Count) { Write-ZiaWarn 'Ignored arguments that are not plain http(s) URLs.' }
$args2 = @('-profile', ('"' + $L.Profile + '"')) + $safe
Start-Process -FilePath $exe -ArgumentList $args2
