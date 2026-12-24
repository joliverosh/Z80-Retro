/* zcovb.c - parte de ZCALC que se carga de ZCALC.OVL: las funciones que reciben rangos,
   @STD @STDS @SUMPRODUCT @SUMIF @COUNTIF @AVGIF @XLOOKUP @VLOOKUP @HLOOKUP @INDEX.
   Se carga en medio de un recalculo (rfgo), asi que ninguna otra parte puede llamar a
   recalc(). fgen (zcalc_a.s) ya calculo las celdas de los rangos: aqui solo se leen.
   (C) OLIVEROS 2026 */
/* mk: --max-allocs-per-node 200000 */
#include "zcalc.h"

#define V_RNG 4
typedef struct { uint8_t t, c1, r1, c2, r2, x; } rng;    /* un val con un rango */
typedef struct { uint8_t t; const char *s; uint8_t n, x[2]; } str;   /* o con un texto */
typedef union { val v; rng r; str s; } arg;
enum { F_STD = 65, F_STDS, F_SUMPROD, F_SUMIF, F_COUNTIF, F_AVGIF, F_XLOOK, F_VLOOK, F_INDEX, F_HLOOK };

#define EQ 1
#define LT 2
#define GT 4
static uint8_t cop, full;        /* la comparacion; la celda leida tiene algo */
static arg key, cur;             /* lo que se busca; la celda leida */
static arg P[3];                 /* argumentos que se usan mucho */
#define A P[0]
#define B P[1]
#define D P[2]
static uint8_t c, r, h, w;       /* por donde va en A (desde 0), y su alto y ancho - 1 */
static char kb[40];

static void get(uint8_t c, uint8_t r) { full = cget(&cur.v, c, r); }
static void getA(void) { get(A.r.c1 + c, A.r.r1 + r); }
static void getB(void) { get(B.r.c1 + c, B.r.r1 + r); }
static void sizeA(void) { c = r = 0; w = A.r.c2 - A.r.c1; h = A.r.r2 - A.r.r1; }
static uint8_t next(void)        /* la celda que sigue en A; 0 si no hay mas */
{
    if (c != w) { c++; return 1; }
    c = 0;
    if (r != h) { r++; return 1; }
    return 0;
}
/* 0 si B no es un rango del tamano de A */
static uint8_t sameB(void)
{
    return B.r.t == V_RNG && (uint8_t)(B.r.c2 - B.r.c1) == w && (uint8_t)(B.r.r2 - B.r.r1) == h;
}
/* el criterio: un valor, o un texto con = <> < > <= >= adelante */
static void setcrit(void)
{
    static const char *p;
    static uint8_t n, neg;
    if (key.v.t != V_STR) return;
    n = key.s.n;
    if (n > sizeof kb - 1) n = sizeof kb - 1;
    memcpy(kb, key.s.s, n); kb[n] = 0;
    p = kb; n = 0;
    if (*p == '<') { n = LT; p++; }
    if (*p == '>') { n |= GT; p++; }
    if (*p == '=') { n |= EQ; p++; }
    if (n) cop = n;
    key.s.s = p; key.s.n = strlen(p);
    neg = *p == '-';
    if (neg) p++;
    if (*p && !*pnum(p, &cur.v.n)) {     /* un numero */
        if (neg) cur.v.n.m = -cur.v.n.m;
        key = cur; key.v.t = V_NUM;
    }
}
static uint8_t up(uint8_t c) { return c >= 'a' && c <= 'z' ? c - 32 : c; }
/* el texto de cur es como el de key? sin mirar mayusculas; * es cualquier texto y ? una letra */
static uint8_t like(void)
{
    static const char *p, *s, *sp, *ss;
    static uint8_t np, ns, mp, ms;
    p = key.s.s; np = key.s.n;
    s = cur.s.s; ns = cur.s.n;
    sp = 0;
    for (;;) {
        if (np && *p == '*') { sp = ++p; mp = --np; ss = s; ms = ns; }
        else if (ns && np && (*p == '?' || up(*p) == up(*s))) { p++; np--; s++; ns--; }
        else if (!ns && !np) return 1;
        else if (sp && ms) { s = ++ss; ns = --ms; p = sp; np = mp; }    /* el * toma una letra mas */
        else return 0;
    }
}
/* cur cumple? */
static uint8_t test(void)
{
    static int8_t d;
    static uint8_t e;
    e = 0;                                         /* 0: no se pueden comparar */
    if (key.v.t == V_STR) {
        if (full ? cur.v.t == V_STR && like() : !key.s.n) e = EQ;
    } else if (full && !cur.v.t && !key.v.t) {
        d = ncmp(&cur.v.n, &key.v.n);
        e = d ? d < 0 ? LT : GT : EQ;
    }
    return e ? cop & e : cop == (LT | GT);
}

