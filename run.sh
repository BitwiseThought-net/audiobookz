#!/bin/bash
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

docker compose run --rm audiobookz
