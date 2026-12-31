# WiredOS 0.1.2 — for the HP Chromebook 11 G5 (SETZER)

> **0.1.2 fixes (audio):** 0.1.1 still had no sound / no output
> device on the real G5, and Pavucontrol hung on "Establishing
> connection to PulseAudio". Root-cause candidate found: the image
> lacked `dbus-user-session`, so no user session bus existed for
> PipeWire/WirePlumber (units were enabled, but WirePlumber needs
> the session bus) — now added, with pipewire/pipewire-pulse/
> wireplumber + sockets + dbus.socket explicitly enabled for all
> users. Also: downstream Chromebook UCM profiles
> (alsa-ucm-conf-cros, pinned commit, BSD-3 license kept in
> /usr/share/doc/wiredos/) vendored over upstream UCM exactly as
> chromebook-linux-audio does (note: it has no chtrt5650 profile,
> so the upstream chtrt5650 profile remains for SETZER),
> WirePlumber headroom/disable-pro-audio config, an
> `alsactl init` oneshot service (non-blocking, failure ignored),
> and a one-click **Audio Report** desktop icon that saves
> ~/wiredos-audio-report.txt (aplay, modules, firmware, UCM,
> pactl/wpctl, pipewire/pipewire-pulse/wireplumber/dbus user
> service status, kernel audio log) to send back if sound still
> fails. dsp_driver stays 2 (SST): SOF is not built in Debian's
> kernel for Braswell, so dsp_driver=3 is a dead end.
> Real-hardware sound is still unproven until tested.
>
> **0.1.1 fixes:** (1) adds `cracklib-runtime` (+ `wamerican`
> wordlist) so password creation in the installer no longer fails
> with "error loading dictionary"; (2) overrides Calamares' package
> removal list to only packages actually in the image, so the
> install no longer fails at the packages step (apt error 100 on
> missing live-*-doc/live-tools/live-task-* packages);
> (3) video: removed Chromium's forced VA-API/blocklist flags
> (broken on Braswell i965) and added Firefox ESR with VA-API
> H.264 decode for YouTube/video; (4) adds `alsa-ucm-conf` +
> `alsa-topology-conf` (bytcr-rt5651/chtrt5650 UCM profiles were
> missing — likely cause of no sound on the G5).

A real, lightweight Linux desktop for the HP Chromebook 11 G5:
regular G5 (board **SETZER**, not the EE/RELM), Celeron N3060, 4GB RAM,
16GB eMMC, non-touch 1366×768. Built for browsing and video, with a
quiet dark Xfce desktop — not a browser kiosk.

