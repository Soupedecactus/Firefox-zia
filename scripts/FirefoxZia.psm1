#Requires -Version 5.1
# Firefox-Zia shared helpers. ASCII only (Windows PowerShell 5.1 reads BOM-less files as ANSI).
Set-StrictMode -Version 3.0

$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:MinFirefoxMajor = 161
$script:MarkerName = '.firefox-zia-root'

function Write-ZiaStep([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }
function Write-ZiaOk([string]$Message) { Write-Host "  [OK] $Message" -ForegroundColor Green }
function Write-ZiaWarn([string]$Message) { Write-Host "  [!] $Message" -ForegroundColor Yellow }

function Get-ZiaRepoRoot { $script:RepoRoot }

function Get-ZiaLayout {
    [CmdletBinding()]
    param([string]$InstallRoot)
    if (-not $InstallRoot) { $InstallRoot = Join-Path $env:LOCALAPPDATA 'Firefox-Zia' }
    if ($InstallRoot -match '^(\\\\|//)') { throw "Install root must be a local drive path (no UNC or \\?\ paths): $InstallRoot" }
    # Resolve relative paths against PowerShell's current location, not the process directory.
    $InstallRoot = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InstallRoot))
    [pscustomobject]@{
        Root    = $InstallRoot
        App     = Join-Path $InstallRoot 'app'
        Profile = Join-Path $InstallRoot 'profile'
        Backups = Join-Path $InstallRoot 'backups'
        State   = Join-Path $InstallRoot 'install-state.json'
        Marker  = Join-Path $InstallRoot $script:MarkerName
    }
}

function Assert-ZiaSafeRoot {
    # Refuse to delete or overwrite anything outside a directory that this
    # project created (marker file) to protect existing Firefox data.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Layout, [switch]$AllowCreate)
    $root = $Layout.Root.TrimEnd('\')
    $forbidden = @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:USERPROFILE,
        $env:APPDATA, $env:LOCALAPPDATA, (Join-Path $env:APPDATA 'Mozilla'),
        (Join-Path $env:LOCALAPPDATA 'Mozilla')) | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') }
    if ($root.Length -lt 4 -or $forbidden -contains $root) { throw "Unsafe install root: $root" }
    foreach ($bad in @((Join-Path $env:APPDATA 'Mozilla'), (Join-Path $env:LOCALAPPDATA 'Mozilla'), $env:ProgramFiles)) {
        if ($bad -and $root.StartsWith($bad.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
            throw "Install root must not be inside $bad"
        }
    }
    if (Test-Path -LiteralPath $root) {
        if ((Get-Item -LiteralPath $root -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Install root $root is a junction or symbolic link. Choose a real folder."
        }
        $items = @(Get-ChildItem -LiteralPath $root -Force -ErrorAction SilentlyContinue)
        if ($items.Count -gt 0 -and -not (Test-Path -LiteralPath $Layout.Marker)) {
            throw "Install root $root exists, is not empty and was not created by Firefox-Zia. Choose another -InstallRoot."
        }
    } elseif (-not $AllowCreate) {
        throw "Firefox-Zia is not installed in $root"
    }
}

function Assert-ZiaNoReparsePoint {
    # robocopy /MIR and (on older Windows PowerShell 5.1 builds) Remove-Item -Recurse
    # follow junctions/symlinks and would delete the *target's* contents.
    # Refuse to touch a tree that contains any reparse point.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Path)
    foreach ($p in $Path) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        $item = Get-Item -LiteralPath $p -Force
        $links = @()
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { $links += $item.FullName }
        elseif ($item.PSIsContainer) {
            $links += @(Get-ChildItem -LiteralPath $p -Recurse -Force -ErrorAction Stop |
                Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint } |
                ForEach-Object { $_.FullName })
        }
        if ($links.Count) {
            throw "Refusing to modify $p because it contains links (junctions/symlinks): $($links -join ', '). Remove them first."
        }
    }
}

function Test-ZiaAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Read-ZiaIni([string]$Path) {
    $data = @{}
    $section = ''
    foreach ($line in Get-Content -LiteralPath $Path -ErrorAction Stop) {
        if ($line -match '^\s*\[(.+)\]\s*$') { $section = $Matches[1]; continue }
        if ($line -match '^\s*([^;#=][^=]*)=(.*)$') { $data["$section.$($Matches[1].Trim())"] = $Matches[2].Trim() }
    }
    $data
}

