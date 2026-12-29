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

Put each disc in its own folder directly under the book's folder:

```
My Book/
├── disc 1/
│   ├── 01.flac
│   └── 02.flac
└── disc 2/
    ├── 01.flac
    └── 02.flac
```

- Disc folders are named `disc`, `disk`, `d` or `cd` followed by a number, optionally separated by spaces, `.`, `_` or `-` (`disc 1`, `disk_2`, `d3`, `cd-04`). Other folders are ignored.
- **The Bash script only recognises lowercase names.** `Disc 1` works with the PowerShell script but not with the Bash one.
- Every file in a disc folder counts as a track, so remove cover art, logs and cue sheets first.
- Tracks are numbered in filename order, so zero-pad the numbers (`01`, `02`, … `10`).

## Docker (recommended)

Docker is the only thing you need to install: FFmpeg and jq are inside the container.

### Requirements

- Docker with the Compose plugin (`docker compose version` should work)
- A bash shell to run `run.sh` (on Windows use WSL or Git Bash, or run the `docker compose` commands below directly)

### Setup

Copy `.env.example` to `.env`, then edit `.env`:

```bash
cp .env.example .env
```

| Variable | Required | Description |
| --- | --- | --- |
| `folder` | Yes | Absolute path to the book's folder. The JSON is written back here |
| `output_file` | No | Name of the JSON file (default `book.json`), replacing any file of that name |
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

Without bash, the same thing is `docker compose build`, then `docker compose run --rm audiobookz`.

To use a different folder for one run: `folder="/path/to/another book" bash run.sh`

The container runs the Bash script, so disc folder names must be lowercase. In the JSON, `root_directory` is `/data`.

The sections below run the scripts directly, without Docker.

## Bash (Linux and macOS)

Requires Bash 4 or later, [FFmpeg](https://ffmpeg.org/) (for `ffprobe`) and [jq](https://jqlang.org/). The Bash that ships with macOS is too old.

```bash
bash extract_file_info.sh --root-path "/path/to/My Book"
bash extract_file_info.sh --root-path "/path/to/My Book" --output-path book.json
```

| Parameter | Required | Description |
| --- | --- | --- |
| `--root-path <dir>` | Yes | The book's folder |
| `--output-path <file>` | No | Write the JSON to this file instead of the screen |
| `-h`, `--help` | No | Show usage |

## PowerShell

Requires PowerShell 7 (`pwsh`) and FFmpeg (for `ffprobe`).

```powershell
.\extract_file_info.ps1 -RootPath "C:\Audiobooks\My Book"
.\extract_file_info.ps1 -RootPath "C:\Audiobooks\My Book" -OutputPath book.json
```

| Parameter | Required | Description |
| --- | --- | --- |
| `-RootPath <dir>` | Yes | The book's folder |
| `-OutputPath <file>` | No | Write the JSON to this file instead of the screen |

## Output

```json
{
  "schema_version": 1,
  "source": "filesystem_and_audio_duration",
  "root_directory": "/path/to/My Book",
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

CI also runs ShellCheck, Hadolint and `docker compose config` validation (the **Lint** workflow), and builds the image and runs it on a sample book (the **Docker Build** workflow). Dependabot proposes weekly updates for the GitHub Actions and the Docker base image.
