#!/usr/bin/env python3
"""csw-extract.py ROOT DATASTREAM...

Install SVR4 package datastreams into the directory ROOT the way
pkgadd would place their files, without pkgadd: Solaris 9's pkgadd
rejects package names longer than nine characters ("bad format in
datastream table-of-contents"), and most of OpenCSW's Solaris 9
packages have longer names.  Files, directories and links come from
each package's pkgmap; installation scripts and class action scripts
are not run.  Prints the package instance names it installed.
"""
import gzip, os, stat, sys

def cpio_entries(data, off):
    """Yield (name, mode, body) from the newc archive at off; return end."""
    out = []
    while True:
        magic = data[off:off + 6]
        if magic not in (b'070701', b'070702'):
            raise SystemExit('bad cpio magic at %d: %r' % (off, magic))
        f = [int(data[off + 6 + 8 * i: off + 14 + 8 * i], 16) for i in range(13)]
        mode, size, nlen = f[1], f[6], f[11]
        p = off + 110
        name = data[p:p + nlen - 1].decode()
        p = (p + nlen + 3) & ~3
        body = data[p:p + size]
        off = (p + size + 3) & ~3
        if name == 'TRAILER!!!':
            return out, (off + 511) & ~511
        out.append((name, mode, body))

def read_stream(path):
    data = open(path, 'rb').read()
    if data[:2] == b'\x1f\x8b':
        data = gzip.decompress(data)
    lines = data[:512].split(b'\n')
    assert lines[0].startswith(b'# PaCkAgE DaTaStReAm'), path
    pkgs = []
    for l in lines[1:]:
        if l.startswith(b'# end of header'): break
        pkgs.append(l.split()[0].decode())
    off = 512
    # first archive: pkginfo and pkgmap of every package
    meta, off = cpio_entries(data, off)
    files = {n: b for n, m, b in meta}
    result = []
    for pkg in pkgs:
        # then one archive per package with the rest of its directory
        ents, off = cpio_entries(data, off)
        tree = {n: (m, b) for n, m, b in ents}
        result.append((pkg, files[pkg + '/pkginfo'].decode(), files[pkg + '/pkgmap'].decode(), tree))
    return result

def install(root, pkg, pkginfo, pkgmap, tree):
    info = dict(l.split('=', 1) for l in pkginfo.splitlines() if '=' in l)
    basedir = info.get('BASEDIR', '/').strip('"')
    links = []
    for line in pkgmap.splitlines():
        f = line.split()
        if not f or f[0].startswith(':'): continue
        if f[0].isdigit(): f = f[1:]
        t, cls, path = f[0], f[1], f[2]
        if t == 'i': continue
        src = path.split('=', 1)[1] if '=' in path else None
        path = path.split('=', 1)[0]
        absp = path if path.startswith('/') else os.path.join(basedir, path)
        dest = root + absp
        if t == 'd' or t == 'x':
            os.makedirs(dest, exist_ok=True)
            os.chmod(dest, int(f[3], 8) if f[3] != '?' else 0o755)
        elif t in 'fve':
            # the package archive names files relative to the package
            # directory: root/<absolute path> or reloc/<relative path>
            key = 'root' + absp
            if key not in tree:
                key = 'reloc/' + path.lstrip('/')
            if key not in tree:
                raise SystemExit('%s: no file for %s' % (pkg, path))
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            if os.path.lexists(dest): os.unlink(dest)
            with open(dest, 'wb') as o: o.write(tree[key][1])
            os.chmod(dest, int(f[3], 8) if f[3] != '?' else 0o644)
        elif t == 's':
            links.append((dest, src, True))
        elif t == 'l':
            links.append((dest, src, False))
    for dest, src, soft in links:
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        if os.path.lexists(dest): os.unlink(dest)
        if soft:
            os.symlink(src, dest)
        else:
            s = src if src.startswith('/') else os.path.join(os.path.dirname(dest[len(root):]), src)
            try:
                os.link(root + os.path.normpath(s), dest)
            except FileNotFoundError:
                # a link to a file no package laid out (isaexec is set
                # up by a class action); report it and go on
                print('%s: skipped hard link %s -> %s' % (pkg, dest[len(root):], s), file=sys.stderr)

root = os.path.abspath(sys.argv[1])
for p in sys.argv[2:]:
    for pkg, pkginfo, pkgmap, tree in read_stream(p):
        if any(n.startswith('archive/') for n in tree):
            raise SystemExit('%s: compressed class archives are not handled' % pkg)
        install(root, pkg, pkginfo, pkgmap, tree)
        print(pkg)
