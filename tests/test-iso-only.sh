#!/bin/bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1

# These globals are consumed by the stage functions in build-iso.
# shellcheck disable=SC2034
iso_only=true ARCH=x86_64 SUDO=fail log_file=/dev/null
unset K_MODVER stop_8 exit_file
enter_stage() { :; }
leave_stage() { :; }
require_programs() { :; }
prep_chroot() { fail "ISO-only entered the chroot"; }
error() { fail "$*"; }

# Stop before Debian template processing or ISO mastering on invalid input.
copy_template_dir() { [[ $DISTRO_FAMILY != debian ]] || fail "Unexpected Debian template work"; }
report_size() { fail "Unexpected ISO mastering"; }
expect_rejection() {
    local message
    message=$("$1" 2>&1)
    [[ $? == 1 && $message == *"$2"* ]] || fail "$1 should reject $2, got $message"
}

for DISTRO_FAMILY in debian arch fedora; do
    work_dir=$TEST_ROOT/$DISTRO_FAMILY
    iso_dir=$work_dir/iso
    output_dir=$work_dir/output
    # shellcheck disable=SC2034
    sqfs_dir=$work_dir/no-chroot
    case $DISTRO_FAMILY in
        debian) inputs=(antiX/vmlinuz antiX/initrd.gz antiX/linuxfs) ;;
        arch)   inputs=(arch/boot/x86_64/vmlinuz-linux arch/boot/x86_64/archiso.img arch/x86_64/airootfs.sfs) ;;
        fedora) inputs=(boot/vmlinuz-linux boot/initramfs-live.img LiveOS/squashfs.img) ;;
    esac
    mkdir -p "$output_dir" || fail "Could not create fixture"
    for path in "${inputs[@]}"; do
        mkdir -p "$iso_dir/${path%/*}" || fail "Could not create fixture"
        echo "$path" > "$iso_dir/$path" || fail "Could not stage $path"
    done
    require_iso_inputs || fail "Valid $DISTRO_FAMILY ISO inputs rejected"

    # Arch and Fedora normally stage new boot images from the chroot.
    # ISO-only must still prepare bootloader data without Stage 4 metadata.
    if [[ $DISTRO_FAMILY != debian ]]; then
        message=$(do_stage_6 2>&1) || fail "Stage 6 failed for $DISTRO_FAMILY, got $message"
        [[ -s $output_dir/bootloader-data ]] || fail "Missing $DISTRO_FAMILY bootloader data"
        for path in "${inputs[@]}"; do
            assert_eq "$path" "$(< "$iso_dir/$path")" "Stage 6 changed $path"
        done
    fi

    for path in "${inputs[@]}"; do
        file=$iso_dir/$path
        mv "$file" "$work_dir/saved" || fail "Cannot move $path"
        expect_rejection do_stage_6 "$file"
        expect_rejection do_stage_8 "$file"
        : > "$file" || fail "Cannot create empty $path"
        expect_rejection do_stage_6 "$file"
        expect_rejection do_stage_8 "$file"
        mv "$work_dir/saved" "$file" || fail "Cannot restore $path"
    done
done
