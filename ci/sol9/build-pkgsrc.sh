#!/bin/sh
# build-pkgsrc.sh STAGE [UNDER]: build one pkgsrc layer on the Solaris 9 image.
#   boot   bootstrap pkgsrc-current into /usr/pkg on top of vm9/tools.qcow2,
#          giving vm9/pkgsrc.qcow2
#   other  run guest/sol9-pkgsrc-STAGE.sh on top of vm9/UNDER (the
#          second argument, pkgsrc.qcow2 by default)
#          (or of an unfinished vm9/STAGE.qcow2), giving vm9/STAGE.qcow2
# The guest cannot fetch over modern TLS; pkgsrc fetches its distfiles
# over http with OpenCSW's wget, which this script lays out under
# /opt/csw like build-tools.sh does.
set -u
. ci/sol9/vm9.sh
chmod 600 vm9/id_rsa
stage=${1:?stage}
# The workflow kills this script after MINUTES; stop the stage early
# enough that the disk is still moved aside and saved for the next run.
deadline=$(( $(date +%s) + (${MINUTES:-60} - 15) * 60 ))
under=${2:-pkgsrc.qcow2}
case $under in pkgsrc.qcow2) ;; *) under=stage-$under.qcow2 ;; esac
mkdir -p fetch
case $stage in
boot)
	command curl -fsSL --retry 3 -o fetch/pkgsrc.tar.gz \
		https://cdn.NetBSD.org/pub/pkgsrc/current/pkgsrc.tar.gz || exit 1
	sh ci/sol9/csw-fetch.sh wget || exit 1
	under=tools.qcow2 out=pkgsrc.qcow2
	;;
openssl)
	# The candidate package: .github/ci/openssl of the wip-pkgsrc-build
	# branch of zakinko/openssl.
	rm -rf fetch/cand && git clone -q --depth 1 --filter=blob:none --sparse \
		-b wip-pkgsrc-build https://github.com/zakinko/openssl fetch/cand || exit 1
	git -C fetch/cand sparse-checkout set .github/ci/openssl || exit 1
	git -C fetch/cand log -1 --format='candidate %H %s'
	(cd fetch/cand/.github/ci && tar --format=ustar -cf ../../../cand.tar openssl) || exit 1
	rm -rf fetch/cand
	out=stage-$stage.qcow2
	;;
*)
	out=stage-$stage.qcow2
	# OpenCSW packages a stage needs, named on its "# csw:" line.
	csw=$(sed -n 's/^# csw: //p' guest/sol9-pkgsrc-$stage.sh)
	[ -z "$csw" ] || CSW_HAVE="gcc4core gmake gtar ggrep gsed coreutils wget" \
		sh ci/sol9/csw-fetch.sh $csw || exit 1
	;;
esac
if [ -f vm9/wip.qcow2 ] && [ "$(cat vm9/wip.stage 2>/dev/null)" = "$stage" ]; then
	echo "resuming an unfinished $stage"
	mv vm9/wip.qcow2 vm9/disk.qcow2
else
	qemu-img create -q -f qcow2 -b $under -F qcow2 vm9/disk.qcow2
