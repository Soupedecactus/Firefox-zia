#Requires -Version 5.1
<#
.SYNOPSIS
  Privacy and hygiene scan for the repository. Exit code 1 when anything is found.
.DESCRIPTION
  Scans every file Git tracks (plus untracked files that are not ignored; or every
  file under -Root when it is not a Git checkout) for:
    * files whose path is not in tests/static/allowed-files.txt
    * forbidden file types (.sqlite .db .jsonlz4 .xpi .exe .dll .zip ...)
    * files larger than 1 MB
    * PNG images carrying metadata chunks (tEXt, iTXt, zTXt, eXIf, tIME)
    * Windows/macOS/Linux user-profile absolute paths
    * the maintainers' personal identifiers (kept below in split form so this
      file does not contain them)
    * e-mail addresses other than noreply/example.com ones (and the few public
      organisation addresses listed in allowed-emails.txt)
    * IPv4 addresses other than 127.0.0.1 and 0.0.0.0
  No exceptions are made for individual files. Placeholders are fine in
  documentation: C:\Users\<you> (or %USERPROFILE%), you@example.com, 127.0.0.1.
.PARAMETER Root
  Directory to scan. Default: the repository root.
.PARAMETER AllowList
  Allow-list file. Default: allowed-files.txt next to this script.
.PARAMETER PassThru
  Return the findings as objects instead of exiting with code 1.
#>
[CmdletBinding()]
param(
    [string]$Root,
    [string]$AllowList,
    [switch]$PassThru
)
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }
$Root = [IO.Path]::GetFullPath($Root).TrimEnd('\')
if (-not $AllowList) { $AllowList = Join-Path $PSScriptRoot 'allowed-files.txt' }
$MaxBytes = 1MB
$EmailAllowList = Join-Path $PSScriptRoot 'allowed-emails.txt'
$allowedEmails = @()
if (Test-Path -LiteralPath $EmailAllowList) {
    $allowedEmails = @(Get-Content -LiteralPath $EmailAllowList | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ -and -not $_.StartsWith('#') })
}

$findings = New-Object System.Collections.Generic.List[object]
function Add-Finding([string]$Check, [string]$Path, [string]$Detail, [int]$Line = 0) {
    $findings.Add([pscustomobject]@{ Check = $Check; Path = $Path; Line = $Line; Detail = $Detail })
}

# --- Glob -> regex -----------------------------------------------------------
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

# --- File list ---------------------------------------------------------------
$files = @()
$git = Get-Command git -ErrorAction SilentlyContinue
if ((Test-Path -LiteralPath (Join-Path $Root '.git')) -and $git) {
    $files = @(& git -C $Root -c core.quotepath=false ls-files --cached --others --exclude-standard)
    if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed.' }
} else {
    $prefix = $Root + '\'
    $files = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force |
        Where-Object { $_.FullName -notlike '*\.git\*' } |
        ForEach-Object { $_.FullName.Substring($prefix.Length).Replace('\', '/') })
}
$files = @($files | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $Root $_) -PathType Leaf) } | Sort-Object -Unique)

