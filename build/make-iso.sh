#!/bin/bash
# WiredOS phase 3: squashfs + GRUB UEFI/BIOS iso-hybrid
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(cd .. && pwd)"
CHROOT="$PWD/chroot"
ISO_DIR="$PWD/iso"
ISO_NAME="wiredos-hp-chromebook-11-g5-0.1.1-amd64.iso"
KVER="$(ls "$CHROOT/boot" | sed -n 's/^vmlinuz-//p' | sort -V | tail -1)"
echo "kernel: $KVER"
test -n "$KVER"

rm -rf "$ISO_DIR"
mkdir -p "$ISO_DIR/live" "$ISO_DIR/boot/grub/i386-pc" "$ISO_DIR/EFI/BOOT"
cp "$CHROOT/boot/vmlinuz-$KVER" "$ISO_DIR/live/vmlinuz"
cp "$CHROOT/boot/initrd.img-$KVER" "$ISO_DIR/live/initrd.img"

# --- squashfs (kernel kept inside: Calamares unpacks this to eMMC) ---
if [ ! -f "$PWD/filesystem.squashfs" ] || [ "${REBUILD_SQUASH:-0}" = "1" ]; then
  mksquashfs "$CHROOT" "$PWD/filesystem.squashfs" \
    -comp zstd -Xcompression-level 15 -b 1M -noappend \
    -e var/cache/apt/archives/*.deb \
       var/lib/apt/lists/*_Packages root/.cache
fi
cp "$PWD/filesystem.squashfs" "$ISO_DIR/live/filesystem.squashfs"

# --- GRUB menu ---
COMMON="boot=live components username=user user-fullname=WiredOS hostname=wiredos locales=en_US.UTF-8 keyboard-layouts=us timezone=America/New_York"
cat > "$ISO_DIR/boot/grub/grub.cfg" <<EOF
set timeout=5
set default=0
insmod part_gpt
insmod part_msdos
insmod fat
insmod iso9660
insmod all_video
insmod gfxterm
terminal_output gfxterm

menuentry "WiredOS 0.1.1 - Live (test from USB, nothing installed)" {
    linux /live/vmlinuz $COMMON quiet loglevel=3
    initrd /live/initrd.img
}
menuentry "WiredOS 0.1.1 - Live with persistence (optional wiredos-persistence partition)" {
    linux /live/vmlinuz $COMMON persistence persistence-label=wiredos-persistence quiet loglevel=3
    initrd /live/initrd.img
}
menuentry "WiredOS 0.1.1 - Live, safe graphics (verbose, nomodeset)" {
    linux /live/vmlinuz $COMMON nomodeset
    initrd /live/initrd.img
}
EOF

# --- UEFI standalone GRUB ---
cat > "$PWD/embedded.cfg" <<'EOF'
search --no-floppy --file --set=root /live/filesystem.squashfs
set prefix=($root)/boot/grub
configfile $prefix/grub.cfg
EOF
grub-mkstandalone --directory="$CHROOT/usr/lib/grub/x86_64-efi" \
  -O x86_64-efi \
  --modules="part_gpt part_msdos fat iso9660 normal configfile search search_fs_file linux echo test all_video gfxterm" \
  -o "$ISO_DIR/EFI/BOOT/BOOTX64.EFI" \
  "boot/grub/grub.cfg=$PWD/embedded.cfg"

# EFI system partition image for El Torito / appended partition
rm -f "$PWD/efi.img"
dd if=/dev/zero of="$PWD/efi.img" bs=1M count=16 status=none
mkfs.vfat -F 12 -n WIREDOS_EFI "$PWD/efi.img" >/dev/null
mmd -i "$PWD/efi.img" ::/EFI ::/EFI/BOOT
mcopy -i "$PWD/efi.img" "$ISO_DIR/EFI/BOOT/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI

# --- BIOS GRUB ---
cp "$CHROOT/usr/lib/grub/i386-pc/"*.mod "$CHROOT/usr/lib/grub/i386-pc/"*.lst \
   "$ISO_DIR/boot/grub/i386-pc/" 2>/dev/null || true
grub-mkimage --directory="$CHROOT/usr/lib/grub/i386-pc" \
  -O i386-pc -o "$PWD/core.img" --prefix=/boot/grub \
  biosdisk iso9660 part_msdos part_gpt fat normal configfile search \
  search_fs_file linux echo test all_video gfxterm
cat "$CHROOT/usr/lib/grub/i386-pc/boot.img" "$PWD/core.img" \
  > "$ISO_DIR/boot/grub/i386-pc/eltorito.img"

# --- ISO-hybrid ---
xorriso -as mkisofs \
  -iso-level 3 -full-iso9660-filenames \
  -volid "WIREDOS_0_1_1" \
  -eltorito-boot boot/grub/i386-pc/eltorito.img \
  -eltorito-catalog boot/grub/boot.cat \
  -no-emul-boot -boot-load-size 4 -boot-info-table \
  --grub2-boot-info \
  --grub2-mbr "$CHROOT/usr/lib/grub/i386-pc/boot_hybrid.img" \
  -append_partition 2 0xef "$PWD/efi.img" \
  -appended_part_as_gpt \
  -eltorito-alt-boot \
  -e --interval:appended_partition_2:all:: \
  -no-emul-boot \
  -o "$ROOT/$ISO_NAME" \
  "$ISO_DIR"

echo "=== ISO done ==="
ls -lh "$ROOT/$ISO_NAME"
sha256sum "$ROOT/$ISO_NAME"
