#!/bin/bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1

# The bootstrap must trust keys in a keyring of its own, never in the host's.
# shellcheck disable=SC2034
script_dir=$TEST_ROOT SUDO='' log_file=/dev/null
calls=$TEST_ROOT/calls
mkdir bin keyrings || fail "Cannot create fixture"
for program in pacman-key gpgconf makepkg; do
    printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$program" "$calls" > "bin/$program"
done
# The MX Arch key is not known yet, so that it gets imported.
cat >> bin/pacman-key <<'STUB'
case " $* " in *" --list-keys "*) exit 1 ;; esac
STUB
printf '#!/bin/sh\nexit 0\n' > bin/curl
chmod +x bin/* || fail "Cannot create stubs"
PATH=$TEST_ROOT/bin:$PATH
# shellcheck disable=SC2034
root_path=$PATH
archlinux_keyrings_dir() { echo "$TEST_ROOT/keyrings"; }

echo key > profile.asc
# shellcheck disable=SC2034
PACMAN_EXTRA_KEY=profile.asc PACMAN_EXTRA_KEY_ID=0123456789ABCDEF

create_build_keyring > log 2>&1 || { cat log; fail "Keyring not created"; }
dir=$BUILD_GPGDIR
[[ -d $dir && $dir != /etc/* ]] || fail "Bad keyring directory '$dir'"
import_mxarch_key >> log 2>&1 || { cat log; fail "MX Arch key not imported"; }
import_profile_key >> log 2>&1 || { cat log; fail "Profile key not imported"; }
grep -q -- --init "$calls" && grep -q -- --lsign-key "$calls" || fail "Keyring not set up"
grep '^pacman-key ' "$calls" | grep -vF -- "--gpgdir $dir " && fail "The host keyring would be used"

# pacstrap must verify against the same keyring, whatever the file said before.
printf '[options]\n#GPGDir = /a\nGPGDir = /etc/pacman.d/gnupg/\n[core]\n' > pacman.conf
set_pacman_gpgdir pacman.conf "$dir"
assert_eq "[options]
GPGDir = $dir
#GPGDir = /a
[core]" "$(cat pacman.conf)" "Point pacman at the build keyring"

remove_build_keyring
[[ ! -e $dir && -z ${BUILD_GPGDIR:-} ]] || fail "Keyring left behind"
grep -qF "gpgconf --homedir $dir --kill all" "$calls" || fail "gpg-agent left running"

# A failure removes it too, also in the pipeline that writes the log, where the
# exit trap of the main shell does not run.
: > "$calls"
{ create_build_keyring; echo "$BUILD_GPGDIR" > dir; fatal "pacstrap failed"; } 2>&1 | cat > log
assert_eq 1 "${PIPESTATUS[0]}" "Report the failure"
dir=$(cat dir)
[[ $dir == /tmp/build-iso-keyring.* && ! -e $dir ]] || fail "Keyring left behind by a failure"
grep -qF "gpgconf --homedir $dir --kill all" "$calls" || fail "gpg-agent left running by a failure"

# In the chroot there is no build keyring: the target's own is used.
: > "$calls"
pacman_key --init
assert_eq "pacman-key --init" "$(cat "$calls")" "Use the target keyring in the chroot"
