/* DIFF - las lineas que cambian entre dos archivos
   DIFF [-U [n]] [-Q] archivo1 archivo2
   Sin opciones, como diff: 3c3, 5a6,7, 8,9d7 con "< " las del 1 y "> " las del 2.
   -U: formato unificado con n lineas de contexto (3). -Q: solo dice si son distintos.
   Los dos archivos tienen que caber en memoria. Busca la diferencia minima
   (algoritmo de Myers, en espacio lineal).    (C) OLIVEROS 2026 */
#include "u.h"
typedef struct { char **l; uint16_t *h; uint8_t *m; int16_t n; } FIL;
static FIL A, B;
static int16_t *v1, *v2;

static uint16_t hash(const char *s) { uint16_t h = 0; while (*s) h = (h << 5) + (h >> 11) + (uint8_t)*s++; return h; }

/* lee el archivo entero: primero cuenta las lineas, despues las guarda */
static uint8_t load(const char *name, FIL *f)
{
    UIN *in = in_open(name, 0);
    int16_t c, n = 0;
    uint8_t any = 0;
    if (!in) return 1;
    while ((c = in_getc(in)) >= 0) { any = 1; if (c == '\n') { n++; any = 0; } }
    if (any) n++;
    in_close(in);
    if (!(in = in_open(name, 0))) return 1;
    f->l = u_alloc(n * sizeof(char *) + 2);
    f->h = u_alloc(n * 2 + 2);
    f->m = u_alloc(n + 1);
    if (!f->l || !f->h || !f->m) goto nomem;
    f->n = 0;
    for (;;) {
        char *s, *p;
        c = in_getc(in);
        if (c < 0 || f->n == n) break;
        s = p = (char *)u_alloc(0);
        for (;;) {
            if (c < 0 || c == '\n') break;
            if (!u_alloc(1)) goto nomem;
            *p++ = c;
            c = in_getc(in);
        }
        if (!u_alloc(1)) goto nomem;
        *p = 0;
        f->h[f->n] = hash(s); f->m[f->n] = 0;
        f->l[f->n++] = s;
        if (c < 0) break;
    }
    in_close(in);
    return 0;
nomem:
    pstr("DIFF: the files do not fit in memory\n");
    return 1;
}
#define EQ(i, j) (A.h[i] == B.h[j] && !strcmp(A.l[i], B.l[j]))

static void cmp(int16_t a0, int16_t a1, int16_t b0, int16_t b1);
/* el camino del medio (como bisect de diff-match-patch), en a0..a1 y b0..b1 */
static void bisect(int16_t a0, int16_t a1, int16_t b0, int16_t b1)
{
    int16_t n1 = a1 - a0, n2 = b1 - b0;
    int16_t maxd = (n1 + n2 + 1) / 2, vo = maxd, vl = 2 * maxd;
    int16_t delta = n1 - n2, d, k1, k2, i;
    int16_t k1s = 0, k1e = 0, k2s = 0, k2e = 0;
    uint8_t front = delta & 1;
    for (i = 0; i < vl; i++) v1[i] = v2[i] = -1;
    v1[vo + 1] = 0; v2[vo + 1] = 0;
    for (d = 0; d < maxd; d++) {
        for (k1 = -d + k1s; k1 <= d - k1e; k1 += 2) {
            int16_t ko = vo + k1, x1, y1;
            if (k1 == -d || (k1 != d && v1[ko - 1] < v1[ko + 1])) x1 = v1[ko + 1];
            else x1 = v1[ko - 1] + 1;
            y1 = x1 - k1;
            while (x1 < n1 && y1 < n2 && EQ(a0 + x1, b0 + y1)) { x1++; y1++; }
            v1[ko] = x1;
            if (x1 > n1) k1e += 2;
            else if (y1 > n2) k1s += 2;
            else if (front) {
                int16_t k2o = vo + delta - k1;
                if (k2o >= 0 && k2o < vl && v2[k2o] != -1 && x1 >= n1 - v2[k2o]) {
                    cmp(a0, a0 + x1, b0, b0 + y1); cmp(a0 + x1, a1, b0 + y1, b1); return;
                }
            }
        }
        for (k2 = -d + k2s; k2 <= d - k2e; k2 += 2) {
            int16_t ko = vo + k2, x2, y2;
            if (k2 == -d || (k2 != d && v2[ko - 1] < v2[ko + 1])) x2 = v2[ko + 1];
            else x2 = v2[ko - 1] + 1;
            y2 = x2 - k2;
            while (x2 < n1 && y2 < n2 && EQ(a1 - x2 - 1, b1 - y2 - 1)) { x2++; y2++; }
            v2[ko] = x2;
            if (x2 > n1) k2e += 2;
            else if (y2 > n2) k2s += 2;
            else if (!front) {
                int16_t k1o = vo + delta - k2;
                if (k1o >= 0 && k1o < vl && v1[k1o] != -1) {
                    int16_t x1 = v1[k1o], y1 = vo + x1 - k1o;
                    if (x1 >= n1 - x2) { cmp(a0, a0 + x1, b0, b0 + y1); cmp(a0 + x1, a1, b0 + y1, b1); return; }
                }
            }
        }
        if (brk()) u_exit();
    }
    for (i = a0; i < a1; i++) A.m[i] = 1;
    for (i = b0; i < b1; i++) B.m[i] = 1;
}
static void cmp(int16_t a0, int16_t a1, int16_t b0, int16_t b1)
{
    while (a0 < a1 && b0 < b1 && EQ(a0, b0)) { a0++; b0++; }
    while (a1 > a0 && b1 > b0 && EQ(a1 - 1, b1 - 1)) { a1--; b1--; }
    if (a0 == a1) { while (b0 < b1) B.m[b0++] = 1; return; }
    if (b0 == b1) { while (a0 < a1) A.m[a0++] = 1; return; }
    bisect(a0, a1, b0, b1);
}

