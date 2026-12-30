# Runs extract_file_info.ps1 and records which of its lines ran, for the coverage badge.
# Appends "<line> <0|1>" rows to the file named by $env:PS_COVERAGE_OUT.
# Without this, an error in the script might not fail the run.
$ErrorActionPreference = "Stop"

$target = (Resolve-Path (Join-Path $PSScriptRoot ".." "extract_file_info.ps1")).Path
$ast = [System.Management.Automation.Language.Parser]::ParseFile($target, [ref]$null, [ref]$null)

$lines = $ast.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.StatementAst] -and
    $node -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and
    ($node.Parent -is [System.Management.Automation.Language.NamedBlockAst] -or
     $node.Parent -is [System.Management.Automation.Language.StatementBlockAst])
}, $true) | ForEach-Object { $_.Extent.StartLineNumber } | Sort-Object -Unique

$breakpoints = foreach ($line in $lines) {
    Set-PSBreakpoint -Script $target -Line $line -Action { }
}

try {
    & $target @args
} finally {
    $breakpoints |
        ForEach-Object { "$($_.Line) $([int]($_.HitCount -gt 0))" } |
        Add-Content -LiteralPath $env:PS_COVERAGE_OUT
}
exit $LASTEXITCODE
