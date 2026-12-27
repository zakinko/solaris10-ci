#!/usr/xpg4/bin/sh
# Unpack zakinko/netbsd-zfs afs-vicep/ and run it.
PATH=/opt/csw/gcc4/bin:/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
head -1 /etc/release
cd /var/tmp && gzip -dc bundle.tar.gz | tar xf - || exit 1
REAL=1 sh afs-vicep/guest.sh
