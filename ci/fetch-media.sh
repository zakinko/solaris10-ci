#!/bin/sh
# Download the installation media archive named by $SOL10_MEDIA_URL
# into $1/media.rar.  The URL is passed to curl on stdin so that it
# never appears in the process list or in the log.
set -eu
: "${SOL10_MEDIA_URL:?SOL10_MEDIA_URL is not set}"
dir=$1
mkdir -p "$dir"
printf 'url = "%s"\n' "$SOL10_MEDIA_URL" |
	curl -fsS --retry 5 --retry-delay 10 -C - -K - -o "$dir/media.rar" ||
	{ echo "media download failed" >&2; exit 1; }
ls -l "$dir/media.rar" | awk '{print "media archive:", $5, "bytes"}'
