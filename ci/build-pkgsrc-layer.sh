#!/bin/sh
# Boot vm/base.qcow2 through a fresh overlay vm/disk.qcow2 and
# bootstrap pkgsrc-current into it; the overlay is the cached layer.
set -eu
. ci/vm.sh
chmod 600 "$VM_DIR/id_rsa"
curl -fsSL --retry 3 -o pkgsrc.tar.gz https://cdn.NetBSD.org/pub/pkgsrc/current/pkgsrc.tar.gz
if [ -f "$VM_DIR/disk.qcow2" ]; then
	echo "resuming an unfinished layer"
else
	qemu-img create -q -f qcow2 -b base.qcow2 -F qcow2 "$VM_DIR/disk.qcow2"
fi
start=$(date +%s)
vm_qemu
vm_wait_ssh 15
vm_ssh test -d /usr/pkgsrc || vm_scp pkgsrc.tar.gz /var/tmp/pkgsrc.tar.gz
vm_scp guest/bootstrap-pkgsrc.sh /var/tmp/bootstrap-pkgsrc.sh
rc=0
vm_ssh 'sh /var/tmp/bootstrap-pkgsrc.sh' > bootstrap.log 2>&1 || rc=$?
tail -100 bootstrap.log
if [ $rc -ne 0 ]; then
	grep -n -E 'rror|\*\*\*' bootstrap.log | head -60
fi
vm_shutdown
echo "pkgsrc layer took $(( ($(date +%s) - start) / 60 )) minutes"
ls -l "$VM_DIR"
exit $rc