void ovl_entry(uint8_t id)
{
    static val *a;
    static num sum, x;
    static int16_t cnt, k;
    static uint8_t n, i, j, pass;
    static arg *q;
    a = rfa; n = rfn;
    nerr = 0; cnt = 0; pass = 0;
    rfv->t = V_ERR;
    nset(&sum, 0);
    memcpy(P, a, sizeof P);
    if (id <= F_STDS) {
        for (;;) {                                 /* el promedio; despues los desvios */
            for (q = (arg *)a, i = n; i; i--, q++) {
                A = *q;
                sizeA();
                if (A.r.t != V_RNG) w = h = 0;
                do {
                    if (A.r.t == V_RNG) getA(); else { cur = A; full = 1; }
                    if (full && cur.v.t != V_STR) {
                        if (cur.v.t) goto bad;
                        if (pass) { nsub(&cur.v.n, &cur.v.n, &x); nmul(&cur.v.n, &cur.v.n, &cur.v.n); }
                        else cnt++;
                        nadd(&sum, &sum, &cur.v.n);
                    }
                } while (next());
            }
            if (pass && id == F_STDS) cnt--;
            if (cnt <= 0) return;
            nset(&x, cnt);
            ndiv(&x, &sum, &x);
            if (pass++) break;
            nset(&sum, 0);
        }
        nsqrt(&sum, &x);
        goto done;
    }
    for (q = (arg *)a, i = n; i; i--, q++) {
        cur = *q;
        if ((cur.v.t == V_ERR || cur.v.t == V_NA) && (id != F_XLOOK || i != 1 || n != 4)) goto bad;
    }
    cop = EQ;
    if (id >= F_XLOOK && id != F_INDEX) { key = A; A = B; B = D; }
    else { key = B; if (n == 3) B = D; else B = A; }
    if (A.r.t != V_RNG || key.r.t == V_RNG) if (id != F_SUMPROD || A.r.t != V_RNG) return;
    sizeA();
    if (id >= F_VLOOK) {
        if (id == F_INDEX) {                       /* @INDEX(rango, fila[, columna]) */
            if (key.v.t || (n == 3 && B.v.t)) return;
            k = ntoi(&key.v.n) - 1; cnt = 0;
            if (n == 3) cnt = ntoi(&B.v.n) - 1;
            else if (!h) { cnt = k; k = 0; }
        } else {                                   /* @VLOOKUP(x, rango, columna[, 0 = exacta]) */
            if (B.v.t) return;
            cnt = ntoi(&B.v.n) - 1;
            pass = key.v.t || (n == 4 && !a[3].n.m);
            k = -1;
            for (j = 0; ; j++) {
                if (id == F_VLOOK) r = j; else c = j;
                getA();
                if (pass) { if (test()) { k = j; break; } }
                else if (full && !cur.v.t) { if (ncmp(&cur.v.n, &key.v.n) > 0) break; k = j; }
                if (j == (id == F_VLOOK ? h : w)) break;
            }
            if (k < 0) { rfv->t = V_NA; return; }
            if (id == F_HLOOK) { i = k; k = cnt; cnt = i; }
        }
        if (k < 0 || k > h || cnt < 0 || cnt > w) return;
        c = cnt; r = k;
        getA();
        *rfv = cur.v;
        return;
    }
    if (id == F_SUMPROD) {
        for (i = 1; i < n; i++) { B = ((arg *)a)[i]; if (!sameB()) return; }
    } else {
        if (id != F_XLOOK) setcrit();
        if (!sameB()) return;
    }
    do {
        if (id == F_SUMPROD) {
            nset(&x, 1);
            for (i = 0; i < n; i++) {
                B = ((arg *)a)[i];
                getB();
                if (cur.v.t == V_STR) nset(&cur.v.n, 0);
                else if (cur.v.t) goto bad;
                nmul(&x, &x, &cur.v.n);
            }
            nadd(&sum, &sum, &x);
            continue;
        }
        getA();
        if (!test()) continue;
        cnt++;
        if (id == F_COUNTIF) continue;
        getB();
        if (id == F_XLOOK) { *rfv = cur.v; return; }
        if (full && cur.v.t != V_STR) {
            if (cur.v.t) goto bad;
            nadd(&sum, &sum, &cur.v.n);
        } else cnt--;
    } while (next());
    if (id == F_XLOOK) {
        rfv->t = V_NA;
        if (n == 4 && a[3].t != V_RNG) *rfv = a[3];
        return;
    }
    if (id == F_COUNTIF) nset(&sum, cnt);
    if (id == F_AVGIF) { if (!cnt) return; nset(&x, cnt); ndiv(&sum, &sum, &x); }
done:
    if (nerr) return;
    rfv->n = sum;
    rfv->t = V_NUM;
    return;
bad:
    rfv->t = cur.v.t;
}
