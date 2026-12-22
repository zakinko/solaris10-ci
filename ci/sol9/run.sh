#!/bin/sh
# Boot the Solaris 9 tools layer (changes discarded), copy in $FETCH
# and the script $1, run it as root with argument $2 and power off.
set -u
. ci/sol9/vm9.sh
chmod 600 vm9/id_rsa
[ -f vm9/tools.qcow2 ] || { echo "no tools layer"; exit 1; }
cp vm9/tools.qcow2 vm9/disk.qcow2
mkdir -p fetch
# A script may name what it needs on a "# fetch:" line.
FETCH="${FETCH:-} $(sed -n "s/^# fetch: //p" "$1")"
# Each URL may be followed by "#name" to name the file.
for f in ${FETCH:-}; do
	name=${f##*#}; url=${f%%#*}
	[ "$name" != "$f" ] || name=${url##*/}
	curl -fsSL --retry 3 -o "fetch/$name" "$url" || exit 1
done
# Repack tarballs as plain ustar: no pax headers for the guest's tars.
for f in fetch/*.tar.gz; do
	[ -f "$f" ] || continue
	rm -rf fetch/x && mkdir fetch/x && tar -xzf "$f" -C fetch/x || exit 1
	(cd fetch/x && tar --format=ustar --owner=0 --group=0 -czf "../${f#fetch/}" *) || exit 1
	rm -rf fetch/x
done
VM_LOG=$PWD/out/console.log
vm_qemu -snapshot
vm_wait_ssh 15 || exit 1
for f in fetch/*; do
	[ ! -f "$f" ] || vm_scp "$f" "/var/tmp/${f#fetch/}"
done
vm_scp "$1" /var/tmp/job.sh
vm_scp guest/hang-diag.sh /var/tmp/hang-diag.sh
vm_scp guest/sol9-prebuild.sh /var/tmp/pre-build.sh
rc=0
vm_ssh "TEST_MINUTES=${TEST_MINUTES:-90} /usr/xpg4/bin/sh /var/tmp/job.sh ${2:-} ${3:-}" || rc=$?
vm_shutdown
exit $rc
