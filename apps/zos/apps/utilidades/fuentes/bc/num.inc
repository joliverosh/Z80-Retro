/* num.inc - los numeros de precision arbitraria de BC (y DC): la memoria,
 * las cuatro operaciones, la potencia, la raiz, la salida y la entrada en
 * cualquier base. Se incluye en bc.c y dc.c (todo es static).
 * Antes de incluirlo: LINEW y MAXSCALE.  (C) OLIVEROS 2026 */
/* ================================================================ memoria */
/* bloques con una cabecera de 2 bytes: el tamano (par) y el bit 0 = ocupado */
static uint8_t *hb, *he, *rover;
static jmp_buf jtop;
static void err(const char *m);

static uint16_t hget(uint8_t *p) { return p[0] | (p[1] << 8); }
static void hset(uint8_t *p, uint16_t v) { p[0] = v; p[1] = v >> 8; }

static void heap_init(void)
{
    uint8_t *p;
    uint32_t left;
    hb = heap_base; he = hb + heap_size; he -= (heap_size & 1);
    p = hb; left = he - hb;
    while (left) {                       /* bloques libres de hasta 60000 */
        uint16_t s = left > 60000 ? 60000 : (uint16_t)left;
        if (left - s < 8 && left > s) s = (uint16_t)left - 8;
        hset(p, s); p += s; left -= s;
    }
    rover = hb;
}

static void *zalloc_try(uint16_t n)
{
    uint8_t *p, *start;
    uint8_t wrapped = 0;
    n = (n + 3) & ~1;
    if (n < 4) n = 4;
    p = start = rover;
    for (;;) {
        uint16_t h, sz;
        if (p >= he) { if (wrapped) return 0; p = hb; wrapped = 1; }
        if (wrapped && p >= start) return 0;
        h = hget(p); sz = h & ~1;
        if (!(h & 1)) {
            uint8_t *q = p + sz;
            while (q < he && !(hget(q) & 1) && (uint32_t)sz + hget(q) <= 65534u) {
                if (q == start) start = p;   /* juntamos el bloque donde empezamos */
                sz += hget(q); q = p + sz;
            }
            hset(p, sz);
            if (sz >= n) {
                if (sz - n >= 8) { hset(p + n, sz - n); sz = n; }
                hset(p, sz | 1);
                rover = p + sz;
                return p + 2;
            }
        }
        p += sz;
    }
}
static void *zalloc(uint16_t n)
{
    void *r = zalloc_try(n);
    if (!r) err("out of memory");
    return r;
}
static void zfree(void *v)
{
    uint8_t *p = (uint8_t *)v - 2;
    hset(p, hget(p) & ~1);
}
static uint16_t zsize(void *v) { return (hget((uint8_t *)v - 2) & ~1) - 2; }
static void *zrealloc(void *v, uint16_t n)
{
    void *r;
    if (v && zsize(v) >= n) return v;
    r = zalloc(n);
    if (v) { memcpy(r, v, zsize(v)); zfree(v); }
    return r;
}
static uint16_t zfree_total(void)
{
    uint8_t *p = hb;
    uint32_t t = 0;
    while (p < he) { uint16_t h = hget(p); if (!(h & 1)) t += h; p += h & ~1; }
    return t > 65535 ? 65535 : (uint16_t)t;
}

/* ================================================================ numeros */
typedef struct num {
    uint16_t ref;
    uint16_t len, scl;           /* cifras enteras y decimales */
    uint8_t neg;
    uint8_t d[1];                /* len+scl cifras, la mas significativa primero */
} num;
#define NHDR (offsetof(num, d))
/* las cifras (SDCC 4.2 corta a 8 bits algunas cuentas con el arreglo del struct) */
#define DP(n) ((uint8_t *)(n) + NHDR)

static num *zero, *one, *two;
static uint8_t dv10[100], md10[100];

static num *nalloc(uint16_t len, uint16_t scl)
{
    uint16_t n = len + scl;
    num *r = zalloc(NHDR + (n ? n : 1));
    r->ref = 1; r->len = len; r->scl = scl; r->neg = 0;
    memset(DP(r), 0, n);
    return r;
}
static num *nref(num *n) { n->ref++; return n; }
static void nfree(num *n) { if (n && --n->ref == 0) zfree(n); }

