#!/bin/bash

THEME_DIR=$(dirname $(readlink -f $0))
source $THEME_DIR/../theme-functions.sh
start_theme "$@"

#
# archxfce: Arch-friendly subset of the `mx` (Xfce) theme.
# This theme reuses `Themes/mx/misc` and `Themes/mx/extra` via symlinks and only
# copies files that make sense for Arch-based live systems.
#

# Fonts used by the desktop stack.
copy_dir extra/ /usr/share/fonts/extra --create

# GRUB configuration for installed system
copy_file grub /etc/default

# Display manager: Arch's LightDM, not Debian's, so not the files of the mx theme.
copy_dir lightdm/ /etc/lightdm/ --create

# Arch's PAM rules let only this group log in automatically. The installer
# renames the live user in /etc/group too, so an installed system keeps it.
user=${LIVE_USER:-demo}
if [ "$PREFIX" ] && [ -z "$DRY_RUN" ]; then
    warn "With --prefix the user $(pqw "$user") is not added to the group $(pqw autologin)"
else
    getent group autologin >/dev/null || echo_run groupadd -r autologin
    echo_run usermod -a -G autologin "$user"
fi

# System configuration files
copy_file rc.local /etc/

# Hardware niceties.
copy_file pc-speaker.conf  /etc/modprobe.d/            --create

# Optional components: safe even if the corresponding packages aren't installed.
copy_file plymouthd.conf /etc/plymouth/ --create
copy_file ufw.conf       /etc/ufw/      --create

# Default live-user autostarts and Xfce settings.
copy_file magnus-autostart.desktop  /etc/skel/.config/autostart/ --create
# Panel, windows and icons as in MX's desktop-defaults-mx-xfce-desktop, which has
# no package for Arch, with themes that Arch does have.
copy_dir skel-config/ /etc/skel/.config/ --create
copy_dir panel/       /etc/xdg/xfce4/panel/ --create

# Wallpaper of MX. Xfce keeps it per monitor, under the name of the connector.
write_desktop_settings() {
    local wallpaper=$1 connector
    echo '<?xml version="1.0" encoding="UTF-8"?>'
    echo '<channel name="xfce4-desktop" version="1.0">'
    echo '  <property name="backdrop" type="empty">'
    echo '    <property name="screen0" type="empty">'
    for connector in eDP-1 eDP-2 LVDS-1 DP-1 DP-2 DP-3 DP-4 HDMI-1 HDMI-2 DVI-D-1 DVI-I-1 VGA-1 \
        eDP eDP1 DP1 DP2 HDMI1 HDMI2 VGA1 HDMI-A-0 HDMI-A-1 DisplayPort-0 DisplayPort-1 \
        Virtual-1 Virtual-2 Virtual1 Virtual2 0; do
        echo "      <property name=\"monitor$connector\" type=\"empty\">"
        echo '        <property name="workspace0" type="empty">'
        echo '          <property name="image-style" type="int" value="5"/>'
        echo "          <property name=\"last-image\" type=\"string\" value=\"$wallpaper\"/>"
        echo '        </property>'
        echo '      </property>'
    done
    echo '    </property>'
    echo '    <property name="single-workspace-mode" type="bool" value="true"/>'
    echo '    <property name="single-workspace-number" type="int" value="0"/>'
    echo '  </property>'
    echo '</channel>'
}
desktop_xml=$PREFIX/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml
if [ "$DRY_RUN" ]; then
    say "Would write:$nc $desktop_xml"
else
    write_desktop_settings /usr/share/backgrounds/default25.png > "$desktop_xml"
fi

# The live user's home was made before this theme.
home=$PREFIX/home/$user
if [[ -d $home ]]; then
    echo_run cp -rf "$PREFIX/etc/skel/.config" "$home/"
    echo_run chown -R --reference="$home" "$home/.config"
fi

# System services
copy_file zramswap.service /etc/systemd/system/

# Enable services
echo_run systemctl ${PREFIX:+--root="$PREFIX"} enable lightdm systemd-resolved 2>&1 | tr '\r' '\n'

exit 0
