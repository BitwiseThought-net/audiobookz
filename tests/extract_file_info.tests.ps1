# Tests for extract_file_info.ps1. Requires ffmpeg (with ffprobe).
# Run with: pwsh -NoProfile -File tests/extract_file_info.tests.ps1
# Optional: PS_COVERAGE_OUT records line coverage, PS_JUNIT_OUT writes a JUnit report.
$ErrorActionPreference = "Stop"
$env:NO_COLOR = "1"

$script = Join-Path $PSScriptRoot ".." "extract_file_info.ps1"
$shell = (Get-Process -Id $PID).Path
$temp = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
$failures = 0
$cases = @()
if ($env:PS_COVERAGE_OUT) { $script = Join-Path $PSScriptRoot "trace.ps1" }

function Invoke-Script {
    $text = & $shell -NoProfile -NonInteractive -File $script @args 2>&1 | Out-String
    [PSCustomObject]@{ Code = $LASTEXITCODE; Text = $text }
}

function New-Track($Book, $Disc, $Name, $Seconds = 1) {
    $dir = Join-Path $Book $Disc
    New-Item -ItemType Directory -Force $dir | Out-Null
    & ffmpeg -v error -f lavfi -i "sine=duration=$Seconds" (Join-Path $dir $Name)
    if ($LASTEXITCODE -ne 0) { throw "ffmpeg failed" }
}

function Assert($Condition, $Message) {
    if (-not $Condition) { throw $Message }
}

function Test($Name, [scriptblock]$Body) {
    $book = Join-Path $temp ([IO.Path]::GetRandomFileName()) "My Book"
    New-Item -ItemType Directory -Force $book | Out-Null
    try {
        & $Body $book
        Write-Host "PASS  $Name"
        $script:cases += "<testcase name=`"$([Security.SecurityElement]::Escape($Name))`" />"
    } catch {
        $script:cases += "<testcase name=`"$([Security.SecurityElement]::Escape($Name))`"><failure /></testcase>"
        Write-Host "FAIL  $Name : $_"
        $script:failures++
    }
}

try {
    Test "--root-path prints JSON to stdout" {
        param($book)
        New-Track $book "Disc 1" "01.wav" 2
        $r = Invoke-Script --root-path $book
        Assert ($r.Code -eq 0) $r.Text
        $json = $r.Text | ConvertFrom-Json
        Assert ($json.schema_version -eq 1) "wrong schema_version"
        Assert ($json.discs[0].directory -eq "Disc 1") "wrong directory"
        Assert ($json.discs[0].track_count -eq 1) "wrong track_count"
        Assert ($json.discs[0].tracks[0].duration_sec -eq 2) "wrong duration"
    }

    Test "--output-path writes a file, with parameters in either order" {
        param($book)
        New-Track $book "disc 1" "01.wav"
        $out = Join-Path $book "out.json"
        $r = Invoke-Script --output-path $out --root-path $book
        Assert ($r.Code -eq 0) $r.Text
        $json = Get-Content -Raw $out | ConvertFrom-Json
        Assert (@($json.discs).Count -eq 1) "expected one disc"
    }

    Test "discs sort by number and tracks by filename" {
        param($book)
        New-Track $book "d10" "01.wav"
        New-Track $book "cd 2" "b.wav"
        New-Track $book "cd 2" "a.wav"
        New-Track $book "disk_1" "01.wav"
        $out = Join-Path $book "out.json"
        $r = Invoke-Script --root-path $book --output-path $out
        Assert ($r.Code -eq 0) $r.Text
        $json = Get-Content -Raw $out | ConvertFrom-Json
        Assert (($json.discs.disc_number -join ",") -eq "1,2,10") "wrong disc order"
        Assert (($json.discs[1].tracks.filename -join ",") -eq "a.wav,b.wav") "wrong track order"
        Assert (($json.discs[1].tracks.track_number -join ",") -eq "1,2") "wrong track numbers"
    }

    Test "a file that is not audio has a null duration" {
        param($book)
        $dir = Join-Path $book "disc 1"
        New-Item -ItemType Directory $dir | Out-Null
        [IO.File]::WriteAllBytes((Join-Path $dir "junk.bin"), [byte[]]::new(64))
        $r = Invoke-Script --root-path $book
        Assert ($r.Code -eq 0) $r.Text
        $json = $r.Text | ConvertFrom-Json
        Assert ($null -eq $json.discs[0].tracks[0].duration_sec) "expected null"
    }

    Test "positional arguments are rejected" {
        param($book)
        $r = Invoke-Script $book
        Assert ($r.Code -ne 0) "expected failure"
        Assert ($r.Text -match "Unknown argument") $r.Text
    }

    Test "--root-path is required" {
        param($book)
        $r = Invoke-Script --output-path (Join-Path $book "out.json")
        Assert ($r.Code -ne 0) "expected failure"
        Assert ($r.Text -match "--root-path") $r.Text
    }

    Test "the old PowerShell-style names are rejected" {
        param($book)
        $r = Invoke-Script -RootPath $book
        Assert ($r.Code -eq 2) $r.Text
    }

    Test "--help prints usage" {
        $r = Invoke-Script --help
        Assert ($r.Code -eq 0) $r.Text
        Assert ($r.Text -match "Usage:") $r.Text
    }

    Test "loosely named disc folders are numbered and sorted" {
        param($book)
        $names = "1", "2", "03", "04", "5", "six", "Disc7", "D8", "d 09", "CD-10", "disk eleven", "Twenty-One",
            "twelve", "13", "14", "15", "16", "17", "18", "19", "20"
        foreach ($name in $names) {
            New-Item -ItemType Directory (Join-Path $book $name) | Out-Null
            New-Item -ItemType File (Join-Path $book $name "01.bin") | Out-Null
        }
        $out = Join-Path $book "out.json"
        $r = Invoke-Script --root-path $book --output-path $out
        Assert ($r.Code -eq 0) $r.Text
        $numbers = (Get-Content -Raw $out | ConvertFrom-Json).discs.disc_number -join ","
        Assert ($numbers -eq ((1..21) -join ",")) "wrong numbers: $numbers"
    }

    Test "two folders for the same disc are an error" {
        param($book)
        New-Item -ItemType Directory (Join-Path $book "1"), (Join-Path $book "disc one") | Out-Null
        $r = Invoke-Script --root-path $book
        Assert ($r.Code -ne 0) "expected failure"
        Assert ($r.Text -match "both") $r.Text
    }

    Test "a root path that does not exist fails" {
        param($book)
        $r = Invoke-Script --root-path (Join-Path $book "missing")
        Assert ($r.Code -ne 0) "expected failure"
        Assert ($r.Text -match "not a") $r.Text
    }

    Test "a root with no disc folders fails" {
        param($book)
        $r = Invoke-Script --root-path $book
        Assert ($r.Code -ne 0) "expected failure"
        Assert ($r.Text -match "No disc") $r.Text
    }
} finally {
    Remove-Item -Recurse -Force $temp -ErrorAction SilentlyContinue
}

if ($env:PS_JUNIT_OUT) {
    "<testsuites><testsuite name=`"powershell`" tests=`"$($cases.Count)`" failures=`"$failures`" errors=`"0`" skipped=`"0`" time=`"0`">$($cases -join '')</testsuite></testsuites>" |
        Set-Content -LiteralPath $env:PS_JUNIT_OUT
}

if ($failures -gt 0) {
    Write-Host "$failures test(s) failed"
    exit 1
}
Write-Host "All tests passed"

# Failure cases leave $LASTEXITCODE non-zero, which CI would report as a failed step.
exit 0
