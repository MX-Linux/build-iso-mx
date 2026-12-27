#!/bin/bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1
prepare_build_tree

# Stop main at its preview hook and exercise the real handoff to Stage 4.
# The fixture has no packages or themes and never enters a chroot.
do_pretend() {
    assert_eq 3 "${stage:?}" "Update must start at chroot preparation"
    mkdir -p "${sqfs_dir:?}" || fail "Cannot create mock chroot"
    # shellcheck disable=SC2034
    SUDO="" THEME=none
    make_build_dir || fail "Cannot prepare chroot input"
    unset ASK_PART EXIT_PART RUN_PART SHELL_PART SKIP_PART TEST_PART
    # shellcheck disable=SC1091
    source "$sqfs_dir/Build/ENV_IN" || fail "Cannot read chroot input"
    selected_parts > "$TEST_ROOT/selection"
}

check_update() {
    # Give --update a completed bootstrap without hardcoding the profile's version.
    (
        do_pretend() {
            mkdir -p "${output_dir:?}" && touch "$output_dir"/stage-{0..2}.out
        }
        main -p --user-default "$1"
    ) || fail "Cannot create markers for $1"
    : > selection
    (main -p --update --user-default "$1") > update.log 2>&1 || {
        cat update.log
        fail "Update failed for $1"
    }
    assert_eq "$2" "$(<selection)" "Parts enabled for $1"
}

check_update defaults-kde    0,1,11,12,13,18,20,21,22
check_update defaults-arch   0,1,2,11,12,13,18,20,21,22
# Fedora handles removal, addition and local RPMs in parts 8, 9 and 10.
check_update defaults-fedora 0,1,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22
SKIP_PART=11-12 RUN_PART=3-4 check_update defaults-kde 0,1,3,4,13,18,20,21,22
