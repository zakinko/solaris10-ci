#!/bin/sh
# Build openssl from /var/tmp/openssl-*.tar.gz the way pkgsrc's
# security/openssl does on SunOS, then run its test suite.
#   $1 = a  CPPFLAGS -D_XOPEN_SOURCE=600 -D__EXTENSIONS__, LDFLAGS -lrt
#        b  as a, without -lrt
#        c  as a, without -D_XOPEN_SOURCE=600
#        d  CPPFLAGS -D_REENTRANT, LDFLAGS -lrt (OpenSSL's solaris gcc
#           targets set neither -pthread nor -D_REENTRANT, so errno is
#           not per-thread)
#        e  as d, without -lrt
#        f  as e, with -pthread (Solaris 9: its libc's pthread functions
#           are stubs, and the solaris gcc targets link no thread library)
#        h  as e, no-shared
#   $2... passed to make test as TESTS (with V=1), e.g. -test_cmp_http
#   to skip one or test_bio_dgram to run just that
set -u
# /opt holds the Solaris 9 image's tools (perl 5.38, OpenCSW gcc 4.6).
PATH=/opt/perl/bin:/opt/csw/gcc4/bin:/opt/csw/bin:/usr/xpg4/bin:/usr/pkg/gcc6/bin:/usr/pkg/bin:/usr/sfw/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
v=${1:?variant}
# "e:base" builds variant e from /var/tmp/base.tar.gz instead.
tarball='/var/tmp/openssl-*.tar.gz'
case $v in *:base) v=${v%:base}; tarball=/var/tmp/base.tar.gz ;; esac
shift
# Words starting with "+" are options for post-build.sh, the rest TESTS.
tests= opts=
for w in ${*-}; do
	case $w in
	+*) opts="$opts $w" ;;
	*) tests="${tests:+$tests }$w" ;;
	esac
done
shared=shared
case $v in
a) CPPFLAGS='-D_XOPEN_SOURCE=600 -D__EXTENSIONS__' LDFLAGS='-lrt' ;;
b) CPPFLAGS='-D_XOPEN_SOURCE=600 -D__EXTENSIONS__' LDFLAGS='' ;;
c) CPPFLAGS='-D__EXTENSIONS__' LDFLAGS='-lrt' ;;
d) CPPFLAGS='-D_REENTRANT' LDFLAGS='-lrt' ;;
e) CPPFLAGS='-D_REENTRANT' LDFLAGS='' ;;
f) CPPFLAGS='-D_REENTRANT' LDFLAGS='-pthread' ;;
h) CPPFLAGS='-D_REENTRANT' LDFLAGS='' shared=no-shared ;;
*) echo "unknown variant $v" >&2; exit 2 ;;
esac
# gcc 6 from pkgsrc comes first in PATH; gcc 3.4.3 cannot compile
# OpenSSL 4 (deprecated("msg") attributes need gcc 4.5).
# Like pkgsrc's do-configure, leave CC unset so the target's "gcc" is used.
unset CC
CFLAGS='-O2'
# gcc 4 (OpenCSW's 4.6 on Solaris 9) defaults to gnu89; OpenSSL needs C99.
case $(gcc -dumpversion) in 4.*) CFLAGS="$CFLAGS -std=gnu99" ;; esac
export CPPFLAGS LDFLAGS CFLAGS

uname -a
head -1 /etc/release
gcc --version | head -1
perl -v | sed -n 2p
gmake --version | head -1

rm -rf /var/tmp/ossl && mkdir -p /var/tmp/ossl && cd /var/tmp/ossl
gzip -dc $tarball | gtar xf -
cd openssl-*
# A platform's source adjustments, if given (Solaris 9 needs some).
if [ -f /var/tmp/pre-build.sh ]; then
	echo "=== pre-build"
	sh /var/tmp/pre-build.sh
fi

