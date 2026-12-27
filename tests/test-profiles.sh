#!/bin/bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1
prepare_build_tree

# defaults-system and defaults-local are configuration layers. Only the
# flavor profiles specify the target architecture and desktop.
count=0
for file in Input/defaults-*; do
    profile=${file##*/}
    case $profile in defaults-system|defaults-local) continue ;; esac
    bash -n "$file" || fail "Invalid Bash syntax in $profile"
    if ! bash ./build-iso -p --color=off --user-default "$profile" > preview 2>&1 ||
        grep -Eq 'Error:|Ignore this error' preview ||
        ! grep -Fxq 'build-iso would next do stage: 0' preview ||
        ! grep -Eq '^ +ARCH: [^ ]' preview || ! grep -Eq '^ +ISO_FLAV: [^ ]' preview; then
        cat preview
        fail "Invalid dry run for $profile"
    fi
    ((++count))
done
(( count > 0 )) || fail "No profiles found"
[[ ! -e Output && ! -e work ]] || fail "Preview created build state"
echo "Checked $count flavor profiles"
