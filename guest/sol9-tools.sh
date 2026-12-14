#!/usr/xpg4/bin/sh
# Solaris 9 guest: install the OpenCSW packages in /var/tmp/tools.tar
# in dependency order, then build perl into /opt/perl.
set -eu
PATH=/opt/csw/gcc4/bin:/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
cd /var/tmp
mkdir -p tools && cd tools
tar xf /var/tmp/tools.tar
rm -f /var/tmp/tools.tar
cat > admin <<'ADM'
mail=
instance=overwrite
partial=nocheck
runlevel=nocheck
idepend=nocheck
rdepend=nocheck
space=nocheck
setuid=nocheck
conflict=nocheck
action=nocheck
basedir=default
ADM
while read f; do
	case $f in
	*.gz) gzip -dc "csw/$f" > pkg.ds ;;
	*) cp "csw/$f" pkg.ds ;;
	esac
	pkgadd -n -a admin -d pkg.ds all > pkgadd.log 2>&1 ||
		{ echo "pkgadd $f failed"; tail -20 pkgadd.log; exit 1; }
	echo "added $f"
done < csw/ORDER
rm -f pkg.ds
ls -l /opt/csw/bin/gcc* /opt/csw/gcc4/bin/gcc 2>&1 || true
gcc --version | head -1
gcc -v 2>&1 | grep -i -e 'with-as' -e 'with-ld' -e 'Configured' | head -3
echo 'int main(void){return 0;}' > t.c && gcc -std=gnu99 t.c -o t && ./t && echo "gcc links and runs"
gmake --version | head -1

if [ ! -x /opt/perl/bin/perl ]; then
	gzip -dc csw/../perl.tar.gz | gtar xf -
	cd perl-5.*
	sh Configure -des -Dprefix=/opt/perl -Dcc=gcc -Dmake=gmake \
		-Dlocincpth= -Dloclibpth= > ../perl-configure.log 2>&1 ||
		{ tail -40 ../perl-configure.log; exit 1; }
	gmake -j4 > ../perl-build.log 2>&1 || { grep -n -i error ../perl-build.log | head -30; tail -40 ../perl-build.log; exit 1; }
	gmake install > ../perl-install.log 2>&1 || { tail -30 ../perl-install.log; exit 1; }
	cd ..
fi
/opt/perl/bin/perl -v | sed -n 2p
/opt/perl/bin/perl -MTest::More -e 'print "Test::More $Test::More::VERSION\n"'
cd /var/tmp && rm -rf tools