static uint8_t niszero(num *n)
{
    uint16_t i, k = n->len + n->scl;
    for (i = 0; i < k; i++) if (DP(n)[i]) return 0;
    return 1;
}
/* quita los ceros a la izquierda de la parte entera; el cero no tiene signo */
static num *nnorm(num *n)
{
    uint16_t z = 0;
    while (z < n->len && DP(n)[z] == 0) z++;
    if (z) { memmove(DP(n), DP(n) + z, n->len - z + n->scl); n->len -= z; }
    if (n->neg && niszero(n)) n->neg = 0;
    return n;
}
/* copia con otra escala (corta o rellena con ceros) */
static num *nrescale(num *a, uint16_t s)
{
    num *r;
    if (a->scl == s) return nref(a);
    r = nalloc(a->len, s);
    memcpy(DP(r), DP(a), a->len + (s < a->scl ? s : a->scl));
    r->neg = a->neg;
    return nnorm(r);
}
static num *nfromu(uint32_t v)
{
    uint8_t t[10], k = 0;
    num *r;
    do { t[k++] = v % 10; v /= 10; } while (v);
    if (k == 1 && t[0] == 0) return nalloc(0, 0);
    r = nalloc(k, 0);
    { uint8_t i; for (i = 0; i < k; i++) DP(r)[i] = t[k - 1 - i]; }
    return r;
}
static num *nfromi(int32_t v)
{
    num *r = nfromu(v < 0 ? -v : v);
    if (v < 0) r->neg = 1;
    return r;
}
/* parte entera como entero (se satura en mas o menos 2^31) */
static int32_t ntoi(num *n)
{
    uint32_t v = 0;
    uint16_t i;
    for (i = 0; i < n->len; i++) {
        if (v > 214748363u) { v = 2147483647u; break; }
        v = v * 10 + DP(n)[i];
    }
    return n->neg ? -(int32_t)v : (int32_t)v;
}

/* |a| comparado con |b|: -1, 0, 1 */
static int8_t cmpmag(num *a, num *b)
{
    uint16_t i, s, sa, sb;
    if (a->len != b->len) return a->len > b->len ? 1 : -1;
    for (i = 0; i < a->len; i++)
        if (DP(a)[i] != DP(b)[i]) return DP(a)[i] > DP(b)[i] ? 1 : -1;
    sa = a->scl; sb = b->scl; s = sa > sb ? sa : sb;
    for (i = 0; i < s; i++) {
        uint8_t x = i < sa ? DP(a)[a->len + i] : 0, y = i < sb ? DP(b)[b->len + i] : 0;
        if (x != y) return x > y ? 1 : -1;
    }
    return 0;
}
static int8_t ncmp(num *a, num *b)
{
    int8_t c;
    if (a->neg != b->neg) {
        if (niszero(a) && niszero(b)) return 0;
        return a->neg ? -1 : 1;
    }
    c = cmpmag(a, b);
    return a->neg ? -c : c;
}

static uint16_t umax(uint16_t a, uint16_t b) { return a > b ? a : b; }
static uint16_t umin(uint16_t a, uint16_t b) { return a < b ? a : b; }

/* |a| + |b| o |a| - |b| (con |a| >= |b|), escala la mayor */
static num *addsub(num *a, num *b, uint8_t sub)
{
    uint16_t rs = umax(a->scl, b->scl);
    uint16_t rl = umax(a->len, b->len) + 1;
    num *r = nalloc(rl, rs);
    uint8_t *rp = DP(r) + rl + rs;              /* despues de la ultima cifra */
    const uint8_t *ap = DP(a) + a->len + a->scl, *bp = DP(b) + b->len + b->scl;
    uint16_t k, nc;
    uint8_t c = 0;
    /* los decimales que solo tiene uno */
    if (a->scl > b->scl) {
        k = a->scl - b->scl;
        ap -= k; rp -= k; memcpy(rp, ap, k);
    } else if (b->scl > a->scl) {
        k = b->scl - a->scl;
        if (!sub) { bp -= k; rp -= k; memcpy(rp, bp, k); }
        else while (k--) {                     /* 0 - b */
            uint8_t y = *--bp + c;
            if (y) { *--rp = 10 - y; c = 1; } else { *--rp = 0; c = 0; }
        }
    }
    /* las cifras de los dos */
    nc = umin(a->len, b->len) + umin(a->scl, b->scl);
    if (!sub) {
        while (nc--) {
            uint8_t x = *--ap + *--bp + c;
            if (x >= 10) { x -= 10; c = 1; } else c = 0;
            *--rp = x;
        }
    } else {
        while (nc--) {
            uint8_t x = *--ap, y = *--bp + c;
            if (x < y) { x += 10; c = 1; } else c = 0;
            *--rp = x - y;
        }
    }
    /* las enteras que solo tiene uno */
    if (a->len > b->len) { k = a->len - b->len; }
    else { k = b->len - a->len; ap = bp; }     /* (al restar, |a| >= |b|: no pasa) */
    while (k--) {
        uint8_t x = *--ap;
        if (!sub) { x += c; if (x >= 10) { x -= 10; c = 1; } else c = 0; }
        else { if (x < c) { x = x + 10 - c; c = 1; } else { x -= c; c = 0; } }
        *--rp = x;
    }
    if (c) *--rp = 1;                          /* (solo al sumar) */
    return r;
}
static num *nadd(num *a, num *b, uint8_t negb)
{
    num *r;
    uint8_t bn = b->neg ^ negb;
    if (a->neg == bn) { r = addsub(a, b, 0); r->neg = a->neg; }
    else if (cmpmag(a, b) >= 0) { r = addsub(a, b, 1); r->neg = a->neg; }
    else { r = addsub(b, a, 1); r->neg = bn; }
    return nnorm(r);
}


