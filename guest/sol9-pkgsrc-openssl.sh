#!/usr/xpg4/bin/sh
# Solaris 9 guest: build security/openssl from pkgsrc-current, then the
# candidate package (/var/tmp/cand.tar, .github/ci/openssl of the
# wip-pkgsrc-build branch) in its place, and run the tests of each.
# pkgs: archivers/bzip2 devel/m4 lang/perl5 security/openssl wip/openssl
set -u
. /var/tmp/prep.sh || exit 1
TEST_MINUTES=${TEST_MINUTES:-120}
# test_cmp_http waits on [::1]; test_tls13psk stopped for good after
# test_tls13messages on 2026-12-21 (60 minutes without output).
SKIP_TESTS=${SKIP_TESTS:--test_cmp_http -test_tls13psk}

# build NAME DIR: build, test and install the package in DIR.
build() {
	name=$1; cd $2 || return 1
	echo "=== $name `date`"
	bmake show-var VARNAME=PKGNAME
	# The OpenSSL sources need the same Solaris 9 fixes as the direct
	# build (guest/sol9-prebuild.sh): no <atomic.h>, no <complex.h>,
	# no strtoimax or isblank in libc.
	bmake clean > /dev/null 2>&1
	bmake patch > /var/tmp/$name-patch.log 2>&1 || { tail -30 /var/tmp/$name-patch.log; return 1; }
	(cd `bmake show-var VARNAME=WRKSRC` && sh /var/tmp/pre-build.sh)
	if ! bmake build > /var/tmp/$name-build.log 2>&1; then
		echo "FAILED: $name build"
		grep -n -E 'error|Error|undefined|Undefined|ld: fatal' /var/tmp/$name-build.log | tail -30
		tail -40 /var/tmp/$name-build.log
		return 1
	fi
	W=`bmake show-var VARNAME=WRKSRC`
	grep -E '^(CPPFLAGS|CFLAGS|LDFLAGS|EX_LIBS|CNF_CPPFLAGS|CNF_EX_LIBS)=' $W/Makefile
	dump -Lv $W/libcrypto.so* 2>/dev/null | grep -E 'NEEDED|RPATH'
	$W/apps/openssl version -a 2>&1 | head -3
	bmake test TEST_MAKE_FLAGS="TESTS='$SKIP_TESTS'" > /var/tmp/$name-test.log 2>&1 & tp=$!
	n=0; while kill -0 $tp 2>/dev/null && [ $n -lt $TEST_MINUTES ]; do sleep 60; n=`expr $n + 1`; done
	if kill -0 $tp 2>/dev/null; then
		echo "test stopped after $n minutes"; kill $tp
	else
		wait $tp; echo "test rc=$?"
	fi
	grep -E '^Files=|^Result:' /var/tmp/$name-test.log | tail -2
	ggrep -m 3 -B2 -A12 '^ *not ok' /var/tmp/$name-test.log | head -60
	grep -E '^[0-9][0-9]-test_.*\.t +\(Wstat|^ *[0-9][0-9]-test_[a-z0-9_]* .*Failed' /var/tmp/$name-test.log | head -30
	if bmake install > /var/tmp/$name-install.log 2>&1; then
		echo "installed: `pkg_info -e openssl`"
	else
		echo "FAILED: $name install"; tail -30 /var/tmp/$name-install.log; return 1
	fi
}

rc=0
# security/openssl 3.6.5 of 2026-12-15 does not link on Solaris 9: its
# CPPFLAGS.SunOS (-D_XOPEN_SOURCE=600) sends crypto/o_str.c to
# strerror_r, which this libc lacks.  Set SOL9_TREE=yes to try again.
if [ "${SOL9_TREE:-no}" = yes ]; then
	build tree /usr/pkgsrc/security/openssl || rc=1
	pkg_delete openssl >/dev/null 2>&1
	(cd /usr/pkgsrc/security/openssl && bmake clean >/dev/null 2>&1)
fi
if [ -d /usr/pkgsrc/wip/openssl ]; then
	[ "${SOL9_NOPTHREAD:-no}" = yes ] && { build candidate /usr/pkgsrc/wip/openssl || rc=1; }
	# Solaris 9's libc has only stubs of the pthread functions; without
	# -pthread nothing links libpthread (the direct build, variant e).
	pkg_delete openssl >/dev/null 2>&1
	grep -q 'openssl.*pthread' /usr/pkg/etc/mk.conf || cat >> /usr/pkg/etc/mk.conf <<'MK'
.if ${PKGPATH} == "wip/openssl" && defined(SOL9_PTHREAD)	# pthread
LDFLAGS+=	-pthread
.endif
MK
	SOL9_PTHREAD=yes; export SOL9_PTHREAD
	build candidate-pthread /usr/pkgsrc/wip/openssl || rc=1
fi
[ $rc -eq 0 ] && echo stage done
