#!/bin/bash

if [ "${1:-}" = "--build" ]; then
    docker compose build && docker compose run --rm audiobookz
else
    docker compose run --rm audiobookz
fi
