#!/bin/bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1

partial_file=$TEST_ROOT/PARTIAL
echo 10 > "$partial_file"
(
    # A skipped part must neither trigger EXIT_PART nor reach PARTIAL.
    # shellcheck disable=SC2034
    SKIP_PART=2,3 EXIT_PART=2,3
    for part in 1 2 3 4 4; do
        do_part "$part" '!fixture'
    done
    _end_part_
) >/dev/null || fail "Could not record completed parts"
assert_eq 10,1,4 "$(paste -sd, "$partial_file")" "Record each completed part exactly once"

(
    # shellcheck disable=SC2034
    EXIT_PART=2
    for part in 1 2 3; do
        do_part "$part" '!fixture' >/dev/null && echo "$part" >> ran
    done
) || fail "EXIT_PART failed"
assert_eq 1,2 "$(paste -sd, ran)" "Exit after the requested completed part"

# Keep the real stage loop and marker handling. Replace every build stage
# and disable the host setup and teardown normally used outside preview mode.
prepare_build_tree
sudo() { [[ $1 == sysctl ]] || fail "Unexpected sudo call"; }
sysctl() { :; }
on_exit() { :; }
convenience_link() { :; }
update_template_file() { :; }
main_case() {
    echo "${stage:?}" >> stages
    (( stage == 9 )) && my_exit 0
    if (( stage == 0 )) && [[ -n $iso_only && $complete == yes ]]; then
        local dir=${iso_dir:?}/arch
        mkdir -p "$dir/boot/x86_64" "$dir/x86_64" || fail "Cannot prepare ISO tree"
        for file in boot/x86_64/{vmlinuz-linux,archiso.img} x86_64/airootfs.sfs; do
            echo fixture > "$dir/$file" || fail "Cannot stage $file"
        done
    fi
    leave_stage notime
}

run_stages() {
    : > stages
    (main -N --user-default defaults-arch "$@") > dispatch.log 2>&1
}

complete=no
if run_stages --iso-only; then fail "Accepted unfinished ISO"; fi
grep -q 'ISO-only rebuild' dispatch.log || { cat dispatch.log; fail "Unexpected ISO error"; }
assert_eq 0,1 "$(paste -sd, stages)" "Stop before skipping bootstrap"
if compgen -G 'Output/*/stage-2.out' >/dev/null; then fail "Published a false bootstrap marker"; fi

mv Output unfinished || fail "Cannot isolate incomplete build"
complete=yes
run_stages --iso-only || { cat dispatch.log; fail "ISO-only dispatch"; }
assert_eq 0,1,6,8,9 "$(paste -sd, stages)" "ISO-only stage selection"

mv Output completed || fail "Cannot isolate completed build"
SKIP_STAGE=7-9 run_stages || fail "Skipping final stage failed"
assert_eq 0,1,2,3,4,5,6 "$(paste -sd, stages)" "Stop when cleanup is skipped"
