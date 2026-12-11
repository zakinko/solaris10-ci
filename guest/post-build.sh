#!/bin/sh
# Run in the built OpenSSL tree before the tests.
#   +ipv6lo  plumb IPv6 on the loopback interface first; the image is
#            installed without IPv6, and test_cmp_http connects to [::1]
PATH=/usr/xpg4/bin:/usr/bin:/usr/sbin:/bin
case " $* " in
*" +ipv6lo "*)
	echo "--- plumbing ::1 on lo0"
	ifconfig lo0 inet6 plumb up
	;;
esac
