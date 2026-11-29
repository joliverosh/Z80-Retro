#!/usr/bin/env python3
"""Sistema de archivos CP/M 2.2 en una imagen: para el disco en flash de ZOS (H:)
y los discos virtuales de la SD (4 MB, mismo formato que ZIOS/CP/M 2.2)."""
import os, sys

class CPMFS:
    def __init__(self, img, off_bytes, spt, bsh, exm, dsm, drm, al, offtrk):
        self.img, self.base = img, off_bytes
        self.spt, self.bsh, self.exm, self.dsm, self.drm = spt, bsh, exm, dsm, drm
        self.bls = 128 << bsh
        self.offrec = offtrk * spt
        self.big = dsm > 255
        self.dirblocks = bin(al).count('1')
        self.used = set(range(self.dirblocks))
        for i in range(drm + 1):
            e = self.dirent(i)
            if e[0] < 0x20:
                ptrs = [e[16+k*2] | e[17+k*2] << 8 for k in range(8)] if self.big else list(e[16:32])
                self.used.update(p for p in ptrs if p)

    def recaddr(self, rec): return self.base + (self.offrec + rec) * 128
    def blkaddr(self, blk): return self.recaddr(blk * (self.bls // 128))
    def dirent(self, i):
        a = self.recaddr(0) + i * 32
        return self.img[a:a+32]
    def setdirent(self, i, e):
        a = self.recaddr(0) + i * 32
        self.img[a:a+32] = e

    def format(self):
        a = self.recaddr(0)
        self.img[a:a + (self.drm + 1) * 32] = b'\xe5' * ((self.drm + 1) * 32)
        self.used = set(range(self.dirblocks))

    def files(self):
        out = {}
        for i in range(self.drm + 1):
            e = self.dirent(i)
            if e[0] < 0x10:
                n = bytes(c & 0x7f for c in e[1:12]).decode()
                out.setdefault((e[0], n), 0)
        return sorted(out)

    def add(self, name, data, user=0, sysattr=False):
        base, _, ext = os.path.basename(name).upper().partition('.')
        nm = (base[:8].ljust(8) + ext[:3].ljust(3)).encode()
        if sysattr:
            nm = nm[:9] + bytes([nm[9] | 0x80]) + nm[10:]
        # borra la anterior
        for i in range(self.drm + 1):
            e = self.dirent(i)
            if e[0] == user and bytes(c & 0x7f for c in e[1:12]) == bytes(c & 0x7f for c in nm):
                self.setdirent(i, b'\xe5' * 32)
        nrec = (len(data) + 127) // 128
        data = data + b'\x1a' * (nrec * 128 - len(data))
        recs_per_blk = self.bls // 128
        nblk = (nrec + recs_per_blk - 1) // recs_per_blk
        free = [b for b in range(self.dsm + 1) if b not in self.used]
        if len(free) < nblk: raise SystemExit("disco lleno: " + name)
        blks = free[:nblk]
        for k, b in enumerate(blks):
            a = self.blkaddr(b)
            chunk = data[k*self.bls:(k+1)*self.bls]
            self.img[a:a+len(chunk)] = chunk
            self.used.add(b)
        ptrs_per_ent = 8 if self.big else 16
        recs_per_ent = ptrs_per_ent * recs_per_blk
        nent = max(1, (nrec + recs_per_ent - 1) // recs_per_ent)
        for k in range(nent):
            r = nrec - k * recs_per_ent
            r = min(r, recs_per_ent)
            lext = (r - 1) // 128 if r > 0 else 0          # extension logica dentro de la entrada
            extn = k * (self.exm + 1) + lext
            rc = r - lext * 128 if r > 0 else 0
            e = bytearray(32)
            e[0] = user; e[1:12] = nm
            e[12] = extn & 0x1f; e[14] = extn >> 5; e[15] = rc
            pb = blks[k*ptrs_per_ent:(k+1)*ptrs_per_ent]
            for j, b in enumerate(pb):
                if self.big: e[16+j*2] = b & 255; e[17+j*2] = b >> 8
                else: e[16+j] = b
            for i in range(self.drm + 1):
                if self.dirent(i)[0] == 0xe5:
                    self.setdirent(i, bytes(e)); break
            else: raise SystemExit("directorio lleno")

    def read(self, name, user=0):
        base, _, ext = name.upper().partition('.')
        nm = (base.ljust(8) + ext.ljust(3)).encode()
        ents = []
        for i in range(self.drm + 1):
            e = self.dirent(i)
            if e[0] == user and bytes(c & 0x7f for c in e[1:12]) == nm:
                ents.append(e)
        ents.sort(key=lambda e: e[14] * 32 + e[12])
        out = bytearray()
        recs_per_blk = self.bls // 128
        for e in ents:
            extn = e[14] * 32 + e[12]
            lext = extn & self.exm
            nrec = lext * 128 + e[15]
            ptrs = [e[16+k*2] | e[17+k*2] << 8 for k in range(8)] if self.big else list(e[16:32])
            for r in range(nrec):
                b = ptrs[r // recs_per_blk]
                a = self.blkaddr(b) + (r % recs_per_blk) * 128
                out += self.img[a:a+128]
        return bytes(out)

def sd_vdisk(img, n):
    """disco virtual n de la SD (como ZIOS: 8192 bloques de 512 por disco)"""
    return CPMFS(img, n * 8192 * 512, 512, 4, 0, 2015, 511, 0xff00 >> 8, 1)

ROM_PAGE0, ROM_NPAGES = 3, 29
def romdisk(img):
    return CPMFS(img, ROM_PAGE0 * 16384, 128, 4, 1, ROM_NPAGES * 8 - 1, 127, 0xc0, 0)
