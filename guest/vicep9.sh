#!/usr/xpg4/bin/sh
# Solaris 9 guest: gcc and the test from the CD.
PATH=/opt/csw/gcc4/bin:/opt/csw/bin:/usr/xpg4/bin:/usr/ccs/bin:/usr/bin:/usr/sbin:/sbin:/bin
export PATH
head -1 /etc/release
df -k /var/tmp
mkdir -p /mnt/cd
if [ ! -f /mnt/cd/csw.tar ]; then
	/etc/init.d/volmgt stop >/dev/null 2>&1
	devfsadm
	for d in /dev/dsk/c*t0d0s2 /dev/dsk/c*t0d0p0; do
		mount -F hsfs -o ro $d /mnt/cd 2>/dev/null && [ -f /mnt/cd/csw.tar ] && echo "CD is $d" && break
	done
fi
[ -f /mnt/cd/csw.tar ] || { ls -l /dev/dsk; exit 1; }
(cd / && tar xf /mnt/cd/csw.tar) || exit 1
for t in gcc cpp; do
	[ -f /opt/csw/bin/$t ] || [ ! -f /opt/csw/bin/$t-4.6 ] || ln -s $t-4.6 /opt/csw/bin/$t
done
cd /var/tmp
echo 'int main(void){return 0;}' > t.c && gcc t.c -o t && ./t && echo "gcc links and runs" || exit 1
gzip -dc /mnt/cd/bundle.tgz | tar xf - || exit 1
REAL=1 sh afs-vicep/guest.sh
