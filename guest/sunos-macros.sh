#!/usr/xpg4/bin/sh
# Print what each compiler predefines that names the OS release.
uname -a
for cc in /usr/pkg/gcc6/bin/gcc /usr/sfw/bin/gcc /opt/*/bin/cc /usr/bin/cc; do
	[ -x "$cc" ] || continue
	echo "== $cc"; "$cc" --version 2>&1 | head -1
	echo | "$cc" -dM -E - 2>/dev/null | grep -i -E 'sun|svr4|solaris|posix' | sort
done
cat > /var/tmp/m.c <<'X'
#include <unistd.h>
#include <time.h>
#ifdef __SunOS_5_10
#warning __SunOS_5_10 defined
#endif
#ifdef _POSIX_TIMERS
#warning _POSIX_TIMERS defined
#endif
int main(void){return 0;}
X
/usr/pkg/gcc6/bin/gcc -c /var/tmp/m.c -o /var/tmp/m.o
