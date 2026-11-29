#!/usr/bin/env python3
"""ZOS.SYS: nucleo + shell + segunda pagina del nucleo (16 KB cada uno) + un
registro con "ZOSSYS" y la suma.
Copiado a A: (usuario 0), ZOS arranca con el y no con lo de la flash.
mksys.py kernel.bin shell.bin kernel2.bin ZOS.SYS"""
import sys
k = open(sys.argv[1], 'rb').read().ljust(16384, b'\xff')[:16384]
s = open(sys.argv[2], 'rb').read().ljust(16384, b'\xff')[:16384]
k2 = open(sys.argv[3], 'rb').read().ljust(16384, b'\xff')[:16384]
img = k + s + k2
tot = sum(img) & 0xffff
trailer = (b"ZOSSYS" + bytes([tot & 255, tot >> 8])).ljust(128, b'\x1a')
open(sys.argv[4], 'wb').write(img + trailer)
print(f"{sys.argv[4]}: {len(img)+128} bytes, suma {tot:04X}")
