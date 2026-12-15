#!/usr/bin/env python3
"""cputest_ref.py - resultados esperados de las pruebas de CPU del TEST de ZLoader
(zloader/ovlcpu.asm). Modelo independiente de los flags documentados del Z80
(S Z H P/V N C; XF e YF se enmascaran con D7h porque cambian segun el fabricante).
Uso: python3 tools/cputest_ref.py   -> imprime las constantes para ovlcpu.asm"""

def par(x): return 0 if bin(x & 255).count('1') & 1 else 4
def sz(r):  return (r & 0x80) | (0x40 if r == 0 else 0)

class Sum:
    """Fletcher de 16 bits: s1 += x; s2 += s1 (modulo 65536). Valor = (s1, s2)."""
    def __init__(s): s.s1 = s.s2 = 0
    def f(s, x): s.s1 = (s.s1 + x) & 0xFFFF; s.s2 = (s.s2 + s.s1) & 0xFFFF
    def af(s, a, f): s.f(a & 255); s.f(f & 0xD7)
    def v(s): return '%04X %04X' % (s.s1, s.s2)

def add8(a, b, c=0):
    r = a + b + c; rr = r & 255
    f = sz(rr) | (0x10 if (a & 15) + (b & 15) + c > 15 else 0)
    f |= 4 if ((a ^ ~b) & (a ^ rr) & 0x80) else 0
    f |= 1 if r > 255 else 0
    return rr, f
def sub8(a, b, c=0):
    r = a - b - c; rr = r & 255
    f = sz(rr) | 2 | (0x10 if (a & 15) < (b & 15) + c else 0)
    f |= 4 if ((a ^ b) & (a ^ rr) & 0x80) else 0
    f |= 1 if r < 0 else 0
    return rr, f
def logic(r, h): return r, sz(r) | (0x10 if h else 0) | par(r)

T1B = [0x00, 0x01, 0x02, 0x0F, 0x10, 0x1F, 0x3C, 0x55, 0x7F, 0x80, 0x81, 0xAA, 0xC3, 0xF0, 0xFE, 0xFF]

def t1():
    s = Sum()
    for b in T1B:
        for a in range(256):
            s.af(*add8(a, b)); s.af(*add8(a, b, 1))
            s.af(*sub8(a, b)); s.af(*sub8(a, b, 1))
            s.af(*logic(a & b, 1)); s.af(*logic(a ^ b, 0)); s.af(*logic(a | b, 0))
            r, f = sub8(a, b); s.af(a, f)                     # CP
    return s.v()

def t2():
    s = Sum()
    for a in range(256):
        for c in (0, 1):
            fin = c                                           # F de entrada = solo C
            keep = fin & 0xC4                                 # S Z P/V se conservan
            r = ((a << 1) | (a >> 7)) & 255; s.af(r, keep | (a >> 7))          # RLCA
            r = ((a >> 1) | (a << 7)) & 255; s.af(r, keep | (a & 1))           # RRCA
            r = ((a << 1) | c) & 255;        s.af(r, keep | (a >> 7))          # RLA
            r = ((a >> 1) | (c << 7)) & 255; s.af(r, keep | (a & 1))           # RRA
            def cb(r, cy): s.af(r, sz(r) | par(r) | cy)
            cb(((a << 1) | (a >> 7)) & 255, a >> 7)                            # RLC A
            cb(((a >> 1) | (a << 7)) & 255, a & 1)                             # RRC A
            cb(((a << 1) | c) & 255, a >> 7)                                   # RL A
            cb(((a >> 1) | (c << 7)) & 255, a & 1)                             # RR A
            cb((a << 1) & 255, a >> 7)                                         # SLA A
            cb((a >> 1) | (a & 0x80), a & 1)                                   # SRA A
            cb(a >> 1, a & 1)                                                  # SRL A
    return s.v()

FINS = [0x00, 0x01, 0x02, 0x03, 0x10, 0x11, 0x12, 0x13]

def daa(a, f):
    c, h, n = f & 1, (f >> 4) & 1, (f >> 1) & 1
    corr, nc = 0, 0
    if h or (a & 15) > 9: corr |= 6
    if c or a > 0x99: corr |= 0x60; nc = 1
    if n: r = (a - corr) & 255; nh = 1 if (h and (a & 15) < 6) else 0
    else: r = (a + corr) & 255; nh = 1 if (a & 15) > 9 else 0
    return r, sz(r) | (nh << 4) | par(r) | (n << 1) | nc

