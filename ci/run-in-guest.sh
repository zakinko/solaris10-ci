#!/bin/sh
# Boot the image in vm/ (changes discarded), copy $SCRIPT and the file
# at $FETCH in, run "$SCRIPT $ARG" as root with the POSIX shell
# (Solaris 10's /bin/sh is a Bourne shell) and power off.
set -eu
. ci/vm.sh
chmod 600 "$VM_DIR/id_rsa"
# FETCH is a URL, optionally followed by "#name" to name the file.
name=${FETCH##*#}; url=${FETCH%%#*}
[ "$name" != "$FETCH" ] || name=${url##*/}
if [ -n "${FETCH:-}" ]; then
	mkdir -p fetch
	curl -fsSL --retry 3 -o "fetch/$name" "$url"
fi
vm_qemu -snapshot
vm_wait_ssh 15
if [ -n "${FETCH:-}" ]; then
	vm_scp "fetch/$name" "/var/tmp/$name"
fi
vm_scp "$SCRIPT" /var/tmp/job.sh
vm_scp guest/hang-diag.sh /var/tmp/hang-diag.sh
[ ! -f guest/post-build.sh ] || vm_scp guest/post-build.sh /var/tmp/post-build.sh
rc=0
vm_ssh "/usr/xpg4/bin/sh /var/tmp/job.sh $ARG" || rc=$?
vm_shutdown
exit $rc
