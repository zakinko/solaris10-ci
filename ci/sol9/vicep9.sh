#!/bin/sh
# Boot the Solaris 9 base with OpenCSW's gcc and the test bundle on a CD
# (copying them in through slirp stalls) and run the test.
set -eu
. ci/sol9/vm9.sh
chmod 600 vm9/id_rsa
mkdir -p cd out
cp fetch/bundle.tar.gz cd/bundle.tgz
# The first half of build-tools.sh lays the packages out in fetch/root.
sed -e '/^(cd fetch \&\& tar --format=ustar -cf .*tools.tar/,$d' \
    -e 's/ gcc4core gmake .* > / gcc4core gmake > /' \
    -e '/perl/d' ci/sol9/build-tools.sh > lay.sh
sh lay.sh
mv fetch/csw.tar cd/csw.tar
cp guest/vicep9.sh cd/job.sh
ls -l cd
xorriso -as mkisofs -quiet -R -o cd.iso cd
cp vm9/base.qcow2 vm9/disk.qcow2
VM_LOG=$PWD/out/console.log
vm_qemu -snapshot -drive file=$PWD/cd.iso,if=ide,index=2,media=cdrom,readonly=on
vm_wait_ssh 15
# Sun_SSH 1.0 does not answer keepalives: no ServerAliveInterval.
S9="ssh -n -i vm9/id_rsa -p $VM_PORT $SSH9 -o BatchMode=yes root@127.0.0.1"
timeout 3m $S9 'set -x; uname -a; (/etc/init.d/volmgt stop) </dev/null >/dev/null 2>&1; devfsadm; mkdir -p /mnt/cd; ls /dev/dsk | grep t0d0' || echo "rc $?"
timeout 3m $S9 'for d in `ls /dev/dsk/c*t0d0s2 /dev/dsk/c*t0d0p0`; do mount -F hsfs -o ro $d /mnt/cd && echo CD is $d && break; done; ls -l /mnt/cd' || echo "rc $?"
rc=0
timeout 70m $S9 '/usr/xpg4/bin/sh /mnt/cd/job.sh' || rc=$?
tail -5 $VM_LOG
kill $vm_qpid
exit $rc
