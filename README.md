# audiobookz

[![Last commit](https://img.shields.io/github/last-commit/BitwiseThought-net/audiobookz)](https://github.com/BitwiseThought-net/audiobookz/commits/main)
<br>
[![Secret scan](https://github.com/BitwiseThought-net/audiobookz/actions/workflows/secret-scan.yml/badge.svg)](https://github.com/BitwiseThought-net/audiobookz/actions/workflows/secret-scan.yml)
[![Tests](https://github.com/BitwiseThought-net/audiobookz/actions/workflows/tests.yml/badge.svg)](https://github.com/BitwiseThought-net/audiobookz/actions/workflows/tests.yml)
[![Coverage](https://raw.githubusercontent.com/BitwiseThought-net/audiobookz/main/badges/coverage-badge.svg)](https://github.com/BitwiseThought-net/audiobookz/actions/workflows/tests.yml)
[![Tests Passing](https://raw.githubusercontent.com/BitwiseThought-net/audiobookz/main/badges/tests-badge.svg)](https://github.com/BitwiseThought-net/audiobookz/actions/workflows/tests.yml)
<br>
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-blue)](LICENSE)
[![Sponsor on Ko-fi](https://img.shields.io/badge/sponsor-Ko--fi-ff5e5b?logo=ko-fi&logoColor=white)](https://ko-fi.com/bitwisethought)
[![Buy Me a Coffee](https://img.shields.io/badge/sponsor-Buy%20Me%20a%20Coffee-ffdd00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/bitwisethought)
[![thanks.dev](https://img.shields.io/badge/sponsor-thanks.dev-black)](https://thanks.dev/u/gh/djdole)

Ripping your own audiobook CDs is a pain, because many physical audiobooks don't have MusicBrainz or CDDB entries, so tools like MusicBrainz or fre:ac can't identify them. This tool aims to help with submitting that data, or at least as much of it as it can.

The `extract_file_info` scripts read a folder of ripped discs and produce JSON listing each disc's tracks and their durations.

## Folder layout

Put each disc in its own folder directly under the audiobook's folder:

```
My Audiobook/
├── disc 1/
│   ├── 01.flac
│   └── 02.flac
└── disc 2/
    ├── 01.flac
    └── 02.flac
```

- Disc folders are named `disc`, `disk`, `d` or `cd` followed by a number, optionally separated by spaces, `.`, `_` or `-` (`disc 1`, `disk_2`, `d3`, `cd-04`). Other folders are ignored.
- Names are not case-sensitive.
- Every file in a disc folder counts as a track, so remove cover art, logs and cue sheets first.
- Tracks are numbered in filename order, so zero-pad the numbers (`01`, `02`, … `10`).

## Docker (recommended)

Docker is the only thing you need to install: FFmpeg and jq are inside the container.

### Requirements

- Docker with the Compose plugin (`docker compose version` should work)
- Bash (for `run.sh`) or PowerShell (for `run.ps1`)

### Setup

Copy `.env.example` to `.env`, then edit `.env`:

```bash
cp .env.example .env
```

| Variable | Required | Description |
| --- | --- | --- |
| `folder` | Yes | Absolute path to the audiobook's folder. The JSON is written back here |
| `output_file` | No | Name of the JSON file (default `audiobook.json`), replacing any file of that name |
| `PUID` / `PGID` | No | Your user and group IDs (`id -u`, `id -g`), so the JSON file is owned by you instead of root |

### Running

The first time, and after updating the project, build the image and run it:

```bash
bash run.sh --build
```

After that:

```bash
bash run.sh
```

In PowerShell, use `.\run.ps1 -Build` the first time and `.\run.ps1` after that. If Windows blocks the script, run it with `powershell -ExecutionPolicy Bypass -File .\run.ps1`.

To use a different folder for one run in Bash: `folder="/path/to/another audiobook" bash run.sh`. In PowerShell, set `$env:folder` before running; it overrides `.env` until you close the window or remove it with `Remove-Item Env:folder`.

In the JSON, `root_directory` is `/data`.

The sections below run the scripts directly, without Docker.

## Bash (Linux and macOS)

Requires Bash 4 or later, [FFmpeg](https://ffmpeg.org/) (for `ffprobe`) and [jq](https://jqlang.org/). The Bash that ships with macOS is too old.

```bash
bash extract_file_info.sh --root-path "/path/to/My Audiobook"
bash extract_file_info.sh --root-path "/path/to/My Audiobook" --output-path audiobook.json
```

| Parameter | Required | Description |
| --- | --- | --- |
| `--root-path <dir>` | Yes | The audiobook's folder |
| `--output-path <file>` | No | Write the JSON to this file instead of the screen |
| `-h`, `--help` | No | Show usage |

## PowerShell

Requires PowerShell 7 (`pwsh`) and FFmpeg (for `ffprobe`).

```powershell
.\extract_file_info.ps1 -RootPath "C:\Audiobooks\My Audiobook"
.\extract_file_info.ps1 -RootPath "C:\Audiobooks\My Audiobook" -OutputPath audiobook.json
```

| Parameter | Required | Description |
| --- | --- | --- |
| `-RootPath <dir>` | Yes | The audiobook's folder |
| `-OutputPath <file>` | No | Write the JSON to this file instead of the screen |

## Output

```json
{
  "schema_version": 1,
  "source": "filesystem_and_audio_duration",
  "root_directory": "/path/to/My Audiobook",
  "metadata_authority": {
    "track_order": "alphabetical_filename_order_within_disc",
    "track_count": "number_of_files_in_disc_directory",
    "duration": "ffprobe_audio_duration",
    "filenames": "informational_only",
    "embedded_tags": "not_used",
    "cd_database_metadata": "not_used"
  },
  "discs": [
    {
      "disc_number": 1,
      "directory": "disc 1",
      "track_count": 1,
      "tracks": [
        { "track_number": 1, "filename": "01.flac", "duration_sec": 312.48 }
      ]
    }
  ]
}
```

Durations are in seconds. A file whose duration can't be read has `"duration_sec": null`.

## Tests

```bash
bats tests/extract_file_info.bats                        # needs bats, ffmpeg and jq
pwsh -NoProfile -File tests/extract_file_info.tests.ps1  # needs ffmpeg
```

CI also runs ShellCheck, Hadolint and `docker compose config` validation (the **Lint** workflow), and builds the image and runs it on a sample audiobook (the **Docker Build** workflow). Dependabot proposes weekly updates for the GitHub Actions and the Docker base image.
