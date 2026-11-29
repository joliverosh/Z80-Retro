/* JOIN - junta las lineas de dos archivos ordenados que tienen el mismo campo
   JOIN [-T c] [-1 n] [-2 n] [-A 1|2] [-V 1|2] archivo1 archivo2
   Campos separados por blancos (o por c); salida: el campo comun, el resto
   del 1 y el resto del 2. -A: tambien las lineas sin pareja; -V: solo esas.
   Los archivos tienen que estar ordenados por ese campo (SORT).  (C) OLIVEROS 2026 */
#include "u.h"
#define LMAX 256
#define NF 32
#define GMAX 4096
static char l1[LMAX], l2[LMAX], grp[GMAX];
static uint16_t gn;
static char tab;                 /* 0: blancos */
static uint8_t j1 = 1, j2 = 1, a1, a2, v1, v2;
static UIN *f1, *f2;
static int16_t r1, r2;

typedef struct { const char *p; uint8_t n; } FLD;
static uint8_t split(const char *s, FLD *f)
{
    uint8_t n = 0;
    if (tab) {
        for (;;) {
            const char *b = s;
            while (*s && *s != tab) s++;
            if (n < NF) { f[n].p = b; f[n].n = s - b; n++; }
            if (!*s) break;
            s++;
        }
    } else {
        for (;;) {
            const char *b;
            while (*s == ' ' || *s == '\t') s++;
            if (!*s) break;
            b = s;
            while (*s && *s != ' ' && *s != '\t') s++;
            if (n < NF) { f[n].p = b; f[n].n = s - b; n++; }
        }
    }
    return n;
}
static int8_t kcmp(const char *a, uint8_t ja, const char *b, uint8_t jb)
{
    FLD fa[NF], fb[NF];
    uint8_t na = split(a, fa), nb = split(b, fb), la, lb, i;
    const char *pa = "", *pb = "";
    la = lb = 0;
    if (ja <= na) { pa = fa[ja - 1].p; la = fa[ja - 1].n; }
    if (jb <= nb) { pb = fb[jb - 1].p; lb = fb[jb - 1].n; }
    for (i = 0; i < la && i < lb; i++)
        if (pa[i] != pb[i]) return (uint8_t)pa[i] < (uint8_t)pb[i] ? -1 : 1;
    return la < lb ? -1 : la > lb;
}
static void emitn(const char *p, uint8_t n) { while (n--) putch(*p++); }
static void sep(void) { putch(tab ? tab : ' '); }
/* una linea: el campo j primero y despues los demas */
static void fields(const char *l, uint8_t j, uint8_t first)
{
    FLD f[NF];
    uint8_t n = split(l, f), i;
    if (first) { if (j <= n) emitn(f[j - 1].p, f[j - 1].n); }
    for (i = 0; i < n; i++) if (i + 1 != j) { sep(); emitn(f[i].p, f[i].n); }
}
static void pair(const char *a, const char *b)
{
    fields(a, j1, 1);
    fields(b, j2, 0);
    u_nl();
}
static void lone(const char *l, uint8_t j) { fields(l, j, 1); u_nl(); }
static void rd1(void) { r1 = in_line(f1, l1, LMAX); }
static void rd2(void) { r2 = in_line(f2, l2, LMAX); }

void umain(void)
{
    uint8_t i;
    const char *n1 = 0, *n2 = 0;
    for (i = 0; i < uargc; i++) {
        char *a = uargv[i];
        if (isopt(a, 'T') && i + 1 < uargc) tab = uargv[++i][0];
        else if (isopt(a, '1') && i + 1 < uargc) j1 = atou(uargv[++i]);
        else if (isopt(a, '2') && i + 1 < uargc) j2 = atou(uargv[++i]);
        else if (isopt(a, 'A') && i + 1 < uargc) { if (uargv[++i][0] == '1') a1 = 1; else a2 = 1; }
        else if (isopt(a, 'V') && i + 1 < uargc) { if (uargv[++i][0] == '1') v1 = 1; else v2 = 1; }
        else if (!n1) n1 = a; else n2 = a;
    }
    if (!n2 || !j1 || !j2) { pstr("Usage: JOIN [-T c] [-1 n] [-2 n] [-A 1|2] [-V 1|2] file1 file2\n"); return; }
    if (v1) a1 = 1;
    if (v2) a2 = 1;
    if (!(f1 = in_open(n1, 0)) || !(f2 = in_open(n2, 0))) return;
    rd1(); rd2();
    while (r1 >= 0 && r2 >= 0) {
        int8_t c = kcmp(l1, j1, l2, j2);
        if (c < 0) { if (a1) lone(l1, j1); rd1(); }
        else if (c > 0) { if (a2) lone(l2, j2); rd2(); }
        else {
            /* las lineas del 2 con esta clave */
            uint16_t k;
            gn = 0;
            do {
                uint16_t n = strlen(l2) + 1;
                if (gn + n <= GMAX) { memcpy(grp + gn, l2, n); gn += n; }
                rd2();
            } while (r2 >= 0 && !kcmp(grp, j2, l2, j2));
            do {
                if (!v1 && !v2) for (k = 0; k < gn; k += strlen(grp + k) + 1) pair(l1, grp + k);
                rd1();
            } while (r1 >= 0 && !kcmp(l1, j1, grp, j2));
        }
        if (brk()) return;
    }
    while (r1 >= 0) { if (a1) lone(l1, j1); rd1(); }
    while (r2 >= 0) { if (a2) lone(l2, j2); rd2(); }
}
