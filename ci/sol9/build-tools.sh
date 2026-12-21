#!/bin/sh
# Boot vm9/base.qcow2 through a fresh overlay vm9/disk.qcow2, add
# OpenCSW's last Solaris 9 i386 packages for gcc 4.6, GNU make and tar,
# and build a perl new enough for OpenSSL's Configure (5.26) into
# /opt/perl.  The overlay is the cached tools layer.
set -u
. ci/sol9/vm9.sh
chmod 600 vm9/id_rsa
CSW=https://mirror.opencsw.org/opencsw/bratislava/i386/5.9
PERL=https://www.cpan.org/src/5.0/perl-5.38.2.tar.gz
mkdir -p fetch/csw
# The mirror sends its certificate without the Let's Encrypt
# intermediate (YR1) that signed it.  Fetch YR1, and Root YR above it as
# cross-signed by ISRG Root X1 (the runners' store predates Root YR),
# from the addresses the certificates name.  A certificate in --cacert
# is a trust anchor and is not checked further, so verify both up to
# the system roots and check their subjects before adding them.
command curl -fsSL --retry 3 -o fetch/yr1.der http://yr1.i.lencr.org/ || exit 1
command curl -fsSL --retry 3 -o fetch/yr.der http://yr.i.lencr.org/ || exit 1
openssl x509 -inform DER -in fetch/yr1.der -out fetch/yr1.pem || exit 1
openssl x509 -inform DER -in fetch/yr.der -out fetch/yr.pem || exit 1
openssl verify -CAfile /etc/ssl/certs/ca-certificates.crt fetch/yr.pem |
	grep -q ': OK$' || { echo "Root YR does not verify"; exit 1; }
openssl verify -CAfile /etc/ssl/certs/ca-certificates.crt -untrusted fetch/yr.pem \
	fetch/yr1.pem | grep -q ': OK$' || { echo "YR1 does not verify"; exit 1; }
openssl x509 -in fetch/yr.pem -noout -subject | grep -q "O *= *ISRG, CN *= *Root YR$" ||
	{ echo "unexpected root: $(openssl x509 -in fetch/yr.pem -noout -subject)"; exit 1; }
openssl x509 -in fetch/yr1.pem -noout -subject | grep -q "O *= *Let's Encrypt, CN *= *YR1$" ||
	{ echo "unexpected intermediate: $(openssl x509 -in fetch/yr1.pem -noout -subject)"; exit 1; }
cat /etc/ssl/certs/ca-certificates.crt fetch/yr.pem fetch/yr1.pem > fetch/ca.pem
curl() { command curl --cacert fetch/ca.pem "$@"; }
curl -fsSL --retry 3 -o fetch/catalog $CSW/catalog || exit 1
python3 ci/sol9/csw-resolve.py fetch/catalog gcc4core gmake gtar ggrep gsed coreutils > fetch/csw/ORDER || exit 1
while read f; do
	curl -fsSL --retry 3 -o "fetch/csw/$f" "$CSW/$(printf %s "$f" | sed 's/,/%2c/g; s/=/%3d/g; s/+/%2b/g')" || { echo "cannot fetch $f"; exit 1; }
	want=$(awk -v f="$f" '$4 == f {print $5}' fetch/catalog)
	have=$(md5sum "fetch/csw/$f" | awk '{print $1}')
	[ "$want" = "$have" ] || { echo "MD5 mismatch for $f"; exit 1; }
done < fetch/csw/ORDER
echo "$(wc -l < fetch/csw/ORDER) OpenCSW packages"
curl -fsSL --retry 3 -o fetch/perl.tar.gz $PERL || exit 1
# Repack as plain ustar, which Solaris 9's tar reads.
mkdir -p fetch/p && tar -xzf fetch/perl.tar.gz -C fetch/p || exit 1
(cd fetch/p && tar --format=ustar --owner=0 --group=0 -czf ../perl.tar.gz perl-*) || exit 1
rm -rf fetch/p
# Solaris 9's pkgadd cannot take these packages (see csw-extract.py), so
# lay their files out here and carry them in as one tar of /opt/csw.
rm -rf fetch/root
(cd fetch/csw && python3 ../../ci/sol9/csw-extract.py ../root $(cat ORDER)) > out/csw-installed.txt || exit 1
echo "$(wc -l < out/csw-installed.txt) packages laid out under /opt/csw"
ls -l fetch/root/opt/csw/bin | grep -i -e gcc -e gmake -e gtar
(cd fetch/root && tar --format=ustar --owner=0 --group=0 -cf ../csw.tar opt) || exit 1
(cd fetch && tar --format=ustar -cf ../tools.tar csw.tar perl.tar.gz) || exit 1
unset -f curl
qemu-img create -q -f qcow2 -b base.qcow2 -F qcow2 vm9/disk.qcow2
VM_LOG=$PWD/out/console.log
vm_qemu
vm_wait_ssh 15 || { tr -d '\r' < "$VM_LOG" | tail -60; exit 1; }
vm_scp tools.tar /var/tmp/tools.tar
vm_scp guest/sol9-tools.sh /var/tmp/sol9-tools.sh
rc=0
# Shown as it comes, so that a run stopped by the time limit shows how
# far it got.
vm_ssh '/usr/xpg4/bin/sh /var/tmp/sol9-tools.sh' 2>&1 | tee out/tools.log
grep -q '^tools done' out/tools.log || rc=1
vm_shutdown
[ $rc -eq 0 ] || exit $rc
mv vm9/disk.qcow2 vm9/tools.qcow2
ls -l vm9
