#!/usr/xpg4/bin/sh
# Solaris 9 guest: unpack the OpenCSW tree from /var/tmp/tools.tar
# into /opt/csw, then build perl into /opt/perl.
set -eu
PATH=/opt/csw/gcc4/bin:/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
cd /var/tmp
mkdir -p tools && cd tools
tar xf /var/tmp/tools.tar
rm -f /var/tmp/tools.tar
# OpenCSW's files, laid out on the host (pkgadd here rejects the long
# package names).
(cd / && tar xf /var/tmp/tools/csw.tar)
rm -f csw.tar
# The cswalternatives class action that would link gcc to gcc-4.6 did
# not run; make the links it would have made.
for t in gcc cpp; do
	[ -f /opt/csw/bin/$t ] || [ ! -f /opt/csw/bin/$t-4.6 ] || ln -s $t-4.6 /opt/csw/bin/$t
done
ls -l /opt/csw/bin/gcc* /opt/csw/gcc4/bin/gcc 2>&1 || true
gcc --version | head -1
gcc -v 2>&1 | grep -i -e 'with-as' -e 'with-ld' -e 'Configured' | head -3
echo 'int main(void){return 0;}' > t.c && gcc -std=gnu99 t.c -o t && ./t && echo "gcc links and runs"
gmake --version | head -1
# The last run hung at the gtar extraction; see whether gtar starts.
gtar --version > gtar.out 2>&1 &
gp=$!
sleep 20
if kill -0 $gp 2>/dev/null; then
	echo "gtar --version does not finish:"; kill $gp
	ldd /opt/csw/bin/gtar
else
	head -1 gtar.out
fi

if [ ! -x /opt/perl/bin/perl ]; then
	date
	gzip -dc perl.tar.gz | tar xf -
	cd perl-5.*
	date
	sh Configure -des -Dprefix=/opt/perl -Dcc=gcc -Dmake=gmake \
		-Dlocincpth= -Dloclibpth= > ../perl-configure.log 2>&1 ||
		{ tail -40 ../perl-configure.log; exit 1; }
	date; echo "perl configured, building"
	gmake > ../perl-build.log 2>&1 || { grep -n -i error ../perl-build.log | head -30; tail -40 ../perl-build.log; exit 1; }
	date; echo "perl built, installing"
	gmake install > ../perl-install.log 2>&1 || { tail -30 ../perl-install.log; exit 1; }
	cd ..
fi
/opt/perl/bin/perl -v | sed -n 2p
/opt/perl/bin/perl -MTest::More -e 'print "Test::More $Test::More::VERSION\n"'
cd /var/tmp && rm -rf tools
echo tools done
