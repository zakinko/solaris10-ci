#!/bin/sh
# hang-diag.sh: show what the processes of a hung test are doing.
# Every process whose command line names the build tree or a test is
# listed with its stack, open files and the sockets in use.
PATH=/usr/xpg4/bin:/usr/bin:/usr/sbin:/bin
echo "=== processes"
ps -eo pid,ppid,etime,time,args | egrep 'PID|ossl|openssl|test/|perl'
for p in $(ps -eo pid,args | egrep 'apps/openssl|/test/|test/[a-z_]+test' | grep -v egrep | awk '{print $1}'); do
	echo "=== pstack $p"; pstack $p 2>&1 | head -40
	echo "=== pfiles $p"; pfiles $p 2>&1 | egrep 'S_IF|sockname|peername|O_' | head -30
done
echo "=== netstat"
netstat -an -f inet | egrep 'LISTEN|Idle|ESTABLISHED' | head -30
netstat -an -f inet6 | egrep 'LISTEN|Idle|ESTABLISHED' | head -30
