#!/bin/bash
# WiredOS phase 2: overlay + system configuration inside the chroot (offline)
set -euo pipefail
cd "$(dirname "$0")"
CHROOT="$PWD/chroot"

# --- overlay files ---
cp -a overlay/. "$CHROOT/"
chmod +x "$CHROOT/usr/lib/live/config/9990-wiredos" "$CHROOT/usr/local/bin/wiredos-audio-diagnostic"
# Workspace dirs are 2770; the squashfs root and system dirs must be 755
# or non-root users (live user, messagebus, lightdm) get permission denied.
chmod 755 "$CHROOT" "$CHROOT/etc" "$CHROOT/usr" "$CHROOT/usr/share" "$CHROOT/usr/lib"
find overlay -type d | while read -r d; do
  rel="${d#overlay}"
  [ -n "$rel" ] && [ -d "$CHROOT$rel" ] && chmod 755 "$CHROOT$rel"
done

# --- identity ---
echo "wiredos" > "$CHROOT/etc/hostname"
cat > "$CHROOT/etc/hosts" <<'EOF'
127.0.0.1 localhost wiredos
::1 localhost ip6-localhost ip6-loopback
EOF
cat > "$CHROOT/etc/os-release" <<'EOF'
PRETTY_NAME="WiredOS 0.1.2 (based on Debian 13)"
NAME="WiredOS"
VERSION_ID="0.1.2"
VERSION="0.1.2"
ID=wiredos
ID_LIKE=debian
HOME_URL="https://www.debian.org/"
SUPPORT_URL="https://www.debian.org/support"
EOF
# keep a copy of the base release info for reference
grep -E '^(PRETTY_NAME|VERSION)=' "$CHROOT/usr/lib/os-release" > "$CHROOT/etc/wiredos-base-release" || true

# --- locale / timezone ---
sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' "$CHROOT/etc/locale.gen"
chroot "$CHROOT" locale-gen en_US.UTF-8
echo "LANG=en_US.UTF-8" > "$CHROOT/etc/locale.conf"
ln -sf /usr/share/zoneinfo/America/New_York "$CHROOT/etc/localtime"
echo "America/New_York" > "$CHROOT/etc/timezone"

# --- keyboard model: verify 'chromebook' exists in xkb-data, else pc105 ---
if grep -qE '^\s*chromebook\s' "$CHROOT/usr/share/X11/xkb/rules/evdev.lst" 2>/dev/null; then
  echo "xkb model 'chromebook' verified in evdev.lst"
else
  echo "WARNING: xkb model 'chromebook' NOT found, falling back to pc105"
  sed -i 's/XKBMODEL="chromebook"/XKBMODEL="pc105"/' "$CHROOT/etc/default/keyboard"
fi

# --- LightDM greeter (installed system; live autologin is live-only) ---
cat > "$CHROOT/etc/lightdm/lightdm.conf.d/50-wiredos.conf" <<'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=xfce
EOF
cat > "$CHROOT/etc/lightdm/lightdm-gtk-greeter.conf" <<'EOF'
[greeter]
theme-name = Greybird-dark
icon-theme-name = elementary-xfce-dark
font-name = DejaVu Sans 10
background = /usr/share/backgrounds/wiredos/wiredos-dark.svg
default-user-image = avatar-default
clock-format = %a %b %e, %I:%M %p
indicators = ~host;~spacer;~clock;~spacer;~session;~a11y;~power
EOF

# --- Chromium: small disk cache for 16GB eMMC; VA-API flags set in
#     /etc/chromium.d/wiredos (verified against shipped binary) ---
mkdir -p "$CHROOT/etc/mpv"
cat > "$CHROOT/etc/mpv/mpv.conf" <<'EOF'
# WiredOS: hardware decode on Braswell (H.264), safe fallback to software
hwdec=auto-safe
vo=gpu
ytdl=no
EOF

# --- audio: Cherry Trail / Braswell RT5650 needs the SST DSP driver ---
# dsp_driver: 1=legacy HDA (wrong here, no card), 2=SST, 3=SOF
cat > "$CHROOT/etc/modprobe.d/wiredos-audio.conf" <<'EOF'
# HP Chromebook 11 G5 (SETZER): Realtek RT5650 on Intel SST (Cherry Trail)
options snd-intel-dspcfg dsp_driver=2
EOF
cat > "$CHROOT/etc/modprobe.d/wiredos.conf" <<'EOF'
blacklist pcspkr
options i915 enable_fbc=1
EOF

