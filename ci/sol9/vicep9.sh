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
# Sun_SSH 1.0 does not answer keepalives, so no ServerAliveInterval.  A
# connection may stall in the key exchange; offer little, to keep the
# packets small, run everything in one command, and connect again if it
# has not started within a minute.
cat > remote.txt <<'R'
echo STARTED; /etc/init.d/volmgt stop </dev/null >/dev/null 2>&1; devfsadm; mkdir -p /mnt/cd; for d in /dev/dsk/c*t0d0s2 /dev/dsk/c*t0d0p0; do mount -F hsfs -o ro $d /mnt/cd && echo CD is $d && break; done; exec /usr/xpg4/bin/sh /mnt/cd/job.sh
R
rc=1
for try in 1 2 3 4 5 6 7 8 9 10; do
	timeout 75m ssh -n -i vm9/id_rsa -p $VM_PORT -o BatchMode=yes \
	    -o Ciphers=aes128-cbc,3des-cbc -o MACs=hmac-sha1 \
	    -o KexAlgorithms=diffie-hellman-group1-sha1 \
	    -o HostKeyAlgorithms=ssh-rsa -o PubkeyAcceptedAlgorithms=ssh-rsa \
	    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
	    root@127.0.0.1 "/usr/xpg4/bin/sh -c '$(cat remote.txt)'" > job.log 2>&1 &
	p=$!
	n=0
	until grep -q STARTED job.log || [ $n -ge 60 ]; do sleep 1; n=$((n + 1)); done
	if grep -q STARTED job.log; then
		echo "started on try $try"
		tail -f job.log & t=$!
		rc=0; wait $p || rc=$?
		sleep 1; kill $t
		break
	fi
	cat job.log; kill $p || true
done
tail -5 $VM_LOG
kill $vm_qpid
exit $rc
