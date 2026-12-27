#!/bin/bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1

# Stage 7 reads these globals from the build environment.
# shellcheck disable=SC2034
script_dir=$REPO_ROOT DISTRO_FAMILY=arch K_MODVER=6.0-test work_name=arch
# shellcheck disable=SC2034
COMPRESSION_TYPE_CODE="-processors 1" SUDO='' log_file=/dev/null
unset exit_file zstd_override lz4_override
sqfs_dir=${TEST_ROOT:?}/squashfs
iso_dir=$TEST_ROOT/iso
ARCH=x86_64
enter_stage() { :; }
leave_stage() { :; }
umount_chroot() { :; }
depmod() { :; }
unbuffer() { "$@"; }

keys=$sqfs_dir/usr/share/pacman/keyrings
private=$sqfs_dir/etc/pacman.d/gnupg
mkdir -p "$private" "$keys" "$sqfs_dir/Build" || fail "Could not create Arch fixture"
echo build-only > "$private/test-key"
echo '[mxarch]' > "$sqfs_dir/etc/pacman.conf"
echo public > "$keys/mxarch.gpg"
echo trust > "$keys/mxarch-trusted"
for file in mxarch.gpg mxarch-trusted; do
    mv "$keys/$file" held || fail "Could not hide $file"
    (install_arch_keyring_service) > missing.log 2>&1 && fail "Accepted missing $file"
    grep -q 'Missing mxarch-repo keyring' missing.log || fail "Unexpected error checking $file"
    mv held "$keys/$file" || fail "Could not restore $file"
done

# CI uses squashfs-tools. On minimal hosts, capture the compressor arguments
# in place of its output so the exclusion rules are still checked.
if ! command -v mksquashfs >/dev/null || ! command -v unsquashfs >/dev/null; then
    echo "squashfs-tools unavailable, checking compressor arguments only"
    cat > "$TEST_ROOT/mksquashfs" <<'STUB'
#!/bin/sh
printf '%s\n' "$@" > "$2"
STUB
    chmod +x "$TEST_ROOT/mksquashfs" || fail "Could not create compressor stub"
    PATH=$TEST_ROOT:$PATH
fi

image=$iso_dir/arch/$ARCH/airootfs.sfs
for pass in 1 2; do
    (do_stage_7) > stage7.log 2>&1 || { cat stage7.log; fail "Stage 7 failed on pass $pass"; }
    [[ -s $image ]] || fail "Stage 7 produced no image"
    assert_eq build-only "$(cat "$private/test-key")" "Build key must survive Stage 7"
done

if [[ -x $TEST_ROOT/mksquashfs ]]; then
    for path in Build etc/pacman.d/gnupg; do
        sed -n '/^-e$/,$p' "$image" | grep -Fxq "$path" || fail "Missing exclusion for $path"
    done
    root=$sqfs_dir
else
    root=$TEST_ROOT/extracted
    unsquashfs -processors 1 -no-progress -d "$root" "$image" >/dev/null || fail "Cannot extract image"
    [[ ! -e $root/Build && ! -e $root/etc/pacman.d/gnupg ]] || fail "Build files leaked into image"
    for file in mxarch.gpg mxarch-trusted; do
        cmp "$keys/$file" "$root/usr/share/pacman/keyrings/$file" || fail "Missing packaged $file"
    done
fi

units=$root/etc/systemd/system
unit=pacman-keyring-init.service
service=$units/$unit
[[ -L $units/multi-user.target.wants/$unit && $units/multi-user.target.wants/$unit -ef $service ]] \
    || fail "Keyring initializer is not enabled"

# A oneshot stops on failure. Mark the keyring ready only after population
# succeeds, so a failed boot is retried and snapshot restores stay independent.
grep -Fxq 'Type=oneshot' "$service" || fail "Expected a oneshot service"
for guard in /etc/pacman.d/gnupg/.keyring-ready /etc/systemd/system/mx-snapshot-pacman-init.service; do
    grep -Fxq "ConditionPathExists=!$guard" "$service" || fail "Missing first-boot guard for $guard"
done
assert_eq '/usr/bin/pacman-key --init
/usr/bin/pacman-key --populate
/usr/bin/touch /etc/pacman.d/gnupg/.keyring-ready' "$(sed -n 's/^ExecStart=//p' "$service")" \
    "Initialize and populate all keyrings before recording success"
