# Extracts the track information, then builds the MusicBrainz page, using .env.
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
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

docker compose run --rm seed
if ($LASTEXITCODE -ne 0) {
    [Console]::Error.WriteLine("The JSON file was written, but the MusicBrainz page was not. Fix the problem above and run this again.")
    exit $LASTEXITCODE
}
Write-Host "Done. Open the .musicbrainz.html file in your audiobook's folder."
