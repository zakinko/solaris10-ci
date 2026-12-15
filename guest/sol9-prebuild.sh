#!/bin/sh
# Run in the OpenSSL source tree before Configure on Solaris 9.
# <atomic.h> arrived with Solaris 10.  threads_common.h already uses the
# Solaris atomics only on 5.10 and 5.11, but threads_pthread.c includes
# the header for any __sun; include it under the same condition.
f=crypto/threads_pthread.c
if grep -n '^#if defined(__sun)$' $f >/dev/null; then
	sed 's/^#if defined(__sun)$/#if defined(OSSL_USE_SOLARIS_ATOMICS)/' $f > $f.new &&
		mv $f.new $f && echo "patched $f"
fi

# Nor is there <complex.h>, which test/rsa_complex.c includes to check
# that it does not clash with <openssl/rsa.h>; the test already does
# without it on djgpp, which lacks the header too.
f=test/rsa_complex.c
if [ ! -f /usr/include/complex.h ] && grep '^#include <complex.h>' $f >/dev/null; then
	sed 's|^#include <complex.h>|/* no <complex.h> on this system */|' $f > $f.new &&
		mv $f.new $f && echo "patched $f"
fi

# strtoimax and strtoumax arrived with Solaris 10 too, though Solaris 9
# has <inttypes.h> and C99 gcc defines INTMAX_MAX; opt.c then takes the
# strtoimax path and the link fails.  Use its fallback based on long.
f=apps/lib/opt.c
if ! grep strtoimax /usr/include/inttypes.h >/dev/null 2>&1 &&
   grep '^#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 199901L && defined(INTMAX_MAX)' $f >/dev/null; then
	sed 's/^#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 199901L && defined(INTMAX_MAX).*/#if 0 \/* no strtoimax on this system *\//' $f > $f.new &&
		mv $f.new $f && echo "patched $f"
fi
