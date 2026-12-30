#!/usr/bin/env bats
# Uses a stand-in for docker. The PowerShell test is skipped without pwsh.

setup() {
    ROOT="$BATS_TEST_DIRNAME/.."
    export LOG="$BATS_TEST_TMPDIR/docker.log"
    mkdir "$BATS_TEST_TMPDIR/bin"
    # Fails when the last argument matches $FAIL.
    cat > "$BATS_TEST_TMPDIR/bin/docker" <<'STUB'
#!/bin/sh
echo "$*" >> "$LOG"
for last; do :; done
[ "$last" != "${FAIL:-}" ]
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/docker"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

ran() {
    diff <(printf '%s\n' "$@") "$LOG"
}

# check <command...>: the behaviour both run scripts share.
check() {
    run "$@"
    [ "$status" -eq 0 ]
    ran "compose run --rm audiobookz" "compose run --rm seed"

    : > "$LOG"
    run "$@" --build
    [ "$status" -eq 0 ]
    ran "compose build" "compose run --rm audiobookz" "compose run --rm seed"

    : > "$LOG"
    FAIL=audiobookz run "$@"
    [ "$status" -ne 0 ]
    ran "compose run --rm audiobookz"

    : > "$LOG"
    FAIL=seed run "$@"
    [ "$status" -ne 0 ]
    [[ "$output" == *"JSON file was written"* ]]
}

@test "run.sh extracts, then builds the MusicBrainz page" {
    check bash "$ROOT/run.sh"
}

@test "run.ps1 does the same" {
    command -v pwsh >/dev/null || skip "pwsh is not installed"
    check pwsh -NoProfile -File "$ROOT/run.ps1"
}
