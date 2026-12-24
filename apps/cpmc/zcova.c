/* zcova.c - parte de ZCALC que se carga de ZCALC.OVL: las formulas de una hoja de
   Lotus 1-2-3, que zcov8 dejo en wkl, a formulas de ZCALC (las que se pueden escribir;
   las otras quedan con su valor)
   (C) OLIVEROS 2026 */
/* mk: --max-allocs-per-node 200000 */
#include "zcalc.h"



static uint8_t fc_, fr_;         /* la celda de la formula (para las relativas) */
static uint8_t sp_;              /* la pila de la formula: donde empieza cada operando en eb */
static uint8_t st[16];
static uint8_t ep;               /* lo que va de eb */
static uint8_t bad;
static char b1[3];

static uint16_t w16(const uint8_t *p) { return p[0] | (uint16_t)p[1] << 8; }

/* la formula en eb: put agrega texto */
static void put(const char *s)
{
    while (*s) { if (ep < MAXE - 1) eb[ep++] = *s; else bad = 1; s++; }
    eb[ep] = 0;
}
static void push_(void) { if (sp_ < 16) st[sp_++] = ep; else bad = 1; }
/* inserta s en la posicion p de eb */
static void ins(uint8_t p, const char *s)
{
    static uint8_t n;
    n = strlen(s);
    if (ep + n >= MAXE) { bad = 1; return; }
    memmove(eb + p + n, eb + p, ep - p + 1);
    memcpy(eb + p, s, n);
    ep += n;
}
/* columna o fila de una referencia: el bit 15 la hace relativa (un desplazamiento de 14 bits) */
static uint8_t rc(uint16_t v, uint8_t base, uint8_t *abs_)
{
    static int16_t d;
    *abs_ = !(v & 0x8000);
    if (v & 0x8000) { d = v & 0x3FFF; if (d >= 0x2000) d -= 0x4000; return base + d; }
    return v;
}
static void ref(const uint8_t *p)
{
    static uint8_t ac, ar, c, r;
    c = rc(w16(p), fc_, &ac) + 1;
    r = rc(w16(p + 2), fr_, &ar) + 1;
    if (c < 1 || c > NC || r < 1 || r > NR) { bad = 1; return; }
    ep += refname(eb + ep, c, r, ac | ar << 1);
    if (ep >= MAXE) bad = 1;
}
/* las funciones de 1-2-3 que ZCALC tiene, en el orden de sus codigos (31-121): cuantos
   argumentos (nibble bajo; 15: siguen en un byte; 0xFF: no esta), el arreglo que piden
   (nibble alto: a = 1...) y el id de la funcion. Los arreglos:
   a  el primer argumento es el ultimo aqui (@PMT @PV @FV)
   b  el ultimo argumento cuenta desde 0 alla y desde 1 aqui
   c  igual, el segundo
   d  igual, el primero
   e  igual, el ultimo, y tambien el resultado (@FIND)
   f  el ano es desde 1900 en el resultado; g en el primer argumento
   h  @INDEX: columna, fila -> fila, columna, desde 1
   i  la varianza: @STD al cuadrado */
