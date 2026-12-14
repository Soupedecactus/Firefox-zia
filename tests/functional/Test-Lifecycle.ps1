#Requires -Version 5.1
<#
.SYNOPSIS
  Firefox-Zia installer lifecycle tests: install idempotence, verify, update,
  backup, restore (latest / named / full profile), launch with URLs, running
  guards, shortcut create/remove, uninstall with and without -RemoveProfile.
.DESCRIPTION
  Works ONLY on a test install root (default name must start with
  "Firefox-Zia-QA"). It ends with that root uninstalled (-RemoveProfile).
  Only firefox.exe processes whose path is under <InstallRoot>\app are ever
  closed (CloseMainWindow). Fictitious sites are served by sites.py.
.PARAMETER InstallRoot
  Test install root, already installed once (scripts\install.ps1 -NoShortcut).
.PARAMETER OutDir
  Where results-lifecycle.json / .md and logs are written.
.PARAMETER SkipShortcutTest
  Skip the Start-menu shortcut create/remove test.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InstallRoot,
    [string]$OutDir = (Join-Path $PSScriptRoot 'out'),
    [string]$FirefoxSource,
    [switch]$SkipShortcutTest
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$scripts = Join-Path $repo 'scripts'
$InstallRoot = [IO.Path]::GetFullPath($InstallRoot)
if ((Split-Path -Leaf $InstallRoot) -notlike 'Firefox-Zia-QA*') { throw 'Refusing to run: the test root name must start with Firefox-Zia-QA.' }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Import-Module (Join-Path $scripts 'FirefoxZia.psm1') -Force
$L = Get-ZiaLayout -InstallRoot $InstallRoot
$results = New-Object System.Collections.Generic.List[object]
$log = Join-Path $OutDir 'lifecycle.log'

function Add-Result([string]$Id, [string]$Name, [bool]$Ok, $Evidence) {
    $s = if ($Ok) { 'PASS' } else { 'FAIL' }
    $ev = if ($Evidence -is [string]) { $Evidence } else { ($Evidence | ConvertTo-Json -Compress -Depth 4) }
    $results.Add([pscustomobject]@{ id = $Id; name = $Name; status = $s; evidence = $ev })
    Write-Host ("[{0}] {1} {2}: {3}" -f $s, $Id, $Name, $ev)
}
function Invoke-Zia([string]$Script, [string[]]$Arguments) {
    $all = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $scripts $Script)) + $Arguments
    # PS 5.1 wraps native stderr lines in ErrorRecords; with 'Stop' an expected
    # refusal message would abort the whole suite, so relax it for this call.
    $ErrorActionPreference = 'Continue'
    $out = & powershell.exe @all 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    Add-Content -LiteralPath $log -Value ("`n### {0} {1} (exit {2})`n{3}" -f $Script, ($Arguments -join ' '), $code, ($out -join "`n"))
    [pscustomobject]@{ Code = $code; Text = ($out -join "`n") }
}
function Get-OurFirefox {
    $prefix = $L.App.TrimEnd('\') + '\'
    @(Get-CimInstance Win32_Process -Filter "Name='firefox.exe'" | Where-Object {
            $_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) })
}
function Get-OurWindow {
    foreach ($p in Get-OurFirefox) { $g = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue; if ($g -and $g.MainWindowHandle -ne 0) { return $g } }
}
function Get-OtherBrowserPids {
    # Main (non-content) firefox.exe processes NOT under this test root: only their
    # PIDs are compared, nothing else is read and they are never touched.
    $prefix = $L.App.TrimEnd('\') + '\'
    @(Get-CimInstance Win32_Process -Filter "Name='firefox.exe'" | Where-Object {
            $_.ExecutablePath -and -not $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -and $_.CommandLine -notmatch '-contentproc' } |
        ForEach-Object ProcessId | Sort-Object)
}
function Wait-Until([scriptblock]$Test, [int]$Seconds = 30) {
    $end = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $end) { $r = & $Test; if ($r) { return $r }; Start-Sleep -Milliseconds 500 }
    $null
}
function Close-OurFirefox {
    # Only processes from THIS test root; graceful close first.
    foreach ($w in @(Get-OurFirefox | ForEach-Object { Get-Process -Id $_.ProcessId -ErrorAction SilentlyContinue } | Where-Object { $_.MainWindowHandle -ne 0 })) {
        try { [void]$w.CloseMainWindow() } catch { Write-Verbose "Process already exited: $($_.Exception.Message)" }
    }
    if (-not (Wait-Until { -not (Get-OurFirefox) } 30)) {
        Get-OurFirefox | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Start-Sleep 2
    }
}
function Get-Sha([string]$Path) { if (Test-Path -LiteralPath $Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash } else { '' } }
function Get-Backups { @(Get-ChildItem -LiteralPath $L.Backups -Directory -ErrorAction SilentlyContinue | Sort-Object Name) }

