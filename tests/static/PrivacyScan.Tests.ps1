#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Tests for tests/static/Test-PrivacyScan.ps1 itself: every rule must trigger on a
# planted violation, and a clean tree must pass. Fixtures are built at run time in
# a temp directory so that this file contains no real personal data either.

BeforeAll {
    $script:Scan = Join-Path $PSScriptRoot 'Test-PrivacyScan.ps1'
    $script:Tmp = Join-Path ([IO.Path]::GetTempPath()) ('zia-privacy-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:Tmp | Out-Null
    $script:Allow = Join-Path $script:Tmp 'allow.txt'
    Set-Content -LiteralPath $script:Allow -Value @('# test allow-list', '*.txt', 'sub/**', '*.png', '*.sqlite', '*.zip') -Encoding ASCII

    function Initialize-TestTree([hashtable]$Files) {
        $dir = Join-Path $script:Tmp ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dir | Out-Null
        foreach ($k in $Files.Keys) {
            $p = Join-Path $dir $k
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) | Out-Null
            if ($Files[$k] -is [byte[]]) { [IO.File]::WriteAllBytes($p, $Files[$k]) }
            else { [IO.File]::WriteAllText($p, [string]$Files[$k]) }
        }
        $dir
    }
    function Invoke-Scan([string]$Dir) { @(& $script:Scan -Root $Dir -AllowList $script:Allow -PassThru) }

    # Minimal valid PNG: signature + IHDR + (optional extra chunk) + IEND. CRCs are not checked by the scanner.
    function Get-TestPngBytes([string]$ExtraChunk) {
        $bytes = New-Object System.Collections.Generic.List[byte]
        $bytes.AddRange([byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A))
        $chunk = {
            param([string]$Type, [byte[]]$Data)
            $len = [BitConverter]::GetBytes([int]$Data.Length); [Array]::Reverse($len)
            $bytes.AddRange($len); $bytes.AddRange([Text.Encoding]::ASCII.GetBytes($Type)); $bytes.AddRange($Data)
            $bytes.AddRange([byte[]](0, 0, 0, 0))
        }
        & $chunk 'IHDR' ([byte[]](0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0))
        if ($ExtraChunk) { & $chunk $ExtraChunk ([Text.Encoding]::ASCII.GetBytes('Author' + [char]0 + 'someone')) }
        & $chunk 'IEND' ([byte[]]@())
        , $bytes.ToArray()
    }

    # Personal identifiers are assembled from pieces so this file stays clean.
    $script:Ident = 't8' + '120'
    $script:UserPath = 'C:' + '\Users\' + 'jdoe' + '\Desktop'
    $script:Mail = 'jane.doe' + '@' + 'gmail.com'
    $script:Ip = '192.168' + '.1.20'
}

AfterAll { if ($script:Tmp -and (Test-Path -LiteralPath $script:Tmp)) { Remove-Item -LiteralPath $script:Tmp -Recurse -Force } }

Describe 'Test-PrivacyScan.ps1' {
    It 'passes on a clean tree' {
        $dir = Initialize-TestTree @{ 'a.txt' = "hello`nlocalhost 127.0.0.1 and 0.0.0.0`nnoreply@example.com`n"; 'sub\b.txt' = 'x'; 'p.png' = (Get-TestPngBytes $null) }
        Invoke-Scan $dir | Should -BeNullOrEmpty
    }

    It 'accepts documentation placeholders' {
        $dir = Initialize-TestTree @{ 'a.txt' = "C:\Users\<you>\x  C:\Users\%USERNAME%\y  you@example.com  12345+bot@users.noreply.github.com  git@github.com:o/r.git  logo@2x.png" }
        Invoke-Scan $dir | Should -BeNullOrEmpty
    }

    It 'flags files that are not in the allow-list' {
        $dir = Initialize-TestTree @{ 'notes.docx' = 'x' }
        (Invoke-Scan $dir).Check | Should -Contain 'not-in-allow-list'
    }

    It 'flags Windows user-profile paths' {
        $dir = Initialize-TestTree @{ 'a.txt' = $script:UserPath }
        (Invoke-Scan $dir).Check | Should -Contain 'user-profile-path'
    }

    It 'flags personal identifiers (case-insensitive)' {
        $dir = Initialize-TestTree @{ 'a.txt' = "owner: $($script:Ident.ToUpper())" }
        (Invoke-Scan $dir).Check | Should -Contain 'personal-identifier'
    }

    It 'flags real e-mail addresses' {
        $dir = Initialize-TestTree @{ 'a.txt' = "contact: $($script:Mail)" }
        (Invoke-Scan $dir).Check | Should -Contain 'email-address'
    }

    It 'flags IPv4 addresses except 127.0.0.1 and 0.0.0.0' {
        $dir = Initialize-TestTree @{ 'a.txt' = "server $($script:Ip)"; 'b.txt' = 'ok 127.0.0.1 0.0.0.0' }
        $f = Invoke-Scan $dir
        ($f | Where-Object Check -eq 'ipv4-address').Path | Should -Be 'a.txt'
        ($f | Where-Object { $_.Path -eq 'b.txt' }) | Should -BeNullOrEmpty
    }

    It 'flags forbidden file types' {
        $dir = Initialize-TestTree @{ 'places.sqlite' = 'x'; 'x.zip' = 'x' }
        (Invoke-Scan $dir | Where-Object Check -eq 'forbidden-file-type').Count | Should -Be 2
    }

    It 'flags files larger than 1 MB' {
        $dir = Initialize-TestTree @{ 'big.txt' = ('a' * 1100000) }
        (Invoke-Scan $dir).Check | Should -Contain 'file-too-large'
    }

    It 'flags PNG <Chunk> metadata chunks' -ForEach @(
        @{ Chunk = 'tEXt' }, @{ Chunk = 'iTXt' }, @{ Chunk = 'zTXt' }, @{ Chunk = 'eXIf' }
    ) {
        $dir = Initialize-TestTree @{ 'shot.png' = (Get-TestPngBytes $Chunk) }
        $f = Invoke-Scan $dir
        $f.Check | Should -Contain 'png-metadata'
        ($f | Where-Object Check -eq 'png-metadata').Detail | Should -BeLike "*$Chunk*"
    }

    It 'rejects a .png that is not a PNG' {
        $dir = Initialize-TestTree @{ 'fake.png' = 'not a png' }
        (Invoke-Scan $dir).Check | Should -Contain 'png-invalid'
    }

    It 'exits with code 1 and prints the findings when run as a script' {
        $dir = Initialize-TestTree @{ 'a.txt' = $script:Mail }
        $exe = (Get-Process -Id $PID).Path
        $null = & $exe -NoProfile -ExecutionPolicy Bypass -File $script:Scan -Root $dir -AllowList $script:Allow
        $LASTEXITCODE | Should -Be 1
    }

    It 'passes on this repository' {
        $repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $f = @(& $script:Scan -Root $repo -PassThru)
        ($f | ForEach-Object { "[$($_.Check)] $($_.Path):$($_.Line) $($_.Detail)" }) | Should -BeNullOrEmpty
    }
}
