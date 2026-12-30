# Arguments match run.sh.
$usage = "Usage: .\run.ps1 [--build]"
$build = $false
foreach ($argument in $args) {
    if ($argument -ceq "--build") {
        $build = $true
    } elseif ($argument -ceq "-h" -or $argument -ceq "--help") {
        Write-Host $usage
        exit 0
    } else {
        [Console]::Error.WriteLine("Unknown argument: $argument")
        Write-Host $usage
        exit 2
    }
}

if ($build) {
    docker compose build
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

docker compose run --rm audiobookz
exit $LASTEXITCODE
