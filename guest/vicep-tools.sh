#!/usr/xpg4/bin/sh
# Solaris 9 guest: unpack OpenCSW's gcc 4.6 and GNU make, and no more.
set -eu
PATH=/opt/csw/gcc4/bin:/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/bin
export PATH
date
cd /var/tmp && tar xf tools.tar && (cd / && tar xf /var/tmp/csw.tar)
rm -f tools.tar csw.tar perl.tar.gz
date
for t in gcc cpp; do
	[ -f /opt/csw/bin/$t ] || [ ! -f /opt/csw/bin/$t-4.6 ] || ln -s $t-4.6 /opt/csw/bin/$t
done
echo 'int main(void){return 0;}' > t.c && gcc t.c -o t </dev/null && ./t && echo "gcc links and runs"
echo tools done