if (Get-OurFirefox) { throw "Firefox-Zia from $($L.App) is running. Close it first." }
if (-not (Test-Path -LiteralPath (Join-Path $L.App 'firefox.exe'))) { throw "Install $InstallRoot first (scripts\install.ps1 -InstallRoot ... -NoShortcut)." }
$srcArgs = @(); if ($FirefoxSource) { $srcArgs = @('-FirefoxSource', $FirefoxSource) }

# ---------------------------------------------------------------- server
$siteLog = Join-Path $OutDir 'sites.txt'
$server = Start-Process -FilePath python -ArgumentList @('-u', ('"' + (Join-Path $PSScriptRoot 'sites.py') + '"'), '--log-hits') -RedirectStandardOutput $siteLog -PassThru -WindowStyle Hidden
function Get-SiteHits([string]$Url) {
    # Requests the fictitious server received for that site (one port per site).
    $port = ([Uri]$Url).Port
    @(Get-Content -LiteralPath $siteLog -ErrorAction SilentlyContinue | Where-Object { $_ -like "HIT $port /*" })
}
try {
    $urls = Wait-Until { $l = @(Get-Content -LiteralPath $siteLog -ErrorAction SilentlyContinue | Where-Object { $_ -notlike 'HIT *' }); if ($l.Count -ge 7) { $l } } 20
    $site = @($urls | Select-Object -First 7 | ForEach-Object { $u, $t = $_ -split ' ', 2; [pscustomobject]@{ Url = $u; Title = $t } })

    # L1 install idempotence ---------------------------------------------------
    $exeTime = (Get-Item -LiteralPath (Join-Path $L.App 'firefox.exe')).LastWriteTimeUtc
    $profBefore = @(Get-ChildItem -LiteralPath $L.Profile -File | ForEach-Object Name)
    $nBack = (Get-Backups).Count
    $r = Invoke-Zia 'install.ps1' (@('-InstallRoot', $L.Root, '-NoShortcut') + $srcArgs)
    $profAfter = @(Get-ChildItem -LiteralPath $L.Profile -File | ForEach-Object Name)
    $missing = @($profBefore | Where-Object { $profAfter -notcontains $_ })
    $state = Get-Content -LiteralPath $L.State -Raw | ConvertFrom-Json
    $stateOk = ($state.files.'app\firefox-zia.cfg' -eq (Get-ZiaHash (Join-Path $repo 'firefox\firefox-zia.cfg')))
    Add-Result 'I2' 'Install run a second time: succeeds, keeps profile data, backs up first' (
        $r.Code -eq 0 -and $missing.Count -eq 0 -and (Get-Backups).Count -eq $nBack + 1 -and
        (Get-Backups)[-1].Name -like '*-pre-install' -and $stateOk -and
        (Get-Item -LiteralPath (Join-Path $L.App 'firefox.exe')).LastWriteTimeUtc -eq $exeTime -and
        $r.Text -match 'Keeping existing Firefox copy' -and $r.Text -match 'Existing keyboard shortcut customization kept') @{
        exit = $r.Code; profileFilesBefore = $profBefore.Count; missingAfter = $missing; newBackup = (Get-Backups)[-1].Name; stateHashMatchesRepo = $stateOk
    }

    # L2 verify detects tampering, update repairs ------------------------------
    $cfg = Join-Path $L.App 'firefox-zia.cfg'
    Add-Content -LiteralPath $cfg -Value '// tampered by QA'
    $v1 = Invoke-Zia 'verify.ps1' @('-InstallRoot', $L.Root)
    $u = Invoke-Zia 'update.ps1' @('-InstallRoot', $L.Root)
    $v2 = Invoke-Zia 'verify.ps1' @('-InstallRoot', $L.Root)
    Add-Result 'U1' 'verify.ps1 detects a modified payload; update.ps1 restores it' (
        $v1.Code -ne 0 -and $v1.Text -match '\[X\] app\\firefox-zia.cfg' -and $u.Code -eq 0 -and $v2.Code -eq 0 -and
        (Get-ZiaHash $cfg) -eq (Get-ZiaHash (Join-Path $repo 'firefox\firefox-zia.cfg'))) @{ verifyTampered = $v1.Code; update = $u.Code; verifyAfter = $v2.Code }

    # L3 backup ----------------------------------------------------------------
    $b = Invoke-Zia 'backup.ps1' @('-InstallRoot', $L.Root)
    $manual = (Get-Backups | Where-Object Name -like '*-manual')[-1]
    $manifest = Get-Content -LiteralPath (Join-Path $manual.FullName 'backup.json') -Raw | ConvertFrom-Json
    Add-Result 'BK1' 'backup.ps1 saves the 5 payload files + user.js + customKeys.json' ($b.Code -eq 0 -and @($manifest.files).Count -eq 7) @{
        exit = $b.Code; backup = $manual.Name; files = $manifest.files }

    # L4 restore latest ---------------------------------------------------------
    $uc = Join-Path $L.Profile 'chrome\userChrome.css'
    $good = Get-Sha $uc
    Start-Sleep 1
    Add-Content -LiteralPath $uc -Value '/* broken by QA */'
    $rl = Invoke-Zia 'restore.ps1' @('-InstallRoot', $L.Root)
    Add-Result 'RS1' 'restore.ps1 (latest backup) restores the customization' ($rl.Code -eq 0 -and (Get-Sha $uc) -eq $good -and $rl.Text -match [regex]::Escape($manual.Name)) @{
        exit = $rl.Code; restored = ((Get-Sha $uc) -eq $good); chosen = ([regex]::Match($rl.Text, 'Restored backup ([\w-]+)').Groups[1].Value) }

    # L5 restore by name + list -------------------------------------------------
    Start-Sleep 1
    Add-Content -LiteralPath $uc -Value '/* broken again */'
    $list = Invoke-Zia 'restore.ps1' @('-InstallRoot', $L.Root, '-List')
    $rn = Invoke-Zia 'restore.ps1' @('-InstallRoot', $L.Root, '-Backup', $manual.Name)
    Add-Result 'RS2' 'restore.ps1 -List lists backups; -Backup <name> restores that backup' (
        $list.Code -eq 0 -and $list.Text -match [regex]::Escape($manual.Name) -and $rn.Code -eq 0 -and (Get-Sha $uc) -eq $good) @{
        listed = @($list.Text -split "`n").Count; exit = $rn.Code; restored = ((Get-Sha $uc) -eq $good) }
    $outside = Invoke-Zia 'restore.ps1' @('-InstallRoot', $L.Root, '-Backup', $env:TEMP)
    Add-Result 'RS3' 'restore.ps1 refuses a folder outside the backups folder' ($outside.Code -ne 0) @{ exit = $outside.Code; message = ($outside.Text -split "`n" | Select-String 'only be restored' | Select-Object -First 1 | ForEach-Object { "$_".Trim() }) }

    # L6 full-profile backup/restore -------------------------------------------
    $bf = Invoke-Zia 'backup.ps1' @('-InstallRoot', $L.Root, '-IncludeProfileData')
    $full = (Get-Backups | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'profile-full.zip') })[-1]
    $marker = Join-Path $L.Profile 'qa-after-backup.txt'
    Set-Content -LiteralPath $marker -Value 'created after the full backup'
    $rf = Invoke-Zia 'restore.ps1' @('-InstallRoot', $L.Root, '-Backup', $full.Name, '-IncludeProfileData')
    Add-Result 'RS4' 'Full profile backup (-IncludeProfileData) and restore' (
        $bf.Code -eq 0 -and $full -and $rf.Code -eq 0 -and -not (Test-Path -LiteralPath $marker) -and (Test-Path -LiteralPath (Join-Path $L.Profile 'prefs.js'))) @{
        backup = $full.Name; zipMB = [math]::Round((Get-Item (Join-Path $full.FullName 'profile-full.zip')).Length / 1MB, 1); restoreExit = $rf.Code
        fileCreatedAfterBackupGone = -not (Test-Path -LiteralPath $marker) }

    # L7 launch with URLs + running guards -------------------------------------
    $othersBefore = Get-OtherBrowserPids
    $l1 = Invoke-Zia 'launch.ps1' @('-InstallRoot', $L.Root, $site[0].Url)
    $w = Wait-Until { $g = Get-OurWindow; if ($g -and $g.MainWindowTitle -like "*$($site[0].Title)*") { $g } } 40
    $title1 = if ($w) { $w.MainWindowTitle } else { (Get-OurWindow).MainWindowTitle }
    Start-Sleep 2
    $hitsBefore = (Get-SiteHits $site[1].Url).Count
    $l2 = Invoke-Zia 'launch.ps1' @('-InstallRoot', $L.Root, $site[1].Url)
    # Delivery is proven by the request reaching that site's port. The window title
    # is only extra evidence: a first-run dialog (e.g. Mozilla's Terms of Use
    # welcome, shown when the profile has never accepted it) can keep the new tab
    # in the background.
    $hit2 = Wait-Until { (Get-SiteHits $site[1].Url).Count -gt $hitsBefore } 30
    $w2 = Wait-Until { $g = Get-OurWindow; if ($g -and $g.MainWindowTitle -like "*$($site[1].Title)*") { $g } } 10
    $mains = @(Get-OurFirefox | Where-Object { $_.CommandLine -notmatch '-contentproc' })
    $othersAfter = Get-OtherBrowserPids
    Add-Result 'LN1' 'launch.ps1 <url> opens the link in Firefox-Zia; a second link goes to the same running instance' (
        $l1.Code -eq 0 -and $w -and $l2.Code -eq 0 -and $hit2 -and (($othersBefore -join ',') -eq ($othersAfter -join ',')) -and @(Get-OurFirefox | ForEach-Object { Get-Process -Id $_.ProcessId -EA 0 } | Where-Object { $_.MainWindowHandle -ne 0 }).Count -eq 1) @{
        firstTitle = $title1; secondUrlRequested = [bool]$hit2; secondTitle = $(if ($w2) { $w2.MainWindowTitle } else { (Get-OurWindow).MainWindowTitle }); secondTabSelected = [bool]$w2; browserProcesses = $mains.Count
        otherFirefoxMainProcessesUnchanged = (($othersBefore -join ',') -eq ($othersAfter -join ',')); otherFirefoxMainProcesses = $othersBefore.Count
        exe = $(if ($w) { $w.Path }) }
    $win = Get-OurWindow
    if ($win) { & (Join-Path $repo 'tests\tools\Capture-Window.ps1') -ProcessId $win.Id -OutFile (Join-Path $OutDir 'launch-url.png') | Out-Null }
    $gi = Invoke-Zia 'install.ps1' @('-InstallRoot', $L.Root, '-NoShortcut')
    $gu = Invoke-Zia 'uninstall.ps1' @('-InstallRoot', $L.Root)
    $gr = Invoke-Zia 'restore.ps1' @('-InstallRoot', $L.Root)
    $gb = Invoke-Zia 'backup.ps1' @('-InstallRoot', $L.Root, '-IncludeProfileData')
    Add-Result 'G1' 'install / uninstall / restore / full backup refuse while Firefox-Zia is running' (
        $gi.Code -ne 0 -and $gu.Code -ne 0 -and $gr.Code -ne 0 -and $gb.Code -ne 0 -and (Test-Path -LiteralPath (Join-Path $L.App 'firefox.exe'))) @{
        install = $gi.Code; uninstall = $gu.Code; restore = $gr.Code; fullBackup = $gb.Code }
    Close-OurFirefox
    Add-Result 'G2' 'Test instance closed gracefully (only processes under the test root)' (-not (Get-OurFirefox)) @{ remaining = @(Get-OurFirefox).Count }

    # L8 shortcuts ---------------------------------------------------------------
    if (-not $SkipShortcutTest) {
        $lnk = (Get-ZiaShortcutPaths)[0]
        if (Test-Path -LiteralPath $lnk) { Add-Result 'SC1' 'Shortcut test' $false "Skipped: $lnk already exists" }
        else {
            # a) a decoy shortcut with the same name must NOT be replaced
            $sh = New-Object -ComObject WScript.Shell
            $d = $sh.CreateShortcut($lnk); $d.TargetPath = Join-Path $env:SystemRoot 'notepad.exe'; $d.Save()
            $before = Get-Sha $lnk
            $i1 = Invoke-Zia 'install.ps1' @('-InstallRoot', $L.Root)
            $kept = (Get-Sha $lnk) -eq $before -and $sh.CreateShortcut($lnk).TargetPath -like '*notepad.exe'
            $u1 = Invoke-Zia 'uninstall.ps1' @('-InstallRoot', $L.Root, '-NoBackup')
            $stillThere = Test-Path -LiteralPath $lnk
            Remove-Item -LiteralPath $lnk -Force
            Add-Result 'SC1' 'An existing "Firefox Zia" shortcut pointing elsewhere is neither replaced by install nor removed by uninstall' (
                $i1.Code -eq 0 -and $u1.Code -eq 0 -and $kept -and $i1.Text -match 'Kept existing shortcut' -and $stillThere) @{ install = $i1.Code; uninstall = $u1.Code; decoyKept = $kept; decoyAfterUninstall = $stillThere }
            # b) create + remove our own shortcut
            $i2 = Invoke-Zia 'install.ps1' @('-InstallRoot', $L.Root)
            $t = if (Test-Path -LiteralPath $lnk) { $sh.CreateShortcut($lnk) }
            $created = $t -and $t.TargetPath -eq (Join-Path $L.App 'firefox.exe') -and $t.Arguments -eq ('-profile "' + $L.Profile + '"')
            $u2 = Invoke-Zia 'uninstall.ps1' @('-InstallRoot', $L.Root, '-NoBackup')
            Add-Result 'SC2' 'install creates the Start-menu shortcut to the copy + its profile; uninstall removes it' (
                $i2.Code -eq 0 -and $created -and $u2.Code -eq 0 -and -not (Test-Path -LiteralPath $lnk)) @{
                target = $(if ($t) { $t.TargetPath }); arguments = $(if ($t) { $t.Arguments }); removed = -not (Test-Path -LiteralPath $lnk) }
            $i3 = Invoke-Zia 'install.ps1' (@('-InstallRoot', $L.Root, '-NoShortcut') + $srcArgs)
            if ($i3.Code) { throw 'Reinstall after shortcut test failed' }
        }
    }

    # L9 uninstall keeping the profile -----------------------------------------
    $sess = Test-Path -LiteralPath (Join-Path $L.Profile 'sessionstore.jsonlz4')
    $un = Invoke-Zia 'uninstall.ps1' @('-InstallRoot', $L.Root)
    $vf = Invoke-Zia 'verify.ps1' @('-InstallRoot', $L.Root)
    Add-Result 'UN1' 'uninstall.ps1 (default) removes the Firefox copy, keeps profile and backups' (
        $un.Code -eq 0 -and -not (Test-Path -LiteralPath $L.App) -and (Test-Path -LiteralPath (Join-Path $L.Profile 'prefs.js')) -and
        (Test-Path -LiteralPath $L.Backups) -and -not (Test-Path -LiteralPath $L.State) -and $vf.Code -ne 0) @{
        exit = $un.Code; appRemoved = -not (Test-Path -LiteralPath $L.App); profileKept = (Test-Path -LiteralPath $L.Profile); sessionKept = $sess; verifyAfter = $vf.Code }
    $ri = Invoke-Zia 'install.ps1' (@('-InstallRoot', $L.Root, '-NoShortcut') + $srcArgs)
    Add-Result 'UN2' 'Reinstall reuses the kept profile' ($ri.Code -eq 0 -and (Test-Path -LiteralPath (Join-Path $L.Profile 'prefs.js'))) @{ exit = $ri.Code }

    # L10 unsafe roots ------------------------------------------------------------
    $foreign = Join-Path (Split-Path -Parent $L.Root) 'Firefox-Zia-QA-foreign'
    New-Item -ItemType Directory -Force -Path $foreign | Out-Null
    Set-Content -LiteralPath (Join-Path $foreign 'someone-else.txt') -Value 'not ours'
    $f1 = Invoke-Zia 'install.ps1' @('-InstallRoot', $foreign, '-NoShortcut')
    $f2 = Invoke-Zia 'uninstall.ps1' @('-InstallRoot', $foreign, '-RemoveProfile')
    $f3 = Invoke-Zia 'install.ps1' @('-InstallRoot', $env:LOCALAPPDATA, '-NoShortcut')
    $intact = Test-Path -LiteralPath (Join-Path $foreign 'someone-else.txt')
    Remove-Item -LiteralPath $foreign -Recurse -Force
    Add-Result 'SF1' 'Installer refuses non-empty foreign folders and %LOCALAPPDATA% itself' ($f1.Code -ne 0 -and $f2.Code -ne 0 -and $f3.Code -ne 0 -and $intact) @{
        installForeign = $f1.Code; uninstallForeign = $f2.Code; installLocalAppData = $f3.Code; foreignFileIntact = $intact }

    # L11 uninstall with -RemoveProfile ----------------------------------------
    $ur = Invoke-Zia 'uninstall.ps1' @('-InstallRoot', $L.Root, '-RemoveProfile')
    $last = (Get-Backups | Where-Object Name -like '*-pre-uninstall')[-1]
    $left = @(Get-ChildItem -LiteralPath $L.Root -Force | ForEach-Object Name)
    Add-Result 'UN3' 'uninstall.ps1 -RemoveProfile removes copy and profile after a full backup' (
        $ur.Code -eq 0 -and -not (Test-Path -LiteralPath $L.App) -and -not (Test-Path -LiteralPath $L.Profile) -and
        (Test-Path -LiteralPath (Join-Path $last.FullName 'profile-full.zip'))) @{ exit = $ur.Code; leftInRoot = $left; backupWithProfile = $last.Name }
} finally {
    Close-OurFirefox
    if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
    $results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $OutDir 'results-lifecycle.json') -Encoding UTF8
    $md = @('| ID | Test | Result | Evidence |', '|---|---|---|---|') + ($results | ForEach-Object { "| $($_.id) | $($_.name) | $($_.status) | $(($_.evidence -replace '\|','\|'))  |" })
    $md | Set-Content -LiteralPath (Join-Path $OutDir 'results-lifecycle.md') -Encoding UTF8
}
$failed = @($results | Where-Object status -eq 'FAIL').Count
Write-Host "$($results.Count) lifecycle checks, $failed failed."
if ($failed) { exit 1 }
