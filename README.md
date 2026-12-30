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

## How it works

1. [Organise](#folder-layout) your ripped discs into folders.
2. [Run](#quick-start-with-docker) one command, which extracts the track information to a JSON file and builds a MusicBrainz page from it.
3. [Submit](#submit-it) that page to MusicBrainz.

You can run the tools [with Docker](#setup-with-docker-recommended) or [without it](#setup-without-docker). Every script comes in a Bash (`.sh`) and a PowerShell (`.ps1`) version, and both take the same arguments.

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

- Disc folders are named `disc`, `disk`, `d` or `cd` followed by a number, optionally separated by spaces, `.`, `_` or `-` (`disc 1`, `Disk_2`, `d3`, `CD-04`). Other folders are ignored.
- Every file in a disc folder counts as a track, so remove cover art, logs and cue sheets first.
- Tracks are numbered in filename order, so zero-pad the numbers (`01`, `02`, … `10`).

## Setup with Docker (recommended)

You only need Docker with the Compose plugin (`docker compose version` should work). Everything else is inside the container.

Copy `.env.example` to `.env`, then edit `.env`:

```
cp .env.example .env
```

| Variable | Required | Description |
| --- | --- | --- |
| `folder` | Yes | Absolute path to the audiobook's folder. Results are written back here |
| `output_file` | No | Name of the JSON file (default `audiobook.json`), replacing any file of that name |
| `isbn` | No | ISBN to look up when [adding to MusicBrainz](#2-add-the-audiobook-to-musicbrainz) |
| `title` / `author` / `narrator` | No | Details for MusicBrainz; these override the ISBN lookup |
| `PUID` / `PGID` | No | Your user and group IDs (`id -u`, `id -g`), so the JSON file is owned by you instead of root |

To use a different folder for one run, set `folder` in your shell, which overrides `.env`:

```bash
folder="/path/to/another audiobook" bash run.sh
```

```powershell
$env:folder = "C:\Audiobooks\Another Audiobook"
.\run.ps1
Remove-Item Env:folder
```

## Quick start with Docker

After [setting up `.env`](#setup-with-docker-recommended), including the audiobook's `isbn`, or its `title` and `author`, run one command. The first time, and after updating the project, add `--build`:

```bash
bash run.sh --build
```

```powershell
.\run.ps1 --build
```

After that, leave it off. Two files are written to the audiobook's folder: `audiobook.json` (or your `output_file`) and a `.musicbrainz.html` page to [submit](#submit-it). On Linux, the HTML file is owned by root.

If the page can't be built, for example because the ISBN isn't on Open Library, the JSON file is still written. Add `title` and `author` to `.env` and run the command again.

| Argument | Required | Description |
| --- | --- | --- |
| `--build` | No | Rebuild the image before running |
| `-h`, `--help` | No | Show usage |

To build only the page again, for example after changing the details in `.env`:

```
docker compose run --rm seed
```

## Setup without Docker

| Version | Requires |
| --- | --- |
| Bash | Bash 4 or later (the one that ships with macOS is too old), [FFmpeg](https://ffmpeg.org/) (for `ffprobe`), [jq](https://jqlang.org/), and curl for ISBN lookups |
| PowerShell | PowerShell 7 (`pwsh`) and FFmpeg |

FFmpeg is only needed to extract track information.

If Windows blocks a PowerShell script, run it with `powershell -ExecutionPolicy Bypass -File` followed by the script and its arguments.

The next two sections run each step yourself.

## 1. Extract the track information

This step on its own, without Docker:

```bash
bash extract_file_info.sh --root-path "/path/to/My Audiobook" --output-path audiobook.json
```

```powershell
.\extract_file_info.ps1 --root-path "C:\Audiobooks\My Audiobook" --output-path audiobook.json
```

| Argument | Required | Description |
| --- | --- | --- |
| `--root-path <dir>` | Yes | The audiobook's folder |
| `--output-path <file>` | No | Write the JSON to this file instead of the screen |
| `-h`, `--help` | No | Show usage |

## 2. Add the audiobook to MusicBrainz

`musicbrainz_seed` turns the JSON into an HTML page that pre-fills the MusicBrainz "Add release" form. MusicBrainz Picard can't import the JSON itself.

Give it an ISBN, and it looks up the title, author and narrator on [Open Library](https://openlibrary.org/). Or give the title and author yourself. Anything you give overrides the lookup. Narrators are often missing from Open Library, so check the details it prints.

You can also set `isbn`, `title`, `author` and `narrator` in [`.env`](#setup-with-docker-recommended), with or without Docker, and then run the script with no arguments. An argument wins over a shell variable, which wins over `.env`, which wins over the ISBN lookup. Update or clear these values when you change to another audiobook.

If `.env` sets `folder`, the scripts find the JSON file there, named by `output_file`, so you can leave out `--json-path`. Variables set in your shell override `.env`.

```bash
bash musicbrainz_seed.sh --isbn 9780000000000
bash musicbrainz_seed.sh --json-path audiobook.json --isbn 9780000000000
bash musicbrainz_seed.sh --json-path audiobook.json --title "Book Title" --author "Author Name" --narrator "Narrator Name"
```

```powershell
.\musicbrainz_seed.ps1 --isbn 9780000000000
.\musicbrainz_seed.ps1 --json-path audiobook.json --isbn 9780000000000
.\musicbrainz_seed.ps1 --json-path audiobook.json --title "Book Title" --author "Author Name" --narrator "Narrator Name"
```

| Argument | Required | Description |
| --- | --- | --- |
| `--json-path <file>` | Without `.env` | The JSON file from step 1; overrides `.env` |
| `--isbn <isbn>` | No | ISBN-10 or ISBN-13 to look up |
| `--title <title>` | Without an ISBN | Audiobook title |
| `--author <name>` | Without an ISBN | Author of the book |
| `--narrator <name>` | No | Who reads it; left out if not given or found |
| `--language <code>` | No | ISO 639-3 code (default `eng`) |
| `--output-path <file>` | No | HTML file to write (default: next to the JSON, ending `.musicbrainz.html`) |
| `-h`, `--help` | No | Show usage |

### Submit it

1. Search [MusicBrainz](https://musicbrainz.org/) first, in case this edition is already there.
2. Open the HTML file in a browser, click the button and log in if asked.
3. Check everything, and pick the existing author and narrator on MusicBrainz where they exist. Add the date, label and barcode from the packaging, then submit.

Tracks are named `Part 1`, `Part 2` and so on, as the [audiobook style guide](https://musicbrainz.org/doc/Style/Specific_types_of_releases/Audiobook) asks for releases not split by chapter. If yours is split by chapter, rename them in the editor.

After submitting, drag the audio files into [MusicBrainz Picard](https://picard.musicbrainz.org/) and match them to the new release to tag them.

## JSON format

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

Durations are in seconds. A file whose duration can't be read has `"duration_sec": null`. With Docker, `root_directory` is `/data`.

## Tests

```bash
bats tests/                                              # needs bats, ffmpeg, jq, curl and python3
pwsh -NoProfile -File tests/extract_file_info.tests.ps1  # needs ffmpeg
```

The Bats tests that cover the PowerShell scripts are skipped if `pwsh` isn't installed.

CI runs these tests, ShellCheck, Hadolint and `docker compose config` validation (the **Lint** workflow), and builds the image and runs it on a sample audiobook (the **Docker Build** workflow). Dependabot proposes weekly updates for the GitHub Actions and the Docker base image.
