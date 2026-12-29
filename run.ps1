[CmdletBinding()]
param([switch]$Build)

if ($Build) {
    docker compose build
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

docker compose run --rm audiobookz
exit $LASTEXITCODE