/* producto con escala min(sa+sb, max(sc, sa, sb)).
 * Por columnas: cada posicion suma productos de una cifra (de una tabla) en 16
 * bits, sin acarreo; los acarreos se pasan al final (o cada 700 filas). */
static void carry16(uint16_t *acc, uint16_t n)
{
    uint16_t c = 0;
    while (n--) {
        uint16_t v = acc[n] + c;
        c = v / 10;
        acc[n] = v - c * 10;
    }
}
/* los lazos de nmul y ldiv_: en asm (bcz.s) en la Z80, en C en Linux */
static uint8_t zpgbuf[512];
uint8_t zpage;                   /* la pagina de las tablas de bcz.s (byte alto) */
#ifdef __SDCC
void mulrow(uint16_t *rp, const uint8_t *bp, uint16_t ai, uint16_t cnt);
uint8_t mulsub(uint8_t *wp, const uint8_t *vp, uint16_t nv, uint16_t q);
#else
/* cnt veces: *rp += ai * *bp, hacia la izquierda */
static void mulrow(uint16_t *rp, const uint8_t *bp, uint16_t ai, uint16_t cnt)
{
    while (cnt--) *rp-- += ai * *bp--;
}
/* w[1..nv] -= q * v[0..nv-1] con prestamo (wp = &w[nv], vp = &v[nv-1]); el prestamo que sale */
static uint8_t mulsub(uint8_t *wp, const uint8_t *vp, uint16_t nv, uint16_t q)
{
    uint8_t b = 0;
    while (nv--) {
        int8_t d = q * *vp-- + b - *wp;
        if (d <= 0) { *wp = -d; b = 0; } else { b = (d + 9) / 10; *wp = b * 10 - d; }
        wp--;
    }
    return b;
}
#endif
static void ztab_init(void)
{
    uint8_t *pg = (uint8_t *)(((uintptr_t)zpgbuf + 255) & ~(uintptr_t)255);
    uint8_t i;
    zpage = (uint8_t)((uintptr_t)pg >> 8);
    for (i = 0; i < 100; i++) {               /* d de -9 a 90 */
        int8_t d = i - 9;
        uint8_t nw, br;
        if (d <= 0) { nw = -d; br = 0; } else { br = (d + 9) / 10; nw = br * 10 - d; }
        pg[10 + i] = nw; pg[110 + i] = br;
    }
}
static num *nmul(num *a, num *b, uint16_t sc)
{
    uint16_t na = a->len + a->scl, nb = b->len + b->scl;
    uint16_t full = a->scl + b->scl;
    uint16_t ps = umin(full, umax(sc, umax(a->scl, b->scl)));
    uint16_t za = 0, zb = 0, i, n = na + nb, rows = 0;
    num *r = nalloc(a->len + b->len, full);
    while (za < na && DP(a)[za] == 0) za++;
    while (zb < nb && DP(b)[zb] == 0) zb++;
    if (za < na && zb < nb) {
        uint16_t *acc = zalloc(n * 2);
        uint16_t cnt = nb - zb;
        memset(acc, 0, n * 2);
        for (i = na; i-- > za;) {
            uint8_t ai = DP(a)[i];
            if (!ai) continue;
            /* la cifra de i*j esta en i+j+1 */
            mulrow(acc + i + nb, DP(b) + nb - 1, ai, cnt);
            if (++rows == 700) { carry16(acc, n); rows = 0; }
        }
        carry16(acc, n);
        for (i = 0; i < n; i++) DP(r)[i] = acc[i];
        zfree(acc);
    }
    r->neg = a->neg ^ b->neg;
    if (ps < full) r->scl = ps;                /* cortar: las cifras sobrantes quedan detras */
    return nnorm(r);
}

