#!/bin/sh
# Boot the image in vm/ (changes discarded), copy $SCRIPT and the file
# at $FETCH in, run "$SCRIPT $ARG" as root with the POSIX shell
# (Solaris 10's /bin/sh is a Bourne shell) and power off.
set -eu
. ci/vm.sh
chmod 600 "$VM_DIR/id_rsa"
# FETCH is a space-separated list of URLs, each optionally followed by
# "#name" to name the file; the guest cannot fetch over modern TLS.
mkdir -p fetch
for f in ${FETCH:-}; do
	name=${f##*#}; url=${f%%#*}
	[ "$name" != "$f" ] || name=${url##*/}
	curl -fsSL --retry 3 -o "fetch/$name" "$url"
done
# The compiler for the Studio jobs; its name and place stay out of the log.
if [ -n "${STUDIO_URL:-}" ]; then
	curl -fsS --retry 3 -o fetch/studio.tar.bz2 "$STUDIO_URL" || { echo "studio fetch failed"; exit 1; }
	echo "d1740e2d8078643a022e744522599f6b056ea4e555c40c5228514e7d55636a59  fetch/studio.tar.bz2" | sha256sum -c --quiet || exit 1
	echo "studio tarball: sha256 ok, $(stat -c %s fetch/studio.tar.bz2) bytes"
fi
vm_qemu -snapshot
vm_wait_ssh 15
for f in fetch/*; do
	[ ! -f "$f" ] || vm_scp "$f" "/var/tmp/${f#fetch/}"
done
rm -f fetch/studio.tar.bz2
vm_scp "$SCRIPT" /var/tmp/job.sh
vm_scp guest/hang-diag.sh /var/tmp/hang-diag.sh
[ ! -f guest/post-build.sh ] || vm_scp guest/post-build.sh /var/tmp/post-build.sh
rc=0
vm_ssh "/usr/xpg4/bin/sh /var/tmp/job.sh $ARG" || rc=$?
vm_shutdown
exit $rc
