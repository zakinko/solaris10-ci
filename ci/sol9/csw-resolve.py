#!/usr/bin/env python3
"""csw-resolve.py CATALOG NAME... -- print, dependencies first, the
file names of the OpenCSW packages NAME (catalog names) needs."""
import sys
cat = {}
for l in open(sys.argv[1], encoding='latin-1'):
    f = l.split()
    if len(f) >= 7 and f[2].startswith('CSW'):
        cat[f[2]] = (f[3], [] if f[6] == 'none' else f[6].split('|'))
byname = {}
for l in open(sys.argv[1], encoding='latin-1'):
    f = l.split()
    if len(f) >= 7 and f[2].startswith('CSW'): byname[f[0]] = f[2]
out, seen = [], set()
def visit(p):
    if p in seen: return
    seen.add(p)
    if p not in cat: print('missing ' + p, file=sys.stderr); return
    for d in cat[p][1]: visit(d)
    out.append(cat[p][0])
for n in sys.argv[2:]: visit(byname.get(n, n))
print('\n'.join(out))
