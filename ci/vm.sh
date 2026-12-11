#!/bin/sh
# Helpers for the Solaris 10 guest.  Source this file.
#   VM_DIR   directory holding disk.qcow2 and the ssh key (id_rsa)
#   VM_LOG   serial console log

: "${VM_DIR:=$PWD/vm}"
: "${VM_LOG:=$PWD/console.log}"
VM_PORT=2222

vm_qemu() {
	# vm_qemu [extra qemu args...]: start qemu in the background.
	# IDE disk and CD (ata(7D)) and an 82540EM NIC (e1000g(7D)) are
	# devices the Solaris 10 kernel drives out of the box.
	qemu-system-x86_64 -machine pc,accel=kvm -cpu qemu64 -m 8192 -smp 4 \
		-drive file="$VM_DIR/disk.qcow2",if=ide,index=0,cache=unsafe \
		-netdev user,id=n0,hostfwd=tcp:127.0.0.1:$VM_PORT-:22 \
		-device e1000,netdev=n0 \
		-display none -monitor none -serial file:"$VM_LOG" \
		-pidfile "$VM_DIR/qemu.pid" "$@" &
	vm_qpid=$!
}

vm_ssh() {
	ssh -q -i "$VM_DIR/id_rsa" -p $VM_PORT \
		-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
		-o KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1 \
		-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa \
		-o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=10 \
		-o BatchMode=yes root@127.0.0.1 "$@"
}

vm_scp() {
	# vm_scp local remote
	scp -q -O -i "$VM_DIR/id_rsa" -P $VM_PORT \
		-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
		-o KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1 \
		-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa \
		-o BatchMode=yes "$1" root@127.0.0.1:"$2"
}

vm_wait_ssh() {
	# vm_wait_ssh minutes
	n=0
	while [ $n -lt $(($1 * 4)) ]; do
		if ! kill -0 "$vm_qpid" 2>/dev/null; then
			echo "qemu exited while waiting for ssh" >&2
			return 1
		fi
		if vm_ssh true 2>/dev/null; then
			echo "ssh up after $((n * 15))s"
			return 0
		fi
		sleep 15
		n=$((n + 1))
	done
	echo "ssh did not come up in $1 minutes" >&2
	return 1
}

vm_shutdown() {
	vm_ssh 'sync; /usr/sbin/init 5' || true
	n=0
	while kill -0 "$vm_qpid" 2>/dev/null && [ $n -lt 40 ]; do
		sleep 5
		n=$((n + 1))
	done
	kill "$vm_qpid" 2>/dev/null || true
	wait "$vm_qpid" 2>/dev/null || true
}
