#!/bin/sh
# Install Solaris 9 into vm9/disk.qcow2 from CD 1 by JumpStart.  The
# Configuration Assistant and the installer talk to the VGA console,
# which drive.py reads from video memory and types into.
set -eu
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
	-drive file=work/floppy.img,if=floppy,index=0,format=raw \
	-netdev user,id=n0 -device pcnet,netdev=n0 -display none -monitor none
rc=$?
for f in out/*.ppm; do [ -f "$f" ] && pnmtopng $f > ${f%.ppm}.png && rm $f; done
exit $rc
