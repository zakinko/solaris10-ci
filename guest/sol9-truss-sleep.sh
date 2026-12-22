#!/bin/sh
# Solaris 9: build libcrypto of OpenSSL master with the change that
# refers to nanosleep() and clock_gettime() weakly, without -lrt, and
# watch with truss what OSSL_sleep() calls when librt is not loaded.
# fetch: https://github.com/zakinko/openssl/archive/8cfc994f95e0e4b2a0e91c3d84ad928a001cb77c.tar.gz#openssl-patched.tar.gz
PATH=/opt/perl/bin:/opt/csw/gcc4/bin:/opt/csw/bin:/usr/pkg/gcc6/bin:/usr/pkg/bin:/usr/sfw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
gcc --version | head -1
# With -pthread, libthread brings librt in and nanosleep() resolves;
# without it nothing loads librt and the fallback is taken.
for LP in -pthread none; do
[ $LP = none ] && LP=
cd /var/tmp
echo "====== LDFLAGS=$LP"
rm -rf /var/tmp/ossl && mkdir -p /var/tmp/ossl && cd /var/tmp/ossl || exit 2
gzip -dc /var/tmp/openssl-patched.tar.gz | gtar xf - && cd openssl-* || exit 2
[ ! -f /var/tmp/pre-build.sh ] || sh /var/tmp/pre-build.sh
CPPFLAGS=-D_REENTRANT CFLAGS='-O2 -std=gnu99' LDFLAGS="$LP" perl ./Configure \
	shared no-devcryptoeng solaris-x86-gcc > ../conf.log 2>&1 || { tail -20 ../conf.log; exit 1; }
grep -E '^(CPPFLAGS|CFLAGS|LDFLAGS|EX_LIBS)=' Makefile
gmake -j2 build_libs > ../build.log 2>&1 || { grep -n -E 'error|Undefined' ../build.log | head -20; tail -20 ../build.log; exit 1; }
echo "build ok"
echo "--- NEEDED libcrypto.so"; dump -Lv libcrypto.so | grep NEEDED
echo "--- nanosleep, clock_gettime, usleep in libcrypto.so"
/usr/ccs/bin/nm libcrypto.so | grep -E '[|](nanosleep|clock_gettime|usleep|sleep)$'
cat > ../s.c <<'C'
#include <stdio.h>
#include <openssl/crypto.h>
int
main(void)
{
	printf("before\n"); fflush(stdout);
	OSSL_sleep(1500);
	printf("after\n");
	return 0;
}
C
gcc -O2 -D_REENTRANT -Iinclude -o ../s ../s.c -L. -lcrypto $LP -R`pwd` || exit 1
echo "--- ldd"; ldd ../s
echo "--- truss"
truss -f -t all ../s 2>&1 | sed -n '/^.*before/,$p' | head -60
echo "--- signals and timers in the truss"
truss -f ../s 2>&1 | grep -E 'SIGALRM|sigaction|setitimer|alarm|nanosleep|lwp_park|pollsys|poll|sigsuspend|sigtimedwait' | head -20
done
echo done