/* division entera de cifras: u (nu cifras) / v (nv cifras, sin ceros a la
 * izquierda, nv >= 1); q recibe nu-nv+1 cifras. u y v se destruyen.
 * u tiene que tener un byte libre antes (u[-1]) para la cifra de arriba. */
static void ldiv_(uint8_t *u, uint16_t nu, uint8_t *v, uint16_t nv, uint8_t *q)
{
    uint16_t j, i, nq = nu - nv + 1, den;
    uint8_t f = 10 / (v[0] + 1);
    uint8_t v0;
    int8_t *w;
    /* normalizar: que la primera cifra del divisor sea >= 5 (q no cambia) */
    u[-1] = 0;
    if (f > 1) {
        uint8_t c = 0;
        for (i = nu; i-- > 0;) { uint8_t t = u[i] * f + c; u[i] = md10[t]; c = dv10[t]; }
        u[-1] = c;
        c = 0;
        for (i = nv; i-- > 0;) { uint8_t t = v[i] * f + c; v[i] = md10[t]; c = dv10[t]; }
    }
    v0 = v[0];
    den = v0 * 10 + (nv > 1 ? v[1] : 0);
    u--;                                       /* u[0]: la cifra extra de arriba */
    for (j = 0; j < nq; j++) {
        /* la ventana es u[j .. j+nv] */
        uint8_t qh;
        if (nv == 1) qh = (u[j] * 10 + u[j + 1]) / v0;
        else qh = (u[j] * 100 + u[j + 1] * 10 + u[j + 2]) / den;
        if (qh > 9) qh = 9;
        w = (int8_t *)u + j;
        if (qh) {
            w[0] -= mulsub((uint8_t *)w + nv, v + nv - 1, nv, qh);
            while (w[0] < 0) {                 /* se paso: devolver el divisor */
                uint8_t c = 0;
                qh--;
                for (i = nv; i > 0; i--) {
                    uint8_t t = w[i] + v[i - 1] + c;
                    if (t >= 10) { t -= 10; c = 1; } else c = 0;
                    w[i] = t;
                }
                w[0] += c;
            }
        }
        for (;;) {                             /* se quedo corto por uno? */
            uint8_t ge = 1;
            if (w[0] == 0) {
                for (i = 0; i < nv; i++)
                    if ((uint8_t)w[i + 1] != v[i]) { ge = (uint8_t)w[i + 1] > v[i]; break; }
            }
            if (!ge) break;
            {
                uint8_t c = 0;
                for (i = nv; i > 0; i--) {
                    int8_t t = w[i] - v[i - 1] - c;
                    if (t < 0) { t += 10; c = 1; } else c = 0;
                    w[i] = t;
                }
                w[0] -= c;
            }
            qh++;
        }
        q[j] = qh;
    }
}

