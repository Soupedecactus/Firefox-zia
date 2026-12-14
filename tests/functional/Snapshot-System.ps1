#Requires -Version 5.1
<#
.SYNOPSIS
  QA helper: records state OUTSIDE a Firefox-Zia install root so tests can prove
  that install/update/uninstall changed nothing else. Reads only; changes nothing.
.DESCRIPTION
  Captures:
   - HKCU:\Software\Mozilla key names and value names (recursive, names only, no data)
   - HKCU:\Software\Classes keys whose name starts with Firefox (names only)
   - HKCU:\Software\Clients\StartMenuInternet key names
   - .lnk files in the user/common Start menu and user/public Desktop (paths only)
   - SHA-256 of every file of the system Firefox (default: C:\Program Files\Mozilla Firefox)
  Never reads profile folders.
.PARAMETER OutFile
  JSON file to write.
.PARAMETER Compare
  Optional earlier snapshot JSON; prints the differences and exits 1 if any.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutFile,
    [string]$Compare,
    [string]$SystemFirefox = (Join-Path $env:ProgramFiles 'Mozilla Firefox')
)
$ErrorActionPreference = 'Stop'

function Get-KeyNames([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    @(Get-ChildItem -LiteralPath $Path -Recurse -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) | Sort-Object
}
function Get-ValueNames([string]$Path) {
    # Value NAMES only (Firefox keys some values by install path). Values are not read.
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    @(@(Get-Item -LiteralPath $Path) + @(Get-ChildItem -LiteralPath $Path -Recurse -ErrorAction SilentlyContinue) | ForEach-Object {
        $k = $_; $k.GetValueNames() | ForEach-Object { $k.Name + ' :: ' + $_ } }) | Sort-Object
}

$links = foreach ($dir in @(
        (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu'),
        [Environment]::GetFolderPath('Desktop'),
        (Join-Path $env:PUBLIC 'Desktop'))) {
    if (Test-Path -LiteralPath $dir) { Get-ChildItem -LiteralPath $dir -Recurse -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName } }
}

$hashes = [ordered]@{}
if (Test-Path -LiteralPath $SystemFirefox) {
    Get-ChildItem -LiteralPath $SystemFirefox -Recurse -File -ErrorAction SilentlyContinue | Sort-Object FullName | ForEach-Object {
        $hashes[$_.FullName.Substring($SystemFirefox.Length)] = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
}

$classes = @(Get-ChildItem -LiteralPath 'HKCU:\Software\Classes' -ErrorAction SilentlyContinue |
    Where-Object { $_.PSChildName -like 'Firefox*' } | ForEach-Object { $_.Name }) | Sort-Object

$snap = [ordered]@{
    taken              = (Get-Date).ToString('o')
    hkcuMozilla        = @(Get-KeyNames 'HKCU:\Software\Mozilla')
    hkcuMozillaValues  = @(Get-ValueNames 'HKCU:\Software\Mozilla')
    hkcuClassesFirefox = @($classes)
    hkcuStartMenuInet  = @(Get-KeyNames 'HKCU:\Software\Clients\StartMenuInternet')
    shortcuts          = @($links | Sort-Object)
    systemFirefox      = $hashes
}
$snap | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $OutFile -Encoding UTF8
Write-Host ("Snapshot: {0} HKCU\Mozilla keys, {1} Firefox* class keys, {2} shortcuts, {3} system Firefox files" -f `
    $snap.hkcuMozilla.Count, $snap.hkcuClassesFirefox.Count, $snap.shortcuts.Count, $hashes.Count)

if ($Compare) {
    $old = Get-Content -LiteralPath $Compare -Raw | ConvertFrom-Json
    $diff = 0
    foreach ($k in 'hkcuMozilla', 'hkcuMozillaValues', 'hkcuClassesFirefox', 'hkcuStartMenuInet', 'shortcuts') {
        $c = Compare-Object @($old.$k | Where-Object { $_ }) @($snap[$k] | Where-Object { $_ })
        foreach ($x in $c) { Write-Host ("  {0} {1}: {2}" -f $x.SideIndicator, $k, $x.InputObject); $diff++ }
    }
    $oldH = @{}; $old.systemFirefox.PSObject.Properties | ForEach-Object { $oldH[$_.Name] = $_.Value }
    foreach ($name in ($oldH.Keys + $hashes.Keys | Select-Object -Unique)) {
        if ($oldH[$name] -ne $hashes[$name]) { Write-Host "  changed systemFirefox: $name"; $diff++ }
    }
    if ($diff) { Write-Host "$diff difference(s) outside the install root." -ForegroundColor Red; exit 1 }
    Write-Host 'No difference outside the install root.' -ForegroundColor Green
}
