#!/bin/sh
# Look at the CDs: El Torito images, top level, boot files.
set -u
for n in 1 2; do
	echo "=== CD $n"
	xorriso -indev media9/cd$n.iso -report_el_torito plain 2>/dev/null
	xorriso -indev media9/cd$n.iso -find / -maxdepth 3 2>/dev/null | head -80
done
xorriso -osirrox on -indev media9/cd1.iso -extract_boot_images out/ 2>&1 | tail -3
ls -l out
for f in out/*; do file "$f"; mdir -/ -i "$f" :: 2>/dev/null | head -60; done
xorriso -osirrox on -indev media9/cd1.iso -extract /boot out/boot 2>/dev/null
find out/boot -type f | head -50
cat out/boot/solaris/bootenv.rc 2>/dev/null
