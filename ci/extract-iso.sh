#!/bin/sh
# Extract the DVD image from $1/media.rar to $2/dvd.iso, quietly.
set -eu
src=$1 out=$2
tmp=$out/x.$$
mkdir -p "$tmp"
7z x -bso0 -bsp0 -o"$tmp" "$src/media.rar"
iso=$(find "$tmp" -type f -iname '*.iso' | head -1)
[ -n "$iso" ] || { echo "no ISO in the archive" >&2; exit 1; }
mv "$iso" "$out/dvd.iso"
rm -rf "$tmp"
ls -l "$out/dvd.iso" | awk '{print "DVD image:", $5, "bytes"}'
