# Turns the JSON from extract_file_info into an HTML page that pre-fills the
# MusicBrainz "Add release" form.
# Arguments are parsed by hand so they match musicbrainz_seed.sh exactly.
function Show-Usage {
    Write-Host "Usage: .\musicbrainz_seed.ps1 [--json-path <file.json>] (--isbn <isbn> | --title <title> --author <name>)"
    Write-Host "       [--narrator <name>] [--language <ISO 639-3>] [--output-path <file.html>]"
    Write-Host "--json-path defaults to the file named by folder and output_file in .env."
    Write-Host "--isbn looks up details on Open Library. --title, --author and --narrator override it."
    Write-Host "isbn, title, author and narrator can also be set in .env."
}

function Stop-Usage($Message) {
    [Console]::Error.WriteLine($Message)
    Show-Usage
    exit 2
}

$options = @{
    "--json-path" = ""
    "--isbn" = ""
    "--title" = ""
    "--author" = ""
    "--narrator" = ""
    "--language" = ""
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
$JsonPath = $options["--json-path"]
$Isbn = $options["--isbn"]
$Title = $options["--title"]
$Author = $options["--author"]
$Narrator = $options["--narrator"]
$Language = if ($options["--language"]) { $options["--language"] } else { "eng" }
$OutputPath = $options["--output-path"]
# The value of a setting: from the environment if set, else from .env, as Compose does.
function Get-Setting($Name) {
    $value = [Environment]::GetEnvironmentVariable($Name)
    if ($value) { return $value }
    $envFile = Join-Path $PSScriptRoot ".env"
    if (-not (Test-Path -LiteralPath $envFile)) { return "" }
    foreach ($line in Get-Content -LiteralPath $envFile -Encoding UTF8) {
        if ($line -cmatch "^\s*$Name\s*=\s*(.*)$") {
            $value = $Matches[1]
            if ($value -match '^"([^"]*)"' -or $value -match "^'([^']*)'") {
                $value = $Matches[1]
            } else {
                $value = ($value -replace '\s#.*$', '').TrimEnd()
            }
        }
    }
    return $value
}

# Arguments win; otherwise these come from the environment or .env.
if (-not $Isbn) { $Isbn = Get-Setting "isbn" }
if (-not $Title) { $Title = Get-Setting "title" }
if (-not $Author) { $Author = Get-Setting "author" }
if (-not $Narrator) { $Narrator = Get-Setting "narrator" }

if (-not $JsonPath) {
    $folder = Get-Setting "folder"
    if (-not $folder) { Stop-Usage "Pass --json-path, or set folder in .env" }
    $file = Get-Setting "output_file"
    if (-not $file) { $file = "audiobook.json" }
    # A relative folder is relative to the project, where .env is.
    if (-not [IO.Path]::IsPathRooted($folder)) { $folder = Join-Path $PSScriptRoot $folder }
    $JsonPath = Join-Path $folder $file
    Write-Host "JSON:     $JsonPath"
}
if (-not (Test-Path -LiteralPath $JsonPath -PathType Leaf)) {
    [Console]::Error.WriteLine("JSON file not found: $JsonPath")
    exit 1
}

$ErrorActionPreference = "Stop"

function Escape($Value) {
    [System.Net.WebUtility]::HtmlEncode([string]$Value)
}

function Field($Name, $Value) {
    "<input type=`"hidden`" name=`"$Name`" value=`"$(Escape $Value)`">"
}

if ($Isbn) {
    $Isbn = ($Isbn -replace '[- ]', '').ToUpperInvariant()
    if ($Isbn -notmatch '^([0-9]{9}[0-9X]|[0-9]{13})$') { Stop-Usage "--isbn must be 10 or 13 characters" }
} else {
    if (-not $Title) { Stop-Usage "Missing required parameter: --title (or use --isbn, or set it in .env)" }
    if (-not $Author) { Stop-Usage "Missing required parameter: --author (or use --isbn, or set it in .env)" }
}

# Overridable so the tests can run without the network.
$openLibrary = if ($env:OPENLIBRARY_URL) { $env:OPENLIBRARY_URL } else { "https://openlibrary.org" }

function Get-Record($Path) {
    $response = Invoke-WebRequest -Uri "$openLibrary$Path.json" -UseBasicParsing -TimeoutSec 30 `
        -UserAgent "audiobookz (https://github.com/BitwiseThought-net/audiobookz)"
    # Decode explicitly: Windows PowerShell can otherwise garble accented names.
    [Text.Encoding]::UTF8.GetString($response.RawContentStream.ToArray()) | ConvertFrom-Json
}

$authors = @()
if ($Author) { $authors = @($Author) }

# Anything not given on the command line is looked up by ISBN.
if ($Isbn -and -not ($Title -and $Author -and $Narrator)) {
    try {
        $edition = Get-Record "/isbn/$Isbn"
    } catch {
        $edition = $null
        Write-Warning "Could not look up ISBN $Isbn on Open Library: $_"
    }
    if ($edition) {
        if (-not $Title) {
            $Title = (@($edition.title, $edition.subtitle) | Where-Object { $_ }) -join ": "
        }
        if (-not $Narrator) {
            $names = @($edition.contributors | Where-Object { $_.role -match "narrat|read" } |
                ForEach-Object { $_.name })
            if ($names.Count -eq 0 -and $edition.by_statement -match '(?:read|narrated) by ([^;,\[\]]+)') {
                $names = @($Matches[1] -replace '[. ]+$', '')
            }
            $Narrator = $names -join " & "
        }
        if (-not $Author) {
            $keys = @($edition.authors | ForEach-Object { $_.key } | Where-Object { $_ })
            # Some editions list authors only on the work they belong to.
            if ($keys.Count -eq 0 -and $edition.works) {
                try {
                    $work = Get-Record @($edition.works)[0].key
                    $keys = @($work.authors | ForEach-Object { $_.author.key } | Where-Object { $_ })
                } catch {
                    Write-Warning "Could not look up the work: $_"
                }
            }
            foreach ($key in $keys) {
                try {
                    $name = (Get-Record $key).name
                    if ($name) { $authors += $name }
                } catch {
                    Write-Warning "Could not look up ${key}: $_"
                }
            }
        }
    }
}

if (-not $Title) { throw "No title found for this ISBN. Pass --title." }
if ($authors.Count -eq 0) { throw "No author found for this ISBN. Pass --author." }
Write-Host "Title:    $Title"
Write-Host "Author:   $($authors -join ' & ')"
Write-Host "Narrator: $(if ($Narrator) { $Narrator } else { '(none)' })"

$data = Get-Content -LiteralPath $JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
$discs = @($data.discs)
if ($data.schema_version -ne 1 -or $discs.Count -eq 0) {
    throw "Not a JSON file from extract_file_info: $JsonPath"
}
if (-not $OutputPath) {
    $OutputPath = ($JsonPath -replace '\.json$', '') + ".musicbrainz.html"
}
$trackCount = @($discs | ForEach-Object { $_.tracks }).Count

$lines = @(
    "<!DOCTYPE html>"
    "<meta charset=`"utf-8`">"
    "<title>Add to MusicBrainz: $(Escape $Title)</title>"
    "<h1>$(Escape $Title)</h1>"
    "<p>$($discs.Count) discs, $trackCount tracks. Nothing is saved until you submit on MusicBrainz.</p>"
    "<form action=`"https://musicbrainz.org/release/add`" method=`"post`" accept-charset=`"utf-8`">"
    Field "name" $Title
    Field "type" "Other"
    Field "type" "Audiobook"
    Field "status" "official"
    Field "language" $Language
    if ($Language -eq "eng") { Field "script" "Latn" }
    $names = @($authors)
    if ($Narrator -and $authors -cnotcontains $Narrator) { $names += $Narrator }
    for ($i = 0; $i -lt $names.Count; $i++) {
        $prefix = "artist_credit.names.$i"
        Field "$prefix.name" $names[$i]
        Field "$prefix.artist.name" $names[$i]
        if ($i -lt $names.Count - 1) {
            Field "$prefix.join_phrase" $(if ($i -eq $authors.Count - 1) { " read by " } else { " & " })
        }
    }
    $part = 0   # Part numbers run on across discs.
    for ($m = 0; $m -lt $discs.Count; $m++) {
        Field "mediums.$m.format" "CD"
        $tracks = @($discs[$m].tracks)
        for ($t = 0; $t -lt $tracks.Count; $t++) {
            $part++
            $prefix = "mediums.$m.track.$t"
            Field "$prefix.number" ($t + 1)
            Field "$prefix.name" "Part $part"
            if ($null -ne $tracks[$t].duration_sec) {
                Field "$prefix.length" ([long][math]::Round($tracks[$t].duration_sec * 1000))
            }
        }
    }
    Field "edit_note" "$(if ($Isbn) { "ISBN $Isbn. " })Track lengths measured with ffprobe from a rip of the CDs, using https://github.com/BitwiseThought-net/audiobookz"
    "<button type=`"submit`">Open in the MusicBrainz release editor</button>"
    "</form>"
)

$lines | Set-Content -LiteralPath $OutputPath -Encoding UTF8
Write-Host "Wrote $OutputPath"
