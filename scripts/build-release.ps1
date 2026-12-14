#Requires -Version 5.1
<#
.SYNOPSIS
  Builds dist\Firefox-Zia-<version>.zip and dist\SHA256SUMS.txt from an explicit
  whitelist of files, then verifies the result.
.DESCRIPTION
  * Only files that Git tracks are packaged (use -FromWorkingTree for a local
    dry run that also includes untracked, non-ignored files).
  * Only paths matched by tests/static/release-files.txt are packaged. That list
    must be a subset of tests/static/allowed-files.txt.
  * The zip is reproducible: sorted entries, fixed timestamps, no extra metadata.
  * Verification: the zip holds exactly the selected files with identical
    content, nothing outside the whitelist (no tests, CI files, node_modules,
    profile data), and the privacy scan passes on the extracted result.
  Personal data never belongs in a release; this script refuses to continue
  when any check fails.
.PARAMETER Version
  Version without leading "v". Default: the "version" field of package.json.
.PARAMETER OutDir
  Output directory. Default: <repository>\dist (git-ignored).
.PARAMETER FromWorkingTree
  Package tracked AND untracked-but-not-ignored files (local dry run).
.PARAMETER AllowDirty
  Do not refuse when tracked files have uncommitted changes.
#>
[CmdletBinding()]
param(
    [string]$Version,
    [string]$OutDir,
    [switch]$FromWorkingTree,
    [switch]$AllowDirty
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0
$repo = Split-Path -Parent $PSScriptRoot
$staticDir = Join-Path $repo 'tests\static'
$releaseList = Join-Path $staticDir 'release-files.txt'
$allowedList = Join-Path $staticDir 'allowed-files.txt'
$privacyScan = Join-Path $staticDir 'Test-PrivacyScan.ps1'
foreach ($p in $releaseList, $allowedList, $privacyScan) { if (-not (Test-Path -LiteralPath $p)) { throw "Missing $p" } }

if (-not $Version) { $Version = (Get-Content -LiteralPath (Join-Path $repo 'package.json') -Raw | ConvertFrom-Json).version }
$Version = $Version.TrimStart('v')
if ($Version -notmatch '^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$') { throw "Invalid version '$Version' (expected 1.2.3 or 1.2.3-rc.1)." }
if (-not $OutDir) { $OutDir = Join-Path $repo 'dist' }
$OutDir = [IO.Path]::GetFullPath($OutDir)
$rootName = "Firefox-Zia-$Version"
$zipPath = Join-Path $OutDir "$rootName.zip"
$sumsPath = Join-Path $OutDir 'SHA256SUMS.txt'

# --- Glob lists (same syntax as tests/static/allowed-files.txt; "!glob" excludes) ---
function ConvertTo-GlobRegex([string]$Glob) {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('^')
    $i = 0
    while ($i -lt $Glob.Length) {
        $c = $Glob[$i]
        if ($c -eq '*') {
            if ($i + 1 -lt $Glob.Length -and $Glob[$i + 1] -eq '*') {
                if ($i + 2 -lt $Glob.Length -and $Glob[$i + 2] -eq '/') { [void]$sb.Append('(?:.*/)?'); $i += 3; continue }
                [void]$sb.Append('.*'); $i += 2; continue
            }
            [void]$sb.Append('[^/]*')
        } elseif ($c -eq '?') { [void]$sb.Append('[^/]') }
        else { [void]$sb.Append([regex]::Escape([string]$c)) }
        $i++
    }
    [void]$sb.Append('$')
    $sb.ToString()
}
function Read-GlobList([string]$Path) {
    $inc = New-Object System.Collections.Generic.List[regex]
    $exc = New-Object System.Collections.Generic.List[regex]
    foreach ($line in Get-Content -LiteralPath $Path) {
        $t = $line.Trim()
        if (-not $t -or $t.StartsWith('#')) { continue }
        if ($t.StartsWith('!')) { $exc.Add((New-Object regex (ConvertTo-GlobRegex $t.Substring(1)))) }
        else { $inc.Add((New-Object regex (ConvertTo-GlobRegex $t))) }
    }
    [pscustomobject]@{ Include = $inc; Exclude = $exc }
}
function Test-GlobList($List, [string]$RelPath) {
    foreach ($re in $List.Exclude) { if ($re.IsMatch($RelPath)) { return $false } }
    foreach ($re in $List.Include) { if ($re.IsMatch($RelPath)) { return $true } }
    $false
}
$release = Read-GlobList $releaseList
$allowed = Read-GlobList $allowedList

# --- Select files ---------------------------------------------------------------
$git = Get-Command git -ErrorAction SilentlyContinue
$isGit = (Test-Path -LiteralPath (Join-Path $repo '.git')) -and $git
if ($isGit) {
    if ($FromWorkingTree) { $all = @(& git -C $repo -c core.quotepath=false ls-files --cached --others --exclude-standard) }
    else {
        $all = @(& git -C $repo -c core.quotepath=false ls-files)
        if (-not $AllowDirty) {
            $dirty = @(& git -C $repo status --porcelain --untracked-files=no)
            if ($dirty.Count -gt 0) { throw "Tracked files have uncommitted changes; commit them or use -AllowDirty.`n$($dirty -join "`n")" }
        }
    }
    if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed.' }
} else {
    $pre = $repo.TrimEnd('\') + '\'
    $all = @(Get-ChildItem -LiteralPath $repo -Recurse -File -Force | Where-Object { $_.FullName -notmatch '\\(\.git|node_modules|dist)\\' } |
        ForEach-Object { $_.FullName.Substring($pre.Length).Replace('\', '/') })
}
$selected = @($all | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $repo $_) -PathType Leaf) -and (Test-GlobList $release $_) } | Sort-Object { $_ } -CaseSensitive)
if ($selected.Count -eq 0) { throw 'No files selected for the release.' }
foreach ($f in $selected) { if (-not (Test-GlobList $allowed $f)) { throw "Release file not in tests/static/allowed-files.txt: $f" } }
foreach ($must in 'Install.cmd', 'scripts/install.ps1', 'scripts/FirefoxZia.psm1', 'firefox/firefox-zia.cfg', 'profile/user.js', 'profile/chrome/userChrome.css', 'README.md') {
    if ($selected -notcontains $must) { throw "Required file is missing from the release: $must" }
}
foreach ($f in $selected) { if ($f -match '(?i)^(tests|\.github|node_modules|dist|backups)/|package(-lock)?\.json$|user-overrides\.js$') { throw "Development file selected: $f" } }

# --- Build the zip -----------------------------------------------------------------
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$stamp = [DateTimeOffset]::new(2026, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
if ($isGit) {
    $ct = (& git -C $repo log -1 --format=%ct 2>$null)
    $epoch = 0L
    if ($ct -and [long]::TryParse(([string]$ct).Trim(), [ref]$epoch) -and $epoch -gt 315532800) { $stamp = [DateTimeOffset]::FromUnixTimeSeconds($epoch) }
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
foreach ($old in $zipPath, $sumsPath) { if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force } }

$fs = [IO.File]::Open($zipPath, [IO.FileMode]::CreateNew)
try {
    $zip = New-Object System.IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($f in $selected) {
            $entry = $zip.CreateEntry("$rootName/$f", [IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime = $stamp
            $es = $entry.Open()
            try {
                $in = [IO.File]::OpenRead((Join-Path $repo $f.Replace('/', '\')))
                try { $in.CopyTo($es) } finally { $in.Dispose() }
            } finally { $es.Dispose() }
        }
    } finally { $zip.Dispose() }
} finally { $fs.Dispose() }

$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText($sumsPath, "$hash  $rootName.zip`n", (New-Object Text.UTF8Encoding $false))

# --- Verify the zip --------------------------------------------------------------
Write-Host "==> Verifying $zipPath"
$problems = New-Object System.Collections.Generic.List[string]
$extract = Join-Path ([IO.Path]::GetTempPath()) ('zia-release-' + [guid]::NewGuid().ToString('N'))
try {
    $za = [IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        $names = @($za.Entries | Where-Object { $_.FullName -notlike '*/' } | ForEach-Object { $_.FullName })
        $prefix = "$rootName/"
        foreach ($n in $names) {
            if (-not $n.StartsWith($prefix)) { $problems.Add("Entry outside the release folder: $n"); continue }
            $rel = $n.Substring($prefix.Length)
            if ($rel -match '(^|/)\.\.(/|$)' -or $rel.StartsWith('/') -or $rel -match '^[A-Za-z]:') { $problems.Add("Unsafe entry path: $n") }
            if (-not (Test-GlobList $release $rel)) { $problems.Add("Entry not in tests/static/release-files.txt: $rel") }
            if (-not (Test-GlobList $allowed $rel)) { $problems.Add("Entry not in tests/static/allowed-files.txt: $rel") }
        }
        $expected = @($selected | ForEach-Object { "$prefix$_" })
        foreach ($e in $expected) { if ($names -notcontains $e) { $problems.Add("Missing from zip: $e") } }
        foreach ($n in $names) { if ($expected -notcontains $n) { $problems.Add("Unexpected in zip: $n") } }
    } finally { $za.Dispose() }

    [IO.Compression.ZipFile]::ExtractToDirectory($zipPath, $extract)
    foreach ($f in $selected) {
        $copy = Join-Path $extract ("$rootName\" + $f.Replace('/', '\'))
        $src = Join-Path $repo $f.Replace('/', '\')
        if (-not (Test-Path -LiteralPath $copy)) { continue }
        if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash) { $problems.Add("Content differs from the repository: $f") }
    }

    # The privacy scan treats the release whitelist as its allow-list for the extracted tree.
    $scan = @(& $privacyScan -Root (Join-Path $extract $rootName) -AllowList $releaseList -PassThru)
    foreach ($s in $scan) { $problems.Add("[privacy:$($s.Check)] $($s.Path):$($s.Line) $($s.Detail)") }
} finally {
    if (Test-Path -LiteralPath $extract) { Remove-Item -LiteralPath $extract -Recurse -Force -ErrorAction SilentlyContinue }
}

# Checksum file must match the zip.
$sumLine = (Get-Content -LiteralPath $sumsPath -TotalCount 1)
if ($sumLine -ne "$hash  $rootName.zip") { $problems.Add('SHA256SUMS.txt does not match the zip.') }

if ($problems.Count -gt 0) {
    Write-Host "Release verification FAILED ($($problems.Count) problem(s)):" -ForegroundColor Red
    $problems | ForEach-Object { Write-Host "  - $_" }
    Remove-Item -LiteralPath $zipPath, $sumsPath -Force -ErrorAction SilentlyContinue
    exit 1
}

Write-Host "  [OK] $($selected.Count) file(s), exactly the whitelist, privacy scan clean" -ForegroundColor Green
Write-Host "  zip:    $zipPath ($([Math]::Round((Get-Item -LiteralPath $zipPath).Length / 1KB, 1)) KB)"
Write-Host "  sha256: $hash"
if ($env:GITHUB_OUTPUT) {
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "version=$Version" -Encoding ASCII
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "zip=$zipPath" -Encoding ASCII
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "sums=$sumsPath" -Encoding ASCII
}
exit 0
