#!/bin/bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1

check_parts() {
    local TEST_PART=$1
    expand_parts TEST_PART
    assert_eq "$2" "$TEST_PART" "Expansion of $1"
    assert_eq "$2" "$(selected_parts)" "Selection for $1"
}

check_parts 1 1
check_parts 1,2,3,5 1,2,3,5
check_parts 1-3,5 1,2,3,5
check_parts 10-10 10
check_parts 0-2,5,8-11 0,1,2,5,8,9,10,11

# shellcheck disable=SC2034
SKIP_PART=all RUN_PART=2-4,10
expand_parts SKIP_PART RUN_PART
assert_eq 2,3,4,10 "$(selected_parts)" "RUN_PART overrides SKIP_PART"
assert_eq 2,3,4,10 "$(SKIP_PART=a selected_parts)" "Short form of all"
check_parts 5-6 5,6

ASK_STAGE=1-3,5
expand_parts ASK_STAGE
assert_eq 1,2,3,5 "$ASK_STAGE" "Stage selector expansion"
has_word ASK_STAGE 3 || fail "Stage range omitted the last stage"
if has_word ASK_STAGE 4; then fail "Stage range included an unlisted stage"; fi
