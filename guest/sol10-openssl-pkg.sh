#!/bin/sh
# Solaris 10: build, test and install security/openssl with the
# candidate Makefile (/var/tmp/Makefile.new, made against
# /var/tmp/Makefile.orig) using this image's gcc 6.  The distfile comes
# in as /var/tmp/openssl-*.tar.gz.
PATH=/usr/pkg/gcc6/bin:/usr/xpg4/bin:/usr/pkg/bin:/usr/pkg/sbin:/usr/sfw/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
TESTS=${TESTS:--test_tls13psk -test_cmp_http}
P=/usr/pkgsrc/security/openssl
cd $P || exit 2
grep -q '^WRKOBJDIR' /usr/pkg/etc/mk.conf || echo 'WRKOBJDIR=	/var/tmp/pkgsrc-work' >> /usr/pkg/etc/mk.conf
head -1 Makefile
cmp Makefile /var/tmp/Makefile.orig || exit 2
cp /var/tmp/Makefile.new Makefile
echo "=== diff"; diff -u /var/tmp/Makefile.orig Makefile
echo "=== show-var"
for v in OS_VERSION CC_VERSION CPPFLAGS CFLAGS LDFLAGS; do echo "$v=`bmake show-var VARNAME=$v`"; done
echo "=== libc: posix_memalign and strerror_r"
nm /lib/libc.so.1 | grep -E '[|](posix_memalign|strerror_r|strerror)$'
echo "(end of nm)"
mkdir -p /usr/pkgsrc/distfiles && cp /var/tmp/openssl-*.tar.gz /usr/pkgsrc/distfiles/
bmake clean >/dev/null 2>&1
echo "=== build `date`"
if bmake build > /var/tmp/build.log 2>&1; then echo "build ok"; else
	echo "FAILED: build"; grep -n -E 'error|Undefined|ld: fatal' /var/tmp/build.log | head -20
	/usr/sfw/bin/ggrep -A4 'Undefined' /var/tmp/build.log | head -10; exit 1; fi
W=`bmake show-var VARNAME=WRKSRC`
/usr/sfw/bin/ggrep -n -A3 '"CFLAGS" =>' $W/configdata.pm | head -4
echo "--- libcrypto: posix_memalign, strerror_r, ___errno"
nm $W/libcrypto.so.3 | grep UNDEF | grep -E '[|](posix_memalign|strerror_r|strerror|___errno|errno)$'
echo "=== test `date`"
bmake test TEST_MAKE_FLAGS="TESTS='$TESTS'" > /var/tmp/test.log 2>&1; echo "test rc=$?"
grep -E '^Files=|^Result:' /var/tmp/test.log | tail -2
echo "failed:"; sed -n "/^Test Summary Report/,/^Files=/p" /var/tmp/test.log | grep -v "^  *Failed test"; grep -E "^[0-9][0-9]-test_.* (Dubious|Failed|skipped: )" /var/tmp/test.log | head -40
echo "=== install"
pkg_delete openssl >/dev/null 2>&1
if bmake install > /var/tmp/install.log 2>&1; then
	echo "installed: `pkg_info -e openssl`"; /usr/pkg/bin/openssl version -a | head -6
else echo "FAILED: install"; tail -20 /var/tmp/install.log; fi