static void range(int16_t a, int16_t b)          /* lineas a..b-1 (desde 0) como "x" o "x,y" */
{
    if (b - a <= 1) pf("%d", b - a == 1 ? a + 1 : a);
    else pf("%d,%d", a + 1, b);
}
static void lines(char c, FIL *f, int16_t a, int16_t b)
{
    while (a < b) { putch(c); putch(' '); pstr(f->l[a++]); u_nl(); }
}

/* las diferencias en bloques: i0..i1 de A cambian por j0..j1 de B */
static uint8_t uni, ctx = 3;
static void normal(void)
{
    int16_t i = 0, j = 0;
    while (i < A.n || j < B.n) {
        int16_t i0, j0;
        if (i < A.n && j < B.n && !A.m[i] && !B.m[j]) { i++; j++; continue; }
        i0 = i; j0 = j;
        while (i < A.n && A.m[i]) i++;
        while (j < B.n && B.m[j]) j++;
        if (i > i0 && j > j0) { range(i0, i); putch('c'); range(j0, j); }
        else if (i > i0) { range(i0, i); putch('d'); pf("%d", j0); }
        else { pf("%d", i0); putch('a'); range(j0, j); }
        u_nl();
        lines('<', &A, i0, i);
        if (i > i0 && j > j0) pstr("---\n");
        lines('>', &B, j0, j);
        if (brk()) return;
    }
}
static void ulines(char c, FIL *f, int16_t a, int16_t b) { while (a < b) { putch(c); pstr(f->l[a++]); u_nl(); } }
typedef struct { int16_t i0, i1, j0, j1; } BLK;
/* el bloque que sigue desde (*i, *j); 0 si no hay mas */
static uint8_t nextblk(int16_t *i, int16_t *j, BLK *b)
{
    while (*i < A.n && *j < B.n && !A.m[*i] && !B.m[*j]) { (*i)++; (*j)++; }
    if (*i >= A.n && *j >= B.n) return 0;
    b->i0 = *i; b->j0 = *j;
    while (*i < A.n && A.m[*i]) (*i)++;
    while (*j < B.n && B.m[*j]) (*j)++;
    b->i1 = *i; b->j1 = *j;
    return 1;
}
static void urange(int16_t a, int16_t n)
{
    if (n == 1) pf("%d", a + 1);
    else pf("%d,%d", n ? a + 1 : a, n);
}
static void unified(const char *n1, const char *n2)
{
    int16_t i = 0, j = 0;
    BLK cur, nx, first, last;
    uint8_t have = nextblk(&i, &j, &cur), have2;
    if (have) pf("--- %s\n+++ %s\n", n1, n2);
    while (have) {
        int16_t a, b, ea, eb;
        first = last = cur;
        for (;;) {
            have2 = nextblk(&i, &j, &nx);
            if (!have2 || nx.i0 - last.i1 > 2 * ctx) break;
            last = nx;
        }
        a = first.i0 - ctx < 0 ? 0 : first.i0 - ctx;
        b = first.j0 - (first.i0 - a);
        ea = last.i1 + ctx > A.n ? A.n : last.i1 + ctx;
        eb = last.j1 + (ea - last.i1);
        pstr("@@ -"); urange(a, ea - a); pstr(" +"); urange(b, eb - b); pstr(" @@\n");
        {
            int16_t x = a, y = b;
            while (x < ea || y < eb) {
                if (x < ea && y < eb && !A.m[x] && !B.m[y]) { ulines(' ', &A, x, x + 1); x++; y++; continue; }
                { int16_t x0 = x, y0 = y;
                  while (x < ea && A.m[x]) x++;
                  while (y < eb && B.m[y]) y++;
                  if (x == x0 && y == y0) { x++; y++; continue; }   /* (no deberia pasar) */
                  ulines('-', &A, x0, x); ulines('+', &B, y0, y); }
            }
        }
        cur = nx; have = have2;
        if (brk()) return;
    }
}

void umain(void)
{
    const char *n1 = 0, *n2 = 0;
    uint8_t i, quiet = 0;
    for (i = 0; i < uargc; i++) {
        if (isopt(uargv[i], 'U')) { uni = 1; if (i + 1 < uargc && uargv[i + 1][0] >= '0' && uargv[i + 1][0] <= '9') ctx = atou(uargv[++i]); }
        else if (isopt(uargv[i], 'Q')) quiet = 1;
        else if (!n1) n1 = uargv[i]; else n2 = uargv[i];
    }
    if (!n2) { pstr("Usage: DIFF [-U [n]] [-Q] file1 file2\n"); return; }
    if (load(n1, &A) || load(n2, &B)) return;
    {
        uint16_t sz = ((A.n + B.n + 1) / 2 * 2 + 4) * 2;
        v1 = u_alloc(sz); v2 = u_alloc(sz);
        if (!v1 || !v2) { pstr("DIFF: the files do not fit in memory\n"); return; }
    }
    cmp(0, A.n, 0, B.n);
    if (quiet) {
        int16_t k;
        for (k = 0; k < A.n; k++) if (A.m[k]) break;
        if (k == A.n) for (k = 0; k < B.n; k++) if (B.m[k]) { k = -1; break; }
        if (k != A.n) pf("Files %s and %s differ\n", n1, n2);
        return;
    }
    if (uni) unified(n1, n2); else normal();
}
