#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Tests for scripts/build-release.ps1: the zip contains only whitelisted files,
# nothing from tests/, .github/ or the npm tooling, and the checksum file matches.

BeforeAll {
    $script:Repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $script:Build = Join-Path $script:Repo 'scripts\build-release.ps1'
    $script:Out = Join-Path ([IO.Path]::GetTempPath()) ('zia-build-' + [guid]::NewGuid().ToString('N'))
    $script:Exe = (Get-Process -Id $PID).Path
    $null = & $script:Exe -NoProfile -ExecutionPolicy Bypass -File $script:Build -Version 9.8.7 -FromWorkingTree -OutDir $script:Out
    $script:ExitCode = $LASTEXITCODE
    $script:Zip = Join-Path $script:Out 'Firefox-Zia-9.8.7.zip'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $script:Entries = @()
    if (Test-Path -LiteralPath $script:Zip) {
        $za = [IO.Compression.ZipFile]::OpenRead($script:Zip)
        try { $script:Entries = @($za.Entries | Where-Object { $_.FullName -notlike '*/' } | ForEach-Object { $_.FullName.Substring('Firefox-Zia-9.8.7/'.Length) }) } finally { $za.Dispose() }
    }
}

AfterAll { if ($script:Out -and (Test-Path -LiteralPath $script:Out)) { Remove-Item -LiteralPath $script:Out -Recurse -Force } }

Describe 'scripts/build-release.ps1' {
    It 'succeeds and writes the zip and SHA256SUMS.txt' {
        $script:ExitCode | Should -Be 0
        Test-Path -LiteralPath $script:Zip | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:Out 'SHA256SUMS.txt') | Should -BeTrue
    }

    It 'writes a checksum line that matches the zip' {
        $expected = (Get-FileHash -LiteralPath $script:Zip -Algorithm SHA256).Hash.ToLowerInvariant() + '  Firefox-Zia-9.8.7.zip'
        (Get-Content -LiteralPath (Join-Path $script:Out 'SHA256SUMS.txt') -TotalCount 1) | Should -Be $expected
    }

    It 'contains the files the installer needs' {
        foreach ($f in 'Install.cmd', 'scripts/install.ps1', 'scripts/FirefoxZia.psm1', 'firefox/firefox-zia.cfg',
            'firefox/defaults/pref/firefox-zia-autoconfig.js', 'profile/user.js', 'profile/chrome/userChrome.css') {
            $script:Entries | Should -Contain $f
        }
    }

    It 'contains no development files' {
        $script:Entries | Where-Object { $_ -match '^(tests|\.github|node_modules|dist|backups)/|package(-lock)?\.json$|^\.git|PSScriptAnalyzerSettings|build-release|user-overrides\.js$' } | Should -BeNullOrEmpty
    }

    It 'contains only paths matched by tests/static/release-files.txt' {
        $out = @(& (Join-Path $PSScriptRoot 'Test-PrivacyScan.ps1') -Root $script:Repo -AllowList (Join-Path $PSScriptRoot 'release-files.txt') -PassThru |
            Where-Object { $_.Check -eq 'not-in-allow-list' -and $script:Entries -contains $_.Path })
        $out | Should -BeNullOrEmpty
    }

    It 'rejects an invalid version' {
        # Run in a child process; stderr from it must not become a terminating error under ErrorActionPreference=Stop.
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $null = & $script:Exe -NoProfile -ExecutionPolicy Bypass -File $script:Build -Version 'not-a-version' -FromWorkingTree -OutDir (Join-Path $script:Out 'bad') 2>&1
            $code = $LASTEXITCODE
        } finally { $ErrorActionPreference = $prev }
        $code | Should -Not -Be 0
    }
}
