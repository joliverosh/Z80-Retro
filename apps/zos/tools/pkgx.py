#!/usr/bin/env python3
"""Saca archivos de un paquete .pkg de DOWNLOAD.COM: pkgx.py paquete dir [nombres]"""
import sys, os
pkg, d = sys.argv[1], sys.argv[2]
want = set(n.upper() for n in sys.argv[3:])
os.makedirs(d, exist_ok=True)
lines = [l.strip() for l in open(pkg, encoding='latin-1').read().replace('\r', '\n').split('\n')]
i = 0
while i < len(lines):
    l = lines[i]
    if l.upper().startswith('A:DOWNLOAD '):
        name = l[11:].strip().upper(); i += 1; hx = ''
        while i < len(lines) and not lines[i].startswith('>'):
            s = lines[i]
            if s.startswith(':'): s = s[1:]
            if not s.upper().startswith('U') or hx: hx += s
            i += 1
        if not want or name in want:
            open(os.path.join(d, name), 'wb').write(bytes.fromhex(hx))
    i += 1
