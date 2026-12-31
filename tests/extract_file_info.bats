#!/usr/bin/env bats
# Requires: bats, ffmpeg (with ffprobe) and jq.

setup() {
    SCRIPT="$BATS_TEST_DIRNAME/../extract_file_info.sh"
    BOOK="$BATS_TEST_TMPDIR/My Book"
    mkdir -p "$BOOK"
}

run_script() {
    run bash "$SCRIPT" "$@"
}

# make_track <disc directory> <filename> [seconds]
make_track() {
    mkdir -p "$BOOK/$1"
    ffmpeg -v error -f lavfi -i "sine=duration=${3:-1}" "$BOOK/$1/$2"
}

@test "--root-path prints JSON to stdout" {
    make_track "disc 1" "01.wav" 2
    run_script --root-path "$BOOK"
    [ "$status" -eq 0 ]
    jq -e '.schema_version == 1
        and .discs[0].directory == "disc 1"
        and .discs[0].track_count == 1
        and .discs[0].tracks[0].duration_sec == 2' <<< "$output"
}

@test "--output-path writes a file, with parameters in either order" {
    make_track "disc 1" "01.wav"
    run_script --output-path "$BATS_TEST_TMPDIR/out.json" --root-path "$BOOK"
    [ "$status" -eq 0 ]
    jq -e '.discs | length == 1' "$BATS_TEST_TMPDIR/out.json"
}

@test "discs sort by number and tracks by filename" {
    make_track "d10" "01.wav"
    make_track "cd 2" "b.wav"
    make_track "cd 2" "a.wav"
    make_track "disk_1" "01.wav"
    extract
    [ "$status" -eq 0 ]
    jq -e '[.discs[].disc_number] == [1, 2, 10]
        and [.discs[1].tracks[].filename] == ["a.wav", "b.wav"]
        and [.discs[1].tracks[].track_number] == [1, 2]' "$BATS_TEST_TMPDIR/out.json"
}

@test "a file that is not audio has a null duration" {
    mkdir "$BOOK/disc 1"
    head -c 64 /dev/zero > "$BOOK/disc 1/junk.bin"
    run_script --root-path "$BOOK"
    [ "$status" -eq 0 ]
    jq -e '.discs[0].tracks[0].duration_sec == null' <<< "$output"
}

@test "capitalised disc folders are recognised" {
    make_track "Disc 1" "01.wav"
    run_script --root-path "$BOOK"
    [ "$status" -eq 0 ]
}

@test "positional arguments are rejected" {
    run_script "$BOOK"
    [ "$status" -eq 2 ]
    [[ "$output" == *"Unknown argument"* ]]
}

@test "--root-path is required" {
    run_script
    [ "$status" -eq 2 ]
    [[ "$output" == *"Missing required parameter"* ]]
}

@test "a parameter without a value is rejected" {
    run_script --root-path
    [ "$status" -eq 2 ]
    run_script --root-path "$BOOK" --output-path
    [ "$status" -eq 2 ]
    run_script --root-path --output-path out.json
    [ "$status" -eq 2 ]
}

@test "--help prints usage" {
    run_script --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
}

@test "a root path that does not exist fails" {
    run_script --root-path "$BOOK/missing"
    [ "$status" -eq 1 ]
    [[ "$output" == *"not a directory"* ]]
}

@test "a root with no disc folders fails" {
    run_script --root-path "$BOOK"
    [ "$status" -eq 1 ]
    [[ "$output" == *"No disc directories"* ]]
}

# Fills each named folder with a placeholder track.
make_folders() {
    for folder in "$@"; do
        mkdir -p "$BOOK/$folder"
        : > "$BOOK/$folder/01.bin"
    done
}

# Runs with the JSON in a file, leaving warnings in $output.
extract() {
    run_script --root-path "$BOOK" --output-path "$BATS_TEST_TMPDIR/out.json"
}

@test "loosely named disc folders are numbered and sorted" {
    make_folders 1 2 03 04 5 six Disc7 D8 "d 09" CD-10 "disk eleven" Twenty-One twelve 13 14 15 16 17 18 19 20
    extract
    [ "$status" -eq 0 ]
    jq -e '[.discs[].disc_number] == [range(1; 22)]' "$BATS_TEST_TMPDIR/out.json"
    [[ "$output" != *"Warning"* ]]
}

@test "unrecognised folders and missing discs are reported" {
    make_folders 1 3 extras
    extract
    [ "$status" -eq 0 ]
    [[ "$output" == *"ignoring folder 'extras'"* ]]
    [[ "$output" == *"no folder for disc 2"* ]]
}

@test "two folders for the same disc are an error" {
    make_folders 1 "disc one"
    extract
    [ "$status" -eq 1 ]
    [[ "$output" == *"both disc 1"* ]]
}
