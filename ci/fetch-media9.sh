#!/bin/sh
# Download the two Solaris 9 CD images named by $SOL9_MEDIA_URL (two
# URLs separated by a space) into $1/cd1.iso and $1/cd2.iso.  The URLs
# go to curl on stdin, so they appear neither in ps nor in the log.
set -eu
: "${SOL9_MEDIA_URL:?SOL9_MEDIA_URL is not set}"
dir=$1
mkdir -p "$dir"
n=1
for u in $SOL9_MEDIA_URL; do
	printf 'url = "%s"\n' "$u" |
		curl -fsS --retry 5 --retry-delay 10 -K - -o "$dir/cd$n.iso" ||
		{ echo "download of CD $n failed" >&2; exit 1; }
	n=$((n + 1))
done
[ -f "$dir/cd2.iso" ] || { echo "SOL9_MEDIA_URL should name two CDs" >&2; exit 1; }
ls -l "$dir" | awk 'NR>1 {print "CD image:", $5, "bytes"}'
