# MX-CachyOS

MX on CachyOS: the Arch profile of build-iso with the CachyOS repositories in
front of Arch's own. Needs a CPU with x86-64-v3 (AVX2), to build and to run.

**State:** alpha. The KDE ISO (3.4 GB, about 40 minutes for the first build) has
been started and installed on a VMware virtual machine only. The Xfce ISO has not
been started on any machine yet.

The version is the one of MX Linux plus one more number (25.4.1). The name is
"MX CachyOS" on screen and `MX-CachyOS` in file names.
`Input/cachyos/setup-target.sh` sets it in the target, with the boot menu, the
splash and the language chosen in the installer (`update-locale`).

## Build

On a minimal Debian 13 (trixie) with about 50 GB free:

```
sudo ./Tools/prepare-build-host-trixie.sh --cachyos
sudo ./build-iso -a --alpha --user-default defaults-cachyos-kde
```

Without a gpg key of yours to sign the ISO with, add `--no-sign` to the second
command: it counts for that build alone.

The keys of the repositories are trusted in a pacman keyring made for the build and
deleted after the bootstrap. The one of the host, `/etc/pacman.d/gnupg`, is neither
read nor changed.

## Where packages come from

The first repository that has a package wins (`Input/cachyos/pacman.conf`):

1. `cachyos-v3`, `cachyos-core-v3`, `cachyos-extra-v3`, `cachyos`
2. Arch `core`, `extra`, `multilib`: what CachyOS does not rebuild
3. `mxarch`: the MX tools

The kernel is `linux-cachyos`. Package lists, themes and boot menu are those of
`Template/Arch`, shared with the Arch profiles.

## Installer

Choosing a language in the installer of `mxarch` leaves the time zone alone.
`Input/cachyos/gazelle-installer-timezone.patch` proposes that of the country
(Italian: Europe/Rome) for the languages on the ISO; it can still be changed.
`Tools/build-gazelle-installer.sh <chroot>` builds the package in a throwaway
Arch chroot and puts it in `Deb/Arch`, where build-iso finds it. Without it the
ISO has the unchanged installer.

## Open points

- Xfce: `mx-usb-unmounter` and `xfce4-datetime-plugin` are in none of these
  repositories. `EXCLUDE_PACKAGES` in `Input/defaults-cachyos-xfce` leaves them
  out; packages built by hand go in `Deb/ArchXfce`.
- `mx-snapshot` ships a mkinitcpio preset for the kernel package `linux`. In a
  snapshot that resets the accounts it may end up beside the one of
  `linux-cachyos`: to be checked.
