#!/bin/sh
# make-install-media.sh dvd.iso outdir id_rsa.pub
# Writes outdir/install.iso, the DVD with a GRUB menu that boots the
# JumpStart installer on ttya at once, and outdir/floppy.img, the
# profile diskette the installer looks for when booted with "install".
set -eu
iso=$1 out=$2 pub=$3
js=$out/js
rm -rf "$js" && mkdir -p "$js"

cp jumpstart/profile jumpstart/sysidcfg "$js/"
sed -e "s|@PUBKEY@|$(cat "$pub")|" jumpstart/finish.in > "$js/finish"
# rules.ok is rules plus the checksum line check(1M) appends; check
# takes it from Solaris /bin/sum, the System V algorithm (sum -s).
cp jumpstart/rules "$js/rules.ok"
echo "# version=2 checksum=$(sum -s "$js/rules.ok" | awk '{print $1}')" >> "$js/rules.ok"

rm -f "$out/floppy.img"
mkfs.fat -C -F 12 -n JUMPSTART "$out/floppy.img" 1440 >/dev/null
mcopy -i "$out/floppy.img" "$js/rules.ok" "$js/profile" "$js/finish" "$js/sysidcfg" ::
mdir -i "$out/floppy.img" ::

cat > "$out/menu.lst" <<'MENU'
default=0
timeout=2
serial --unit=0 --speed=9600
terminal serial
min_mem64 1024
title Oracle Solaris JumpStart, serial console ttya
	kernel$ /boot/multiboot kernel/$ISADIR/unix - install -B install_media=cdrom,console=ttya
	module$ /boot/$ISADIR/x86.miniroot
MENU

rm -f "$out/install.iso"
xorriso -indev "$iso" -outdev "$out/install.iso" -boot_image any replay \
	-map "$out/menu.lst" /boot/grub/menu.lst -commit 2>&1 | grep -v UPDATE | tail -5
xorriso -indev "$out/install.iso" -report_el_torito plain 2>/dev/null | grep 'img path'
