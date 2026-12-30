#!/usr/bin/env bash
# Turns the JSON from extract_file_info into an HTML page that pre-fills the
# MusicBrainz "Add release" form. Requires jq, plus curl for --isbn.
set -euo pipefail

usage() {
    echo "Usage: $0 [--json-path <file.json>] (--isbn <isbn> | --title <title> --author <name>)"
    echo "       [--narrator <name>] [--language <ISO 639-3>] [--output-path <file.html>]"
    echo "--json-path defaults to the file named by folder and output_file in .env."
    echo "--isbn looks up details on Open Library. --title, --author and --narrator override it."
    echo "isbn, title, author and narrator can also be set in .env."
}

die_usage() {
    echo "$1" >&2
    usage >&2
    exit 2
}

json_path="" language="eng" output_path=""
# Keep any values from the environment (how the Docker service passes .env on).
title="${title:-}" author="${author:-}" narrator="${narrator:-}" isbn="${isbn:-}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --json-path|--title|--author|--narrator|--language|--output-path|--isbn)
            [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || die_usage "Missing value for $1"
            name="${1#--}"
            printf -v "${name//-/_}" '%s' "$2"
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

# The value of a setting: from the environment if set, else from .env, as Compose does.
setting() {
    local name="$1" line value=""
    if [[ -n "${!name:-}" ]]; then
        printf '%s' "${!name}"
        return
    fi
    local env_file
    env_file="$(dirname -- "${BASH_SOURCE[0]}")/.env"
    [[ -f "$env_file" ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^[[:space:]]*${name}[[:space:]]*=[[:space:]]*(.*)$ ]] || continue
        value="${BASH_REMATCH[1]}"
        if [[ "$value" =~ ^\"([^\"]*)\" || "$value" =~ ^\'([^\']*)\' ]]; then
            value="${BASH_REMATCH[1]}"
        else
            value="${value%%[[:space:]]#*}"
            value="${value%"${value##*[![:space:]]}"}"
        fi
    done < "$env_file"
    printf '%s' "$value"
}

# Arguments win; otherwise these come from the environment or .env.
for key in isbn title author narrator; do
    if [[ -z "${!key}" ]]; then
        printf -v "$key" '%s' "$(setting "$key")"
    fi
done

if [[ -z "$json_path" ]]; then
    folder_setting="$(setting folder)"
    [[ -n "$folder_setting" ]] || die_usage "Pass --json-path, or set folder in .env"
    file_setting="$(setting output_file)"
    # A relative folder is relative to the project, where .env is.
    if [[ "$folder_setting" != /* && ! "$folder_setting" =~ ^([A-Za-z]:|\\) ]]; then
        folder_setting="$(dirname -- "${BASH_SOURCE[0]}")/$folder_setting"
    fi
    json_path="${folder_setting%/}/${file_setting:-audiobook.json}"
    echo "JSON:     $json_path"
fi
if [[ -n "$isbn" ]]; then
    isbn="${isbn//[- ]/}"
    isbn="${isbn^^}"
    [[ "$isbn" =~ ^([0-9]{9}[0-9X]|[0-9]{13})$ ]] || die_usage "--isbn must be 10 or 13 characters"
else
    [[ -n "$title" ]] || die_usage "Missing required parameter: --title (or use --isbn, or set it in .env)"
    [[ -n "$author" ]] || die_usage "Missing required parameter: --author (or use --isbn, or set it in .env)"
fi
[[ -f "$json_path" ]] || { echo "JSON file not found: $json_path" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "jq was not found in PATH. Install jq." >&2; exit 1; }
output_path="${output_path:-${json_path%.json}.musicbrainz.html}"

# Overridable so the tests can run without the network.
OPENLIBRARY_URL="${OPENLIBRARY_URL:-https://openlibrary.org}"

fetch() {
    curl -fsSL --max-time 30 \
        -A "audiobookz (https://github.com/BitwiseThought-net/audiobookz)" \
        "$OPENLIBRARY_URL$1.json"
}

authors='[]'
if [[ -n "$author" ]]; then
    authors="$(jq -n --arg name "$author" '[$name]')"
fi

# Anything not given on the command line is looked up by ISBN.
if [[ -n "$isbn" && ( -z "$title" || -z "$author" || -z "$narrator" ) ]]; then
    command -v curl >/dev/null 2>&1 || { echo "curl was not found in PATH. Install curl." >&2; exit 1; }
    if edition="$(fetch "/isbn/$isbn")"; then
        if [[ -z "$title" ]]; then
            title="$(jq -r '[.title, .subtitle] | map(select(. != null and . != "")) | join(": ")' <<< "$edition")"
        fi
        if [[ -z "$narrator" ]]; then
            narrator="$(jq -r '
                [.contributors[]? | select(.role // "" | test("narrat|read"; "i")) | .name]
                | if length == 0 then
                    [$by | capture("(?:read|narrated) by (?<name>[^;,\\[\\]]+)"; "i") | .name | sub("[. ]+$"; "")]
                  else . end
                | join(" & ")' --arg by "$(jq -r '.by_statement // ""' <<< "$edition")" <<< "$edition")"
        fi
        if [[ -z "$author" ]]; then
            keys="$(jq -r '.authors[]?.key' <<< "$edition")"
            # Some editions list authors only on the work they belong to.
            if [[ -z "$keys" ]]; then
                work="$(jq -r '.works[0].key // empty' <<< "$edition")"
                if [[ -n "$work" ]] && record="$(fetch "$work")"; then
                    keys="$(jq -r '.authors[]?.author.key' <<< "$record")"
                fi
            fi
            for key in $keys; do
                record="$(fetch "$key")" || continue
                authors="$(jq --argjson record "$record" '. + [$record.name // empty]' <<< "$authors")"
            done
        fi
    else
        echo "Could not look up ISBN $isbn on Open Library." >&2
    fi
fi

author="$(jq -r 'join(" & ")' <<< "$authors")"
[[ -n "$title" ]] || { echo "No title found for this ISBN. Pass --title." >&2; exit 1; }
[[ -n "$author" ]] || { echo "No author found for this ISBN. Pass --author." >&2; exit 1; }
echo "Title:    $title"
echo "Author:   $author"
echo "Narrator: ${narrator:-(none)}"

html="$(jq -r \
    --arg title "$title" --argjson authors "$authors" --arg isbn "$isbn" \
    --arg narrator "$narrator" --arg language "$language" '
    def field($name; $value):
        "<input type=\"hidden\" name=\"\($name)\" value=\"\($value | tostring | @html)\">";

    if .schema_version != 1 or (.discs | length) == 0 then
        error("not a JSON file from extract_file_info")
    else . end
    | .discs as $discs
    | "<!DOCTYPE html>",
      "<meta charset=\"utf-8\">",
      "<title>Add to MusicBrainz: \($title | @html)</title>",
      "<h1>\($title | @html)</h1>",
      "<p>\($discs | length) discs, \([$discs[].tracks[]] | length) tracks. Nothing is saved until you submit on MusicBrainz.</p>",
      "<form action=\"https://musicbrainz.org/release/add\" method=\"post\" accept-charset=\"utf-8\">",
      field("name"; $title),
      field("type"; "Other"),
      field("type"; "Audiobook"),
      field("status"; "official"),
      field("language"; $language),
      (if $language == "eng" then field("script"; "Latn") else empty end),
      (($authors + (if $narrator != "" and ($authors | index($narrator)) == null then [$narrator] else [] end)) as $names
        | range($names | length) as $i
        | "artist_credit.names.\($i)" as $p
        | field("\($p).name"; $names[$i]),
          field("\($p).artist.name"; $names[$i]),
          (if $i == ($names | length) - 1 then empty
           elif $i == ($authors | length) - 1 then field("\($p).join_phrase"; " read by ")
           else field("\($p).join_phrase"; " & ")
           end)),
      ($discs | to_entries[] | .key as $m
        # Part numbers run on across discs.
        | ([$discs[:$m][].tracks[]] | length) as $before
        | field("mediums.\($m).format"; "CD"),
          (.value.tracks | to_entries[] | .key as $t
            | "mediums.\($m).track.\($t)" as $p
            | field("\($p).number"; $t + 1),
              field("\($p).name"; "Part \($before + $t + 1)"),
              (if .value.duration_sec != null then
                  field("\($p).length"; .value.duration_sec * 1000 | round)
               else empty end))),
      field("edit_note"; (if $isbn != "" then "ISBN \($isbn). " else "" end) + "Track lengths measured with ffprobe from a rip of the CDs, using https://github.com/BitwiseThought-net/audiobookz"),
      "<button type=\"submit\">Open in the MusicBrainz release editor</button>",
      "</form>"
' "$json_path")"

printf '%s\n' "$html" > "$output_path"
echo "Wrote $output_path"