/* a / b con sc decimales (corta) */
static num *ndiv(num *a, num *b, uint16_t sc)
{
    uint16_t na = a->len + a->scl, nb = b->len + b->scl, zb = 0, za = 0;
    int32_t sh = (int32_t)sc + b->scl - a->scl;
    uint16_t nu, nv, nq;
    uint8_t *u, *v, *q;
    num *r;
    if (niszero(b)) err("divide by zero");
    while (zb < nb && DP(b)[zb] == 0) zb++;
    nv = nb - zb;
    while (za < na && DP(a)[za] == 0) za++;
    /* el dividendo: las cifras de a sin ceros a la izquierda, corrido sh */
    if (sh >= 0) nu = na - za + (uint16_t)sh;
    else nu = (na - za > (uint16_t)-sh) ? na - za - (uint16_t)-sh : 0;
    if (nu < nv) {                              /* da cero */
        r = nalloc(0, sc);
        return r;
    }
    u = zalloc(nu + 2);
    v = zalloc(nv);
    nq = nu - nv + 1;
    q = zalloc(nq);
    memset(u, 0, nu + 2);
    memcpy(u + 1, DP(a) + za, umin(nu, na - za));
    memcpy(v, DP(b) + zb, nv);
    if (nv <= 3) {
        /* divisor de hasta 3 cifras: division corta */
        uint16_t d = 0, rem = 0, k;
        for (k = 0; k < nv; k++) d = d * 10 + v[k];
        for (k = 0; k < nu; k++) {
            uint8_t qd = 0;
            rem = rem * 10 + u[1 + k];
            while (rem >= d) { rem -= d; qd++; }
            if (k + 1 >= nv) q[k + 1 - nv] = qd;
        }
    } else ldiv_(u + 1, nu, v, nv, q);
    /* q tiene sc decimales */
    if (nq > sc) {
        r = nalloc(nq - sc, sc);
        memcpy(DP(r), q, nq);
    } else {
        r = nalloc(0, sc);
        memcpy(DP(r) + (sc - nq), q, nq);
    }
    zfree(u); zfree(v); zfree(q);
    r->neg = a->neg ^ b->neg;
    return nnorm(r);
}

/* a % b = a - (a/b)*b, con a/b a la escala sc; escala max(sc+sb, sa) */
static num *nmod(num *a, num *b, uint16_t sc)
{
    num *q, *p, *r;
    uint16_t rs = umax(sc + b->scl, a->scl);
    q = ndiv(a, b, sc);
    p = nmul(q, b, rs);
    r = nadd(a, p, 1);
    nfree(q); nfree(p);
    if (r->scl != rs) { p = nrescale(r, rs); nfree(r); r = p; }
    return r;
}

/* a ^ e (e entero), como GNU bc, pero sin pasar de las decimales que hacen
 * falta: GNU lleva las intermedias con todas las decimales (1.0001^1000 son
 * 8000), y aqui no caben. Con exponente positivo, la escala intermedia se
 * limita a rscale + las cifras enteras que puede tener el resultado + 12.
 * lg[n-10] = 1000 * log10((n+1)/10), por arriba, para las dos primeras cifras */
static const uint16_t lg[90] = { 42, 80, 114, 147, 177, 205, 231, 256, 279, 302, 323, 343, 362, 381, 398, 415, 432, 448, 463, 478, 492, 506, 519, 532, 545, 557, 569, 580, 592, 603, 613, 624, 634, 644, 654, 663, 673, 682, 691, 699, 708, 717, 725, 733, 741, 749, 756, 764, 771, 779, 786, 793, 800, 807, 813, 820, 827, 833, 839, 846, 852, 858, 864, 870, 876, 881, 887, 893, 898, 904, 909, 914, 920, 925, 930, 935, 940, 945, 950, 955, 960, 964, 969, 974, 978, 983, 987, 992, 996, 1000 };
static num *npow(num *a, num *ex, uint16_t sc)
{
    int32_t e = ntoi(ex);
    uint8_t neg = 0;
    uint16_t rscale, pws, cs, cap = MAXSCALE;
    num *pw, *t, *x;
    if (e == 0) return nref(one);
    if (e < 0) { neg = 1; e = -e; rscale = sc; }
    else {
        uint32_t m = (uint32_t)a->scl * e;
        rscale = umin(m > 65535 ? 65535 : (uint16_t)m, umax(sc, a->scl));
        if (a->len == 1 && DP(a)[0] == 1) {
            /* 1.000ddd: log10(a) < 0.4343 * (a - 1) */
            uint16_t p = 0;
            uint32_t g, q = 4343;
            while (p < a->scl && p < 9 && DP(a)[1 + p] == 0) p++;
            g = (uint32_t)(p < a->scl && p < 9 ? DP(a)[1 + p] + 1 : 1) * e;
            for (p++; p; p--) { if (q >= 10) q /= 10; else g /= 10; }
            g = g * q / 1000 + 12 + rscale;    /* (q*10^-4 = 0.4343 * 10^-p, en partes) */
            if (g < cap) cap = g;
        } else if (a->len) {
            uint8_t n2 = DP(a)[0] * 10 + (a->len + a->scl > 1 ? DP(a)[1] : 0);
            uint32_t g = ((uint32_t)(a->len - 1) * 1000 + lg[n2 - 10]) * e / 1000 + 12 + rscale;
            if (g < cap) cap = g;
        } else if (rscale + 12 < cap) cap = rscale + 12;
    }
    pw = nref(a); pws = a->scl;
    while (!(e & 1)) {
        pws = umin(pws * 2 > MAXSCALE ? MAXSCALE : pws * 2, umax(cap, a->scl));
        x = nmul(pw, pw, pws); nfree(pw); pw = x;
        e >>= 1;
    }
    t = nref(pw); cs = pws;
    e >>= 1;
    while (e > 0) {
        pws = umin(pws * 2 > MAXSCALE ? MAXSCALE : pws * 2, umax(cap, a->scl));
        x = nmul(pw, pw, pws); nfree(pw); pw = x;
        if (e & 1) {
            cs = umin(cs + pws > MAXSCALE ? MAXSCALE : cs + pws, umax(cap, a->scl));
            x = nmul(t, pw, cs); nfree(t); t = x;
        }
        e >>= 1;
    }
    nfree(pw);
    if (neg) { x = ndiv(one, t, rscale); nfree(t); return x; }
    if (t->scl > rscale) { x = nrescale(t, rscale); nfree(t); return x; }
    return t;
}

