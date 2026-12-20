# INSTALL APPS
command -q 1password; or omarchy pkg add 1password 1password-cli
command -q ghostty; or omarchy default terminal --install ghostty
command -q ladybird; or omarchy install browser ladybird; or return $status
command -q zen-browser; or omarchy default browser --install zen
command -q trash; or omarchy pkg add trash-cli
omarchy pkg add lact; or return $status
omarchy pkg add inter-font ttf-ibm-plex; or return $status
omarchy pkg aur add ttf-literata ttf-katagami; or return $status
command -q rex; or curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh; or return $status
# command -q flea; or omarchy pkg add flea && flea --default >/dev/null
# flea --ui-state | string match -q '*"keys": "mac"*'; or flea --ui-state '{"keys":"mac"}' >/dev/null; or return $status
omarchy plugin list | grep -q typecraft.omacast; or omarchy plugin add https://github.com/typecraft-dev/oma-cast.git --enable --yes; or return $status

# REMOVE OMARCHY EXTRAS
omarchy webapp remove all >/dev/null
omarchy pkg drop herdr libreoffice-fresh obsidian localsend pinta system-config-printer cliamp fantasi flowtunes; or return $status
rm -f ~/.local/share/applications/"Game Vibes.desktop"
trash ~/Projects ~/Work 2>/dev/null

# SYSTEM CONFIG (sudo)
# Let the 1Password extension in Zen talk to the desktop app.
if not grep -Fxq zen-bin /etc/1password/custom_allowed_browsers 2>/dev/null
    sudo mkdir -p /etc/1password; or return
    echo zen-bin | sudo tee -a /etc/1password/custom_allowed_browsers >/dev/null; or return
end

# Keep the NuPhy keyboard (19f5:1028) and Pulsar mouse dongle (3710:5406) from waking the machine.
set rule /etc/udev/rules.d/90-disable-usb-wakeup.rules
set content 'ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="19f5|3710", ATTR{idProduct}=="1028|5406", ATTR{power/wakeup}="disabled"'
if test "$content" != "$(cat $rule 2>/dev/null)"
    echo $content | sudo tee $rule >/dev/null; or return
    sudo udevadm control --reload-rules; or return
    sudo udevadm trigger --action=add --subsystem-match=usb; or return
end

# Let the desktop session's browser configure the NuPhy keyboard (19f5) at nuphy.io over WebHID.
# Sorted before 73-seat-late.rules so uaccess grants the active session access.
set rule /etc/udev/rules.d/62-nuphy-hidraw.rules
set content 'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="19f5", MODE="0660", TAG+="uaccess"'
if test "$content" != "$(cat $rule 2>/dev/null)"
    echo $content | sudo tee $rule >/dev/null; or return
    sudo udevadm control --reload-rules; or return
    sudo udevadm trigger --action=add --subsystem-match=hidraw; or return
end

# CURRENT SESSION
# A running Hyprland started before this config was linked: link it, then do what its start hooks would have.
# pgrep, not HYPRLAND_INSTANCE_SIGNATURE, which is missing over SSH and stale in an old tmux.
if pgrep -u $USER -x Hyprland >/dev/null
    dfs-link >/dev/null
    set expandr ~/.config/hypr/plugins/hypr-expandr
    make -s -C $expandr; or return
    hyprctl -i 0 plugin load $expandr/hypr-expandr.so >/dev/null
    hyprctl -i 0 reload >/dev/null
    # Night light, launched by Hyprland so it gets the session's environment.
    hyprctl -i 0 dispatch 'hl.dsp.exec_cmd("pgrep -x hyprsunset || omarchy-restart-hyprsunset")' >/dev/null
end

dfs-success "Omarchy"
