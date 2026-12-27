# MX-CachyOS

MX on CachyOS: the Arch profile of build-iso with the CachyOS repositories in
front of Arch's own. Needs a CPU with x86-64-v3 (AVX2), to build and to run.

**State:** the KDE ISO builds (3.5 GB, about 40 minutes); not started on a machine
yet. Xfce is prepared but not built.

## Build

On a minimal Debian 13 (trixie) with about 50 GB free:

```
sudo ./Tools/prepare-build-host-trixie.sh --cachyos --no-sign
sudo ./build-iso -a --alpha --user-default defaults-cachyos-kde
```

## Where packages come from

The first repository that has a package wins (`Input/cachyos/pacman.conf`):

1. `cachyos-v3`, `cachyos-core-v3`, `cachyos-extra-v3`, `cachyos`
2. Arch `core`, `extra`, `multilib`: what CachyOS does not rebuild
3. `mxarch`: the MX tools

The kernel is `linux-cachyos`. Package lists, themes and boot menu are those of
`Template/Arch`, shared with the Arch profiles.

## Open points

- Xfce: `mx-usb-unmounter` and `xfce4-datetime-plugin` are in none of these
  repositories. `EXCLUDE_PACKAGES` in `Input/defaults-cachyos-xfce` leaves them
  out; packages built by hand go in `Deb/ArchXfce`.
- `mx-snapshot` ships a mkinitcpio preset for the kernel package `linux`. In a
  snapshot that resets the accounts it may end up beside the one of
  `linux-cachyos`: to be checked.
