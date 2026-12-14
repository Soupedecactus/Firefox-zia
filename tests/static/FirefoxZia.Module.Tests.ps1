#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Unit tests for scripts/FirefoxZia.psm1. They never touch a real Firefox or profile:
# every folder used here lives under a throw-away temp directory.

BeforeDiscovery {
    # Roots that Assert-ZiaSafeRoot must always refuse (evaluated at discovery time).
    $script:DangerousRoots = @(
        @{ Name = 'SystemRoot'; Path = $env:SystemRoot }
        @{ Name = 'drive root'; Path = ($env:SystemDrive + '\') }
        @{ Name = 'ProgramFiles'; Path = $env:ProgramFiles }
        @{ Name = 'inside ProgramFiles'; Path = (Join-Path $env:ProgramFiles 'Firefox-Zia') }
        @{ Name = 'USERPROFILE'; Path = $env:USERPROFILE }
        @{ Name = 'APPDATA'; Path = $env:APPDATA }
        @{ Name = 'LOCALAPPDATA'; Path = $env:LOCALAPPDATA }
        @{ Name = 'APPDATA\Mozilla'; Path = (Join-Path $env:APPDATA 'Mozilla') }
        @{ Name = 'inside APPDATA\Mozilla (profiles)'; Path = (Join-Path $env:APPDATA 'Mozilla\Firefox\Profiles\x') }
        @{ Name = 'LOCALAPPDATA\Mozilla'; Path = (Join-Path $env:LOCALAPPDATA 'Mozilla') }
        @{ Name = 'inside LOCALAPPDATA\Mozilla'; Path = (Join-Path $env:LOCALAPPDATA 'Mozilla\Firefox') }
    ) | Where-Object { $_.Path }
}

BeforeAll {
    $script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    Import-Module (Join-Path $script:RepoRoot 'scripts\FirefoxZia.psm1') -Force
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('zia-pester-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:Tmp | Out-Null
}

AfterAll {
    if ($script:Tmp -and (Test-Path -LiteralPath $script:Tmp)) { Remove-Item -LiteralPath $script:Tmp -Recurse -Force }
    Remove-Module FirefoxZia -ErrorAction SilentlyContinue
}

Describe 'Get-ZiaLayout' {
    It 'defaults to %LOCALAPPDATA%\Firefox-Zia' {
        $l = Get-ZiaLayout
        $l.Root | Should -Be (Join-Path $env:LOCALAPPDATA 'Firefox-Zia')
    }

    It 'derives every path from the install root' {
        $root = Join-Path $script:Tmp 'layout'
        $l = Get-ZiaLayout -InstallRoot $root
        $l.Root | Should -Be $root
        $l.App | Should -Be (Join-Path $root 'app')
        $l.Profile | Should -Be (Join-Path $root 'profile')
        $l.Backups | Should -Be (Join-Path $root 'backups')
        $l.State | Should -Be (Join-Path $root 'install-state.json')
        $l.Marker | Should -Be (Join-Path $root '.firefox-zia-root')
    }

    It 'normalises relative paths and ".." segments' {
        $l = Get-ZiaLayout -InstallRoot (Join-Path $script:Tmp 'a\..\b')
        $l.Root | Should -Be (Join-Path $script:Tmp 'b')
    }
}

Describe 'Assert-ZiaSafeRoot' {
    It 'refuses <Name>' -ForEach $script:DangerousRoots {
        $layout = Get-ZiaLayout -InstallRoot $Path
        { Assert-ZiaSafeRoot -Layout $layout -AllowCreate } | Should -Throw
    }

    It 'refuses a non-empty folder that Firefox-Zia did not create' {
        $foreign = Join-Path $script:Tmp 'foreign'
        New-Item -ItemType Directory -Path $foreign | Out-Null
        Set-Content -LiteralPath (Join-Path $foreign 'important.txt') -Value 'do not delete'
        { Assert-ZiaSafeRoot -Layout (Get-ZiaLayout -InstallRoot $foreign) -AllowCreate } | Should -Throw '*not empty*'
        Test-Path -LiteralPath (Join-Path $foreign 'important.txt') | Should -BeTrue
    }

    It 'accepts a folder that carries the Firefox-Zia marker' {
        $mine = Join-Path $script:Tmp 'mine'
        New-Item -ItemType Directory -Path $mine | Out-Null
        Set-Content -LiteralPath (Join-Path $mine '.firefox-zia-root') -Value 'x'
        Set-Content -LiteralPath (Join-Path $mine 'anything.txt') -Value 'x'
        { Assert-ZiaSafeRoot -Layout (Get-ZiaLayout -InstallRoot $mine) } | Should -Not -Throw
    }

    It 'accepts an empty existing folder' {
        $empty = Join-Path $script:Tmp 'empty'
        New-Item -ItemType Directory -Path $empty | Out-Null
        { Assert-ZiaSafeRoot -Layout (Get-ZiaLayout -InstallRoot $empty) -AllowCreate } | Should -Not -Throw
    }

    It 'accepts a new folder only with -AllowCreate' {
        $layout = Get-ZiaLayout -InstallRoot (Join-Path $script:Tmp 'does-not-exist-yet')
        { Assert-ZiaSafeRoot -Layout $layout -AllowCreate } | Should -Not -Throw
        { Assert-ZiaSafeRoot -Layout $layout } | Should -Throw '*not installed*'
    }
}

Describe 'Read-ZiaIni' {
    BeforeAll {
        $script:IniPath = Join-Path $script:Tmp 'sample.ini'
        $lines = @(
            '; a comment'
            '# another comment'
            'Loose=before any section'
            '[App]'
            'Vendor=Mozilla'
            'Name = Firefox'
            'Version=161.0.1'
            ''
            '[Settings]'
            'ACCEPTED_MAR_CHANNEL_IDS=firefox-mozilla-release'
            'Equation=a=b'
        )
        Set-Content -LiteralPath $script:IniPath -Value $lines -Encoding ASCII
        $script:Ini = Read-ZiaIni $script:IniPath
    }

    It 'reads keys as Section.Key' {
        $script:Ini['App.Vendor'] | Should -Be 'Mozilla'
        $script:Ini['App.Version'] | Should -Be '161.0.1'
        $script:Ini['Settings.ACCEPTED_MAR_CHANNEL_IDS'] | Should -Be 'firefox-mozilla-release'
    }

    It 'trims whitespace around keys and values' {
        $script:Ini['App.Name'] | Should -Be 'Firefox'
    }

    It 'ignores comment lines' {
        ($script:Ini.Keys | Where-Object { $_ -match 'comment' }) | Should -BeNullOrEmpty
    }

    It 'keeps everything after the first "=" as the value' {
        $script:Ini['Settings.Equation'] | Should -Be 'a=b'
    }

    It 'files keys that precede any section under an empty section name' {
        $script:Ini['.Loose'] | Should -Be 'before any section'
    }

    It 'throws for a missing file' {
        { Read-ZiaIni (Join-Path $script:Tmp 'missing.ini') } | Should -Throw
    }
}

Describe 'Get-ZiaPayload' {
    BeforeAll { $script:Payload = @(Get-ZiaPayload) }

    It 'lists the five customization files' {
        $script:Payload.Count | Should -Be 5
        ($script:Payload | ForEach-Object { $_.Relative }) | Should -Contain 'firefox-zia.cfg'
        ($script:Payload | ForEach-Object { $_.Relative }) | Should -Contain 'defaults\pref\firefox-zia-autoconfig.js'
        ($script:Payload | ForEach-Object { $_.Relative }) | Should -Contain 'chrome\userChrome.css'
    }

    It 'only targets the app or the profile' {
        ($script:Payload | ForEach-Object { $_.Target } | Sort-Object -Unique) | Should -Be @('app', 'profile')
    }

    It 'ships only files that exist inside the repository' {
        foreach ($p in $script:Payload) {
            Test-Path -LiteralPath $p.Source -PathType Leaf | Should -BeTrue -Because "$($p.Source) must exist"
            ([IO.Path]::GetFullPath($p.Source)).StartsWith($script:RepoRoot + '\', [StringComparison]::OrdinalIgnoreCase) | Should -BeTrue
        }
    }

    It 'never writes outside its target folder' {
        foreach ($p in $script:Payload) {
            $p.Relative | Should -Not -Match '(^|[\\/])\.\.([\\/]|$)'
            [IO.Path]::IsPathRooted($p.Relative) | Should -BeFalse
        }
    }

    It 'also ships profile\user.js and customKeys.json' {
        Test-Path -LiteralPath (Join-Path $script:RepoRoot 'profile\user.js') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:RepoRoot 'profile\customKeys.json') | Should -BeTrue
    }
}

Describe 'Get-ZiaUserJs' {
    It 'starts with the managed profile preferences' {
        $js = Get-ZiaUserJs
        $js | Should -Match 'user_pref\("local\.zia\.enabled", true\);'
    }
}

Describe 'Get-ZiaHash' {
    It 'returns a lowercase SHA-256 hex digest' {
        $f = Join-Path $script:Tmp 'hash.txt'
        [IO.File]::WriteAllText($f, 'abc')
        Get-ZiaHash $f | Should -Be 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
    }
}

Describe 'Write-ZiaTextFile' {
    It 'writes UTF-8 without BOM and with LF line endings' {
        $f = Join-Path $script:Tmp 'sub\dir\out.txt'
        Write-ZiaTextFile $f "a`r`nb`r`n"
        $bytes = [IO.File]::ReadAllBytes($f)
        $bytes[0] | Should -Not -Be 0xEF
        [Text.Encoding]::UTF8.GetString($bytes) | Should -Be "a`nb`n"
    }
}
