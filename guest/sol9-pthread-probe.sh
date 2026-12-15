#!/bin/sh
# Does pthread_rwlock_init work when only libc is linked?
PATH=/opt/csw/bin:/usr/ccs/bin:/usr/bin
cd /var/tmp
cat > pt.c <<'C'
#include <pthread.h>
#include <stdio.h>
int main(void) {
	pthread_rwlock_t l; pthread_mutex_t m; pthread_key_t k;
	printf("rwlock_init %d\n", pthread_rwlock_init(&l, NULL));
	printf("mutex_init %d\n", pthread_mutex_init(&m, NULL));
	printf("key_create %d\n", pthread_key_create(&k, NULL));
	return 0;
}
C
for l in "" -pthread -lpthread; do
	echo "--- gcc $l"
	gcc -D_REENTRANT -o pt pt.c $l && ./pt && ldd pt | grep -i thread
done
cat > po.c <<'C'
#include <pthread.h>
#include <stdio.h>
static int ran;
static void init(void) { ran = 1; }
int main(void) {
	pthread_once_t o = PTHREAD_ONCE_INIT; pthread_key_t k; int v = 1;
	printf("once %d ran %d\n", pthread_once(&o, init), ran);
	pthread_key_create(&k, NULL); pthread_setspecific(k, &v);
	printf("getspecific %s\n", pthread_getspecific(k) == &v ? "ok" : "NULL");
	return 0;
}
C
for l in "" -pthread; do
	echo "--- once/specific, gcc $l"
	gcc -D_REENTRANT -o po po.c $l && ./po
done