function Find-ZiaSystemFirefox {
    # Returns candidate official Firefox install directories (never modified).
    # Machine-wide locations first. HKCU is user-writable and is overwritten by
    # any copied Firefox that updates itself, so it is only a last resort.
    param([string]$ExcludeRoot)
    $dirs = New-Object System.Collections.Generic.List[string]
    foreach ($d in @((Join-Path $env:ProgramFiles 'Mozilla Firefox'), (Join-Path ${env:ProgramFiles(x86)} 'Mozilla Firefox'))) {
        if ($d) { $dirs.Add($d) }
    }
    foreach ($hive in 'HKLM:\SOFTWARE\Mozilla\Mozilla Firefox', 'HKLM:\SOFTWARE\WOW6432Node\Mozilla\Mozilla Firefox', 'HKCU:\SOFTWARE\Mozilla\Mozilla Firefox') {
        try {
            $current = (Get-ItemProperty -LiteralPath $hive -ErrorAction Stop).CurrentVersion
            if ($current) {
                $dir = (Get-ItemProperty -LiteralPath "$hive\$current\Main" -ErrorAction Stop).'Install Directory'
                if ($dir) { $dirs.Add($dir) }
            }
        } catch { Write-Verbose "Firefox registry key not available: $hive" }
    }
    $skip = if ($ExcludeRoot) { [IO.Path]::GetFullPath($ExcludeRoot).TrimEnd('\') + '\' } else { $null }
    $dirs | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'firefox.exe') } |
        Where-Object { -not $skip -or -not ([IO.Path]::GetFullPath($_).TrimEnd('\') + '\').StartsWith($skip, [StringComparison]::OrdinalIgnoreCase) } |
        Select-Object -Unique
}

function Get-ZiaFirefoxInfo {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Directory)
    $exe = Join-Path $Directory 'firefox.exe'
    $ini = Join-Path $Directory 'application.ini'
    if (-not (Test-Path -LiteralPath $exe) -or -not (Test-Path -LiteralPath $ini)) { throw "No Firefox found in $Directory" }
    $app = Read-ZiaIni $ini
    $sig = Get-AuthenticodeSignature -LiteralPath $exe
    $channel = ''
    $updIni = Join-Path $Directory 'update-settings.ini'
    if (Test-Path -LiteralPath $updIni) { $channel = (Read-ZiaIni $updIni)['Settings.ACCEPTED_MAR_CHANNEL_IDS'] }
    $major = 0
    [void][int]::TryParse((($app['App.Version']) -split '\.')[0], [ref]$major)
    [pscustomobject]@{
        Directory       = $Directory
        Exe             = $exe
        Vendor          = $app['App.Vendor']
        Name            = $app['App.Name']
        Version         = $app['App.Version']
        Major           = $major
        BuildID         = $app['App.BuildID']
        Channel         = $channel
        SignatureStatus = [string]$sig.Status
        Signer          = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '' }
    }
}

function Assert-ZiaOfficialFirefox {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Info)
    if ($Info.Vendor -ne 'Mozilla' -or $Info.Name -ne 'Firefox') { throw "Not a Mozilla Firefox build: $($Info.Directory)" }
    if ($Info.SignatureStatus -ne 'Valid' -or $Info.Signer -notmatch 'O=Mozilla Corporation') {
        throw "firefox.exe in $($Info.Directory) does not carry a valid Mozilla Corporation signature ($($Info.SignatureStatus))."
    }
    if ($Info.Major -lt $script:MinFirefoxMajor) { throw "Firefox $($Info.Version) is too old. Firefox $($script:MinFirefoxMajor) or newer is required." }
    # Every executable and library must be validly signed by Mozilla (or Microsoft for the VC++ runtime / D3D).
    # (-Include is ignored together with -LiteralPath in Windows PowerShell 5.1: filter by extension.)
    $bad = @(Get-ChildItem -LiteralPath $Info.Directory -Recurse -File -Force |
        Where-Object { $_.Extension -in '.exe', '.dll' -and $_.FullName -notmatch '\\(updated|tobedeleted)\\' } |
        Where-Object {
            $s = Get-AuthenticodeSignature -LiteralPath $_.FullName
            $s.Status -ne 'Valid' -or -not $s.SignerCertificate -or
                $s.SignerCertificate.Subject -notmatch 'O=(Mozilla|Microsoft) Corporation'
        } | ForEach-Object { $_.Name })
    if ($bad.Count) { throw "Unsigned or foreign binaries in $($Info.Directory): $($bad -join ', ')" }
    if ($Info.Channel -and $Info.Channel -notmatch 'release') { Write-ZiaWarn "Firefox channel is '$($Info.Channel)', only Release is tested." }
}

