#!/usr/bin/env python3
"""Arma la imagen de 512 KB de la flash de ZOS:
  pagina 0: nucleo, 1: shell, 2: segunda pagina del nucleo, 3-31: disco H: (CP/M).
mkrom.py salida.bin kernel.bin shell.bin kernel2.bin [archivos ...]"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from cpmfs import romdisk

out, kern, sh, k2 = sys.argv[1:5]
img = bytearray(b'\xff' * 512 * 1024)
k = open(kern, 'rb').read(); img[0:len(k)] = k
s = open(sh, 'rb').read(); img[16384:16384+len(s)] = s
k = open(k2, 'rb').read(); img[32768:32768+len(k)] = k
fs = romdisk(img)
fs.format()
for f in sys.argv[5:]:
    data = open(f, 'rb').read()
    fs.add(os.path.basename(f), data)
free = (fs.dsm + 1 - len(fs.used)) * fs.bls // 1024
open(out, 'wb').write(img)
print(f"{out}: {len(sys.argv)-5} archivos en H:, {free} KB libres")
