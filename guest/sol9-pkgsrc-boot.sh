#!/usr/xpg4/bin/sh
# Solaris 9 guest: bootstrap pkgsrc-current under /usr/pkg (32-bit)
# with OpenCSW's gcc 4.6.3.  /var/tmp holds pkgsrc.tar.gz and csw.tar.gz
# (OpenCSW's wget, for fetching distfiles over http).
set -u
PATH=/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
if [ -f /var/tmp/csw.tar.gz ]; then
	(cd / && gzip -dc /var/tmp/csw.tar.gz | tar xf -) && rm -f /var/tmp/csw.tar.gz
fi
wget --version | head -1
/usr/sbin/psrinfo
# libc's printf and the C99 length modifiers (z, t, j)
printf '#include <stdio.h>\n#include <stddef.h>\nint main(void){char b[64]; snprintf(b,sizeof b,"%%zu|%%jd|%%td|%%s",(size_t)7,(long long)8,(ptrdiff_t)9,"x"); puts(b); return 0;}\n' > /var/tmp/pf.c
/opt/csw/bin/gcc -std=gnu99 -o /var/tmp/pf /var/tmp/pf.c && /var/tmp/pf
rm -f /var/tmp/pf /var/tmp/pf.c
cd /usr
if [ ! -d /usr/pkgsrc ]; then
	gzip -dc /var/tmp/pkgsrc.tar.gz | gtar xf - || exit 1
fi
rm -f /var/tmp/pkgsrc.tar.gz
# bmake is installed early, so a bootstrap that failed later leaves it
# behind; judge by what the bootstrap installs last.
if [ ! -x /usr/pkg/sbin/pkg_admin ] || [ ! -f /usr/pkg/etc/mk.conf ]; then
	rm -rf /usr/pkg
	cd /usr/pkgsrc/bootstrap
	rm -rf /var/tmp/bootstrap-work
	# libarchive (in pkg_install) calls strtoimax unconditionally in
	# archive_write_set_format_7zip.c and archive_write_add_filter_zstd.c;
	# Solaris 9's libc has none, though <inttypes.h> declares it.
	# intmax_t is long long here, so strtoll is the same function.
	# Solaris 9's <bzlib.h> (bzip2 1.0.1) uses FILE without including
	# <stdio.h>, and libarchive's archive_read_support_format_7zip.c
	# includes it before anything that brings in <stdio.h>.  The
	# bootstrap's libarchive does not need bzip2; make configure miss it.
	env ac_cv_header_bzlib_h=no \
	    CC='/opt/csw/bin/gcc-4.6 -std=gnu99 -Dstrtoimax=strtoll -Dstrtoumax=strtoull' ./bootstrap --prefix /usr/pkg \
		--abi=32 --make-jobs 4 --workdir /var/tmp/bootstrap-work \
		> /var/tmp/bootstrap.log 2>&1
	rc=$?
	tail -60 /var/tmp/bootstrap.log
	if [ $rc -ne 0 ]; then
		echo "BOOTSTRAP FAILED"
		grep -n -E 'rror|\*\*\*|undefined' /var/tmp/bootstrap.log | head -60
		exit 1
	fi
	rm -rf /var/tmp/bootstrap-work
fi
grep -q '^MASTER_SITE_OVERRIDE' /usr/pkg/etc/mk.conf ||
cat >> /usr/pkg/etc/mk.conf <<'MK'
# The guest has no TLS the distfile mirrors accept; fetch over http
# and let distinfo vouch for the files.
MASTER_SITE_OVERRIDE=	http://cdn.NetBSD.org/pub/pkgsrc/distfiles/
FETCH_USING=		custom
FETCH_CMD=		/opt/csw/bin/wget
FETCH_BEFORE_ARGS=	-q
FETCH_RESUME_ARGS=	-c
FETCH_OUTPUT_ARGS=	-O
WRKOBJDIR=		/var/tmp/pkgsrc-work
SKIP_LICENSE_CHECK=	yes
MK
cat /usr/pkg/etc/mk.conf || exit 1
/usr/pkg/sbin/pkg_info || exit 1
echo stage done