fi
echo $stage > vm9/wip.stage
# The guest fetches distfiles through this, at 10.0.2.2:3128 (slirp).
python3 ci/sol9/fetch-proxy.py 3128 2> out/proxy.log &
proxypid=$!
VM_LOG=$PWD/out/console.log
vm_qemu
vm_wait_ssh 15 || exit 1
ls -l fetch
# A copy that broke off in an earlier run is still on a resumed disk.
vm_ssh 'rm -f /var/tmp/csw.tar /var/tmp/csw.tar.gz /var/tmp/distfiles.tar; df -k / /var/tmp'
for f in fetch/*; do
	[ ! -f "$f" ] || vm_scp "$f" "/var/tmp/${f#fetch/}" || exit 1
done
echo "copied in"
vm_scp guest/sol9-pkgsrc-$stage.sh /var/tmp/stage.sh
vm_scp guest/sol9-pkgsrc-prep.sh /var/tmp/prep.sh
vm_scp guest/sol9-prebuild.sh /var/tmp/pre-build.sh
if [ -f fetch/cand.tar ]; then
	vm_ssh 'mkdir -p /usr/pkgsrc/wip && cd /usr/pkgsrc/wip && rm -rf openssl && tar xf /var/tmp/cand.tar && rm /var/tmp/cand.tar && ls openssl'
fi
# Hand in the distfiles of the packages the stage script names on its
# "# pkgs:" line.  The guest's own fetches through slirp crawl (73 KB/s)
# and break off; scp does not.  pkgsrc still checks them with distinfo.
pkgs=$(sed -n 's/^# pkgs: //p' guest/sol9-pkgsrc-$stage.sh)
if [ -n "$pkgs" ]; then
	for p in $pkgs; do
		# A file a broken fetch left behind counts as present to
		# fetch-list, so drop the ones that do not match distinfo.
		vm_ssh "PATH=/usr/pkg/bin:/usr/pkg/sbin:/usr/bin:/bin; export PATH; cd /usr/pkgsrc/$p &&
			sed -n 's/^SHA512 (\\(.*\\)) = \\(.*\\)/\\1 \\2/p' distinfo | while read f h; do
				[ -f ../../distfiles/\$f ] || continue
				[ \"\`digest sha512 ../../distfiles/\$f | sed 's/.* = //'\`\" = \"\$h\" ] ||
					{ echo \"# stale \$f\" >&2; rm -f ../../distfiles/\$f; }
			done; bmake fetch-list"
	done > out/fetch-list.sh 2>&1
	rm -rf fetch/distfiles && mkdir -p fetch/distfiles
	n=0
	# Each file appears as: cd /usr/pkgsrc/distfiles/SUBDIR && { [ -f NAME ...
	for rel in $(sed -n 's|^cd /usr/pkgsrc/distfiles/\([^ ]*\) && { \[ -f \([^ ]*\) .*|\1\2|p' out/fetch-list.sh | sort -u); do
		# Every one, even if the guest has it: a broken-off fetch
		# leaves a short file behind that pkgsrc would not replace.
		mkdir -p "fetch/distfiles/$(dirname "$rel")"
		command curl -fsSL --retry 3 -o "fetch/distfiles/$rel" "https://cdn.NetBSD.org/pub/pkgsrc/distfiles/$rel" &&
			n=$((n + 1)) || { echo "cannot fetch $rel"; rm -f "fetch/distfiles/$rel"; }
	done
	echo "$n distfiles fetched on the runner"; [ $n -gt 0 ] || head -30 out/fetch-list.sh
	if [ $n -gt 0 ]; then
		(cd fetch/distfiles && tar --format=ustar -cf ../distfiles.tar . &&
			find . -type f -exec sha256sum {} +) > out/distfiles.sha256
		ls -l fetch/distfiles.tar
		vm_scp fetch/distfiles.tar /var/tmp/distfiles.tar
		vm_ssh 'ls -l /var/tmp/distfiles.tar; mkdir -p /usr/pkgsrc/distfiles && cd /usr/pkgsrc/distfiles && tar xf /var/tmp/distfiles.tar && rm /var/tmp/distfiles.tar && echo extracted'
		# The guest's own digest of what arrived, against the runner's.
		while read sum f; do
			g=$(vm_ssh "/usr/pkg/bin/digest sha256 /usr/pkgsrc/distfiles/$f" | sed 's/.* = //')
			[ "$g" = "$sum" ] || echo "MISMATCH in the guest: $f ($g)"
		done < out/distfiles.sha256
	fi
	rm -rf fetch/distfiles fetch/distfiles.tar
fi
rc=0
# A time limit below the job's, so that what was done is kept.
vm_ssh "/usr/xpg4/bin/sh /var/tmp/stage.sh" 2>&1 | tee out/$stage.log &
tpid=$!
( sleep $(( deadline - $(date +%s) )); echo "STAGE TIME LIMIT"; kill $tpid ) &
wpid=$!
wait $tpid
kill $wpid 2>/dev/null
grep -q '^stage done' out/$stage.log || rc=1
vm_shutdown
kill $proxypid 2>/dev/null
grep -c ' 200 ' out/proxy.log | sed 's/^/distfiles passed by the proxy: /'
grep -v ' 200 ' out/proxy.log | tail -5
if [ $rc -eq 0 ]; then
	mv vm9/disk.qcow2 vm9/$out
	case $stage in boot) ;; *) touch vm9/stage-new ;; esac
else
	# Kept apart, to be resumed by the next run (see the workflow).
	mv vm9/disk.qcow2 vm9/wip.qcow2
fi
ls -l vm9
exit $rc