def t3():
    s = Sum()
    for a in range(256):
        for fin in FINS:
            s.af(*daa(a, fin))
            r = (a + 1) & 255                                                    # INC A
            s.af(r, sz(r) | (0x10 if (a & 15) == 15 else 0) | (4 if a == 0x7F else 0) | (fin & 1))
            r = (a - 1) & 255                                                    # DEC A
            s.af(r, sz(r) | (0x10 if (a & 15) == 0 else 0) | (4 if a == 0x80 else 0) | 2 | (fin & 1))
            s.af(*sub8(0, a))                                                    # NEG
            s.af((~a) & 255, (fin & 0xC5) | 0x12)                                # CPL
    return s.v()

def lfsr(x):
    lsb = x & 1; x >>= 1
    return x ^ 0xB400 if lsb else x

def t4():
    s = Sum(); x = 0xACE1
    for i in range(512):
        x = lfsr(x); hl = x
        x = lfsr(x); de = x
        c = i & 1
        r = hl + de                                                              # ADD HL,DE
        f = (0x10 if (hl & 0xFFF) + (de & 0xFFF) > 0xFFF else 0) | (1 if r > 0xFFFF else 0) | (c & 0xC4)
        r &= 0xFFFF; s.f(r >> 8); s.f(r & 255); s.f(f & 0xD7)
        r = hl + de + c; rr = r & 0xFFFF                                         # ADC HL,DE
        f = (0x80 if rr & 0x8000 else 0) | (0x40 if rr == 0 else 0)
        f |= 0x10 if (hl & 0xFFF) + (de & 0xFFF) + c > 0xFFF else 0
        f |= 4 if ((hl ^ ~de) & (hl ^ rr) & 0x8000) else 0
        f |= 1 if r > 0xFFFF else 0
        s.f(rr >> 8); s.f(rr & 255); s.f(f)
        r = hl - de - c; rr = r & 0xFFFF                                         # SBC HL,DE
        f = (0x80 if rr & 0x8000 else 0) | (0x40 if rr == 0 else 0) | 2
        f |= 0x10 if (hl & 0xFFF) < (de & 0xFFF) + c else 0
        f |= 4 if ((hl ^ de) & (hl ^ rr) & 0x8000) else 0
        f |= 1 if r < 0 else 0
        s.f(rr >> 8); s.f(rr & 255); s.f(f)
    return s.v()

MULS = [(0x12345678, 0x9ABCDEF0), (0xFFFFFFFF, 0xFFFFFFFF), (0x00010000, 0x00010000), (0xDEADBEEF, 3)]
SQRS = [0, 1, 2, 99, 0xFFFE0001, 0xFFFFFFFF, 1000000, 0x40000000]

def isqrt(n):
    r = int(n ** 0.5)
    while r * r > n: r -= 1
    while (r + 1) ** 2 <= n: r += 1
    return r

def hanoi():
    s = Sum(); cnt = [0]
    def h(n, f, t, v):
        if n == 0: return
        h(n - 1, f, v, t); cnt[0] += 1; s.f((f << 4) | t); h(n - 1, v, t, f)
    h(10, 1, 3, 2)
    s.f(cnt[0] & 255); s.f(cnt[0] >> 8)          # el numero de movimientos
    return cnt[0], s.v()

def pi_digits(n=100):
    L = 10 * n // 3 + 1
    a = [2] * L; out = []; nines = 0; pred = 0; xmax = 0
    for j in range(n):
        q = 0
        for i in range(L, 0, -1):
            x = 10 * a[i - 1] + q * i; xmax = max(xmax, x)
            a[i - 1] = x % (2 * i - 1); q = x // (2 * i - 1)
        a[0] = q % 10; q //= 10
        if q == 9: nines += 1
        elif q == 10:
            out.append(pred + 1); out += [0] * nines; pred = 0; nines = 0
        else:
            out.append(pred); pred = q; out += [9] * nines; nines = 0
    out.append(pred)
    return out, L, xmax

if __name__ == '__main__':
    print('T1 ALU8    %s' % t1())
    print('T2 ROT     %s' % t2())
    print('T3 DAA     %s' % t3())
    print('T4 ALU16   %s' % t4())
    for a, b in MULS: print('MUL %08X*%08X = %016X' % (a, b, a * b))
    for n in SQRS: print('SQRT %08X = %04X' % (n, isqrt(n)))
    print('HANOI moves %d sum %s' % hanoi())
    d, L, xm = pi_digits()
    print('PI L=%d xmax=%d digits=%s' % (L, xm, ''.join(map(str, d))))
