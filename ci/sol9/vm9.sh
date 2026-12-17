#!/bin/sh
# Helpers for the Solaris 9 guest, on top of ci/vm.sh.  Source this.
: "${VM_DIR:=$PWD/vm9}"
. ci/vm.sh

vm_qemu() {
	# Solaris 9 is 32-bit and predates e1000g: pcn(7D) drives the
	# PCnet card, ata(7D) the IDE disk.  The console is ttya.
	qemu-system-x86_64 -machine pc,accel=kvm -cpu pentium3 -m ${VM_MEM:-2048} -smp ${VM_SMP:-1} \
		-drive file="$VM_DIR/disk.qcow2",if=ide,index=0,cache=unsafe \
		-netdev user,id=n0,hostfwd=tcp:127.0.0.1:$VM_PORT-:22 \
		-device pcnet,netdev=n0 \
		-display none -monitor none -serial file:"$VM_LOG" \
		-pidfile "$VM_DIR/qemu.pid" "$@" &
	vm_qpid=$!
}

# Sun_SSH 1.0 offers only the old key exchange and CBC ciphers.
SSH9='-o Ciphers=+aes128-cbc,3des-cbc -o KexAlgorithms=+diffie-hellman-group1-sha1,diffie-hellman-group14-sha1 -o HostKeyAlgorithms=+ssh-rsa,ssh-dss -o PubkeyAcceptedAlgorithms=+ssh-rsa -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null'
vm_ssh() {
	ssh -q -i "$VM_DIR/id_rsa" -p $VM_PORT $SSH9 \
		-o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=10 \
		-o BatchMode=yes root@127.0.0.1 "$@"
}
vm_scp() {
	# A copy through slirp has stalled for good once, for the whole
	# job; give each try a limit and try again.
	for try in 1 2 3; do
		timeout ${SCP_MINUTES:-20}m scp -q -O -i "$VM_DIR/id_rsa" -P $VM_PORT $SSH9 \
			-o BatchMode=yes -o ServerAliveInterval=60 "$1" root@127.0.0.1:"$2" && return 0
		echo "scp of $1 failed or stalled (try $try)"
	done
	return 1
}
