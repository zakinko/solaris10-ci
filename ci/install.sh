#!/bin/sh
# Install Solaris 10 into vm/disk.qcow2 from work/dvd.iso without a
# keyboard: GRUB on the remastered DVD boots "- install" on the serial
# console, and the installer reads its JumpStart profile and sysidcfg
# from the floppy.  qemu -no-reboot turns the installer's final reboot
# into qemu exiting.  Then boot the disk once to see ssh come up.
set -eu
. ci/vm.sh
mkdir -p "$VM_DIR"
[ -f "$VM_DIR/id_rsa" ] || ssh-keygen -q -t rsa -b 2048 -N '' -f "$VM_DIR/id_rsa"
sh ci/make-install-media.sh work/dvd.iso work "$VM_DIR/id_rsa.pub"
rm -f "$VM_DIR/disk.qcow2"
qemu-img create -q -f qcow2 "$VM_DIR/disk.qcow2" 40G

start=$(date +%s)
VM_LOG=$PWD/install.log
vm_qemu -no-reboot -boot d \
	-drive file=work/install.iso,if=ide,index=2,media=cdrom \
	-drive file=work/floppy.img,if=floppy,index=0,format=raw
( tail -F "$VM_LOG" 2>/dev/null | tr -d '\r' | grep --line-buffered -v '^$' ) &
tailpid=$!
wait "$vm_qpid" || true
kill $tailpid 2>/dev/null || true
echo "install took $(( ($(date +%s) - start) / 60 )) minutes"
grep -q -E 'finish script done|Executing finish script' "$VM_LOG" ||
	{ echo "installation did not reach the finish script" >&2; exit 1; }

start=$(date +%s)
VM_LOG=$PWD/console.log
vm_qemu
vm_wait_ssh 20 || { tr -d '\r' < "$VM_LOG" | tail -80; exit 1; }
echo "first boot took $(( ($(date +%s) - start) / 60 )) minutes"
vm_ssh 'uname -a; cat /etc/release; df -h /; ls /usr/sfw/bin/gcc /usr/bin/perl; svcs -x'
vm_shutdown
qemu-img convert -O qcow2 "$VM_DIR/disk.qcow2" "$VM_DIR/base.qcow2"
rm -f "$VM_DIR/disk.qcow2"
ls -l "$VM_DIR"
