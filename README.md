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

Organizing your own audiobook CDs is a pain, because many physical audiobooks don't have MusicBrainz or CDDB entries, so tools like MusicBrainz or fre:ac can't identify them.

I mean... you COULD use MusicBrainz site and manually enter all the data, like a data-entry BEAST... but who wants to manually enter 10+ fields of each of the dozens of tracks on each of the dozens of CDs, which make up EACH audiobook?

Let's do the math... 10-ish fields * 29-ish tracks * 13-or-so discs, + album info... 
That's 3770 (give or take a thousand-sih) fields to input!

NOPE NOPE NOPE! That's a HARRRD pass.
It's no wonder so many audiobooks go un-listed!

This tool aims to help with all that organizing, by streamlining the collection, organization, and submission of that missing data... 

...or at least as much of it as it can.

You already rip your physical CDs for your own digital storage and consumption, right?

Well after all that ripping, did Picard fail at recognizing your rip? Tired of banging your head on your desk, or explaining the red face-palm mark on your forehead?

This tools read your ripped discs and takes either the ISBN, or the title, author, & narrator, to build a page that pre-fills the MusicBrainz "Add release" form, allowing you to rescan and match your tracks for submission of the AcoustIDs from your ripped files!

Collect your cape, you're now a hero for anyone who needs that data (which could also include future-you!). 🦸

## Quick start

You need [Docker](https://docs.docker.com/get-started/get-docker/) with Docker Compose. Everything else is inside the container.

### 1. Organise your files (you probably already did this)

Put each disc in its own folder under the audiobook's folder:

```
My Audiobook/
├── disc 1/
│   ├── 01.mp3
│   └── 02.mp3
└── disc 2/
    ├── 01.mp3
    └── 02.mp3
```

- Name each disc folder with its number: `1`, `01`, `six`, `disc 7`, `D8`, `d 09` and `CD-10` all work, and you can mix them.
- Watch for warnings about ignored folders or missing disc numbers. Two folders with the same number stop the run.
- Keep only audio files in them, because every file counts as a track.
- Zero-pad the track numbers (`01`, `02`, … `10`), because tracks are ordered by filename.

### 2. Search [MusicBrainz](https://musicbrainz.org/search) first, in case your edition is already there.
We love our musicbrainz.org moderators and curiators... let's not add unnecessary duplicates! That would be embarrassing. Building internet-cred through digital integrity, FTW!

### 3. Fill in `.env`

In the project folder, copy the example file:

```
cp .env.example .env
```

Then edit `.env`:

```
folder="/path/to/My Audiobook folder"
isbn=9780000000000
title="Book Title"
author="Author Name"
narrator="Narrator Name"
```

`folder` is required. Give an `isbn`, or a `title` and `author`. Remove the `#` from each line you use.

### 4. Run it

The first time, and after updating the project:

```bash
bash run.sh --build
```

```powershell
.\run.ps1 --build
```

After that, leave off `--build`. If Windows blocks the script, use `powershell -ExecutionPolicy Bypass -File .\run.ps1 --build`.

### 5. Submit to MusicBrainz

1. Search [MusicBrainz](https://musicbrainz.org/search) AGAIN, to double-check in case your edition is already there.
2. Open the `.musicbrainz.html` file in your audiobook's folder, click the button and log in if asked. (You'll need a free account. Go ahead and treat yourself to one. You deserve it!)
3. Check the details, pick the existing author and narrator where they exist, add the date, label and barcode from the packaging, then submit.

Tracks are named `Part 1`, `Part 2` and so on, following the [audiobook style guide](https://musicbrainz.org/doc/Style/Specific_types_of_releases/Audiobook). If your discs are split by chapter, rename them in the editor.

To tag your files afterwards, drag them into [MusicBrainz Picard](https://picard.musicbrainz.org/) and match them to the new release.

To submit the AcoustIDs, you'll need that MusicBrainz account you used earlier, to connect Picard to it via Picard's "Options" > "Options" > "General" > "MusicBrains Account" ... Make It So!

## Troubleshooting

| Problem | Fix |
| --- | --- |
| "No title found" or "No author found" | Your ISBN isn't on [Open Library](https://openlibrary.org/), or its record is incomplete. Set `title` and `author` in `.env` |
| Narrator is missing | Set `narrator` in `.env`; Open Library often doesn't list one |
| Wrong book's details | Update or clear `isbn`, `title`, `author` and `narrator` in `.env` |
| "No disc directories were found" | Check the [folder names](#1-organise-your-files-you-probably-already-did-this) and the `folder` setting |
| `musicbrainz_seed.sh: No such file or directory` | Run again with `--build` |

After changing only the book details, you can rebuild just the page with `docker compose run --rm seed`.

## Settings

| `.env` setting | Description |
| --- | --- |
| `folder` | The audiobook's folder. Results are written there |
| `isbn` | Looks up the title, author and narrator |
| `title`, `author`, `narrator` | Override the ISBN lookup. Put quotes around a value that contains ` #` |
| `output_file` | Name of the JSON file (default `audiobook.json`) |
| `PUID`, `PGID` | Linux only: your `id -u` and `id -g`, so you own the JSON file. The HTML file is still owned by root |

A variable set in your shell overrides the same setting in `.env`.

## Running without Docker

You need FFmpeg, plus either:

- Bash 4 or later (not the one that ships with macOS), [jq](https://jqlang.org/) and curl
- PowerShell 7 (`pwsh`)

[Set up `.env`](#3-fill-in-env) first. Then extract the track information to that folder, using your `output_file` name if you set one, and build the page:

```bash
bash extract_file_info.sh --root-path "/path/to/My Audiobook" --output-path "/path/to/My Audiobook/audiobook.json"
bash musicbrainz_seed.sh
```

```powershell
.\extract_file_info.ps1 --root-path "C:\Audiobooks\My Audiobook" --output-path "C:\Audiobooks\My Audiobook\audiobook.json"
.\musicbrainz_seed.ps1
```

`musicbrainz_seed` reads `.env`. Its arguments override it:

| Argument | Description |
| --- | --- |
| `--json-path <file>` | The JSON file to use |
| `--isbn`, `--title`, `--author`, `--narrator` | Same as the `.env` settings |
| `--language <code>` | ISO 639-3 code (default `eng`) |
| `--output-path <file>` | Where to write the HTML page |

Run any script with `--help` to see its usage.

## Development

```bash
bats tests/                                              # needs bats, ffmpeg, jq, curl and python3
pwsh -NoProfile -File tests/extract_file_info.tests.ps1  # needs ffmpeg
```

CI also runs ShellCheck, Hadolint and a Docker build.
