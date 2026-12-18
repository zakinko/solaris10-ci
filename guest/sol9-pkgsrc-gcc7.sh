#!/usr/xpg4/bin/sh
# Solaris 9 guest: build lang/gcc7 with the bootstrap compiler
# (OpenCSW's gcc 4.6.3, found as gcc in PATH).  gcc 4.6 cannot build a
# gcc of 10 or later (they need C++11), so gcc 7 is the first step.
# pkgs: archivers/bzip2 lang/gcc7
# csw: gcc4g++
set -u
PATH=/usr/pkg/bin:/usr/pkg/sbin:/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
/usr/sbin/psrinfo | wc -l
# gcc 7 is written in C++, so it needs OpenCSW's g++ 4.6.3 as well.
if [ -f /var/tmp/csw.tar.gz ]; then
	(cd / && gzip -dc /var/tmp/csw.tar.gz | tar xf -) && rm -f /var/tmp/csw.tar.gz
fi
[ -x /opt/csw/bin/g++ ] || [ ! -x /opt/csw/bin/g++-4.6 ] ||
	ln -s g++-4.6 /opt/csw/bin/g++
g++ --version | head -1 || exit 1
[ -f /var/tmp/gcc7-cxx ] ||
	{ (cd /usr/pkgsrc/lang/gcc7 && bmake clean >/dev/null 2>&1)
	  touch /var/tmp/gcc7-cxx; }
grep -q '^MAKE_JOBS' /usr/pkg/etc/mk.conf ||
	echo "MAKE_JOBS=	$(/usr/sbin/psrinfo | wc -l | tr -d ' ')" >> /usr/pkg/etc/mk.conf
gcc --version | head -1
# Fetch through the runner's proxy (ci/sol9/fetch-proxy.py): the cdn
# now sends http on to https, which this wget cannot speak.
if ! grep http_proxy /usr/pkg/etc/mk.conf >/dev/null; then
	sed 's|^FETCH_BEFORE_ARGS=.*|FETCH_BEFORE_ARGS=	-q -e use_proxy=yes -e http_proxy=http://10.0.2.2:3128/|' \
		/usr/pkg/etc/mk.conf > /var/tmp/mk.conf && cp /var/tmp/mk.conf /usr/pkg/etc/mk.conf
fi
grep FETCH_BEFORE /usr/pkg/etc/mk.conf
# Solaris 9's /usr/include/bzlib.h uses FILE without including
# <stdio.h>, which breaks libarchive (archivers/bsdtar, a tool of
# lang/gcc7) as it broke the bootstrap; take bzip2 from pkgsrc.
grep -q 'PREFER_PKGSRC.*bzip2' /usr/pkg/etc/mk.conf ||
	echo 'PREFER_PKGSRC+=	bzip2' >> /usr/pkg/etc/mk.conf
# libarchive calls strtoimax, which Solaris 9 declares in <inttypes.h>
# but its libc lacks (the bootstrap needed the same).
grep -q 'Dstrtoimax' /usr/pkg/etc/mk.conf || cat >> /usr/pkg/etc/mk.conf <<'MK'
.if ${PKGPATH} == "archivers/bsdtar" || ${PKGPATH} == "archivers/libarchive"
CPPFLAGS+=	-Dstrtoimax=strtoll -Dstrtoumax=strtoull
.endif
MK
# The bootstrap's nawk (onetrue awk, /usr/pkg/bin/nawk) hands %d to
# libc as %jd, which Solaris 9's printf does not know: printf "%d"
# prints "jd", and perl's Configure wrote its signal table that way.
# xpg4 awk prints numbers but cannot read pkgsrc's own PLIST regexes,
# so it is used for lang/perl5 alone.
for a in /usr/pkg/bin/nawk /usr/xpg4/bin/awk; do
	echo "$a: `$a 'BEGIN { printf "%d\n", 15 }'`"
done
sed 's|^TOOLS_PLATFORM.awk?=.*|TOOLS_PLATFORM.awk?=		/usr/pkg/bin/nawk|' \
	/usr/pkg/etc/mk.conf > /var/tmp/mk.conf && cp /var/tmp/mk.conf /usr/pkg/etc/mk.conf
grep -q 'perl5.*awk' /usr/pkg/etc/mk.conf || cat >> /usr/pkg/etc/mk.conf <<'MK'
.if ${PKGPATH} == "lang/perl5"	# awk
CONFIGURE_ARGS+=	-Dawk=/usr/xpg4/bin/awk
.endif
MK
# An install broken off by the xpg4 attempt left files in .destdir.
[ -f /var/tmp/perl-destdir ] ||
	{ rm -rf /var/tmp/pkgsrc-work/lang/perl5/work/.destdir \
	      /var/tmp/pkgsrc-work/lang/perl5/work/.install_done
	  touch /var/tmp/perl-destdir; }
# A work directory configured before these keeps the old settings.
[ -f /var/tmp/bsdtar-reset2 ] ||
	{ (cd /usr/pkgsrc/archivers/bsdtar && bmake clean >/dev/null 2>&1)
	  touch /var/tmp/bsdtar-reset2; }

