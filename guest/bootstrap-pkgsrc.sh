#!/bin/sh
# Bootstrap pkgsrc under /usr/pkg with the gcc 3.4.3 Solaris ships in
# /usr/sfw, then build the tools OpenSSL needs (gcc 6 among them): a perl newer than the
# system's 5.8.4 (it wants 5.10, and Test::More 0.96 for the tests),
# GNU make and GNU m4.  /var/tmp/pkgsrc.tar.gz is copied in by the
# host, because the guest cannot speak the TLS cdn.NetBSD.org offers.
set -eu
PATH=/usr/xpg4/bin:/usr/sfw/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH

cd /usr
if [ ! -d /usr/pkgsrc ]; then
	gzip -dc /var/tmp/pkgsrc.tar.gz | gtar xf -
fi
rm -f /var/tmp/pkgsrc.tar.gz

if [ ! -x /usr/pkg/bin/bmake ]; then
	cd /usr/pkgsrc/bootstrap
	rm -rf work
	# gcc 3.4.3 defaults to gnu89, and Solaris 10's <stdbool.h>
	# refuses to be included outside a C99 compilation.
	# 32-bit: with --abi=64, the stage-1 gcc 6 that gcc 3.4.3 builds
	# for amd64 segfaults compiling libgcc2.c (__mulxc3), at -O2 and
	# at -O0 and with an unlimited stack alike.
	env CC='/usr/sfw/bin/gcc -std=gnu99' ./bootstrap --prefix /usr/pkg \
		--abi=32 \
		--make-jobs 2 --workdir /var/tmp/bootstrap-work
	rm -rf /var/tmp/bootstrap-work
fi

# mk.conf is the bootstrap's own plus the settings below, written
# afresh on every run so that a resumed run does not repeat them.
[ -f /usr/pkg/etc/mk.conf.bootstrap ] ||
	cp /usr/pkg/etc/mk.conf /usr/pkg/etc/mk.conf.bootstrap
# An earlier version appended the block instead; keep what precedes it.
sed -n -e '/^# The guest has no TLS/q' -e p /usr/pkg/etc/mk.conf.bootstrap \
	> /usr/pkg/etc/mk.conf.new
cat >> /usr/pkg/etc/mk.conf.new <<'MK'
# The guest has no TLS the distfile mirrors accept; fetch over http
# and let distinfo vouch for the files.
MASTER_SITE_OVERRIDE=	http://cdn.NetBSD.org/pub/pkgsrc/distfiles/
FETCH_USING=		custom
FETCH_CMD=		/usr/sfw/bin/wget
FETCH_BEFORE_ARGS=	-q
FETCH_RESUME_ARGS=	-c
FETCH_OUTPUT_ARGS=	-O
MAKE_JOBS=		4
# gcc 3.4.3 for amd64 ignores the visibility attribute ("not
# supported in this configuration") yet still calls the functions
# perl marks hidden PC-relative, so ld refuses libperl.so for its
# text relocations.  Configure -Ud_attribute_visibility did not stop
# perl.h using it; take it out there.
.if ${PKGPATH} == "lang/perl5"
SUBST_CLASSES+=		novis
SUBST_STAGE.novis=	pre-configure
SUBST_FILES.novis=	perl.h
SUBST_SED.novis=	-e 's/^\#if defined(HASATTRIBUTE_VISIBILITY) &&/\#if 0 \&\&/'
.endif
WRKOBJDIR=		/var/tmp/pkgsrc-work
SKIP_LICENSE_CHECK=	yes
MK
mv /usr/pkg/etc/mk.conf.new /usr/pkg/etc/mk.conf

PATH=/usr/pkg/bin:/usr/pkg/sbin:$PATH
# OpenSSL 4 cannot be built by gcc 3.4.3: its headers use the
# deprecated("message") attribute, which needs gcc 4.5.  gcc 6 is the
# newest pkgsrc gcc whose build gcc 3.4.3's C++98 can manage, and it
# needs the perl above.
for p in lang/perl5 devel/gmake devel/m4 lang/gcc6; do
	echo "=== $p"
	cd /usr/pkgsrc/$p
	# A resumed run starts a package that failed before from scratch.
	pkg_info -qe "$(bmake show-var VARNAME=PKGBASE)" || bmake clean
	bmake install
	bmake clean clean-depends
done
rm -rf /var/tmp/pkgsrc-work /usr/pkgsrc/distfiles/*
pkg_info