# security/openssl passes OPENSSL_HOST.SunOS-${MACHINE_ARCH}.
case $(grep '^ABI' /usr/pkg/etc/mk.conf 2>/dev/null | awk '{print $NF}') in
64) target=solaris64-x86_64-gcc ;;
*)  target=solaris-x86-gcc ;;
esac
grep '^ABI' /usr/pkg/etc/mk.conf 2>/dev/null
echo "=== config -t"
./config -t 2>&1 | tail -5
echo "=== Configure (variant $v: CPPFLAGS=$CPPFLAGS LDFLAGS=$LDFLAGS)"
env PERL="$(command -v perl)" perl ./Configure --prefix=/var/tmp/ossl/inst \
	--libdir=lib --openssldir=/var/tmp/ossl/inst/ssl $shared \
	no-devcryptoeng $target || exit 1
grep -E '^(CPPFLAGS|LDFLAGS|EX_LIBS|LIB_CPPFLAGS|LIB_LDFLAGS|CNF_CPPFLAGS|CNF_EX_LIBS)=' Makefile

echo "=== build"
if ! gmake -j2 depend all > ../build.log 2>&1; then
	echo "BUILD FAILED"
	grep -n -i -E 'undefined|error|referenced in' ../build.log | head -60
	# Every failing file at once, not only the first.
	MAKEFLAGS=k gmake -k all > ../build-k.log 2>&1
	echo "--- all errors (gmake -k)"
	grep -E 'error:|undefined|referenced in' ../build-k.log | sort | uniq -c | sort -rn | head -80
	tail -40 ../build.log
	exit 1
fi
echo "build ok"
grep -i -E 'warning.*(implicit|clock_gettime|nanosleep|sched_yield)' ../build.log | sort -u | head -20
for f in libcrypto.so libssl.so apps/openssl; do
	[ -f $f ] || continue
	echo "--- ldd $f"; ldd $f
	echo "--- NEEDED $f"; elfdump -d $f | grep NEEDED
done

# How the weak references came out, where there are any.
for f in libcrypto.so apps/openssl; do
	[ -f $f ] || continue
	echo "--- $f: nanosleep and clock_gettime"
	nm $f | grep -E '[|](nanosleep|clock_gettime)$'
done

# A diagnosis to run in the built tree before the tests, if given.
if [ -f /var/tmp/post-build.sh ]; then
	echo "=== post-build"
	sh /var/tmp/post-build.sh $opts
fi

echo "=== test"
# A test that dies leaves a core for the stack below.
ulimit -c unlimited
# The output goes to the job log as it comes, so that a run stopped by
# the time limit still shows how far it got; a watchdog stops the
# suite after ${TEST_MINUTES:-90} minutes so that the summary is printed.
case $tests in -*) v= ;; *) v=1 ;; esac
gmake test HARNESS_JOBS=4 ${tests:+TESTS="$tests"} ${tests:+${v:+V=1}} > ../test.log 2>&1 &
tpid=$!
# A hang is looked at before the kill.
minutes=${TEST_MINUTES:-90}
# Selected tests get 15 minutes, unless all but some are selected.
case $tests in ''|-*) ;; *) minutes=15 ;; esac
( sleep $((minutes * 60)); echo "WATCHDOG: stopping make test"; \
  [ ! -f /var/tmp/hang-diag.sh ] || sh /var/tmp/hang-diag.sh; \
  pkill -TERM -P $tpid; sleep 5; kill $tpid ) >> ../test.log 2>&1 &
wpid=$!
tail -f ../test.log &
tailpid=$!
wait $tpid
rc=$?
kill $wpid $tailpid 2>/dev/null
sleep 1
# tail -f can drop output; print the whole log for a selected run.
case $tests in ''|-*) ;; *) echo "=== test.log"; cat ../test.log ;; esac
echo "=== summary"
grep -E '^(Files=|Result:)' ../test.log
grep WATCHDOG ../test.log
# With HARNESS_JOBS the harness prints no per-file summary; a failing
# file's name follows "Looks like you failed" on the same line.
echo "failed test files:"
sed -n 's/.*Looks like you failed .*\] \([0-9][0-9]-[^ ]*\.t\).*/  \1/p' ../test.log | sort -u
echo "test files that never reported (hung or not selected):"
ls test/recipes | grep '^[0-9][0-9]-.*\.t$' | while read t; do
	grep "\] $t \." ../test.log >/dev/null || echo "  $t"
done
for c in $(find . -name core -type f 2>/dev/null); do
	echo "=== $c: $(file $c)"
	pstack $c 2>&1 | head -60
done
echo "make test exit $rc"
exit $rc
