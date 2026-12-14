# PSScriptAnalyzer settings for Firefox-Zia (used by CI and by `Invoke-ScriptAnalyzer -Settings`).
# Fails the build on Error and Warning findings.
@{
    Severity     = @('Error', 'Warning')

    ExcludeRules = @(
        # The installer is an interactive console tool for end users. Write-Host with
        # colours is the intended UX (status lines such as "[OK]"), and nothing consumes
        # its output through the pipeline.
        'PSAvoidUsingWriteHost'

        # The singular-noun heuristic gives false positives on this module's public names
        # (Get-ZiaUserJs = "Js" is not a plural, Test-ZiaShortcutIsOurs) and the remaining
        # one (Get-ZiaShortcutPaths) deliberately returns a list. Renaming would break the
        # scripts and users' own automation for no benefit.
        'PSUseSingularNouns'
    )
}
