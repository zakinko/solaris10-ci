# solaris10-ci

A Solaris 10 1/13 (update 11) x86 virtual machine for GitHub Actions,
with pkgsrc-current bootstrapped under `/usr/pkg`, for building and
testing software on Solaris 10 repeatedly.

Only the scripts live here.  The installation media and the installed
disk images are kept in the repository's Actions cache and are never
published as artifacts or release assets.

## How it works

`build-image` (run by hand) builds three cache layers:

| cache key             | contents                                                 |
|-----------------------|----------------------------------------------------------|
| `sol10-media-u11-v1`  | the DVD archive, fetched from the `SOL10_MEDIA_URL` secret |
| `sol10-base-u11-v1`   | `vm/base.qcow2`, Solaris installed by JumpStart, and the root ssh key |
| `sol10-pkgsrc-u11-v1` | `vm/disk.qcow2`, a qcow2 overlay on the base: pkgsrc-current bootstrapped for the 32-bit ABI with gcc 3.4.3, perl 5.44, gmake, m4, gcc 6.5 |

Rough times on a standard runner: media 7 minutes, base 20 minutes
(install 13), pkgsrc layer about 4 h 45 min, most of it gcc 6.  A failed
layer build is cached under `sol10-pkgsrc-wip-<run id>` and the next run
carries on from it.

The pkgsrc layer is 32-bit because gcc 3.4.3 built for amd64 produced a
gcc 6 stage-1 compiler that segfaults building libgcc.  gcc 6 is there
because OpenSSL 4's headers need gcc 4.5 or later.

The installation is unattended.  The DVD's GRUB menu is replaced
(El Torito boot is kept) so that it boots `- install` with the console on
ttya, and the installer reads `rules.ok`, `profile`, `sysidcfg` and the
`finish` script from a floppy built from `jumpstart/`.  The guest uses an
IDE disk and an e1000 NIC, runs under KVM, and is reached by ssh as root
on a host-forwarded port.

`run` restores the base and pkgsrc layers, boots the guest with
`-snapshot`, copies a script from this repository (and optionally one
downloaded file) to `/var/tmp`, and runs it as root, once per element of
the `args` list, in parallel jobs.

## Usage

    gh workflow run build-image.yml -f stage=all
    gh workflow run run.yml -f script=guest/openssl-test.sh -f args='["a","b","c"]'

The media URL is a repository secret:

    gh secret set SOL10_MEDIA_URL < file-containing-the-url

## Cache expiry

GitHub evicts a cache that has not been used for 7 days (and when the
repository passes 10 GB).  If `run` fails with a cache miss, run
`build-image` with `stage=all`; it rebuilds only the missing layers.
`stage=base` or `stage=pkgsrc` forces that layer and the ones above it to
be rebuilt.

## OpenSSL on SunOS

`guest/openssl-test.sh` builds OpenSSL as pkgsrc's `security/openssl`
does on SunOS (`CPPFLAGS+= -D_XOPEN_SOURCE=600 -D__EXTENSIONS__`,
`LDFLAGS+= -lrt`) and runs `make test`: `a` with both, `b` without
`-lrt`, `c` without `-D_XOPEN_SOURCE=600`, `d` with `-D_REENTRANT` and
`-lrt` only, `e` with `-D_REENTRANT` only.  Further arguments go to
`make test` as `TESTS` (run verbosely), e.g. `["d test_bio_dgram"]`;
words starting with `+` are options for `guest/post-build.sh`, of which
`+ipv6lo` plumbs `::1` (the image has no IPv6, and test_cmp_http needs
it).  `make test` is stopped after 90 minutes, 15 with `TESTS`, and a
hung test's processes are shown with `pstack` and `pfiles` first.  The
stack of any core a test leaves is printed.  `fetch` may end in
`#name` to name the downloaded file, e.g. a source archive of a commit:

    gh workflow run run.yml -f args='["d +ipv6lo"]' \
      -f fetch='https://codeload.github.com/<owner>/openssl/tar.gz/<sha>#openssl-<sha>.tar.gz'
