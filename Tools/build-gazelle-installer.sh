#!/bin/bash
# Builds gazelle-installer with Input/cachyos/gazelle-installer-timezone.patch and
# puts the package in Deb/Arch, where build-iso takes it from.  Without it the
# ISO has the installer of the mxarch repository.
#
# The compiler and Qt have to be those of the target, so the work is done in an
# Arch or CachyOS chroot, which gets the build programs installed: use one that
# can be thrown away, with /proc, /dev and a working resolv.conf.
#
# Usage (as root): Tools/build-gazelle-installer.sh <chroot directory>

set -e

tag=26.10mx25    # the version in the mxarch repository
url=https://github.com/gazelle-installer/gazelle-installer
top=$(cd "$(dirname "$0")/.." && pwd)
root=${1%/}

(( UID == 0 )) && [[ -x $root/usr/bin/pacman ]] || {
    echo "Usage (as root): ${0##*/} <Arch chroot directory>" >&2
    exit 2
}

src=$root/tmp/gazelle-installer
rm -rf "$src"
git clone -q --depth 1 -c advice.detachedHead=false -b "$tag" "$url" "$src"
patch -d "$src" -p1 < "$top/Input/cachyos/gazelle-installer-timezone.patch"
# Newer than the package it replaces, older than the next one.  makepkg sets
# pkgrel back to 1 when pkgver() changes the version, so both are set here.
sed -i -e "s/^pkgver=.*/pkgver=$tag/" -e 's/^pkgrel=.*/pkgrel=1.1/' "$src/PKGBUILD"

chroot "$root" /bin/bash -e <<'END'
pacman -Sy --noconfirm --needed base-devel cmake ninja git qt6-base qt6-svg qt6-tools
chown -R nobody: /tmp/gazelle-installer
cd /tmp/gazelle-installer
runuser -u nobody -- env HOME=/tmp/gazelle-installer PKGDEST=/tmp/gazelle-installer \
    PKGEXT=.pkg.tar.zst makepkg --nodeps --noconfirm
END

mkdir -p "$top/Deb/Arch"
rm -f "$top"/Deb/Arch/gazelle-installer-*.pkg.tar.zst
for package in "$src"/gazelle-installer-"$tag"-*.pkg.tar.zst; do
    [[ $package == *-debug-* ]] || install -m644 "$package" "$top/Deb/Arch/"
done
ls -l "$top"/Deb/Arch/gazelle-installer-*
