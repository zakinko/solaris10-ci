#!/usr/xpg4/bin/sh
# Solaris 9 guest: what security/openssl's CPPFLAGS and CFLAGS come to
# with the candidate Makefile (/var/tmp/Makefile.new).
# pkgs: security/openssl
. /var/tmp/prep.sh || exit 1
cd /usr/pkgsrc/security/openssl || exit 1
cmp Makefile /var/tmp/Makefile.orig || exit 1
cp Makefile /var/tmp/Makefile.keep && cp /var/tmp/Makefile.new Makefile
for v in OS_VERSION CC_VERSION CPPFLAGS CFLAGS; do echo "$v=`bmake show-var VARNAME=$v`"; done
cp /var/tmp/Makefile.keep Makefile
echo stage done
