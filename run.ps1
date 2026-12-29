[CmdletBinding()]
param(
    [switch]$Build,

    # Catches "--build", the form run.sh takes, which PowerShell does not treat as -Build.
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Remaining
)

foreach ($argument in $Remaining) {
    if ($argument -ne "--build") {
        Write-Error "Unknown argument: $argument. Usage: .\run.ps1 [-Build | --build]"
        exit 2
    }
    $Build = $true
}

if ($Build) {
    docker compose build
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

docker compose run --rm audiobookz
exit $LASTEXITCODE
