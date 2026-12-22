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

# libc has no strtoimax or strtoumax before Solaris 10, though
# <inttypes.h> declares them and C99 gcc defines INTMAX_MAX; opt.c
# then takes the strtoimax path and the link fails.  Use its fallback
# based on long.  Whether libc has it is found by linking.
f=apps/lib/opt.c
printf '#include <inttypes.h>\nint main(void){return (int)strtoimax("0",0,0);}\n' > /var/tmp/si.c
nosi=
gcc -o /var/tmp/si /var/tmp/si.c >/dev/null 2>&1 || nosi=1
if [ -n "$nosi" ] &&
   grep '^#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 199901L && defined(INTMAX_MAX)' $f >/dev/null; then
	sed 's/^#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 199901L && defined(INTMAX_MAX).*/#if 0 \/* no strtoimax on this system *\//' $f > $f.new &&
		mv $f.new $f && echo "patched $f"
fi
rm -f /var/tmp/si /var/tmp/si.c
# params_conversion_test.c maps them to strtoll and strtoull on VMS,
# which Solaris 9 has; do the same.
f=test/params_conversion_test.c
if [ -n "$nosi" ] && grep '^#ifdef OPENSSL_SYS_VMS$' $f >/dev/null; then
	sed 's/^#ifdef OPENSSL_SYS_VMS$/#if 1 \/* no strtoimax in libc here *\//' $f > $f.new &&
		mv $f.new $f && echo "patched $f"
fi

# Nor isblank (C99).  ctype_internal_test.c already defines its own for
# old VMS and Tru64 libcs; use it here as well.
f=test/ctype_internal_test.c
printf '#include <ctype.h>\nint main(void){return isblank(32);}\n' > /var/tmp/ib.c
if ! gcc -O0 -o /var/tmp/ib /var/tmp/ib.c >/dev/null 2>&1 &&
   grep '^#if (defined(__VMS) && __CRTL_VER <= 80400000) || defined(__osf__)$' $f >/dev/null; then
	sed 's/^#if (defined(__VMS) && __CRTL_VER <= 80400000) || defined(__osf__)$/#if 1 \/* no isblank in libc here *\//' $f > $f.new &&
		mv $f.new $f && echo "patched $f"
fi
rm -f /var/tmp/ib /var/tmp/ib.c

# Solaris 9 has neither PRI*PTR in <inttypes.h> nor PTRDIFF_MAX in
# <stdint.h>; test/bioprinttest.c uses both.  uintptr_t is unsigned
# int and ptrdiff_t is int on this ILP32 system.
f=test/bioprinttest.c
if [ -f $f ] && ! grep PRIoPTR /usr/include/sys/int_fmtio.h >/dev/null 2>&1 &&
   ! grep 'no PRI.PTR' $f >/dev/null; then
	{ echo '#include <inttypes.h>  /* no PRI*PTR on this system */'
	  echo "#include <limits.h>"
	  for c in d i o u x X; do echo "#ifndef PRI${c}PTR
#define PRI${c}PTR \"$c\"
#endif"; done; echo "#ifndef PTRDIFF_MAX
#define PTRDIFF_MAX INT_MAX
#define PTRDIFF_MIN INT_MIN
#endif"; cat $f; } > $f.new && mv $f.new $f && echo "patched $f"
fi
