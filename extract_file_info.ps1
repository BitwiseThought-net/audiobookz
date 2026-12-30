# Arguments are parsed by hand so they match extract_file_info.sh exactly.
function Show-Usage {
    Write-Host "Usage: .\extract_file_info.ps1 --root-path <audiobook-directory> [--output-path <output.json>]"
}

function Stop-Usage($Message) {
    [Console]::Error.WriteLine($Message)
    Show-Usage
    exit 2
}

$options = @{
    "--root-path" = ""
    "--output-path" = ""
}
for ($i = 0; $i -lt $args.Count; $i++) {
    $name = [string]$args[$i]
    if ($name -ceq "-h" -or $name -ceq "--help") {
        Show-Usage
        exit 0
    }
    if ($options.Keys -cnotcontains $name) { Stop-Usage "Unknown argument: $name" }
    $value = if ($i + 1 -lt $args.Count) { [string]$args[$i + 1] } else { "" }
    if (-not $value -or $value.StartsWith("--")) { Stop-Usage "Missing value for $name" }
    $options[$name] = $value
    $i++
}
$RootPath = $options["--root-path"]
$OutputPath = $options["--output-path"]
if (-not $RootPath) { Stop-Usage "Missing required parameter: --root-path" }

$ErrorActionPreference = "Stop"

function Get-DiscNumber([string]$Name) {
    $patterns = @(
        '^(?:disc|disk|d)[\s._-]*(\d+)$',
        '^(?:cd)[\s._-]*(\d+)$'
    )

    foreach ($pattern in $patterns) {
        if ($Name -match $pattern) {
            return [int]$Matches[1]
        }
    }

    return $null
}

function Get-DurationSeconds([string]$FilePath) {
    $result = & ffprobe `
        -v error `
        -show_entries format=duration `
        -of default=noprint_wrappers=1:nokey=1 `
        -- "$FilePath" 2>$null

    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($result -join ""))) {
        return $null
    }

    $value = 0.0
    if ([double]::TryParse(
        ($result -join "").Trim(),
        [Globalization.NumberStyles]::Float,
        [Globalization.CultureInfo]::InvariantCulture,
        [ref]$value
    )) {
        return $value
    }

    return $null
}

if (-not (Test-Path -LiteralPath $RootPath -PathType Container)) {
    throw "Root path is not a directory: $RootPath"
}

if (-not (Get-Command ffprobe -ErrorAction SilentlyContinue)) {
    throw "ffprobe was not found in PATH. Install FFmpeg and ensure ffprobe is available."
}

$root = (Resolve-Path -LiteralPath $RootPath).Path

$discDirs = @(
    Get-ChildItem -LiteralPath $root -Directory |
        ForEach-Object {
            $number = Get-DiscNumber $_.Name
            if ($null -ne $number) {
                [PSCustomObject]@{
                    Number = $number
                    Name   = $_.Name
                    Path   = $_.FullName
                }
            }
        } |
        Sort-Object Number, Name
)

if ($discDirs.Count -eq 0) {
    throw "No disc directories were found. Expected names such as 'Disc 1', 'Disk 1', 'D1', etc."
}

$discs = @()

foreach ($disc in $discDirs) {
    $files = @(
        Get-ChildItem -LiteralPath $disc.Path -File |
            Sort-Object Name
    )

    $tracks = @()
    $trackNumber = 1

    foreach ($file in $files) {
        $duration = Get-DurationSeconds $file.FullName

        $track = [ordered]@{
            track_number = $trackNumber
            filename     = $file.Name
            duration_sec = if ($null -ne $duration) { [math]::Round($duration, 3) } else { $null }
        }

        $tracks += [PSCustomObject]$track
        $trackNumber++
    }

    $discs += [PSCustomObject]([ordered]@{
        disc_number = $disc.Number
        directory   = $disc.Name
        track_count = $tracks.Count
        tracks      = $tracks
    })
}

$output = [ordered]@{
    schema_version = 1
    source         = "filesystem_and_audio_duration"
    root_directory = $root
    metadata_authority = [ordered]@{
        track_order = "alphabetical_filename_order_within_disc"
        track_count = "number_of_files_in_disc_directory"
        duration    = "ffprobe_audio_duration"
        filenames   = "informational_only"
        embedded_tags = "not_used"
        cd_database_metadata = "not_used"
    }
    discs = $discs
}

$json = $output | ConvertTo-Json -Depth 10

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $json
} else {
    $json | Set-Content -LiteralPath $OutputPath -Encoding UTF8
    Write-Host "Wrote $OutputPath"
}

# A file ffprobe cannot read must not leave a failing exit code behind.
exit 0
