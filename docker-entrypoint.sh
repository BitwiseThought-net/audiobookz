#!/bin/bash
# Container entrypoint: read the audiobook in /data and write the JSON back into it.
# Any arguments are passed to extract_file_info.sh instead.
set -euo pipefail

# Paths are overridable (used by the tests); defaults match the container.
APP_SCRIPT="${APP_SCRIPT:-/app/extract_file_info.sh}"
DATA_DIR="${DATA_DIR:-/data}"

if [[ $# -gt 0 ]]; then
    exec bash "$APP_SCRIPT" "$@"
fi

# A .env file saved on Windows may leave a carriage return on each value.
output_file="${output_file:-audiobook.json}"
output_file="${output_file//$'\r'/}"
PUID="${PUID:-}"
PUID="${PUID//$'\r'/}"
PGID="${PGID:-}"
PGID="${PGID//$'\r'/}"

bash "$APP_SCRIPT" --root-path "$DATA_DIR" --output-path "$DATA_DIR/$output_file" >/dev/null

# Hand the file to the host user instead of root, if requested.
if [[ -n "$PUID" ]]; then
    chown "$PUID:${PGID:-$PUID}" "$DATA_DIR/$output_file" 2>/dev/null || true
fi

echo "Wrote $output_file to your audiobook folder."
