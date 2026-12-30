#!/usr/bin/env bats
# Requires: bats, jq, curl and python3. The PowerShell tests also need pwsh, and are skipped without it.

setup() {
    # Run copies of the scripts, so a developer's own .env is never read.
    ROOT="$BATS_TEST_TMPDIR/scripts"
    mkdir -p "$ROOT"
    cp "$BATS_TEST_DIRNAME"/../*.{sh,ps1} "$ROOT"
    unset folder output_file isbn title author narrator
    JSON="$BATS_TEST_TMPDIR/book.json"
    cat > "$JSON" <<'JSON'
{"schema_version": 1, "discs": [
  {"tracks": [{"duration_sec": 178.56}, {"duration_sec": null}]},
  {"tracks": [{"duration_sec": 2}]}
]}
JSON
    OUT="$BATS_TEST_TMPDIR/book.musicbrainz.html"
}

seed() {
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON" --title "A & B" --author "Writer" "$@"
}

has_field() {
    grep -qF "name=\"$1\" value=\"$2\"" "$OUT"
}

@test "writes release, disc and track fields" {
    seed --narrator "Reader"
    [ "$status" -eq 0 ]
    has_field "name" "A &amp; B"
    has_field "type" "Audiobook"
    has_field "artist_credit.names.0.join_phrase" " read by "
    has_field "artist_credit.names.1.name" "Reader"
    has_field "mediums.0.track.0.length" "178560"
    has_field "mediums.1.track.0.name" "Part 3"
    ! grep -qF 'mediums.0.track.1.length' "$OUT"
}

@test "a narrator is optional" {
    seed
    [ "$status" -eq 0 ]
    ! grep -qF 'artist_credit.names.1' "$OUT"
}

@test "--author is required" {
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON" --title "T"
    [ "$status" -eq 2 ]
}

@test "other JSON is rejected" {
    echo '{}' > "$JSON"
    seed
    [ "$status" -ne 0 ]
    [ ! -e "$OUT" ]
}

@test "the PowerShell script writes the same page" {
    command -v pwsh >/dev/null || skip "pwsh is not installed"
    seed --narrator "Reader"
    pwsh -NoProfile -File "$ROOT/musicbrainz_seed.ps1" --json-path "$JSON" --title "A & B" \
        --author "Writer" --narrator "Reader" --output-path "$BATS_TEST_TMPDIR/ps.html"
    diff <(cat "$OUT") <(sed '1s/^\xef\xbb\xbf//; s/\r$//' "$BATS_TEST_TMPDIR/ps.html")
}

# A local stand-in for Open Library.
start_open_library() {
    local web="$BATS_TEST_TMPDIR/web"
    mkdir -p "$web/isbn" "$web/works" "$web/authors"
    echo '{"title": "Found", "subtitle": "A Tale", "works": [{"key": "/works/W1"}],
           "by_statement": "by them ; read by Some Reader."}' > "$web/isbn/9780000000002.json"
    echo '{"authors": [{"author": {"key": "/authors/A1"}}, {"author": {"key": "/authors/A2"}}]}' > "$web/works/W1.json"
    echo '{"name": "Zoë One"}' > "$web/authors/A1.json"
    echo '{"name": "Two"}' > "$web/authors/A2.json"
    local port=$((20000 + RANDOM % 20000))
    python3 -m http.server "$port" --bind 127.0.0.1 --directory "$web" >/dev/null 2>&1 3>&- &
    SERVER=$!
    export OPENLIBRARY_URL="http://127.0.0.1:$port"
    export no_proxy=127.0.0.1
    for _ in {1..50}; do
        curl -fs "$OPENLIBRARY_URL/authors/A1.json" >/dev/null && return
        sleep 0.1
    done
    return 1
}

teardown() {
    [ -z "${SERVER:-}" ] || kill "$SERVER"
}

lookup() {
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON" --isbn "978-0-00-000000-2" "$@"
}

@test "--isbn finds the title, authors and narrator" {
    start_open_library
    lookup
    [ "$status" -eq 0 ]
    has_field "name" "Found: A Tale"
    has_field "artist_credit.names.0.name" "Zoë One"
    has_field "artist_credit.names.0.join_phrase" " &amp; "
    has_field "artist_credit.names.1.join_phrase" " read by "
    has_field "artist_credit.names.2.name" "Some Reader"
}

@test "given values override the ISBN lookup" {
    start_open_library
    lookup --title "Mine" --author "Me"
    [ "$status" -eq 0 ]
    has_field "name" "Mine"
    has_field "artist_credit.names.0.name" "Me"
    ! grep -qF 'Two' "$OUT"
}

@test "an unknown ISBN fails unless title and author are given" {
    start_open_library
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON" --isbn 9780000000019
    [ "$status" -eq 1 ]
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON" --isbn 9780000000019 --title T --author A
    [ "$status" -eq 0 ]
}

@test "the PowerShell script finds the same details" {
    command -v pwsh >/dev/null || skip "pwsh is not installed"
    start_open_library
    lookup
    pwsh -NoProfile -File "$ROOT/musicbrainz_seed.ps1" --json-path "$JSON" --isbn 978-0-00-000000-2 \
        --output-path "$BATS_TEST_TMPDIR/ps.html"
    # The two escape accented letters differently, so compare the decoded pages.
    decode() { python3 -c 'import html,sys; print(html.unescape(open(sys.argv[1], encoding="utf-8-sig").read().strip()))' "$1"; }
    diff <(decode "$OUT") <(decode "$BATS_TEST_TMPDIR/ps.html")
}

# Both versions of each script must accept the same options.
@test "the Bash and PowerShell scripts take the same arguments" {
    command -v pwsh >/dev/null || skip "pwsh is not installed"
    for name in extract_file_info musicbrainz_seed run; do
        diff <(cd "$ROOT" && bash "$name.sh" --help | grep -oE -- '--[a-z-]+' | sort -u) \
             <(cd "$ROOT" && pwsh -NoProfile -File "$name.ps1" --help | grep -oE -- '--[a-z-]+' | sort -u)
    done
}

# Copies the scripts beside a test .env, so a real one is never read.
use_env_file() {
    PROJECT="$BATS_TEST_TMPDIR/project"
    mkdir -p "$PROJECT" "$BATS_TEST_TMPDIR/My Audiobook"
    cp "$ROOT"/musicbrainz_seed.{sh,ps1} "$PROJECT"
    cp "$JSON" "$BATS_TEST_TMPDIR/My Audiobook/named.json"
    printf 'folder=%s\r\noutput_file="named.json"\r\n' "$BATS_TEST_TMPDIR/My Audiobook" > "$PROJECT/.env"
    unset folder output_file
    FROM_ENV="$BATS_TEST_TMPDIR/My Audiobook/named.musicbrainz.html"
}

@test ".env supplies the JSON file" {
    use_env_file
    run bash "$PROJECT/musicbrainz_seed.sh" --title T --author A
    [ "$status" -eq 0 ]
    [ -f "$FROM_ENV" ]
}

@test "--json-path overrides .env" {
    use_env_file
    run bash "$PROJECT/musicbrainz_seed.sh" --json-path "$JSON" --title T --author A
    [ "$status" -eq 0 ]
    [ -f "$OUT" ]
    [ ! -e "$FROM_ENV" ]
}

@test "without .env, --json-path is required" {
    use_env_file
    rm "$PROJECT/.env"
    run bash "$PROJECT/musicbrainz_seed.sh" --title T --author A
    [ "$status" -eq 2 ]
}

@test "the PowerShell script reads .env the same way" {
    command -v pwsh >/dev/null || skip "pwsh is not installed"
    use_env_file
    pwsh -NoProfile -File "$PROJECT/musicbrainz_seed.ps1" --title T --author A
    [ -f "$FROM_ENV" ]
}

@test ".env supplies the title, author and narrator, and arguments override it" {
    printf 'title="From Env #1"\nauthor=Patrick O'"'"'Env\nnarrator=Env Reader # comment\n' > "$ROOT/.env"
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON"
    [ "$status" -eq 0 ]
    has_field "name" "From Env #1"
    has_field "artist_credit.names.0.name" "Patrick O&apos;Env"
    has_field "artist_credit.names.1.name" "Env Reader"
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON" --title Mine
    has_field "name" "Mine"
}

@test ".env supplies the ISBN, and its values override the lookup" {
    start_open_library
    printf 'isbn=978-0-00-000000-2\ntitle=From Env\n' > "$ROOT/.env"
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON"
    [ "$status" -eq 0 ]
    has_field "name" "From Env"
    has_field "artist_credit.names.0.name" "Zoë One"
}

@test "the PowerShell script reads the details from .env the same way" {
    command -v pwsh >/dev/null || skip "pwsh is not installed"
    printf 'title="From Env #1"\nauthor=Writer\nnarrator=Env Reader # comment\n' > "$ROOT/.env"
    run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON"
    pwsh -NoProfile -File "$ROOT/musicbrainz_seed.ps1" --json-path "$JSON" --output-path "$BATS_TEST_TMPDIR/ps.html"
    diff <(cat "$OUT") <(sed '1s/^\xef\xbb\xbf//; s/\r$//' "$BATS_TEST_TMPDIR/ps.html")
}

# The Docker "seed" service passes .env settings as environment variables.
@test "title, author and narrator are read from the environment" {
    title="Env Title" author="Env Author" narrator="Env Reader" \
        run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON"
    [ "$status" -eq 0 ]
    has_field "name" "Env Title"
    has_field "artist_credit.names.0.name" "Env Author"
    has_field "artist_credit.names.1.name" "Env Reader"
}

@test "the ISBN is read from the environment" {
    start_open_library
    isbn=978-0-00-000000-2 run bash "$ROOT/musicbrainz_seed.sh" --json-path "$JSON"
    [ "$status" -eq 0 ]
    has_field "name" "Found: A Tale"
}