/* raiz cuadrada, escala max(sc, sa): la parte entera de sqrt(a * 10^2s) */
static num *nsqrt(num *a, uint16_t sc)
{
    uint16_t rs = umax(sc, a->scl), nd, k;
    num *n, *x, *y, *t;
    if (a->neg && !niszero(a)) err("square root of a negative number");
    if (niszero(a)) return nalloc(0, rs);
    if (ncmp(a, one) == 0) return nref(one);   /* como GNU bc */
    /* n = a con 2*rs decimales, como entero */
    t = nrescale(a, rs * 2);
    n = nalloc(t->len + t->scl, 0);
    memcpy(DP(n), DP(t), t->len + t->scl);
    nfree(t); nnorm(n);
    /* arranque: la raiz de las primeras cifras (de 7 a 8, con el resto par)
       mas uno, por 10^(resto/2): un poco mayor que la raiz */
    nd = n->len;
    {
        uint8_t kk = nd <= 8 ? nd : ((nd & 1) ? 7 : 8), i;
        uint32_t lead = 0, r0 = 0, bit;
        for (i = 0; i < kk; i++) lead = lead * 10 + DP(n)[i];
        for (bit = 1UL << 14; bit; bit >>= 1) if ((r0 + bit) * (r0 + bit) <= lead) r0 += bit;
        r0++;
        k = (nd - kk) / 2;
        t = nfromu(r0);
        x = nalloc(t->len + k, 0);
        memcpy(DP(x), DP(t), t->len);
        nfree(t);
    }
    for (;;) {
        t = ndiv(n, x, 0);
        y = nadd(x, t, 0); nfree(t);
        t = ndiv(y, two, 0); nfree(y);   /* (x + n/x) / 2 */
        if (cmpmag(t, x) >= 0) { nfree(t); break; }
        nfree(x); x = t;
    }
    nfree(n);
    /* x es la raiz entera; ponerle rs decimales */
    if (x->len > rs) { t = nalloc(x->len - rs, rs); memcpy(DP(t), DP(x), x->len); }
    else { t = nalloc(0, rs); memcpy(DP(t) + rs - x->len, DP(x), x->len); }
    nfree(x);
    return nnorm(t);
}

/* ================================================================ salida */
static uint8_t col;
static void outc(char c)
{
    out_c(c);
    if (c == '\n') col = 0; else col++;
}
static void outs(const char *s) { while (*s) outc(*s++); }
static void ndig(char c)                 /* una cifra de un numero: corta la linea */
{
    if (col >= LINEW) { outc('\\'); outc('\n'); }
    outc(c);
}
static void outu(uint32_t v)
{
    char b[11], *p = b + 10;
    *p = 0;
    do { *--p = '0' + v % 10; v /= 10; } while (v);
    outs(p);
}

static uint16_t obase = 10, ibase = 10, scale = 0;

/* "cifra" de una base mayor que 16: " 07" con el ancho de obase-1 */
static void bigdig(uint16_t d, uint8_t first)
{
    uint16_t w = 1, m = obase - 1;
    uint8_t k;
    char b[6];
    while (m >= 10) { m /= 10; w++; }
    if (first) ndig(' ');
    for (k = w; k > 0; k--) { b[k - 1] = '0' + d % 10; d /= 10; }
    for (k = 0; k < w; k++) ndig(b[k]);
}
static void odig(uint16_t d, uint8_t first)
{
    if (obase <= 16) ndig(d < 10 ? '0' + d : 'A' + d - 10);
    else bigdig(d, first);
}

