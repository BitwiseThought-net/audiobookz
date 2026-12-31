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

# Accepts 7, 07, "seven", "twenty-one", optionally after disc, disk, cd or d.
function Get-DiscNumber([string]$Name) {
    $ones = "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen" -split " "
    $tens = "twenty thirty forty fifty sixty seventy eighty ninety" -split " "

    $value = $Name.Trim().ToLowerInvariant()
    if ($value -match '^(?:disc|disk|cd|d)[\s._-]*(.+)$') { $value = $Matches[1] }

    if ($value -match '^[0-9]{1,3}$') {
        if ([int]$value -gt 0) { return [int]$value }
        return $null
    }

    $i = [array]::IndexOf($ones, $value)
    if ($i -ge 0) { return $i + 1 }

    for ($i = 0; $i -lt $tens.Count; $i++) {
        if ($value -eq $tens[$i]) { return ($i + 2) * 10 }
        for ($j = 0; $j -lt 9; $j++) {
            if ($value -match "^$($tens[$i])[\s._-]*$($ones[$j])$") { return ($i + 2) * 10 + $j + 1 }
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
            } else {
                # Written to stderr so it cannot end up in the JSON.
                [Console]::Error.WriteLine("Warning: ignoring folder '$($_.Name)': no disc number recognised.")
            }
        } |
        Sort-Object Number, Name
)

if ($discDirs.Count -eq 0) {
    throw "No disc directories were found. Expected names such as '1', '02', 'three' or 'Disc 4'."
}

# Two folders for one disc would silently make an extra disc; a gap may mean one is missing.
$previous = $null
foreach ($disc in $discDirs) {
    $last = if ($previous) { $previous.Number } else { 0 }
    if ($disc.Number -eq $last) {
        throw "Folders '$($previous.Name)' and '$($disc.Name)' are both disc $last. Rename or remove one."
    }
    if ($disc.Number -gt $last + 1) {
        [Console]::Error.WriteLine("Warning: no folder for disc $($last + 1) (before '$($disc.Name)').")
    }
    $previous = $disc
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