function Test-ZiaAppRunning {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$AppDir)
    $prefix = $AppDir.TrimEnd('\') + '\'
    @(Get-CimInstance Win32_Process -Filter "Name='firefox.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
}

function Get-ZiaPayload {
    # Whitelisted files shipped by this repository and where they go.
    $r = $script:RepoRoot
    @(
        [pscustomobject]@{ Source = "$r\firefox\firefox-zia.cfg"; Target = 'app'; Relative = 'firefox-zia.cfg' }
        [pscustomobject]@{ Source = "$r\firefox\defaults\pref\firefox-zia-autoconfig.js"; Target = 'app'; Relative = 'defaults\pref\firefox-zia-autoconfig.js' }
        [pscustomobject]@{ Source = "$r\firefox\zia-media\ZiaYouTubeDockChild.sys.mjs"; Target = 'app'; Relative = 'zia-media\ZiaYouTubeDockChild.sys.mjs' }
        [pscustomobject]@{ Source = "$r\profile\chrome\userChrome.css"; Target = 'profile'; Relative = 'chrome\userChrome.css' }
        [pscustomobject]@{ Source = "$r\profile\chrome\userContent.css"; Target = 'profile'; Relative = 'chrome\userContent.css' }
    )
}

function Get-ZiaUserJs {
    # Managed prefs + optional personal overrides (config\user-overrides.js, git-ignored).
    $base = Get-Content -LiteralPath "$script:RepoRoot\profile\user.js" -Raw
    $overrides = Join-Path $script:RepoRoot 'config\user-overrides.js'
    if (Test-Path -LiteralPath $overrides) {
        $base += "`n// ---- config\user-overrides.js ----`n" + (Get-Content -LiteralPath $overrides -Raw)
    }
    $base
}

function Write-ZiaTextFile([string]$Path, [string]$Text) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
}

function Get-ZiaHash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }

function New-ZiaBackup {
    # Local backup of the Firefox-Zia customization (and optionally its whole
    # profile). Backups stay on this computer and are never part of the repo.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only creates a new timestamped folder inside the Firefox-Zia install root; it never overwrites or deletes anything.')]
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Layout, [string]$Reason = 'manual', [switch]$IncludeProfileData)
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $dest = Join-Path $Layout.Backups "$stamp-$Reason"
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $copied = @()
    foreach ($p in Get-ZiaPayload) {
        $base = if ($p.Target -eq 'app') { $Layout.App } else { $Layout.Profile }
        $src = Join-Path $base $p.Relative
        if (Test-Path -LiteralPath $src) {
            $to = Join-Path $dest (Join-Path $p.Target $p.Relative)
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
            Copy-Item -LiteralPath $src -Destination $to -Force
            $copied += "$($p.Target)\$($p.Relative)"
        }
    }
    foreach ($rel in 'user.js', 'customKeys.json') {
        $src = Join-Path $Layout.Profile $rel
        if (Test-Path -LiteralPath $src) {
            New-Item -ItemType Directory -Force -Path (Join-Path $dest 'profile') | Out-Null
            Copy-Item -LiteralPath $src -Destination (Join-Path $dest "profile\$rel") -Force
            $copied += "profile\$rel"
        }
    }
    if ($IncludeProfileData -and (Test-Path -LiteralPath $Layout.Profile)) {
        if (Test-ZiaAppRunning -AppDir $Layout.App) { throw 'Close Firefox-Zia before backing up the full profile.' }
        Compress-Archive -Path (Join-Path $Layout.Profile '*') -DestinationPath (Join-Path $dest 'profile-full.zip') -CompressionLevel Optimal
        $copied += 'profile-full.zip'
    }
    $manifest = [ordered]@{ created = (Get-Date).ToString('o'); reason = $Reason; files = $copied }
    Write-ZiaTextFile (Join-Path $dest 'backup.json') ($manifest | ConvertTo-Json)
    $dest
}

