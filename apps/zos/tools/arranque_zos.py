#!/usr/bin/env python3
"""Pone el arranque de ZOS en la SD de la Z80-Retro: BOS 5 en ZLoader.

Uso:  sudo python3 arranque_zos.py ZOSBOOT.IMG              (solo mira y dice que haria)
      sudo python3 arranque_zos.py ZOSBOOT.IMG --escribir   (escribe)

1. ZOSBOOT.IMG (ZOS.SYS y su cargador, 49 KB) en la pista de sistema del disco
   virtual 149 (64 KB que CP/M no usa: el directorio empieza despues). Solo si
   esa pista esta vacia (todo E5h o 00h) o ya tiene un ZOSBOOT.
2. La entrada 5 de la tabla de arranque de ZLoader (sector 0):
       5  ZOS  00  0012A000  0000  C400  C000  00
   Si ya hay una entrada 5 igual no la toca; si hay otra 5 distinta, no hace nada.
Relee lo escrito y dice "Verificacion: BIEN".
"""
import os, sys, glob, struct, subprocess
MB4 = 4 * 1024 * 1024
DISCO, ID = 149, 5
ENTRIES, ENTSIZE = 16, 23
TAB = ENTRIES * ENTSIZE
ESCRIBIR = '--escribir' in sys.argv
args = [a for a in sys.argv[1:] if not a.startswith('--')]
if not args: sys.exit(__doc__)
img = open(args[0], 'rb').read()
if len(img) != 0xC400 or img[0xC300:0xC306] != b'ZOSSYS' or b'ZOSBOOT' not in img[0xC000:0xC300]:
    sys.exit(f'{args[0]} no es un ZOSBOOT.IMG')

def suma(s):
    t = 0
    for i in range(TAB >> 1): t = (t + s[2*i] + (s[2*i + 1] << 8)) & 0xFFFF
    return t
def tabla_ok(s0): return s0[TAB] != 0 and suma(s0) == s0[TAB + 1] | s0[TAB + 2] << 8

# la SD: el disco con la tabla de arranque de la ZLoader en el sector 0
cand = [args[1]] if len(args) > 1 else []
if not cand:
    for d in sorted(glob.glob('/sys/block/sd*')) + sorted(glob.glob('/sys/block/mmcblk*')):
        dev = '/dev/' + os.path.basename(d)
        try:
            with open(dev, 'rb') as f: s0 = f.read(512)
        except OSError: continue
        if tabla_ok(s0) and any(s0[k*ENTSIZE] == 1 for k in range(ENTRIES)):
            cand.append(dev)
if len(cand) != 1: sys.exit(f'Encontre {len(cand)} tarjetas con tabla de la ZLoader: {cand}. Deja solo la SD de la placa.')
dev = cand[0]
for p in glob.glob(dev + '*'):
    if p != dev and subprocess.run(['findmnt', '-S', p], capture_output=True).returncode == 0:
        sys.exit(f'{p} esta montada: desmontala primero (sudo umount {p}).')
f = open(dev, 'r+b' if ESCRIBIR else 'rb')
f.seek(0, 2); tam = f.tell()
print(f'SD de la placa: {dev}, {tam / 2**30:.1f} GB')
if tam < (DISCO + 1) * MB4: sys.exit('La tarjeta no llega al disco 149')

# 1. la pista de sistema del disco 149
off = DISCO * MB4
f.seek(off); pista = f.read(0xC400)
if pista == img:
    print(f'  disco {DISCO}, pista de sistema: ya tiene este ZOSBOOT')
    p1 = False
elif all(b in (0xE5, 0x00) for b in pista) or b'ZOSBOOT' in pista[0xC000:0xC300]:
    print(f'  disco {DISCO}, pista de sistema: se escribe ZOSBOOT ({len(img)} bytes)')
    p1 = True
else:
    sys.exit(f'  disco {DISCO}, pista de sistema: tiene otros datos. No escribo nada.')

# 2. la entrada de la tabla
f.seek(0); s0 = bytearray(f.read(512))
if not tabla_ok(s0): sys.exit('La tabla de arranque del sector 0 no tiene la suma bien. No escribo nada.')
ent = (bytes([1, ID]) + b'ZOS'.ljust(8, b'\0') + bytes([0]) + struct.pack('<I', DISCO * 8192)
       + struct.pack('<HHH', 0x0000, 0xC400, 0xC000) + bytes([0])).ljust(ENTSIZE, b'\0')
slot = None; p2 = False
for k in range(ENTRIES):
    e = s0[k*ENTSIZE:(k+1)*ENTSIZE]
    if e[0] == 1 and e[1] == ID:
        if e[:22] == ent[:22]: print(f'  tabla de ZLoader: la entrada {ID} (ZOS) ya esta'); slot = -1
        else: sys.exit(f'  tabla de ZLoader: ya hay una entrada {ID} que no es esta ({bytes(e[2:10]).rstrip(b"\\0").decode(errors="replace")}). No escribo nada.')
        break
if slot is None:
    for k in range(ENTRIES):
        if s0[k*ENTSIZE] != 1: slot = k; break
    if slot is None: sys.exit('  tabla de ZLoader: llena. No escribo nada.')
    print(f'  tabla de ZLoader: entrada {ID} (ZOS) en el hueco {slot}')
    s0[slot*ENTSIZE:(slot+1)*ENTSIZE] = ent
    s0[TAB] = 0xFF
    t = suma(s0); s0[TAB + 1] = t & 255; s0[TAB + 2] = t >> 8
    p2 = True

if not (p1 or p2): print('Nada que escribir.'); sys.exit(0)
if not ESCRIBIR: print('Para escribir: sudo python3 ' + ' '.join(sys.argv) + ' --escribir'); sys.exit(0)
if p1: f.seek(off); f.write(img)
if p2: f.seek(0); f.write(s0)
f.flush(); os.fsync(f.fileno()); f.close()
subprocess.run(['blockdev', '--flushbufs', dev], capture_output=True)
with open(dev, 'rb') as g:
    g.seek(off); ok1 = g.read(len(img)) == img
    g.seek(0); s = g.read(512); ok2 = tabla_ok(s) and any(s[k*ENTSIZE:k*ENTSIZE+22] == ent[:22] for k in range(ENTRIES))
print('Verificacion: ' + ('BIEN' if ok1 and ok2 else 'MAL'))
print('En la placa: BOS 5')
