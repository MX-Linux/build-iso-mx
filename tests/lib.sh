#!/bin/bash
# Shared setup for tests that exercise build-iso functions directly.
# The build script uses optional unset variables and nonzero statuses as control
# flow, so check results explicitly instead of enabling nounset or errexit.
fail() {
    printf 'FAIL %s\n' "$*" >&2
    exit 1
}

assert_eq() {
    [[ $1 == "$2" ]] || fail "$3 (expected '$1', got '$2')"
}

unset CDPATH ASK_PART EXIT_PART RUN_PART SHELL_PART SKIP_PART TEST_PART
unset ASK_STAGE EXIT_STAGE SKIP_STAGE exit_file
REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P) || exit 1
TEST_ROOT=$(mktemp -d --tmpdir build-iso-test.XXXXXXXX) || exit 1
TEST_ROOT=$(realpath "$TEST_ROOT") || exit 1
trap 'rm -rf -- "$TEST_ROOT"' EXIT
cd "$TEST_ROOT" || exit 1
export TMPDIR="$TEST_ROOT" LC_ALL=C

# shellcheck source=../build-iso
source "$REPO_ROOT/build-iso" || fail "Could not load build-iso"

# main locates the build tree relative to $0. Give it a private copy without
# the builder's defaults-local overrides, stage markers or output directories.
prepare_build_tree() {
    local file
    mkdir -p Input Template/{Arch,Fedora} Tools Remaster || fail "Cannot create test tree"
    cp "$REPO_ROOT/build-iso" . || fail "Cannot copy build-iso"
    for file in "$REPO_ROOT"/Input/defaults-* "$REPO_ROOT"/Input/*.regex; do
        [[ $file == */defaults-local ]] && continue
        cp "$file" Input/ || fail "Cannot copy $file"
    done
    : > Input/defaults-local || fail "Cannot initialize local defaults"
    BASH_ARGV0="$TEST_ROOT/build-iso"
    [[ $0 == "$TEST_ROOT/build-iso" ]] || fail "The tests require Bash 5 or newer"
}

# Use the same part filter as do_part, without starting a timer or work.
selected_parts() {
    local part result=()
    for part in {0..22}; do
        if _do_part_ >/dev/null; then
            result+=("$part")
        fi
    done
    local IFS=,
    echo "${result[*]}"
}
