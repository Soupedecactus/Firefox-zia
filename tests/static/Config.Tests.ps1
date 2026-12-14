#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Static guard rails for the files that get deployed into Firefox. They protect the
# project's safety promises: opt-in per profile, no proxy/remote-control prefs,
# no hard-coded profile identifiers, no personal paths.

BeforeAll {
    $script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $script:UserJs = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'profile\user.js') -Raw
    $script:Cfg = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'firefox\firefox-zia.cfg') -Raw
    $script:CfgLines = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'firefox\firefox-zia.cfg')
    $script:Auto = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'firefox\defaults\pref\firefox-zia-autoconfig.js') -Raw
}

Describe 'profile/user.js' {
    It 'opts the Firefox-Zia profile in with local.zia.enabled' {
        $script:UserJs | Should -Match 'user_pref\("local\.zia\.enabled",\s*true\);'
    }

    It 'enables userChrome.css / userContent.css loading' {
        $script:UserJs | Should -Match 'user_pref\("toolkit\.legacyUserProfileCustomizations\.stylesheets",\s*true\);'
    }

    It 'sets no proxy preferences' {
        $script:UserJs | Should -Not -Match '(?i)network\.proxy'
    }

    It 'sets no Marionette / remote-control preferences' {
        $script:UserJs | Should -Not -Match '(?i)marionette'
        $script:UserJs | Should -Not -Match '(?i)user_pref\("remote\.'
        $script:UserJs | Should -Not -Match '(?i)devtools\.debugger\.remote'
    }

    It 'contains only comments, blank lines and user_pref() calls' {
        $bad = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'profile\user.js') |
            Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith('//') -and $_ -notmatch '^\s*user_pref\("[^"]+",\s*.+\);\s*(//.*)?$' }
        $bad | Should -BeNullOrEmpty
    }

    It 'does not contain personal paths' {
        $script:UserJs | Should -Not -Match '(?i)[a-z]:\\Users\\'
    }
}

Describe 'firefox/firefox-zia.cfg' {
    It 'starts with a comment line (Firefox skips the first line)' {
        $script:CfgLines[0] | Should -Match '^\s*//'
    }

    It 'only acts when local.zia.enabled is true' {
        $script:Cfg | Should -Match 'local\.zia\.enabled'
    }

    It 'has no leafName profile-folder guard' {
        $script:Cfg | Should -Not -Match 'leafName'
    }

    It 'has no hard-coded profile identifiers or profile folders' {
        $script:Cfg | Should -Not -Match '(?i)\b[a-z0-9]{8}\.default'
        $script:Cfg | Should -Not -Match '(?i)profiles\.ini'
        $script:Cfg | Should -Not -Match '(?i)Mozilla[\\/]+Firefox[\\/]+Profiles'
    }

    It 'has no hard-coded user directories' {
        $script:Cfg | Should -Not -Match '(?i)[a-z]:\\+Users\\'
    }

    It 'sets no proxy or Marionette preferences' {
        $script:Cfg | Should -Not -Match '(?i)network\.proxy'
        $script:Cfg | Should -Not -Match '(?i)marionette'
    }
}

Describe 'firefox/defaults/pref/firefox-zia-autoconfig.js' {
    It 'points AutoConfig at firefox-zia.cfg' {
        $script:Auto | Should -Match 'pref\("general\.config\.filename",\s*"firefox-zia\.cfg"\);'
    }

    It 'does not obscure the config (the file is plain text and reviewable)' {
        $script:Auto | Should -Match 'pref\("general\.config\.obscure_value",\s*0\);'
    }

    It 'sets nothing except general.config.* preferences' {
        $others = [regex]::Matches($script:Auto, '(?m)^\s*(?:pref|user_pref|lockPref)\("([^"]+)"') |
            ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -notlike 'general.config.*' }
        $others | Should -BeNullOrEmpty
    }
}

Describe 'customization files' {
    It 'userChrome.css and userContent.css contain no personal paths' {
        foreach ($f in 'profile\chrome\userChrome.css', 'profile\chrome\userContent.css') {
            (Get-Content -LiteralPath (Join-Path $script:RepoRoot $f) -Raw) | Should -Not -Match '(?i)[a-z]:\\+Users\\'
        }
    }

    It 'customKeys.json is valid JSON' {
        { Get-Content -LiteralPath (Join-Path $script:RepoRoot 'profile\customKeys.json') -Raw | ConvertFrom-Json } | Should -Not -Throw
    }
}

Describe 'PowerShell sources' {
    It '<Name> is ASCII only (Windows PowerShell 5.1 reads BOM-less files as ANSI)' -ForEach @(
        Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'scripts') -File |
            Where-Object { $_.Extension -in '.ps1', '.psm1' } |
            ForEach-Object { @{ Name = $_.Name; Path = $_.FullName } }
    ) {
        $bytes = [IO.File]::ReadAllBytes($Path)
        ($bytes | Where-Object { $_ -gt 127 }) | Should -BeNullOrEmpty
    }
}