static const uint8_t fns[] = {
    0x0, 16, 0x0, 17, 0x1, 6, 0x1, 7, 0x1, 9, 0x1, 37, 0x1, 35, 0x0, 15,   /* NA ERROR ABS INT SQRT LOG LN PI */
    0x1, 31, 0x1, 32, 0x1, 33, 0xFF, 0, 0x1, 34, 0xFF, 0, 0xFF, 0, 0x1, 36,   /* SIN COS TAN - ATAN - - EXP */
    0x2, 10, 0x4f, 64, 0x1, 18, 0x1, 19, 0xFF, 0, 0xFF, 0, 0xFF, 0, 0x73, 25,   /* MOD CHOOSE ISNA ISERROR - - - DATE */
    0x0, 27, 0x13, 20, 0x13, 21, 0x13, 22, 0x3, 11, 0x1, 30, 0x1, 29, 0x61, 28,   /* NOW PMT PV FV IF DAY MONTH YEAR */
    0x2, 8, 0xFF, 0, 0x1, 58, 0x1, 59, 0xFF, 0, 0x1, 54, 0x1, 53, 0x1, 41,   /* ROUND - HOUR MINUTE - ISNUM ISSTR LEN */
    0x1, 46, 0x2, 47, 0x33, 40, 0x1, 50, 0x1, 51, 0x53, 48, 0xFF, 0, 0xFF, 0,   /* VALUE STRING MID CHAR CODE FIND - - */
    0xFF, 0, 0xf, 0, 0xf, 1, 0xf, 4, 0xf, 2, 0xf, 3, 0x23, 72, 0x2, 23,   /* - SUM AVG COUNT MIN MAX VLOOKUP NPV */
    0x9f, 65, 0xf, 65, 0x2, 24, 0x23, 74, 0xFF, 0, 0xFF, 0, 0xFF, 0, 0xFF, 0,   /* STD STD IRR HLOOKUP - - - - */
    0xFF, 0, 0xFF, 0, 0xFF, 0, 0x83, 73, 0xFF, 0, 0xFF, 0, 0x2, 49, 0x1, 42,   /* - - - INDEX - - REPEAT UPPER */
    0x1, 43, 0x2, 38, 0x2, 39, 0xFF, 0, 0x1, 44, 0xFF, 0, 0x1, 45, 0xFF, 0,   /* LOWER LEFT RIGHT - PROPER - TRIM - */
    0xFF, 0, 0xFF, 0, 0x2, 52, 0xFF, 0, 0xFF, 0, 0x3, 60, 0x3, 61, 0xFF, 0,   /* - - EXACT - - RATE TERM - */
    0x3, 62,   /* SLN */
};
/* pasa el argumento a al final (hay k desde ahi) */
static void tolast(uint8_t a, uint8_t k)
{
    static uint8_t n, i, p;
    p = st[a];
    n = st[a + 1] - p;
    if (n >= sizeof sb) { bad = 1; return; }
    memcpy(sb, eb + p, n);
    memmove(eb + p, eb + p + n, ep - p - n);
    ep -= n;
    memcpy(eb + ep, sb, n);
    for (i = 1; i < k - 1; i++) st[a + i] = st[a + i + 1] - n;
    st[a + k - 1] = ep;
    ep += n; eb[ep] = 0;
}
/* 1 + el argumento a; los que siguen se corren */
static void plus1(uint8_t a)
{
    ins(st[a], "1+");
    for (a++; a < sp_; a++) st[a] += 2;
}
/* la funcion id con los ultimos n argumentos, separados por comas */
static void func(uint8_t id, uint8_t n)
{
    static uint8_t a, k;
    b1[0] = TK_FN; b1[1] = id;                     /* el nombre, con @ */
    dtok((uint8_t *)b1, sb, 60);
    if (!n) { push_(); put(sb); return; }
    if (n > sp_) { bad = 1; return; }
    a = sp_ - n;
    for (k = n - 1; k; k--) ins(st[a + k], ",");
    put(")");
    ins(st[a], "(");
    ins(st[a], sb);
    sp_ = a + 1;
}
static void lotus(uint8_t op, uint8_t **pp)
{
    static const uint8_t *f;
    static uint8_t n, a, k;
    f = fns + 2 * (op - 31);
    if (op < 31 || op > 119 || *f == 0xFF) { bad = 1; return; }
    k = *f >> 4; n = *f & 15;
    if (n == 15) n = *(*pp)++;
    if (n > sp_) { bad = 1; return; }
    a = sp_ - n;
    if (k == 1) tolast(a, 3);
    if (k == 8) { tolast(a + 1, 2); plus1(a + 1); }
    if (k == 2 || k == 5 || k == 8) plus1(sp_ - 1);
    if (k == 3) plus1(a + 1);
    if (k == 4) plus1(a);
    if (k == 7) { ins(st[a], "1900+"); st[a + 1] += 5; st[a + 2] += 5; }
    func(f[1], n);
    if (k == 5 || k == 6 || k == 9) {
        ins(st[sp_ - 1], "(");
        put(k == 5 ? "-1)" : k == 6 ? "-1900)" : "^2)");
    }
}
static const char *const bops[] = { "+", "-", "*", "/", "^", "=", "<>", "<=", ">=", "<", ">" };
/* el codigo de la formula (rb + 15) -> texto de ZCALC en eb; 0 si no se pudo */
static uint8_t decomp(uint8_t *p, uint8_t *e)
{
    static uint8_t op, i, a;
    static num v;
    sp_ = 0; ep = 0; bad = 0; eb[0] = 0;
    put("+");
    while (p < e && !bad) {
        op = *p++;
        switch (op) {
        case 0:                            /* numero */
            push_(); memcpy(&v, p, 5); p += 8;       /* zcov8 lo paso a num */
            if (!(op = nplain(eb + ep, &v, -1, 22))) op = nsci(eb + ep, &v, 22);
            ep += op;
            break;
        case 1: push_(); ref(p); p += 4; break;
        case 2:                            /* rango */
            push_(); ref(p); put(":"); ref(p + 4); p += 8;
            break;
        case 3: p = e; break;
        case 4: if (!sp_) { bad = 1; break; } ins(st[sp_ - 1], "("); put(")"); break;
        case 5: push_(); nset(&v, (int16_t)w16(p)); p += 2;       /* entero */
            ep += nplain(eb + ep, &v, -1, 22); break;
        case 6:                            /* texto, hasta el 0 */
            push_(); put("\"");
            for (; p < e && *p; p++) { b1[0] = *p; b1[1] = 0; put(b1); if (*p == '"') put(b1); }
            p++;
            put("\"");
            break;
        case 8: case 23:                   /* signo */
            if (!sp_) { bad = 1; break; }
            ins(st[sp_ - 1], op == 8 ? "-" : "+");
            break;
        default:
            if (op >= 9 && op <= 19) {        /* binarios  */
                if (sp_ < 2) { bad = 1; break; }
                ins(st[--sp_], bops[op - 9]);
                break;
            }
            if (op == 20) func(12, 2);
            else if (op == 21) func(13, 2);
            else if (op == 22) func(14, 1);
            else lotus(op, &p);
        }
    }
    if (sp_ != 1) bad = 1;
    return !bad;
}

/* wkl: una lista de formulas: siguiente (2), columna, fila, largo y el codigo */
void ovl_entry(uint8_t op)
{
    static uint8_t *p, *nx;
    static uint8_t c, r, f;
    static cell *x;
    (void)op;
    for (p = wkl; p; p = nx) {
        nx = *(uint8_t **)p;
        c = p[2]; r = p[3];
        fc_ = c - 1; fr_ = r - 1;
        x = find(c, r);
        f = x ? x->f : 0;
        if (decomp(p + 5, p + 5 + p[4]) && !setcell(c, r, eb, 0) && (x = find(c, r))) x->f = f;
        zfree(p);
    }
    wkl = 0;
    stale = 2;
    modified = 0;
    dirty = 1;
}