# --- services ---
chroot "$CHROOT" systemctl enable NetworkManager bluetooth lightdm acpid zramswap wiredos-alsactl-init 2>/dev/null || true
# Audio user services must be enabled for every user (incl. live user):
# pipewire + pipewire-pulse + wireplumber + their sockets + user dbus.
# (0.1.1 lacked dbus-user-session, so no user session bus existed for
# WirePlumber/PipeWire; Pavucontrol hung on "Establishing connection".)
chroot "$CHROOT" systemctl --global enable pipewire pipewire-pulse wireplumber pipewire.socket pipewire-pulse.socket dbus.socket 2>/dev/null || true
chroot "$CHROOT" systemctl set-default graphical.target 2>/dev/null || true

# --- Calamares: WiredOS branding + fit a 16GB eMMC ---
# (calamares-settings-debian defaults remove only live-*/calamares-settings
#  on install; firmware, Chromium and hardware config are kept - verified)
sed -i 's/^requiredStorage:.*/    requiredStorage:    8/' \
  "$CHROOT/etc/calamares/modules/welcome.conf" 2>/dev/null || true
grep -q 'requiredStorage' "$CHROOT/etc/calamares/modules/welcome.conf" && \
  sed -i -E 's/(requiredStorage:[[:space:]]*)15/\18/' \
  "$CHROOT/etc/calamares/modules/welcome.conf"
if [ -d "$CHROOT/etc/calamares/branding/debian" ]; then
  cp -a "$CHROOT/etc/calamares/branding/debian" "$CHROOT/etc/calamares/branding/wiredos"
  sed -i \
    -e 's/componentName:.*/componentName:   wiredos/' \
    -e 's/productName:.*/productName:         WiredOS/' \
    -e 's/shortProductName:.*/shortProductName:    WiredOS/' \
    -e 's/versionedName:.*/versionedName:       WiredOS 0.1.2 (Debian 13 based)/' \
    -e 's/shortVersionedName:.*/shortVersionedName:  WiredOS 0.1.2/' \
    -e 's/bootloaderEntryName:.*/bootloaderEntryName: WiredOS/' \
    -e 's|SidebarBackground:.*|SidebarBackground:    "#10151d"|' \
    -e 's|SidebarBackgroundCurrent:.*|SidebarBackgroundCurrent: "#1d2735"|' \
    "$CHROOT/etc/calamares/branding/wiredos/branding.desc"
  sed -i 's/^branding: debian/branding: wiredos/' "$CHROOT/etc/calamares/settings.conf"
fi

# --- apt sources for the installed system (official Debian only) ---
mkdir -p "$CHROOT/etc/apt/sources.list.d"
cat > "$CHROOT/etc/apt/sources.list" <<'EOF'
deb https://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb https://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb https://deb.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
EOF
rm -f "$CHROOT/etc/apt/sources.list.d/"*.list "$CHROOT/etc/apt/sources.list.d/"*.sources 2>/dev/null || true

# --- initramfs: rebuild so live-boot hooks + microcode + modprobe opts apply ---
chroot "$CHROOT" update-initramfs -u -k all

# --- cleanup: no build leftovers, no proxy, no machine-id, no apt cache ---
rm -f "$CHROOT/usr/sbin/policy-rc.d" "$CHROOT/tmp/proxy.env" "$CHROOT/.mmdebstrap-done"
rm -rf "$CHROOT/var/cache/apt/archives/"*.deb "$CHROOT/var/lib/apt/lists/"*_Packages \
       "$CHROOT/var/lib/apt/lists/"*_InRelease "$CHROOT/root/.cache" "$CHROOT/tmp/"*
: > "$CHROOT/etc/machine-id"
rm -f "$CHROOT/var/lib/dbus/machine-id"
ln -sf /etc/machine-id "$CHROOT/var/lib/dbus/machine-id"
# mountpoint dirs must exist in the squashfs (live-boot panics without them)
mkdir -p "$CHROOT/proc" "$CHROOT/sys" "$CHROOT/dev" "$CHROOT/run" "$CHROOT/tmp"
rm -f "$CHROOT/dev/null"
chmod 1777 "$CHROOT/tmp"
# empty fstab placeholder (Calamares writes the real one on install)
printf '# WiredOS live system - installer writes fstab on install\n' > "$CHROOT/etc/fstab"

echo "=== configure done ==="
du -sh "$CHROOT"
ls -lh "$CHROOT/boot/"
