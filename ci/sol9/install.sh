#!/bin/sh
# Install Solaris 9 into vm9/disk.qcow2 from CD 1 by JumpStart.  The
# Configuration Assistant and the installer talk to the VGA console,
# which drive.py reads from video memory and types into.
set -u
mkdir -p vm9 work
[ -f vm9/id_rsa ] || ssh-keygen -q -t rsa -b 2048 -N '' -f vm9/id_rsa
js=work/js; rm -rf $js; mkdir -p $js
cp jumpstart9/profile jumpstart9/sysidcfg $js/
sed -e "s|@PUBKEY@|$(cat vm9/id_rsa.pub)|" jumpstart9/finish.in > $js/finish
cp jumpstart9/rules $js/rules.ok
echo "# version=2 checksum=$(sum -s $js/rules.ok | awk '{print $1}')" >> $js/rules.ok
rm -f work/floppy.img
mkfs.fat -C -F 12 -n JUMPSTART work/floppy.img 1440 >/dev/null
mcopy -i work/floppy.img $js/rules.ok $js/profile $js/finish $js/sysidcfg ::
[ -f vm9/disk.qcow2 ] || qemu-img create -q -f qcow2 vm9/disk.qcow2 16G
python3 ci/sol9/drive.py ci/sol9/install.scen out/install.log -- \
	qemu-system-x86_64 -machine pc,accel=kvm -cpu pentium3 -m 1024 -no-reboot \
	-drive file=vm9/disk.qcow2,if=ide,index=0,cache=unsafe \
	-drive file=media9/cd1.iso,if=ide,index=2,media=cdrom,readonly=on -boot d \
	-drive file=media9/cd2.iso,if=ide,index=3,media=cdrom,readonly=on \
	-drive file=work/floppy.img,if=floppy,index=0,format=raw \
	-netdev user,id=n0 -device pcnet,netdev=n0 -display none -monitor none
rc=$?
tr -d '\r' < out/install.log | tail -40 || true
for f in out/*.ppm; do [ -f "$f" ] && pnmtopng $f > ${f%.ppm}.png && rm $f; done
[ $rc -eq 0 ] || exit $rc

# First boot from the disk; the finish script put the console on ttya.
. ci/sol9/vm9.sh
VM_LOG=$PWD/out/console.log
# If the first boot still runs the Web Start launcher, which asks for
# CD 2 on the console, skip it: its packages are in already.
cat > work/first.scen <<'S'
answer Media.\[1\]: 3\r
answer 1\.\sSkip\sInstallation 1\r
answer Press.Return.to.reboot \r
expect 900 console login:
sleep 20
S
python3 ci/sol9/drive.py work/first.scen out/first.log -- \
	qemu-system-x86_64 -machine pc,accel=kvm -cpu pentium3 -m 2048 -no-reboot \
	-drive file=vm9/disk.qcow2,if=ide,index=0,cache=unsafe \
	-netdev user,id=n0 -device pcnet,netdev=n0 -display none -monitor none ||
	echo "first boot ended without a login prompt"
vm_qemu
if ! vm_wait_ssh 20; then
	tr -d '\r' < "$VM_LOG" | tail -80
	exit 1
fi
vm_ssh 'uname -a; cat /etc/release; df -k /; ls -l /usr/ccs/bin/ld /usr/include/stdio.h; pkginfo | wc -l'
vm_shutdown
tr -d '\r' < "$VM_LOG" | tail -30
qemu-img convert -O qcow2 vm9/disk.qcow2 vm9/base.qcow2
rm -f vm9/disk.qcow2
ls -l vm9