/* n entre 0 y obase-1 */
static uint16_t nsmall(num *n)
{
    uint16_t v = 0, i;
    for (i = 0; i < n->len; i++) v = v * 10 + DP(n)[i];
    return v;
}

static void nprint(num *n)
{
    uint16_t i;
    if (niszero(n)) { ndig('0'); return; }
    if (n->neg) ndig('-');
    if (obase == 10) {
        for (i = 0; i < n->len; i++) ndig('0' + DP(n)[i]);
        if (n->scl) {
            ndig('.');
            for (i = 0; i < n->scl; i++) ndig('0' + DP(n)[n->len + i]);
        }
        return;
    }
    {
        num *b = nfromu(obase), *ip, *fp, *t, *q;
        uint16_t *st, nst = 0, cap;
        /* parte entera: restos de dividir por obase */
        ip = nrescale(n, 0); ip->neg = 0;
        cap = ip->len + 2;
        st = zalloc(cap * 2);
        while (!niszero(ip)) {
            q = ndiv(ip, b, 0);
            t = nmul(q, b, 0);
            fp = nadd(ip, t, 1);
            nfree(t);
            if (nst == cap) { cap += 8; st = zrealloc(st, cap * 2); }
            st[nst++] = nsmall(fp);
            nfree(fp); nfree(ip); ip = q;
        }
        nfree(ip);
        while (nst) odig(st[--nst], 1);
        zfree(st);
        /* decimales: multiplicar por obase mientras la precision no pase la escala */
        if (n->scl) {
            num *tn = nref(one);
            fp = nalloc(0, n->scl);
            memcpy(DP(fp), DP(n) + n->len, n->scl);
            ndig('.');
            { uint8_t sp = 0;
            while (tn->len <= n->scl) {
                uint16_t dg;
                t = nmul(fp, b, n->scl); nfree(fp);
                dg = nsmall(t);
                ip = nrescale(t, 0);
                fp = nadd(t, ip, 1);
                nfree(t); nfree(ip);
                odig(dg, sp); sp = 1;
                t = nmul(tn, b, 0); nfree(tn); tn = t;
            } }
            nfree(tn); nfree(fp);
        }
        nfree(b);
    }
}

/* texto a numero, en la base ib */
static num *str2num(const char *s, uint16_t ib)
{
    const char *p = s, *dot;
    uint16_t ni = 0, nf = 0, i;
    num *r;
    while (*p && *p != '.') { p++; ni++; }
    dot = p;
    if (*p == '.') { p++; while (*p) { p++; nf++; } }
    uint8_t mx;
    if (ni == 1 && nf == 0) ib = 16, mx = 15;  /* una sola cifra: su valor, sin importar ibase */
    else mx = ib - 1;                          /* las demas: no mas que ibase-1 */
    if (ib == 10) {
        r = nalloc(ni, nf);
        for (i = 0; i < ni; i++) DP(r)[i] = s[i] - '0' > 9 ? 9 : s[i] - '0';
        for (i = 0; i < nf; i++) { char c = dot[1 + i]; DP(r)[ni + i] = c - '0' > 9 ? 9 : c - '0'; }
        return nnorm(r);
    }
    {
        num *b = nfromu(ib), *t, *u;
        r = nalloc(0, 0);
        for (i = 0; i < ni; i++) {
            uint8_t c = s[i], dgt = c <= '9' ? c - '0' : c - 'A' + 10;
            if (dgt > mx) dgt = mx;
            t = nmul(r, b, 0); nfree(r);
            u = nfromu(dgt); r = nadd(t, u, 0); nfree(t); nfree(u);
        }
        if (nf) {                              /* decimales: de derecha a izquierda */
            num *f = nalloc(0, 0);
            for (i = nf; i-- > 0;) {
                uint8_t c = dot[1 + i], dgt = c <= '9' ? c - '0' : c - 'A' + 10;
                if (dgt > mx) dgt = mx;
                u = nfromu(dgt); t = nadd(f, u, 0); nfree(f); nfree(u);
                f = ndiv(t, b, nf); nfree(t);
            }
            t = nadd(r, f, 0); nfree(r); nfree(f); r = t;
        }
        nfree(b);
        return r;
    }
}

