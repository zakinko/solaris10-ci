#!/usr/xpg4/bin/sh
# Solaris 9 guest: build lang/gcc7 with the bootstrap compiler
# (OpenCSW's gcc 4.6.3, found as gcc in PATH).  gcc 4.6 cannot build a
# gcc of 10 or later (they need C++11), so gcc 7 is the first step.
set -u
PATH=/usr/pkg/bin:/usr/pkg/sbin:/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
/usr/sbin/psrinfo | wc -l
grep -q '^MAKE_JOBS' /usr/pkg/etc/mk.conf ||
	echo "MAKE_JOBS=	$(/usr/sbin/psrinfo | wc -l | tr -d ' ')" >> /usr/pkg/etc/mk.conf
gcc --version | head -1
for p in lang/gcc7; do
	echo "=== $p $(date)"
	cd /usr/pkgsrc/$p || exit 1
	if ! bmake install > /var/tmp/build-${p##*/}.log 2>&1; then
		echo "FAILED: $p"
		grep -n -E 'error|Error|\*\*\*|undefined|Undefined' /var/tmp/build-${p##*/}.log | tail -40
		tail -60 /var/tmp/build-${p##*/}.log
		for c in $(ls -t $(find /var/tmp/pkgsrc-work -name config.log) 2>/dev/null | head -1); do
			echo "=== $c"; ggrep -n -B5 -A40 'checking whether the C compiler works' $c | tail -60
		done
		for w in $(ls -t $(find /var/tmp/pkgsrc-work -name .work.log) 2>/dev/null | head -1); do
			echo "=== $w"; ggrep -n -A3 'conftest' $w | tail -40
		done
		echo 'int main(void){return 0;}' > /var/tmp/t.c
		echo "--- gcc -v link with -Wl,-R/usr/pkg/lib, outside the wrappers"
		gcc -v -O2 -Wl,-R/usr/pkg/lib -o /var/tmp/t /var/tmp/t.c 2>&1 | tail -6
		exit 1
	fi
	tail -5 /var/tmp/build-${p##*/}.log
	bmake clean clean-depends > /dev/null 2>&1
done
rm -rf /var/tmp/pkgsrc-work /usr/pkgsrc/distfiles/*
/usr/pkg/gcc7/bin/gcc --version | head -1
pkg_info | wc -l
echo stage done
