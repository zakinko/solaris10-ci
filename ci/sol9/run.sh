#!/bin/sh
# Boot the Solaris 9 tools layer (changes discarded), copy in $FETCH
# and the script $1, run it as root with argument $2 and power off.
set -u
. ci/sol9/vm9.sh
chmod 600 vm9/id_rsa
[ -f vm9/tools.qcow2 ] || { echo "no tools layer"; exit 1; }
cp vm9/tools.qcow2 vm9/disk.qcow2
mkdir -p fetch
# Each URL may be followed by "#name" to name the file.
for f in ${FETCH:-}; do
	name=${f##*#}; url=${f%%#*}
	[ "$name" != "$f" ] || name=${url##*/}
	curl -fsSL --retry 3 -o "fetch/$name" "$url" || exit 1
done
VM_LOG=$PWD/out/console.log
vm_qemu -snapshot
vm_wait_ssh 15 || exit 1
for f in fetch/*; do
	[ ! -f "$f" ] || vm_scp "$f" "/var/tmp/${f#fetch/}"
done
vm_scp "$1" /var/tmp/job.sh
vm_scp guest/hang-diag.sh /var/tmp/hang-diag.sh
rc=0
vm_ssh "/usr/xpg4/bin/sh /var/tmp/job.sh ${2:-}" || rc=$?
vm_shutdown
exit $rc