# --- 1. Allow-list -----------------------------------------------------------
# A line starting with "!" excludes matching paths (used by the release whitelist).
if (-not (Test-Path -LiteralPath $AllowList)) { throw "Allow-list not found: $AllowList" }
$allowLines = @(Get-Content -LiteralPath $AllowList | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
$allow = @($allowLines | Where-Object { -not $_.StartsWith('!') } | ForEach-Object { New-Object regex (ConvertTo-GlobRegex $_) })
$deny = @($allowLines | Where-Object { $_.StartsWith('!') } | ForEach-Object { New-Object regex (ConvertTo-GlobRegex $_.Substring(1)) })
foreach ($f in $files) {
    $ok = $false
    foreach ($re in $allow) { if ($re.IsMatch($f)) { $ok = $true; break } }
    foreach ($re in $deny) { if ($re.IsMatch($f)) { $ok = $false; break } }
    if (-not $ok) { Add-Finding 'not-in-allow-list' $f 'Path is not matched by the allow-list (tests/static/allowed-files.txt)' }
}
# --- 2. Content patterns -----------------------------------------------------
# Personal identifiers, split so that this file does not contain them verbatim.
$personal = @(('t8' + '120'), ('l64' + 'dzg80'), ('soupe' + 'decactus'))
$personalRe = New-Object regex (($personal | ForEach-Object { [regex]::Escape($_) }) -join '|'), 'IgnoreCase'

$winPathRe = New-Object regex '(?i)(?<![A-Za-z0-9])[A-Za-z]:[\\/]{1,4}(?:Users|Documents and Settings)[\\/]{1,4}([^\\/\s"''<>|*?:%$`{}()]+)'
$posixPathRe = New-Object regex '(?<![\w.:/-])/(?:Users|home)/([A-Za-z0-9._-]+)'
$placeholderNames = @('public', 'default', 'default user', 'all users', 'user', 'username', 'you', 'yourname', 'name', 'example')

$emailRe = New-Object regex '[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}'
$fileExtLike = @('png', 'svg', 'jpg', 'jpeg', 'gif', 'webp', 'ico', 'css', 'js', 'mjs', 'json', 'cfg', 'md', 'txt', 'zip')

$octet = '(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)'
$ipRe = New-Object regex ('(?<![\d.])' + $octet + '(?:\.' + $octet + '){3}(?![\d]|\.\d)')
$ipAllowed = @('127.0.0.1', '0.0.0.0')

$binaryExt = @('.png', '.ico', '.jpg', '.jpeg', '.gif', '.webp', '.woff', '.woff2', '.ttf', '.otf')
$forbiddenExt = @('.sqlite', '.sqlite-wal', '.sqlite-shm', '.db', '.jsonlz4', '.xpi', '.exe', '.dll', '.zip', '.msi', '.lnk',
    '.pem', '.pfx', '.p12', '.7z', '.rar', '.dmp', '.mozlz4')
$pngBadChunks = @('tEXt', 'iTXt', 'zTXt', 'eXIf', 'tIME')

foreach ($f in $files) {
    $full = Join-Path $Root ($f.Replace('/', '\'))
    $ext = [IO.Path]::GetExtension($f).ToLowerInvariant()

    if ($forbiddenExt -contains $ext) { Add-Finding 'forbidden-file-type' $f "Files of type $ext must not be committed" }
    $len = (Get-Item -LiteralPath $full -Force).Length
    if ($len -gt $MaxBytes) { Add-Finding 'file-too-large' $f ("{0:N0} bytes (limit {1:N0})" -f $len, $MaxBytes) }
    if ($len -gt 50MB) { continue }

    $bytes = [IO.File]::ReadAllBytes($full)

    # PNG metadata
    $isPng = ($ext -eq '.png') -or ($bytes.Length -ge 8 -and $bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47)
    if ($isPng) {
        $sig = @(0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
        $valid = $bytes.Length -ge 8
        for ($k = 0; $valid -and $k -lt 8; $k++) { if ($bytes[$k] -ne $sig[$k]) { $valid = $false } }
        if (-not $valid) { Add-Finding 'png-invalid' $f 'Not a valid PNG file'; continue }
        $pos = 8
        while ($pos + 8 -le $bytes.Length) {
            $clen = ([int64]$bytes[$pos] * 16777216) + ($bytes[$pos + 1] * 65536) + ($bytes[$pos + 2] * 256) + $bytes[$pos + 3]
            $type = [Text.Encoding]::ASCII.GetString($bytes, $pos + 4, 4)
            if ($pngBadChunks -contains $type) { Add-Finding 'png-metadata' $f "PNG contains a '$type' metadata chunk (strip it, e.g. re-save with a tool that drops metadata)" }
            if ($type -eq 'IEND') { break }
            $pos += 12 + $clen
        }
        continue
    }
    if ($binaryExt -contains $ext) { continue }

    # Skip anything that looks binary (NUL byte near the start).
    $probe = [Math]::Min($bytes.Length, 8000)
    $isBinary = $false
    for ($k = 0; $k -lt $probe; $k++) { if ($bytes[$k] -eq 0) { $isBinary = $true; break } }
    if ($isBinary) { continue }

    $text = [Text.Encoding]::UTF8.GetString($bytes)
    $lineNo = 0
    foreach ($line in ($text -split "`n")) {
        $lineNo++
        if ($line.Length -eq 0) { continue }

        if ($personalRe.IsMatch($line)) { Add-Finding 'personal-identifier' $f 'Contains a maintainer identifier' $lineNo }

        foreach ($m in $winPathRe.Matches($line)) {
            if ($placeholderNames -notcontains $m.Groups[1].Value.ToLowerInvariant()) {
                Add-Finding 'user-profile-path' $f ("Windows user-profile path: " + $m.Value) $lineNo
            }
        }
        foreach ($m in $posixPathRe.Matches($line)) {
            if ($placeholderNames -notcontains $m.Groups[1].Value.ToLowerInvariant()) {
                Add-Finding 'user-profile-path' $f ("User-profile path: " + $m.Value) $lineNo
            }
        }

        if ($line.IndexOf('@') -ge 0) {
            foreach ($m in $emailRe.Matches($line)) {
                $parts = $m.Value.Split('@')
                $local = $parts[0].ToLowerInvariant()
                $domain = $parts[1].ToLowerInvariant()
                $tld = $domain.Substring($domain.LastIndexOf('.') + 1)
                $okEmail = ($local -match '^(noreply|no-reply)$') -or ($domain -match '(^|\.)noreply\.github\.com$') -or
                    ($domain -in @('example.com', 'example.org', 'example.net')) -or
                    ($local -eq 'git' -and $domain -eq 'github.com') -or
                    ($fileExtLike -contains $tld) -or ($allowedEmails -contains $m.Value.ToLowerInvariant())
                if (-not $okEmail) { Add-Finding 'email-address' $f ("E-mail address: " + $m.Value) $lineNo }
            }
        }

        if ($line -match '\d\.\d+\.\d+\.\d') {
            foreach ($m in $ipRe.Matches($line)) {
                if ($ipAllowed -notcontains $m.Value) { Add-Finding 'ipv4-address' $f ("IPv4 address: " + $m.Value) $lineNo }
            }
        }
    }
}

# --- Report ------------------------------------------------------------------
if ($PassThru) { return $findings.ToArray() }
if ($findings.Count -gt 0) {
    Write-Host "Privacy scan FAILED: $($findings.Count) finding(s) in $($files.Count) file(s)" -ForegroundColor Red
    $findings | ForEach-Object {
        $where = if ($_.Line) { "$($_.Path):$($_.Line)" } else { $_.Path }
        Write-Host ("  [{0}] {1} - {2}" -f $_.Check, $where, $_.Detail)
    }
    if ($env:GITHUB_ACTIONS) {
        $findings | ForEach-Object { Write-Host "::error file=$($_.Path),line=$([Math]::Max($_.Line,1))::[$($_.Check)] $($_.Detail)" }
    }
    exit 1
}
Write-Host "Privacy scan passed: $($files.Count) file(s) checked." -ForegroundColor Green
exit 0
