#!/bin/sh
# Solaris 10: build OpenSSL with the Studio cc (/var/tmp/studio.tar.bz2,
# unpacked here and thrown away with the VM) and check how the weak
# references to nanosleep() and clock_gettime() come out.
#   $1 = a  master (/var/tmp/base.tar.gz) without -lrt: should not link
#        b  master with the change (/var/tmp/openssl-patched.tar.gz)
#           without -lrt: build, warnings, nm, OSSL_sleep, make test
#        m  master with -lrt: make test, to compare with b
PATH=/usr/xpg4/bin:/usr/pkg/bin:/usr/sfw/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
v=${1:?variant}
TESTS='-test_tls13psk -test_cmp_http'
S=/var/tmp/studio
rm -rf $S && mkdir -p $S && cd $S || exit 2
bzcat /var/tmp/studio.tar.bz2 | /bin/tar -xf - || { echo "studio unpack failed"; exit 2; }
rm -f /var/tmp/studio.tar.bz2
# Give the unpacked tree a plain name, so that paths in messages do not
# carry the distribution's own.
for d in $S/*; do mv "$d" $S/x; break; done
CCDIR=`find $S -name cc | grep '/bin/cc$' | head -1`
[ -n "$CCDIR" ] || { echo "no cc in the unpacked tree (`du -sk $S | cut -f1` KB)"; exit 2; }
CCDIR=`dirname $CCDIR`
PATH=$CCDIR:$PATH; export PATH
echo "=== cc -V"; cc -V 2>&1 | head -3
# The Studio tarball carries the Solaris 10 patches its cc needs, and
# its own script to apply them; without them iropt and ube do not load.
IP=`find $S -name install_patches.sh | head -1`
[ -n "$IP" ] || { echo "no patch script in the tree"; exit 2; }
if [ $v = d ]; then
	echo "=== patch script"; sed "s|$S/x/||g" "$IP"
	echo "=== patch directories"; ls `dirname $IP`/* 2>&1 | sed "s|$S/x/||g"
fi
showrev -p 2>/dev/null | awk '{print $2}' | sort > /var/tmp/rev.before
echo "=== applying the bundled patches `date`"
(cd `dirname $IP` && sh ./install_patches.sh) > /var/tmp/ip.log 2>&1; echo "patch script rc=$?"
sed "s|$S/x/||g" /var/tmp/ip.log | grep -v '^ *$' | ggrep -i -E 'patch|reboot|error|fail|already|success|install' | head -60
showrev -p 2>/dev/null | awk '{print $2}' | sort > /var/tmp/rev.after
echo "=== showrev -p: `wc -l < /var/tmp/rev.before` before, `wc -l < /var/tmp/rev.after` after; added:"
comm -13 /var/tmp/rev.before /var/tmp/rev.after | sed 's/^/  /'
ls /usr/lib/libsunmath* /lib/libsunmath* 2>&1
echo 'int main(void){return 0;}' > /var/tmp/t.c
for o in -xO0 -xO5; do echo "--- cc $o"; cc $o -o /var/tmp/t /var/tmp/t.c 2>&1 | head -4; /var/tmp/t && echo "ran ok"; rm -f /var/tmp/t; done
[ $v = d ] && exit 0
if [ $v = w ]; then
	# The declarations of the change, alone: a shared library that refers
	# to nanosleep() and clock_gettime() weakly, and a program using it.
	mkdir -p /var/tmp/w && cd /var/tmp/w || exit 2
	cat > w.c <<'C'
#include <stdio.h>
#include <time.h>
#include <unistd.h>
#pragma weak nanosleep
#pragma weak clock_gettime
int
w_check(void)
{
	struct timespec ts;

	printf("nanosleep %s, clock_gettime %s\n",
	    nanosleep == NULL ? "NULL" : "present",
	    clock_gettime == NULL ? "NULL" : "present");
	if (nanosleep != NULL) {
		ts.tv_sec = 0;
		ts.tv_nsec = 200000000;
		printf("nanosleep() = %d\n", nanosleep(&ts, NULL));
	}
	if (clock_gettime != NULL)
		printf("clock_gettime() = %d, tv_sec %ld\n",
		    clock_gettime(CLOCK_REALTIME, &ts), (long)ts.tv_sec);
	return 0;
}
C
	echo 'int w_check(void); int main(void) { return w_check(); }' > m.c
	for o in -xO0 -xO5; do for m in "" -m64; do
		echo "=== $o $m"
		cc -xc99=all $o $m -D_REENTRANT -KPIC -G -o libw.so w.c || continue
		echo "--- nm libw.so"; nm libw.so | grep -E '[|](nanosleep|clock_gettime)$'
		echo "--- NEEDED"; elfdump -d libw.so | grep NEEDED
		for l in none -lrt; do
			[ $l = none ] && l=
			cc $o $m -o m m.c -L. -lw $l -R`pwd` || continue
			echo "--- run, linked ${l:-without -lrt}: `ldd m | grep -c librt` librt"
			./m
		done
	done; done
	exit 0
fi
echo 'int main(void){return 0;}' > /var/tmp/t.c && cc -o /var/tmp/t /var/tmp/t.c && /var/tmp/t && echo "cc compiles and links"
case $v in
a) tb=/var/tmp/base.tar.gz LD= ;;
b) tb=/var/tmp/openssl-patched.tar.gz LD= ;;
m) tb=/var/tmp/base.tar.gz LD=-lrt ;;
esac
rm -rf /var/tmp/ossl && mkdir -p /var/tmp/ossl && cd /var/tmp/ossl || exit 2
gzip -dc $tb | gtar xf - && cd openssl-* || exit 2
target=solaris64-x86_64-cc
isainfo -b
# Studio 12.6 does not compile C99 by default and the target does not ask
# for it; pass it as a Configure argument so the target's own flags stay.
# If the build still fails, the next set of options is tried.
# OSSL_BEGIN_ALLOW_DEPRECATED expands to a #pragma inside a macro for
# __SUNPRO_C, which cc rejects; OPENSSL_SUPPRESS_DEPRECATED makes it empty.
for opts in "-xc99=all -DOPENSSL_SUPPRESS_DEPRECATED" \
    "-xc99=all -DOPENSSL_SUPPRESS_DEPRECATED no-asm"; do
CPPFLAGS=-D_REENTRANT LDFLAGS="$LD" perl ./Configure shared no-devcryptoeng $opts $target > ../conf.log 2>&1 || {
	echo "Configure $target failed"; tail -5 ../conf.log; target=solaris-x86-cc
	CPPFLAGS=-D_REENTRANT LDFLAGS="$LD" perl ./Configure shared no-devcryptoeng $opts $target > ../conf.log 2>&1 || { tail -20 ../conf.log; exit 1; }; }
echo "=== options: $opts"
echo "configdata.pm:"; grep -n -E 'xc99|"-xO5' configdata.pm | head -5
echo "=== variant $v, $target"
grep -E '^(CC|CFLAGS|CPPFLAGS|LDFLAGS|EX_LIBS|CNF_EX_LIBS)=' Makefile
if [ $v = b ]; then
	gmake build_generated > ../gen.log 2>&1 || { tail -20 ../gen.log; exit 1; }
	echo "=== cc on the two files the change touches"
	for o in crypto/libcrypto-lib-sleep.o providers/implementations/rands/seeding/libdefault-lib-rand_unix.o \
	    crypto/libcrypto-shlib-sleep.o; do
		gmake $o > ../one.log 2>&1; echo "$o rc=$?"; grep -v '^cc ' ../one.log | sed 's/^/  /'
	done
fi
echo "=== build `date`"
if gmake -j4 > ../build.log 2>&1; then echo "build ok"; break; fi
echo "BUILD FAILED with $opts"; ggrep -B2 -A8 -m 3 -E 'Undefined|ld: fatal|error' ../build.log | cut -c1-300 | head -40
[ $v = a ] && grep -q -E 'Undefined' ../build.log && break
gmake clean > /dev/null 2>&1
done
if tail -3 ../build.log | grep -q 'Error'; then [ $v = a ] && exit 0; exit 1; fi
echo "a compile line:"; grep -m1 'sleep\.c' ../build.log | cut -c1-400
echo "warnings in the build log: `grep -c -i warning ../build.log`"
grep -i -E 'sleep\.c|rand_unix\.c' ../build.log | grep -i -E 'warning|error' | head
for f in libcrypto.so apps/openssl; do
	echo "--- $f: NEEDED"; elfdump -d $f | grep NEEDED
	echo "--- $f: nanosleep and clock_gettime"; nm $f | grep -E '[|](nanosleep|clock_gettime)$'
done
if [ $v = b ]; then
	cat > ../s.c <<'C'
#include <stdio.h>
#include <sys/time.h>
#include <openssl/crypto.h>
int
main(void)
{
	struct timeval a, b;

	gettimeofday(&a, NULL);
	OSSL_sleep(1500);
	gettimeofday(&b, NULL);
	printf("slept %ld ms\n", (long)((b.tv_sec - a.tv_sec) * 1000 +
	    (b.tv_usec - a.tv_usec) / 1000));
	return 0;
}
C
	for l in none -lrt; do
		[ $l = none ] && l=
		cc -m64 -D_REENTRANT -Iinclude -o ../s ../s.c -L. -lcrypto $l -R`pwd` 2>&1 ||
			cc -D_REENTRANT -Iinclude -o ../s ../s.c -L. -lcrypto $l -R`pwd` || continue
		echo "--- OSSL_sleep(1500), link ${l:-without -lrt}: `ldd ../s | grep -c librt` librt"
		../s
	done
fi
[ $v = a ] && exit 0
echo "=== test `date`"
gmake test HARNESS_JOBS=4 TESTS="$TESTS" > ../test.log 2>&1; echo "test rc=$?"
grep -E '^(Files=|Result:)' ../test.log
echo "failed test files:"
sed -n 's/.*Looks like you failed .*\] \([0-9][0-9]-[^ ]*\.t\).*/  \1/p' ../test.log | sort -u
