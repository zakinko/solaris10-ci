#!/usr/xpg4/bin/sh
# Solaris 9 guest: try two changes to security/openssl of pkgsrc-current
# without the mk.conf workaround for C99: declaring C99 in the package,
# and a _XOPEN_SOURCE that Solaris 9's headers know.
# pkgs: security/openssl
set -u
. /var/tmp/prep.sh || exit 1
TESTS=${TESTS:-test_sanity test_bio_dgram test_quic*}
P=/usr/pkgsrc/security/openssl
MK=/usr/pkg/etc/mk.conf

# Drop the mk.conf block that set FORCE_C_STD for openssl.
perl -0pi -e 's/\.if [^\n]*# C99\nFORCE_C_STD=[^\n]*\n\.endif\n//' $MK
grep -q 'security/openssl.*pthread' $MK || cat >> $MK <<'MK'
.if ${PKGPATH} == "security/openssl"	# pthread
LDFLAGS+=	-pthread
.endif
MK
echo "=== mk.conf"; cat $MK
pkg_delete openssl >/dev/null 2>&1


cd $P || exit 1
# The candidate Makefile (/var/tmp/Makefile.new) is made against
# pkgsrc-current's; check this tree has the same one.
cmp Makefile /var/tmp/Makefile.orig && echo "the tree's Makefile is the one the change is made against" || exit 1
cp Makefile Makefile.orig && cp /var/tmp/Makefile.new Makefile
echo "=== diff"; diff -u Makefile.orig Makefile
echo "=== show-var"
for v in CC_VERSION CFLAGS CPPFLAGS USE_CC_FEATURES FORCE_C_STD; do echo "$v=`bmake show-var VARNAME=$v`"; done
bmake clean >/dev/null 2>&1
bmake patch > /var/tmp/fix-patch.log 2>&1 || { tail -20 /var/tmp/fix-patch.log; exit 1; }
W=`bmake show-var VARNAME=WRKSRC`
(cd $W && sh /var/tmp/pre-build.sh)
echo "=== build `date`"
if ! bmake build > /var/tmp/fix-build.log 2>&1; then
	echo "FAILED: build"; ggrep -n -m 20 -E 'error|Undefined|ld: fatal' /var/tmp/fix-build.log; exit 1
fi
echo "build ok, `ggrep -c 'error:' /var/tmp/fix-build.log` lines with error:"
echo "--- configdata.pm:"; ggrep -n -E '^ *"?(CFLAGS|CPPFLAGS)"? *=>' $W/configdata.pm | head -6
ggrep -n -A3 '"CFLAGS" =>' $W/configdata.pm | head -12
echo "--- o_str.c compile line:"; ggrep -m 1 'crypto/o_str.c' /var/tmp/fix-build.log
echo "--- socket calls and errno the libraries import:"
for l in $W/libcrypto.so.3 $W/libssl.so.3; do /usr/ccs/bin/nm $l | grep UNDEF | grep -E 'strerror|recvmsg|xnet|___errno|\|errno$' | sed "s|^|`basename $l`: |"; done
echo "=== test `date`"
bmake test TEST_MAKE_FLAGS="TESTS='$TESTS'" > /var/tmp/fix-test.log 2>&1 & tp=$!
n=0; while kill -0 $tp 2>/dev/null && [ $n -lt 90 ]; do sleep 60; n=`expr $n + 1`; done
if kill -0 $tp 2>/dev/null; then echo "test stopped after $n minutes"; kill $tp; else wait $tp; echo "test rc=$?"; fi
ggrep -E '^[0-9][0-9]-test_|^All tests|^Files=|^Result:' /var/tmp/fix-test.log | tail -30
echo "=== install"
pkg_delete openssl >/dev/null 2>&1
if bmake install > /var/tmp/fix-install.log 2>&1; then
	echo "installed: `pkg_info -e openssl`"
	/usr/pkg/bin/openssl version -a 2>&1 | head -2
	/usr/pkg/bin/openssl version -f
else
	echo "FAILED: install"; tail -30 /var/tmp/fix-install.log
fi
cp Makefile.orig Makefile && rm Makefile.orig
echo stage done
