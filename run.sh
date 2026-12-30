#!/bin/bash
# Extracts the track information, then builds the MusicBrainz page, using .env.
# Arguments match run.ps1.

usage="Usage: $0 [--build]"
build=false
for argument in "$@"; do
    case "$argument" in
        --build) build=true ;;
        -h|--help) echo "$usage"; exit 0 ;;
        *) echo "Unknown argument: $argument" >&2; echo "$usage" >&2; exit 2 ;;
    esac
done

if "$build"; then
    docker compose build || exit
fi

docker compose run --rm audiobookz || exit

docker compose run --rm seed || {
    status=$?
    echo "The JSON file was written, but the MusicBrainz page was not. Fix the problem above and run this again." >&2
    exit "$status"
}
echo "Done. Open the .musicbrainz.html file in your audiobook's folder."
