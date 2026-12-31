#!/bin/bash
# WiredOS 0.1.2 for HP Chromebook 11 G5 (SETZER) - reproducible build, phase 1
# Base: Debian 13 (trixie) amd64, official Debian repos only.
# Method: mmdebstrap (host-side apt download + dpkg install into chroot),
#         then configure.sh (overlay, initramfs) and make-iso.sh
#         (squashfs + GRUB UEFI/BIOS iso-hybrid via xorriso).
# Host tools: mmdebstrap squashfs-tools xorriso grub-efi-amd64-bin
#   grub-pc-bin mtools dosfstools isolinux debian-archive-keyring
set -euo pipefail
cd "$(dirname "$0")"
CHROOT="$PWD/chroot"
export DEBIAN_FRONTEND=noninteractive

PACKAGES="linux-image-amd64,initramfs-tools,iucode-tool,intel-microcode,\
firmware-iwlwifi,firmware-misc-nonfree,firmware-intel-sound,firmware-sof-signed,\
firmware-realtek,bluez-firmware,firmware-intel-graphics,\
live-boot,live-config,live-config-systemd,user-setup,\
systemd-sysv,dbus,dbus-x11,dbus-user-session,sudo,locales,keyboard-configuration,console-setup,\
xserver-xorg-core,xserver-xorg-input-libinput,xserver-xorg-video-intel,\
x11-xserver-utils,xinit,xauth,\
lightdm,lightdm-gtk-greeter,accountsservice,\
xfce4,xfce4-terminal,xfce4-power-manager,xfce4-notifyd,xfce4-pulseaudio-plugin,\
xfce4-screenshooter,thunar,thunar-archive-plugin,mousepad,ristretto,xarchiver,\
network-manager,network-manager-gnome,wpasupplicant,iw,\
bluez,blueman,\
pipewire,pipewire-pulse,pipewire-alsa,wireplumber,alsa-utils,alsa-ucm-conf,alsa-topology-conf,pavucontrol,\
chromium,firefox-esr,fonts-dejavu-core,fonts-liberation2,fonts-noto-color-emoji,\
mesa-va-drivers,i965-va-driver,libva2,vainfo,libgl1-mesa-dri,\
mpv,gstreamer1.0-libav,gstreamer1.0-plugins-good,gstreamer1.0-pulseaudio,\
calamares,calamares-settings-debian,grub-efi-amd64,grub-pc-bin,efibootmgr,os-prober,\
zram-tools,upower,acpi,acpid,synaptic,packagekit,cracklib-runtime,wamerican,\
xdg-utils,xdg-user-dirs,desktop-file-utils,hicolor-icon-theme,adwaita-icon-theme,\
greybird-gtk-theme,elementary-xfce-icon-theme,\
ca-certificates,curl,wget,gnupg,\
dosfstools,e2fsprogs,parted,ntfs-3g,exfatprogs,thunar-volman,gvfs,gvfs-backends,\
udisks2,tumbler,wireless-regdb,dnsmasq-base,libspa-0.2-bluetooth,squashfs-tools"

if [ -f "$CHROOT/.mmdebstrap-done" ]; then
  echo "chroot already built; remove $CHROOT to rebuild"
  exit 0
fi
# unmount anything left from earlier attempts
for m in dev/pts dev/null dev/zero dev/full dev/random dev/urandom dev/tty proc sys run; do
  mountpoint -q "$CHROOT/$m" 2>/dev/null && umount -l "$CHROOT/$m" || true
done
rm -rf "$CHROOT"

mmdebstrap \
  --mode=root \
  --arch=amd64 \
  --variant=debootstrap \
  --components=main,contrib,non-free,non-free-firmware \
  --keyring=/usr/share/keyrings/debian-archive-keyring.gpg \
  --aptopt='APT::Install-Recommends "false"' \
  --include="$PACKAGES" \
  trixie "$CHROOT" \
  "deb https://deb.debian.org/debian trixie main contrib non-free non-free-firmware" \
  "deb https://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware" \
  "deb https://deb.debian.org/debian-security trixie-security main contrib non-free non-free-firmware"

touch "$CHROOT/.mmdebstrap-done"
echo "=== mmdebstrap done ==="
du -sh "$CHROOT"
