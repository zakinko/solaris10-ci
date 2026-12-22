#!/bin/sh
# Build crypto/sleep.c and the seeding rand_unix.c with the strictest
# warnings OpenSSL offers (--strict-warnings, plus -Wall -Wextra
# -pedantic), in /var/tmp/base.tar.gz (master) and /var/tmp/patched.tar.gz
# (master with the change), and compare the warnings of the two.  Also
# say whether a Sun Studio cc is on the image.
PATH=/usr/xpg4/bin:/usr/pkg/gcc6/bin:/usr/pkg/bin:/usr/sfw/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
gcc --version | head -1
echo "=== Sun Studio cc"
ls -d /opt/SUNWspro /opt/solarisstudio* /opt/sunstudio* /opt/developerstudio* 2>&1
for c in cc /usr/ucb/cc; do echo "$c: `$c -V 2>&1 | head -2`"; done
pkginfo 2>/dev/null | grep -i -E 'SPRO|studio' | head
o1=crypto/libcrypto-lib-sleep.o
o2=providers/implementations/rands/seeding/libdefault-lib-rand_unix.o
for t in base patched; do
	rm -rf /var/tmp/w-$t && mkdir -p /var/tmp/w-$t && cd /var/tmp/w-$t || exit 2
	gzip -dc /var/tmp/$t.tar.gz | gtar xf - && cd openssl-* || exit 2
	echo "=== $t: Configure"
	CPPFLAGS=-D_REENTRANT CFLAGS='-O2 -Wall -Wextra -pedantic' perl ./Configure \
		--strict-warnings shared no-devcryptoeng solaris-x86-gcc > ../conf.log 2>&1 || { tail ../conf.log; exit 1; }
	grep -E '^CFLAGS=' Makefile
	gmake build_generated > ../gen.log 2>&1 || { tail ../gen.log; exit 1; }
	gmake $o1 $o2 > ../warn.log 2>&1; echo "make rc=$?"
	grep -c 'warning:' ../warn.log
	cat ../warn.log | grep -E 'warning:|error:' | sed 's/^/  /'
	sed -n '/^gcc .*sleep.c/p' ../warn.log | head -1
done
echo "=== warnings in the two files, base vs patched"
for t in base patched; do grep -E 'warning:|error:' /var/tmp/w-$t/warn.log | sed 's/:[0-9]*:[0-9]*:/:/' | sort > /var/tmp/w-$t.w; done
diff /var/tmp/w-base.w /var/tmp/w-patched.w && echo "no new warnings"
