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
ls -l cd
xorriso -as mkisofs -quiet -R -o cd.iso cd
cp vm9/base.qcow2 vm9/disk.qcow2
VM_LOG=$PWD/out/console.log
vm_qemu -snapshot -drive file=$PWD/cd.iso,if=ide,index=2,media=cdrom,readonly=on
vm_wait_ssh 15
SCP_MINUTES=2 vm_scp guest/vicep9.sh /var/tmp/job.sh
rc=0
timeout 60m ssh -q -n -i vm9/id_rsa -p $VM_PORT $SSH9 -o ServerAliveInterval=30 \
    -o BatchMode=yes root@127.0.0.1 '/usr/xpg4/bin/sh /var/tmp/job.sh' || rc=$?
tail -5 $VM_LOG
kill $vm_qpid
exit $rc
