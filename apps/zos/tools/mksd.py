#!/usr/bin/env python3
"""Imagen de tarjeta SD para ZOS (y ZLoader/CP/M): discos virtuales de 4 MB
desde el 1 (A:). mksd.py imagen.img MB [-d n] [archivos ...]  (-d: disco destino)"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from cpmfs import sd_vdisk

path, mb = sys.argv[1], int(sys.argv[2])
if os.path.exists(path):
    img = bytearray(open(path, 'rb').read())
else:
    img = bytearray(mb * 1024 * 1024)
    for n in range(1, min(16, mb // 4 - 1) + 1):
        sd_vdisk(img, n).format()
disk = 1
args = sys.argv[3:]
i = 0
while i < len(args):
    if args[i] == '-d':
        disk = int(args[i+1]); i += 2; continue
    f = args[i]
    sd_vdisk(img, disk).add(os.path.basename(f), open(f, 'rb').read())
    i += 1
open(path, 'wb').write(img)