function New-ZiaShortcut {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates the one .lnk file the caller asked for (install.ps1 passes -NoShortcut to skip it).')]
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)]$Layout)
    $shell = New-Object -ComObject WScript.Shell
    $lnk = $shell.CreateShortcut($Path)
    $lnk.TargetPath = Join-Path $Layout.App 'firefox.exe'
    $lnk.Arguments = '-profile "' + $Layout.Profile + '"'
    $lnk.WorkingDirectory = $Layout.App
    $lnk.IconLocation = (Join-Path $Layout.App 'firefox.exe') + ',0'
    $lnk.Description = 'Firefox-Zia (separate profile)'
    $lnk.Save()
}

function Get-ZiaShortcutPaths {
    @((Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Firefox Zia.lnk'),
      (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Firefox Zia.lnk'))
}

function Test-ZiaShortcutIsOurs {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)]$Layout)
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut($Path)
    $lnk.TargetPath -and $lnk.TargetPath.StartsWith($Layout.App.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Remove-ZiaWindowsIntegration {
    # A Firefox copy that ran/updated registers itself per user (Default apps
    # entry, ProgIDs, scheduled tasks). Remove only entries whose command points
    # inside this copy's app folder; the system Firefox entries are never touched.
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)]$Layout)
    $prefix = $Layout.App.TrimEnd('\') + '\'
    $ours = { param($text) $text -and ($text.Trim('"', ' ')).StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) }
    foreach ($t in @(Get-ScheduledTask -TaskPath '\Mozilla\' -ErrorAction SilentlyContinue)) {
        if (@($t.Actions | Where-Object { & $ours $_.Execute }).Count -and $PSCmdlet.ShouldProcess($t.TaskName, 'Unregister scheduled task')) {
            Unregister-ScheduledTask -TaskName $t.TaskName -TaskPath $t.TaskPath -Confirm:$false; Write-ZiaOk "Removed task $($t.TaskName)"
        }
    }
    $smi = 'HKCU:\Software\Clients\StartMenuInternet'
    foreach ($k in @(Get-ChildItem -LiteralPath $smi -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like 'Firefox-*' })) {
        $cmd = (Get-ItemProperty -LiteralPath "$($k.PSPath)\shell\open\command" -ErrorAction SilentlyContinue).'(default)'
        if (-not (& $ours $cmd)) { continue }
        $id = $k.PSChildName; $hash = $id.Substring('Firefox-'.Length)
        if (-not $PSCmdlet.ShouldProcess($id, 'Remove Windows browser registration')) { continue }
        Remove-ItemProperty -LiteralPath 'HKCU:\Software\RegisteredApplications' -Name $id -ErrorAction SilentlyContinue
        foreach ($prog in "FirefoxHTML-$hash", "FirefoxURL-$hash", "FirefoxPDF-$hash") {
            $p = "HKCU:\Software\Classes\$prog"
            $c = (Get-ItemProperty -LiteralPath "$p\shell\open\command" -ErrorAction SilentlyContinue).'(default)'
            if (& $ours $c) { Remove-Item -LiteralPath $p -Recurse -Force }
        }
        Remove-Item -LiteralPath $k.PSPath -Recurse -Force
        Write-ZiaOk "Removed Windows browser registration $id"
    }
    # Firefox's own per-install-path bookkeeping, written on every run of the copy.
    # Only values whose NAME starts with this copy's app folder are removed.
    $appNoSlash = $Layout.App.TrimEnd('\')
    $removed = 0
    foreach ($sub in 'Launcher', 'PreXULSkeletonUISettings', 'DllPrefetchExperiment', 'Default Browser Agent') {
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Software\Mozilla\Firefox\$sub", $true)
        if (-not $key) { continue }
        try {
            foreach ($n in @($key.GetValueNames() | Where-Object {
                        $_.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -or
                        $_.StartsWith($appNoSlash + '|', [StringComparison]::OrdinalIgnoreCase) })) {
                if ($PSCmdlet.ShouldProcess("HKCU\Software\Mozilla\Firefox\$sub : $n", 'Remove registry value')) { $key.DeleteValue($n); $removed++ }
            }
        } finally { $key.Close() }
    }
    if ($removed) { Write-ZiaOk "Removed $removed Firefox registry value(s) recorded for this copy" }
}

Export-ModuleMember -Function *-Zia*
