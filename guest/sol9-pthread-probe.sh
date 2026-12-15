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
