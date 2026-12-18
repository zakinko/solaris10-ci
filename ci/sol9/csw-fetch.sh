#!/bin/sh
# csw-fetch.sh NAME...: fetch OpenCSW's Solaris 9 i386 packages NAME
# with what they depend on, check them against the catalog, and lay
# them out as fetch/csw.tar (a tar of /opt/csw) for the guest.
set -u
CSW=https://mirror.opencsw.org/opencsw/bratislava/i386/5.9
mkdir -p fetch/csw
# The mirror sends its certificate without the Let's Encrypt
# intermediate (YR1) that signed it.  Fetch YR1, and Root YR above it as
# cross-signed by ISRG Root X1 (the runners' store predates Root YR),
# from the addresses the certificates name.  A certificate in --cacert
# is a trust anchor and is not checked further, so verify both up to
# the system roots and check their subjects before adding them.
curl -fsSL --retry 3 -o fetch/yr1.der http://yr1.i.lencr.org/ || exit 1
curl -fsSL --retry 3 -o fetch/yr.der http://yr.i.lencr.org/ || exit 1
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
rm -f fetch/yr*.der fetch/yr*.pem
curl -fsSL --retry 3 --cacert fetch/ca.pem -o fetch/catalog $CSW/catalog || exit 1
python3 ci/sol9/csw-resolve.py fetch/catalog "$@" > fetch/csw/ORDER || exit 1
# CSW_HAVE names packages the image already has (with what they pull
# in); leave those out, or the tar runs to hundreds of megabytes.
if [ -n "${CSW_HAVE:-}" ]; then
	python3 ci/sol9/csw-resolve.py fetch/catalog $CSW_HAVE > fetch/csw/HAVE || exit 1
	grep -vxF -f fetch/csw/HAVE fetch/csw/ORDER > fetch/csw/NEW
	mv fetch/csw/NEW fetch/csw/ORDER
fi
while read f; do
	curl -fsSL --retry 3 --cacert fetch/ca.pem -o "fetch/csw/$f" \
		"$CSW/$(printf %s "$f" | sed 's/,/%2c/g; s/=/%3d/g; s/+/%2b/g')" ||
		{ echo "cannot fetch $f"; exit 1; }
	want=$(awk -v f="$f" '$4 == f {print $5}' fetch/catalog)
	have=$(md5sum "fetch/csw/$f" | awk '{print $1}')
	[ "$want" = "$have" ] || { echo "MD5 mismatch for $f"; exit 1; }
done < fetch/csw/ORDER
echo "$(wc -l < fetch/csw/ORDER) OpenCSW packages"
# Solaris 9's pkgadd cannot take these packages (see csw-extract.py), so
# lay their files out here and carry them in as one tar of /opt/csw.
rm -rf fetch/root
(cd fetch/csw && python3 ../../ci/sol9/csw-extract.py ../root $(cat ORDER)) > out/csw-installed.txt || exit 1
(cd fetch/root && tar --format=ustar --owner=0 --group=0 -cf - opt | gzip -9 > ../csw.tar.gz) || exit 1
ls -l fetch/csw.tar.gz
rm -rf fetch/root fetch/csw fetch/catalog fetch/ca.pem
