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

# In the chroot there is no build keyring: the target's own is used.
: > "$calls"
pacman_key --init
assert_eq "pacman-key --init" "$(cat "$calls")" "Use the target keyring in the chroot"

# Exercise Stage 2 through main's logging pipeline and its direct (-N) path.
# Keep the real keyring allocation, EXIT traps and failure reporting.
prepare_build_tree
cp -r "$REPO_ROOT/Input/cachyos" Input/ || fail "Cannot copy profile inputs"
sudo() { [[ $1 == sysctl ]] || fail "Unexpected sudo call"; }
sysctl() { :; }
convenience_link() { :; }
update_template_file() { :; }
do_stage_0() { leave_stage notime; }
do_stage_1() { leave_stage notime; }
enter_stage() {
    [[ $1 == 2 && ${sqfs_dir:?} == "$TEST_ROOT/"* ]] || fail "Unexpected build stage"
    # shellcheck disable=SC2034
    SUDO='' root_path=$PATH
}
umount_chroot() { :; }
restore_cache() { return 1; }
check_errors_strict() { :; }
refresh_build_keyring() { :; }
pacstrap_with_keyring_retry() { return 23; }

# Keep even a leaked directory inside the fixture. Simulate an early error
# while initializing the keyring or a later failure running pacstrap.
mktemp() { command mktemp -d "$TEST_ROOT/keyring.XXXXXX"; }
pacman-key() {
    [[ $3 == --init ]] || return 0
    echo "$2" > created
    return "$init_status"
}

check_failure() {
    local init_status=$1 message=$2
    shift 2
    : > created
    : > "$calls"
    (main --user-default defaults-cachyos-kde "$@") > log 2>&1
    assert_eq 1 "$?" "Bootstrap failure status"
    grep -Fq "$message" log || { cat log; fail "Expected $message"; }
    local keyring
    keyring=$(<created)
    [[ $keyring == "$TEST_ROOT/"* ]] || fail "Bootstrap never allocated a keyring"
    [[ ! -e $keyring ]] || fail "Failed bootstrap left $keyring behind"
    grep -Fxq "gpgconf --homedir $keyring --kill all" "$calls" || fail "Agent cleanup missing"
}

check_failure 0 "pacstrap failed"
check_failure 1 "Could not create the pacman keyring"
check_failure 0 "pacstrap failed" -N
check_failure 1 "Could not create the pacman keyring" -N