**Prerequisite:** this image assumes MrChromebox **UEFI Full ROM is
already installed** (see the firmware background section below if it
isn't). The plan is simply: write this ISO to a USB stick, boot it
from the UEFI boot menu, test everything live, and only install later
if you choose. The live session does not touch the internal drive, so
your existing system stays exactly as it is until/unless you run the
installer.

## What's inside

- **Base:** Debian 13 (trixie) amd64, official Debian repositories only
  (main, contrib, non-free, non-free-firmware). Kernel 6.12.123+deb13.
- **Desktop:** Xfce 4.20, LightDM, dark Greybird theme, quiet custom
  wallpaper. Live session auto-logs in (user `user`, password `live`
  if ever asked) — no terminal needed.
- **Browsers:** Chromium 156 (Debian package, disk cache capped at
  256MB) and Firefox ESR. Plain Chromium as chosen: **no Google
  Chrome, no Widevine, no Google Sync** — Netflix/Spotify-type DRM
  streams won't play in Chromium. For video, use **Firefox ESR**:
  Chromium dropped libva-intel-driver (i965) support in v116 and
  Debian's i965 driver fails Chromium's surface export (bug 1153873),
  while Firefox does VA-API hardware H.264 decode via i965. Firefox
  is preset to prefer H.264 over VP9/AV1 (the h264ify approach, no
  extension). Chromium is left with clean software decoding — no
  forced VA-API/blocklist flags.
- **Apps:** Thunar file manager, Mousepad text editor, Ristretto image
  viewer, mpv media player (hardware decode, safe fallback), Xfce
  Terminal, Synaptic graphical package manager, Pavucontrol sound
  settings, Blueman Bluetooth manager. No LibreOffice or other large
  extras — installed size is about 3.0GB, leaving comfortable headroom
  on 16GB. A microSD card or USB stick is a good home for files/media.
- **Hardware support baked in (no first-boot downloads needed):**
  - Wi-Fi: `firmware-iwlwifi` including `iwlwifi-7265D-29.ucode` for
    the Intel Wireless-AC 7265, plus Bluetooth firmware; NetworkManager
    with the Wi-Fi picker in the panel.
  - Touchpad: Elan I2C (`elan_i2c` / `i2c_hid_acpi` modules present),
    libinput config with tap-to-click, two-finger scroll and
    two-finger right-click.
  - Keyboard: xkb model `chromebook` (verified present in Debian's
    xkb-data), US layout. The Search key acts as Super. Top-row keys
    (back/forward/refresh/fullscreen/overview, brightness, volume)
    should map as media/function keys — this is on the test list.
  - Graphics: i915 + Mesa, VA-API drivers (`i965-va-driver`,
    `mesa-va-drivers`).
  - Audio: PipeWire + WirePlumber, Realtek RT5650 codec driver
    (`snd_soc_rt5645`, ACPI alias 10EC5650) and the SST machine driver,
    with `snd-intel-dspcfg dsp_driver=2` (SST) for
    Cherry Trail/Braswell, alsa-ucm-conf/alsa-topology-conf plus
    vendored alsa-ucm-conf-cros profiles, WirePlumber headroom
    config, alsactl-init service, and dbus-user-session so the
    PipeWire/WirePlumber user services get a session bus.
    **Audio is the least certain part** — see the test list.
  - `intel-microcode`, `firmware-misc-nonfree`, `firmware-intel-sound`,
    `firmware-sof-signed`, `firmware-realtek`, `bluez-firmware`.
  - zram swap: 50% of RAM (≈2GB), zstd — no swap partition needed.
- **Installer:** Calamares (graphical, "Install WiredOS" icon on the
  live desktop; it never auto-starts). Installing replaces ChromeOS
  Flex on the internal drive — back up anything local first. The
  installer removes only the live-boot/live-config packages and itself;
  firmware, Chromium and the hardware configuration stay.

## Video expectations (honest)

The N3060's HD Graphics 400 hardware-decodes **H.264** (and VP8).
It does **not** hardware-decode HEVC, AV1, or (practically) VP9, which
YouTube often serves by default — those fall back to software decoding
on a 1.6GHz dual-core, so expect smooth **720p**, with 1080p only when
the stream is H.264. If a video stutters, dropping it to 720p is the
fix, not a fault. Use **Firefox ESR** for YouTube/video (hardware
H.264 via VA-API/i965, preset to prefer H.264); Chromium
software-decodes and will be slower at video. mpv handles local
files and direct streams well with the same hardware decoder.

## Write the USB stick

Use a USB stick of **8GB or larger** (everything on it will be erased).

- **balenaEtcher:** select the ISO, select the stick, Flash. Done.
- **Rufus (Windows):** select the ISO; when asked, choose **DD mode**
  (not ISO mode). Everything else default.

## Boot it (USB test — Flex untouched)

1. Plug the stick into the Chromebook, power on.
2. At the MrChromebox/UEFI boot screen, open the boot menu
   (usually **Esc** at the boot logo, then choose the USB device;
   on some builds it's in the UEFI setup under Boot Manager).
3. Choose **"WiredOS 0.1.2 - Live (test from USB, nothing installed)"**.
4. Wait for the desktop. First boot from USB can take a minute or two.
   You should land on the Xfce desktop already logged in, with
   Chromium and Install WiredOS icons. **Don't click Install yet** —
   test first. Shutting down and removing the stick returns you to
   ChromeOS Flex exactly as before.

Other boot entries: *Live with persistence* (optional, see below) and
*Safe graphics* (verbose, `nomodeset`) if the screen stays black.

### Optional: persistence

By default the live session forgets everything on reboot. If you want
settings/Wi-Fi to survive on the stick, create an ext4 partition in the
stick's remaining free space (e.g. with GParted on another machine),
label it exactly `wiredos-persistence`, and put a file `persistence.conf`
on it containing the single line `/ union`. Then use the persistence
boot entry. The default entry never depends on this.

## Live-test checklist

Please check these in the live session and report back what works:

- [ ] Desktop appears, auto-logged in, panel icons visible
- [ ] **Wi-Fi:** click the network icon in the panel, join your network
- [ ] **Browsers:** Chromium opens/loads pages; **Firefox ESR**
      plays a 720p YouTube video smoothly (hardware H.264)
- [ ] **Keyboard:** normal typing; top row (brightness, volume, mute,
      back/forward/refresh); Search key opens the app menu (Super)
- [ ] **Touchpad:** move, tap-to-click, two-finger scroll,
      two-finger tap = right-click, physical click
- [ ] **Sound out:** play something at **low volume first** (speakers),
      then headphones if you have them. Note: Flex on this model is
      reported to have broken internal sound/mic, so this check matters
      — WiredOS may or may not do better; it is untested on real SETZER
      hardware.
- [ ] **Microphone:** record a few seconds (e.g. in Chromium's mic
      test or `arecord` via Pavucontrol's Input tab). A SETZER owner
      report on another distro found speakers/webcam worked but the
      internal mic did not — **the mic is not promised**.
- [ ] **Webcam** (optional): any site/app that shows a preview
- [ ] **Battery:** percentage in the panel, roughly sane; charging icon
      when plugged in
- [ ] **Suspend:** close the lid, wait, open — does it wake to the
      desktop? (If it doesn't wake, hold power to restart; Flex is
      still untouched.)
- [ ] **Bluetooth** (optional): panel icon, pair something if handy
- [ ] Shutdown from the menu works; Flex boots normally afterwards

## If you decide to install (later, optional)

Only after the live test looks good:

1. Back up anything local in Flex you care about — installing
   **replaces Flex** on the 16GB eMMC.
2. Boot the live USB again, click **Install WiredOS**, follow the
   graphical installer (language, keyboard, erase disk, your user).
   No swap partition is needed; zram handles swap.
3. Reboot without the stick. First things: join Wi-Fi, open Synaptic
   or a terminal and run updates (`sudo apt update && sudo apt upgrade`
   — or Synaptic's Reload / Mark All Upgrades), then you're set.

Estimated installed size ≈3.0GB of 16GB, before your files and updates.

## Background: firmware (already done on this machine — do not redo)

For the record only: a stock Chromebook can't boot a normal Linux USB.
SETZER/RELM's RW_LEGACY slot is end-of-life, so the route is MrChromebox
UEFI Full ROM, which requires opening the machine (six rubber pads,
eleven 4mm Phillips #00 screws, pry the keyboard assembly carefully —
two ribbon cables), removing the black write-protect screw near the
keyboard ribbon connector, enabling Developer Mode (which wipes the
drive), backing up the stock firmware during the MrChromebox script,
then flashing. After that flash ChromeOS no longer boots normally.
**If your machine already has the UEFI Full ROM, none of this
applies** — it's documented here only so the history is clear.
GalliumOS was not used: it's based on an old, end-of-life Ubuntu and is
no longer maintained.

## Caveats

- Built and boot-tested in QEMU (UEFI) only — **not yet tested on real
  G5 hardware**. Wi-Fi/touchpad/keyboard drivers and firmware are
  verified present in the image; only the live test proves them.
- Audio (speakers/headphone/mic) is the most likely thing to need a
  fix after the first test, based on SETZER owner reports.
- No touchscreen on this unit, so none is configured or tested.
- Chromium has no Widevine/Google Sync (chosen); DRM streaming
  services may refuse to play in it.

## Build details

Reproducible from `build/` : `build.sh` (mmdebstrap, Debian 13 trixie,
official repos only), `configure.sh` (overlay in `build/overlay/`),
`make-iso.sh` (squashfs + GRUB UEFI/BIOS iso-hybrid). Package list in
`packages.txt`.

ISO: `wiredos-hp-chromebook-11-g5-0.1.2-amd64.iso` — see `SHA256SUMS`.

## Credits

WiredOS was requested by the repo owner and built by **Lain**, his AI
assistant (Muse). Lain designed the system, wrote the build scripts and
configuration, debugged the installer, video, and audio issues across
versions 0.1–0.1.2, and prepared this repository. The owner tested every
build on real HP Chromebook 11 G5 hardware and reported what broke —
WiredOS exists because he asked for it and stuck with the debugging.
