#!/bin/sh
# Solaris 10: with the security/openssl change that adds -std=gnu99 for
# gcc before 5 only, see what pkgsrc passes with this image's gcc 6 and
# with the system's gcc 3.4.3, then build with gcc 6.  The Makefiles
# come in as /var/tmp/Makefile.orig and Makefile.new, the distfile as
# /var/tmp/openssl-*.tar.gz.
BASEPATH=/usr/xpg4/bin:/usr/pkg/bin:/usr/pkg/sbin:/usr/sfw/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
P=/usr/pkgsrc/security/openssl
PATH=$BASEPATH; export PATH
cd $P || exit 2
grep -q '^WRKOBJDIR' /usr/pkg/etc/mk.conf || echo 'WRKOBJDIR=	/var/tmp/pkgsrc-work' >> /usr/pkg/etc/mk.conf
head -1 Makefile; grep '^DISTNAME' Makefile
if cmp Makefile /var/tmp/Makefile.orig; then
	cp /var/tmp/Makefile.new Makefile
else
	# An older tree: apply the same change to it.
	cp Makefile Makefile.orig
	diff -u /var/tmp/Makefile.orig /var/tmp/Makefile.new | /usr/pkg/bin/gpatch -p0 Makefile ||
		diff -u /var/tmp/Makefile.orig /var/tmp/Makefile.new | patch Makefile || exit 2
fi
grep -n -E 'USE_CC_FEATURES|compiler.mk|CC_VERSION|std=gnu99' Makefile
for g in gcc6 sfw; do
	case $g in
	gcc6) PATH=/usr/pkg/gcc6/bin:$BASEPATH ;;
	sfw) PATH=$BASEPATH ;;
	esac
	export PATH
	echo "=== $g: `command -v gcc`: `gcc --version | head -1`"
	for v in CC_VERSION CFLAGS USE_CC_FEATURES FORCE_C_STD; do
		echo "$v=`bmake show-var VARNAME=$v 2>&1`"
	done
done
PATH=/usr/pkg/gcc6/bin:$BASEPATH; export PATH
mkdir -p /usr/pkgsrc/distfiles && cp /var/tmp/openssl-*.tar.gz /usr/pkgsrc/distfiles/
bmake clean >/dev/null 2>&1
echo "=== build with gcc 6 `date`"
if bmake build > /var/tmp/build.log 2>&1; then
	echo "build ok"
else
	echo "FAILED: build"; grep -n -E 'error|Undefined|ld: fatal' /var/tmp/build.log | head -20; tail -20 /var/tmp/build.log
fi
W=`bmake show-var VARNAME=WRKSRC`
grep -n -A3 '"CFLAGS" =>' $W/configdata.pm | head -8
echo "--- o_str.c compile line:"; grep 'crypto/o_str.c' /var/tmp/build.log | head -1
echo "--- -std in the build log: `grep -c -e '-std=' /var/tmp/build.log`"
