#!/bin/bash
# Gives the target its own identity.  Runs inside the chroot (PROFILE_SETUP):
# once before the initramfs is built and once after the theme, so every step
# can be repeated.
#
# Files owned by packages are not edited in place, an update would bring the
# old ones back: they are copied under a new name, or listed in NoUpgrade.
#
# Usage: setup-target.sh <name on screen> <internal name> <version> <codename>

set -e

screen_name=$1
internal_name=$2
version=${3%%_*}
variant=${3#*_}
codename=$4

[[ $screen_name && $internal_name && $version ]] || {
    echo "Usage: ${0##*/} <screen name> <internal name> <version> <codename>" >&2
    exit 2
}

# Names shown by the system.  No package owns /etc/os-release, so a real file in
# place of the symlink stays there.  ID_LIKE keeps "arch": the installer and
# other programs look for it.
rm -f /etc/os-release
cat > /etc/os-release <<END
NAME="$screen_name"
PRETTY_NAME="$screen_name $version"
ID=${internal_name,,}
ID_LIKE="cachyos arch"
VERSION="$version ($codename)"
VERSION_ID=$version
VARIANT="$variant"
BUILD_ID=rolling
ANSI_COLOR="38;2;23;147;209"
HOME_URL="https://sourceforge.net/projects/mx-linux-respins-uncledan74/"
END

cat > /etc/lsb-release <<END
PRETTY_NAME="$screen_name $version $codename"
DISTRIB_ID=$internal_name
DISTRIB_RELEASE=$version
DISTRIB_CODENAME="$codename"
DISTRIB_DESCRIPTION="$screen_name $version"
END

about=/etc/xdg/kcm-about-distrorc
if [[ -f $about ]]; then
    sed -i -e "s/^Name=.*/Name=$screen_name/" -e "s/^Version=.*/Version=$version/" "$about"
fi

# Boot menu of the installed system: a copy of the MX theme with our name.
themes=/boot/grub/themes
if [[ -d $themes/mx_linux ]]; then
    rm -rf "$themes/mx_cachyos"
    cp -r "$themes/mx_linux" "$themes/mx_cachyos"
    sed -i "s/MX[- ]Linux/$screen_name/g" "$themes/mx_cachyos/theme.txt"
fi
if [[ -f /etc/default/grub ]]; then
    sed -i "s|^GRUB_DISTRIBUTOR=.*|GRUB_DISTRIBUTOR=\"$screen_name\"|" /etc/default/grub
    [[ -d $themes/mx_cachyos ]] \
        && sed -i "s|^GRUB_THEME=.*|GRUB_THEME=\"$themes/mx_cachyos/theme.txt\"|" /etc/default/grub
fi

# Splash at login and shutdown.  The theme named by the MX files is not packaged
# for Arch, and plymouth then falls back to one with the Arch logo.
splash=/usr/share/plymouth/themes
logo=/usr/share/icons/MXLogoStart-THE.png
if [[ -d $splash/spinner ]]; then
    rm -rf "$splash/mx-cachyos"
    cp -r "$splash/spinner" "$splash/mx-cachyos"
    rm -f "$splash/mx-cachyos/watermark.png"
    [[ -f $logo ]] && cp -L "$logo" "$splash/mx-cachyos/watermark.png"
    sed -e '/^Name\[/d' -e "s/^Name=.*/Name=$screen_name/" \
        -e "s|^ImageDir=.*|ImageDir=$splash/mx-cachyos|" \
        "$splash/spinner/spinner.plymouth" > "$splash/mx-cachyos/mx-cachyos.plymouth"
    rm -f "$splash/mx-cachyos/spinner.plymouth"
    mkdir -p /etc/plymouth
    printf '[Daemon]\nTheme=mx-cachyos\n' > /etc/plymouth/plymouthd.conf
fi

# The installer sets the language with update-locale and, where there is none,
# only generates the locale: /etc/locale.conf stayed in English, and the login
# screen with it.
cat > /usr/bin/update-locale <<'END'
#!/bin/bash
# Small stand-in for Debian's update-locale, used by the MX programs.
# Usage: update-locale [NAME=value | NAME]...
set -e
conf=/etc/locale.conf
declare -A new=()
for arg; do
    case $arg in
        --reset)              : > "$conf" ;;
        -*)                   ;;
        LANG=*|LANGUAGE=*|LC_[A-Z]*=*) new[${arg%%=*}]=${arg#*=} ;;
        LANG|LANGUAGE|LC_[A-Z]*)       new[$arg]= ;;
        *) echo "${0##*/}: bad argument: $arg" >&2; exit 2 ;;
    esac
done
touch "$conf"
generate=
for name in "${!new[@]}"; do
    value=${new[$name]//\"/}
    value=${value/.utf8/.UTF-8}
    [[ $value =~ ^[A-Za-z0-9_.:@-]*$ ]] || { echo "${0##*/}: bad value: $value" >&2; exit 2; }
    sed -i "/^$name=/d" "$conf"
    [[ $value ]] || continue
    echo "$name=$value" >> "$conf"
    [[ $name != LANGUAGE ]] || continue
    if grep -q "^#[[:space:]]*${value//./\\.}[[:space:]]" /etc/locale.gen; then
        sed -i "s/^#[[:space:]]*\(${value//./\\.}[[:space:]]\)/\1/" /etc/locale.gen
        generate=1
    fi
done
[[ -z $generate ]] || locale-gen
END
chmod 755 /usr/bin/update-locale

# Keep the files above when their packages are updated.
if ! grep -q '^NoUpgrade.*etc/lsb-release' /etc/pacman.conf; then
    sed -i '/^\[options\]/a # Ours, not to be replaced by those of the packages.\nNoUpgrade   = etc/lsb-release etc/xdg/kcm-about-distrorc etc/plymouth/plymouthd.conf' /etc/pacman.conf
fi

# pacman's keyring has a private key that signs what pacman trusts: it must not
# be the same on every machine.  build-iso empties the keyring at the end, and
# this unit makes a new one at the first boot.
cat > /etc/systemd/system/pacman-keyring-init.service <<'END'
[Unit]
Description=Create pacman's keyring
ConditionPathExists=!/etc/pacman.d/gnupg/.keyring-ready
After=time-sync.target
Before=archlinux-keyring-wkd-sync.service mx-snapshot-pacman-init.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/pacman-key --init
ExecStart=/usr/bin/pacman-key --populate
ExecStart=/usr/bin/touch /etc/pacman.d/gnupg/.keyring-ready

[Install]
WantedBy=multi-user.target
END
systemctl enable pacman-keyring-init.service 2>&1

# The agent pacman-key leaves behind would stop the build with a question.
gpgconf --homedir /etc/pacman.d/gnupg --kill all 2>/dev/null || true

echo "$screen_name $version: identity set"
