# Sourced by the Solaris 9 pkgsrc stage scripts: what pkgsrc-current
# needs on this system beyond the bootstrap, with OpenCSW's gcc 4.6.3
# as the compiler.  GCC dropped Solaris 9 in GCC 5 (config.gcc lists
# *-*-solaris2.[0-9] as unsupported), so no gcc in pkgsrc builds here.
PATH=/usr/pkg/bin:/usr/pkg/sbin:/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
gcc --version | head -1
grep -q '^MAKE_JOBS' /usr/pkg/etc/mk.conf ||
	echo "MAKE_JOBS=	`/usr/sbin/psrinfo | wc -l | tr -d ' '`" >> /usr/pkg/etc/mk.conf
# Solaris 9's /usr/include/bzlib.h uses FILE without including
# <stdio.h>; take bzip2 from pkgsrc.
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
grep -q 'perl5.*awk' /usr/pkg/etc/mk.conf || cat >> /usr/pkg/etc/mk.conf <<'MK'
.if ${PKGPATH} == "lang/perl5"	# awk
CONFIGURE_ARGS+=	-Dawk=/usr/xpg4/bin/awk
.endif
MK

# gcc 4.6 defaults to gnu89, and OpenSSL is C99 (loop declarations in
# crypto/conf/conf_ssl.c) without the package saying so.
grep -q 'openssl.*C99' /usr/pkg/etc/mk.conf || cat >> /usr/pkg/etc/mk.conf <<'MK'
.if ${PKGPATH} == "security/openssl" || ${PKGPATH} == "wip/openssl"	# C99
FORCE_C_STD=	gnu99
.endif
MK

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
