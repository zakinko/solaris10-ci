#!/bin/sh
# Build and test a security/openssl candidate with the pkgsrc of this
# image.  /var/tmp/pkc.tar.gz holds the package at .github/ci/openssl
# and the driver at .github/ci/pkgsrc-build.sh; the guest cannot fetch
# over modern TLS, so the distfile comes in as /var/tmp/openssl-*.tar.gz.
PATH=/usr/xpg4/bin:/usr/pkg/gcc6/bin:/usr/pkg/bin:/usr/pkg/sbin:/usr/sfw/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
rm -rf /var/tmp/pkc && mkdir -p /var/tmp/pkc && cd /var/tmp/pkc || exit 2
gzip -dc /var/tmp/pkc.tar.gz | gtar xf - || exit 2
mkdir -p /usr/pkgsrc/distfiles && cp /var/tmp/openssl-*.tar.gz /usr/pkgsrc/distfiles/ || exit 2
cd */.github/ci || exit 2
grep -q '^WRKOBJDIR' /usr/pkg/etc/mk.conf || echo 'WRKOBJDIR=	/var/tmp/pkgsrc-work' >> /usr/pkg/etc/mk.conf
sh ./pkgsrc-build.sh solaris-10 ./openssl
