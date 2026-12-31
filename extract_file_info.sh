#!/usr/bin/env bash
set -euo pipefail

ROOT_PATH=""
OUTPUT_PATH=""

usage() {
    echo "Usage: $0 --root-path <audiobook-directory> [--output-path <output.json>]"
}

die_usage() {
    echo "$1" >&2
    usage >&2
    exit 2
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --root-path|--output-path)
            [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || die_usage "Missing value for $1"
            if [[ "$1" == "--root-path" ]]; then
                ROOT_PATH="$2"
            else
                OUTPUT_PATH="$2"
            fi
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die_usage "Unknown argument: $1"
            ;;
    esac
done

if [[ -z "$ROOT_PATH" ]]; then
    die_usage "Missing required parameter: --root-path"
fi

if [[ ! -d "$ROOT_PATH" ]]; then
    echo "Root path is not a directory: $ROOT_PATH" >&2
    exit 1
fi

if ! command -v ffprobe >/dev/null 2>&1; then
    echo "ffprobe was not found in PATH. Install FFmpeg and ensure ffprobe is available." >&2
    exit 1
fi

# jq is used for reliable JSON construction and escaping.
if ! command -v jq >/dev/null 2>&1; then
    echo "jq was not found in PATH. Install jq." >&2
    exit 1
fi

ROOT_PATH="$(cd "$ROOT_PATH" && pwd)"

# Accepts 7, 07, "seven", "twenty-one", optionally after disc, disk, cd or d.
# Prints the number, or fails if the name is not a disc folder.
get_disc_number() {
    local name="${1,,}" i j
    local ones=(one two three four five six seven eight nine ten eleven twelve
        thirteen fourteen fifteen sixteen seventeen eighteen nineteen)
    local tens=(twenty thirty forty fifty sixty seventy eighty ninety)

    name="${name#"${name%%[![:space:]]*}"}"
    name="${name%"${name##*[![:space:]]}"}"
    if [[ "$name" =~ ^(disc|disk|cd|d)[[:space:]_.-]*(.+)$ ]]; then
        name="${BASH_REMATCH[2]}"
    fi

    if [[ "$name" =~ ^[0-9]{1,3}$ ]]; then
        # 10# stops a leading zero from meaning octal.
        ((10#$name > 0)) || return 1
        echo "$((10#$name))"
        return 0
    fi

    for i in "${!ones[@]}"; do
        if [[ "$name" == "${ones[i]}" ]]; then
            echo "$((i + 1))"
            return 0
        fi
    done

    for i in "${!tens[@]}"; do
        if [[ "$name" == "${tens[i]}" ]]; then
            echo "$(((i + 2) * 10))"
            return 0
        fi
        for j in {0..8}; do
            if [[ "$name" =~ ^${tens[i]}[[:space:]_.-]*${ones[j]}$ ]]; then
                echo "$(((i + 2) * 10 + j + 1))"
                return 0
            fi
        done
    done

    return 1
}

# Find immediate child directories, identify disc directories, and sort
# numerically by disc number.
mapfile -t DISC_LINES < <(
    find "$ROOT_PATH" -mindepth 1 -maxdepth 1 -type d -print0 |
        while IFS= read -r -d '' dir; do
            name="$(basename "$dir")"
            if number="$(get_disc_number "$name")"; then
                printf '%s\t%s\t%s\n' "$number" "$name" "$dir"
            elif [[ "$name" != .* ]]; then
                echo "Warning: ignoring folder '$name': no disc number recognised." >&2
            fi
        done |
        sort -t $'\t' -k1,1n -k2,2
)

if [[ "${#DISC_LINES[@]}" -eq 0 ]]; then
    echo "No disc directories were found. Expected names such as '1', '02', 'three' or 'Disc 4'." >&2
    exit 1
fi

# Two folders for one disc would silently make an extra disc; a gap may mean one is missing.
previous_number=0
previous_name=""
for line in "${DISC_LINES[@]}"; do
    IFS=$'\t' read -r number name _ <<< "$line"
    if ((number == previous_number)); then
        echo "Folders '$previous_name' and '$name' are both disc $number. Rename or remove one." >&2
        exit 1
    fi
    if ((number > previous_number + 1)); then
        echo "Warning: no folder for disc $((previous_number + 1)) (before '$name')." >&2
    fi
    previous_number=$number
    previous_name=$name
done

DISCS_JSON='[]'

for line in "${DISC_LINES[@]}"; do
    IFS=$'\t' read -r DISC_NUMBER DISC_NAME DISC_PATH <<< "$line"

    TRACKS_JSON='[]'
    TRACK_NUMBER=1

    # Sort filenames alphabetically using the current locale. Set LC_ALL=C
    # below for deterministic byte-wise ordering.
    mapfile -d '' FILES < <(
        find "$DISC_PATH" -mindepth 1 -maxdepth 1 -type f -print0 |
            LC_ALL=C sort -z
    )

    for file in "${FILES[@]}"; do
        filename="$(basename "$file")"

        duration="$(ffprobe \
            -v error \
            -show_entries format=duration \
            -of default=noprint_wrappers=1:nokey=1 \
            -- "$file" 2>/dev/null || true)"

        if [[ "$duration" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
            # jq preserves the duration as a JSON number.
            TRACKS_JSON="$(
                jq -c \
                    --arg filename "$filename" \
                    --argjson duration "$duration" \
                    --argjson track_number "$TRACK_NUMBER" \
                    '. + [{
                        track_number: $track_number,
                        filename: $filename,
                        duration_sec: ($duration * 1000 | round / 1000)
                    }]' <<< "$TRACKS_JSON"
            )"
        else
            TRACKS_JSON="$(
                jq -c \
                    --arg filename "$filename" \
                    --argjson track_number "$TRACK_NUMBER" \
                    '. + [{
                        track_number: $track_number,
                        filename: $filename,
                        duration_sec: null
                    }]' <<< "$TRACKS_JSON"
            )"
        fi

        ((TRACK_NUMBER++))
    done

    TRACK_COUNT=$((TRACK_NUMBER - 1))

    DISCS_JSON="$(
        jq -c \
            --argjson disc_number "$DISC_NUMBER" \
            --arg directory "$DISC_NAME" \
            --argjson track_count "$TRACK_COUNT" \
            --argjson tracks "$TRACKS_JSON" \
            '. + [{
                disc_number: $disc_number,
                directory: $directory,
                track_count: $track_count,
                tracks: $tracks
            }]' <<< "$DISCS_JSON"
    )"
done

OUTPUT="$(
    jq -n \
        --arg root_directory "$ROOT_PATH" \
        --argjson discs "$DISCS_JSON" \
        '{
            schema_version: 1,
            source: "filesystem_and_audio_duration",
            root_directory: $root_directory,
            metadata_authority: {
                track_order: "alphabetical_filename_order_within_disc",
                track_count: "number_of_files_in_disc_directory",
                duration: "ffprobe_audio_duration",
                filenames: "informational_only",
                embedded_tags: "not_used",
                cd_database_metadata: "not_used"
            },
            discs: $discs
        }'
)"

if [[ -n "$OUTPUT_PATH" ]]; then
    printf '%s\n' "$OUTPUT" > "$OUTPUT_PATH"
    echo "Wrote $OUTPUT_PATH"
else
    printf '%s\n' "$OUTPUT"
fi
