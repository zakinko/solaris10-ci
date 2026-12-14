#!/bin/sh
# Look at CD 1's Solaris partition, then boot it and watch the screen.
set -u
sudo modprobe ufs 2>&1
fdisk -l media9/cd1.iso 2>&1 | tail -4
lo=$(sudo losetup -f --show -o 512 media9/cd1.iso)
sudo dd if=$lo bs=512 skip=1 count=1 2>/dev/null | od -A d -t x1 | head -30
mkdir -p mnt
# VTOC slices on the CD: try each slice offset the label gives.
python3 - "$lo" <<'PY'
import struct,sys,subprocess
d=open(sys.argv[1],'rb'); d.seek(512); v=d.read(512)
# x86 VTOC: sanity at 12, slices at 72, 16 slices of (tag,flag,start,size)
print('sanity %x' % struct.unpack_from('<I',v,12)[0])
for i in range(16):
    t,f,st,sz=struct.unpack_from('<HHii',v,72+i*12)
    if sz: print('slice',i,'tag',t,'start',st,'size',sz)
PY
for s in $(python3 -c "
import struct;d=open('$lo','rb');d.seek(512);v=d.read(512)
print(' '.join(str(struct.unpack_from('<HHii',v,72+i*12)[2]) for i in range(16) if struct.unpack_from('<HHii',v,72+i*12)[3]))"); do
	l2=$(sudo losetup -f --show -r -o $(( (s+1)*512 )) media9/cd1.iso)
	if sudo mount -t ufs -o ro,ufstype=sunx86 $l2 mnt 2>/dev/null; then
		echo "=== slice at $s"; ls mnt; ls mnt/boot mnt/boot/solaris 2>/dev/null
		cat mnt/boot/solaris/bootenv.rc 2>/dev/null
		find mnt -maxdepth 2 -name '*.rc' -o -maxdepth 2 -name 'bootenv*' 2>/dev/null | head
		sudo umount mnt
	fi
	sudo losetup -d $l2
done
sudo losetup -d $lo
qemu-img create -q -f qcow2 disk.qcow2 16G
cat > scen <<'S'
sleep 240
shot boot
S
python3 ci/sol9/drive.py scen out/serial.log -- qemu-system-x86_64 -machine pc,accel=kvm \
	-cpu pentium3 -m 1024 -drive file=disk.qcow2,if=ide,index=0 \
	-drive file=media9/cd1.iso,if=ide,index=2,media=cdrom -boot d \
	-netdev user,id=n0 -device pcnet,netdev=n0 -display none -monitor none
for f in out/*.ppm; do pnmtopng $f > ${f%.ppm}.png && rm $f; done