# pkgsrc's cwrappers turn every -Wl,-R into -Wl,-rpath, (normalise-cc.c)
# and never back, and Solaris 9's ld (5.9-1.276) does not know -rpath:
# it reads the letters as options ("option -dn and -P are
# incompatible"), so no configure test can link.  Put a shim in front
# of ld that passes -rpath DIR on as -R DIR.
if [ ! -f /usr/ccs/bin/ld.real ]; then
	cat > /var/tmp/ldshim.c <<'C'
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int
main(int argc, char **argv)
{
	char **a = malloc((argc + 1) * sizeof(*a));
	int i, n = 0;

	a[n++] = "/usr/ccs/bin/ld.real";
	for (i = 1; i < argc; i++) {
		if ((strcmp(argv[i], "-rpath") == 0 ||
		    strcmp(argv[i], "--rpath") == 0) && i + 1 < argc) {
			a[n++] = "-R";
			a[n++] = argv[++i];
		} else if (strncmp(argv[i], "-rpath=", 7) == 0 ||
		    strncmp(argv[i], "--rpath=", 8) == 0) {
			a[n++] = "-R";
			a[n++] = strchr(argv[i], '=') + 1;
		} else
			a[n++] = argv[i];
	}
	a[n] = NULL;
	execv(a[0], a);
	return 127;
}
C
	gcc -O2 -o /var/tmp/ldshim /var/tmp/ldshim.c || exit 1
	mv /usr/ccs/bin/ld /usr/ccs/bin/ld.real &&
		cp /var/tmp/ldshim /usr/ccs/bin/ld && chmod 755 /usr/ccs/bin/ld || exit 1
	rm -f /var/tmp/ldshim /var/tmp/ldshim.c
fi
echo 'int main(void){return 0;}' > /var/tmp/t.c
gcc -O2 -Wl,-rpath,/usr/pkg/lib -o /var/tmp/t /var/tmp/t.c && /var/tmp/t &&
	dump -Lv /var/tmp/t | grep -i rpath && echo "the ld shim works"
rm -f /var/tmp/t /var/tmp/t.c
for p in lang/gcc7; do
	echo "=== $p $(date)"
	cd /usr/pkgsrc/$p || exit 1
	if ! bmake install > /var/tmp/build-${p##*/}.log 2>&1; then
		echo "FAILED: $p"
		for d in /var/tmp/pkgsrc-work/lang/perl5/work/perl-*; do
			[ -f $d/config.sh ] || continue
			echo "=== perl signal table"
			ggrep -E "^(awk|sig_num|sig_num_init|sig_count|sig_size|printf|cc)=" $d/config.sh | cut -c1-300
			ggrep -n "SIG_NUM" $d/config.h | cut -c1-300
			ls -l /var/tmp/pkgsrc-work/lang/perl5/work/.tools/bin/awk
			ggrep -n awk /usr/pkg/etc/mk.conf
			for a in /usr/pkg/bin/nawk /usr/pkg/bin/awk; do
				[ -x $a ] && echo "$a: `$a 'BEGIN { printf "%d\n", 15 }'`"
			done
		done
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

# pkgsrc's cwrappers turn every -Wl,-R into -Wl,-rpath, (normalise-cc.c)
# and never back, and Solaris 9's ld (5.9-1.276) does not know -rpath:
# it reads the letters as options ("option -dn and -P are
# incompatible"), so no configure test can link.  Put a shim in front
# of ld that passes -rpath DIR on as -R DIR.
if [ ! -f /usr/ccs/bin/ld.real ]; then
	cat > /var/tmp/ldshim.c <<'C'
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int
main(int argc, char **argv)
{
	char **a = malloc((argc + 1) * sizeof(*a));
	int i, n = 0;

	a[n++] = "/usr/ccs/bin/ld.real";
	for (i = 1; i < argc; i++) {
		if ((strcmp(argv[i], "-rpath") == 0 ||
		    strcmp(argv[i], "--rpath") == 0) && i + 1 < argc) {
			a[n++] = "-R";
			a[n++] = argv[++i];
		} else if (strncmp(argv[i], "-rpath=", 7) == 0 ||
		    strncmp(argv[i], "--rpath=", 8) == 0) {
			a[n++] = "-R";
			a[n++] = strchr(argv[i], '=') + 1;
		} else
			a[n++] = argv[i];
	}
	a[n] = NULL;
	execv(a[0], a);
	return 127;
}
C
	gcc -O2 -o /var/tmp/ldshim /var/tmp/ldshim.c || exit 1
	mv /usr/ccs/bin/ld /usr/ccs/bin/ld.real &&
		cp /var/tmp/ldshim /usr/ccs/bin/ld && chmod 755 /usr/ccs/bin/ld || exit 1
	rm -f /var/tmp/ldshim /var/tmp/ldshim.c
fi
echo 'int main(void){return 0;}' > /var/tmp/t.c
gcc -O2 -Wl,-rpath,/usr/pkg/lib -o /var/tmp/t /var/tmp/t.c && /var/tmp/t &&
	dump -Lv /var/tmp/t | grep -i rpath && echo "the ld shim works"
rm -f /var/tmp/t /var/tmp/t.c
pkg_info | wc -l
echo stage done
