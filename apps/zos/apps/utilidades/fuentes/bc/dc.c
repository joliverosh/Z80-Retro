/* dc.c - calculadora de notacion polaca inversa (el dc de Unix) para ZOS y
 * CP/M, con los mismos numeros de precision arbitraria que BC (num.inc).
 * (C) OLIVEROS 2026
 *
 *   DC [archivo...]     lee los archivos y despues el teclado
 * Numeros: 12.5, _3 (negativo), en la base i. Operaciones: + - * / % ~ ^ | v
 * Pila: p n f P c d r R z Z X    Escala y bases: k K i I o O
 * Registros (cualquier caracter): sX lX SX LX, arreglos :X ;X
 * Cadenas: [texto], x (ejecuta), a, <X >X =X !<X !>X !=X (ejecutan X),
 * ? (lee una linea), q Q, # comentario.
 */
#include <stdint.h>
#include <string.h>
#include <setjmp.h>
#include <stddef.h>
#include "plat.h"

#define LINEW 69                 /* dc corta en 69 (bc en 68) */
#define MAXSCALE 9999
#include "num.inc"

/* ---------------------------------------------------------------- valores */
/* un valor es un puntero a un numero o a una cadena; las cadenas llevan
   FFFF donde el numero tiene la cantidad de cifras enteras
   (SDCC 4.2 no pasa ni devuelve estructuras) */
typedef struct str { uint16_t ref; uint16_t mark; char s[1]; } str;
typedef void *val;
#define ISSTR(v) (((str *)(v))->mark == 0xFFFF)
#define VN(v) ((num *)(v))
#define VS(v) ((str *)(v))
typedef struct cell { val v; struct cell *up; } cell;
typedef struct arr { uint16_t n; val *e; } arr;
typedef struct reg { cell *top; arr *a; } reg;
#define NSTK 256
static val stk[NSTK];
static uint16_t sp;
static reg *regs[256];

static str *snew(const char *p, uint16_t n)
{
    str *s = zalloc(sizeof(str) + n);
    s->ref = 1; s->mark = 0xFFFF; memcpy(s->s, p, n); s->s[n] = 0;
    return s;
}
static void vref(val v) { if (!v) return; if (ISSTR(v)) VS(v)->ref++; else nref(VN(v)); }
static void vfree(val v)
{
    if (!v) return;
    if (ISSTR(v)) { if (--VS(v)->ref == 0) zfree(v); }
    else nfree(VN(v));
}
static void push(val v) { if (sp == NSTK) err("stack full"); stk[sp++] = v; }
static void pushn(num *n) { push(n); }
static void pushs(str *s) { push(s); }
static val pop(void) { if (!sp) err("stack empty"); return stk[--sp]; }
static num *popn(void)
{
    if (!sp) err("stack empty");
    if (ISSTR(stk[sp - 1])) err("non-numeric value");
    return VN(stk[--sp]);
}
static void need(uint8_t k) { if (sp < k) err("stack empty"); }
static reg *rget(uint8_t c)
{
    if (!regs[c]) { regs[c] = zalloc(sizeof(reg)); regs[c]->top = 0; regs[c]->a = 0; }
    return regs[c];
}

static void pval(val v)
{
    if (ISSTR(v)) { const char *p = VS(v)->s; while (*p) outc(*p++); }
    else nprint(VN(v));
}

/* ---------------------------------------------------------------- errores */
static void err(const char *m)
{
    out_c(0);
    if (col) outc('\n');
    outs("dc: "); outs(m); outc('\n');
    longjmp(jtop, 1);
}

/* ---------------------------------------------------------------- entrada */
/* la fuente: una cadena (macro) o la entrada (archivos y teclado) */
typedef struct src { const char *p; uint8_t ismac; } src;
static char **files;
static uint8_t nfiles, fidx, infile;
static int16_t pend = -2;
static int16_t inraw(void)
{
    int16_t c;
    for (;;) {
        if (infile) {
            c = file_getc();
            if (c >= 0) return c;
            infile = 0;
        }
        while (fidx < nfiles && !infile) {
            if (file_open(files[fidx])) { outs("File "); outs(files[fidx]); outs(" not found\n"); }
            else infile = 1;
            fidx++;
        }
        if (infile) continue;
        return con_getc();
    }
}
static int16_t srcgetc(src *s)
{
    int16_t c;
    if (s->ismac) { c = *s->p; if (c) { s->p++; return (uint8_t)c; } return -1; }
    if (pend != -2) { c = pend; pend = -2; return c; }
    c = inraw();
    return c == 0x1A ? -1 : c;
}
static void sungetc(src *s, int16_t c)
{
    if (s->ismac) { if (c >= 0) s->p--; }
    else pend = c;
}

/* un numero que empieza con c */
static char *nb;
static uint16_t nbcap;
static num *readnum(src *s, int16_t c)
{
    uint16_t n = 0;
    uint8_t neg = 0, dot = 0;
    num *r;
    if (c == '_') { neg = 1; c = srcgetc(s); }
    for (;;) {
        if (c == '\\') {                       /* \ y fin de linea: sigue */
            int16_t d = srcgetc(s);
            if (d == '\n') { c = srcgetc(s); continue; }
            sungetc(s, d); break;
        }
        if (!((c >= '0' && c <= '9') || (c >= 'A' && c <= 'F') || (c == '.' && !dot))) break;
        if (c == '.') dot = 1;
        if (n + 2 >= nbcap) { nbcap += 32; nb = zrealloc(nb, nbcap); }
        nb[n++] = c;
        c = srcgetc(s);
    }
    sungetc(s, c);
    if (!n || (n == 1 && nb[0] == '.')) { nb[0] = '0'; n = 1; }
    nb[n] = 0;
    r = str2num(nb, ibase);
    if (neg && !niszero(r)) r->neg = 1;
    return r;
}
/* [cadena] con corchetes anidados */
static str *readstr(src *s)
{
    uint16_t n = 0, depth = 1;
    int16_t c;
    for (;;) {
        c = srcgetc(s);
        if (c < 0) break;
        if (c == '[') depth++;
        if (c == ']' && --depth == 0) break;
        if (n + 2 >= nbcap) { nbcap += 64; nb = zrealloc(nb, nbcap); }
        nb[n++] = c;
    }
    return snew(nb ? nb : "", n);
}

/* ---------------------------------------------------------------- ejecutar */
static uint8_t cnt_;
static uint8_t quitlv;           /* niveles de macro que quedan por salir */
static uint8_t depth;
static void exec(src *s);

static void runmac(val v)
{
    src m;
    if (!ISSTR(v)) { push(v); return; }
    if (depth > 100 || stack_low()) { vfree(v); err("recursion too deep"); }
    m.p = VS(v)->s; m.ismac = 1;
    depth++;
    exec(&m);
    depth--;
    vfree(v);
}
static void cond(src *s, uint8_t op, uint8_t neg)
{
    int16_t r = srcgetc(s);
    num *a, *b;
    int8_t c;
    uint8_t t;
    need(2);
    a = popn(); b = popn();
    c = ncmp(a, b);                            /* a: la de arriba */
    nfree(a); nfree(b);
    t = op == '<' ? c < 0 : op == '>' ? c > 0 : c == 0;
    if (neg) t = !t;
    if (t && r >= 0) {
        reg *g = rget(r);
        if (!g->top) err("register empty");
        { val v = g->top->v; vref(v); runmac(v); }
    }
}
static uint16_t toidx(num *n)
{
    int32_t i = ntoi(n);
    if (i < 0 || i > 2047) err("array index out of range");
    return i;
}
static void binop(uint8_t c)
{
    num *b, *a, *r = 0;
    need(2);
    if (ISSTR(stk[sp - 1]) || ISSTR(stk[sp - 2])) err("non-numeric value");
    b = popn(); a = popn();
    switch (c) {
    case '+': r = nadd(a, b, 0); break;
    case '-': r = nadd(a, b, 1); break;
    case '*': r = nmul(a, b, scale); break;
    case '/': r = ndiv(a, b, scale); break;
    case '%': if (niszero(b)) { nfree(a); nfree(b); err("remainder by zero"); } r = nmod(a, b, scale); break;
    case '^': r = npow(a, b, scale); break;
    case '~':
        if (niszero(b)) { nfree(a); nfree(b); err("divide by zero"); }
        pushn(ndiv(a, b, scale)); r = nmod(a, b, scale); break;
    }
    nfree(a); nfree(b);
    pushn(r);
}

/* (fuera de exec: su marco se repite en cada macro anidada) */
static void printP(void)
{
    val v = pop();
    if (ISSTR(v)) pval(v);
    else {
        /* el numero como bytes (base 256) */
        num *n = nrescale(VN(v), 0), *b = nfromu(256), *q, *t, *r;
        char by[64]; uint8_t k = 0;
        n->neg = 0;
        while (!niszero(n) && k < 64) {
            q = ndiv(n, b, 0); t = nmul(q, b, 0); r = nadd(n, t, 1);
            by[k++] = (char)ntoi(r);
            nfree(t); nfree(r); nfree(n); n = q;
        }
        nfree(n); nfree(b);
        while (k) outc(by[--k]);
    }
    vfree(v);
}
static void unimpl(int16_t c)
{
    char m[32];
    strcpy(m, "'x' (0000) unimplemented");
    m[1] = (char)c; m[6] = '0' + ((c >> 6) & 7); m[7] = '0' + ((c >> 3) & 7); m[8] = '0' + (c & 7);
    err(m);
}
static void exec(src *s)
{
    int16_t c;
    for (;;) {
        if (quitlv) { if (s->ismac) { quitlv--; return; } quitlv = 0; }
        c = srcgetc(s);
        if (c < 0) return;
        if (!++cnt_ && check_break()) err("interrupted");
        if ((c >= '0' && c <= '9') || (c >= 'A' && c <= 'F') || c == '.' || c == '_') { pushn(readnum(s, c)); continue; }
        switch (c) {
        case ' ': case '\t': case '\n': case '\r': break;
        case '#': while ((c = srcgetc(s)) >= 0 && c != '\n') ; break;
        case '+': case '-': case '*': case '/': case '%': case '^': case '~': binop(c); break;
        case '|': {                            /* a^b mod c */
            num *m, *e, *b, *r, *t;
            int32_t k;
            need(3);
            m = popn(); e = popn(); b = popn();
            if (niszero(m)) err("modulus is zero");
            k = ntoi(e);
            r = nref(one);
            { num *x = nmod(b, m, 0); nfree(b); b = x; }
            while (k > 0) {
                if (k & 1) { t = nmul(r, b, 0); nfree(r); r = nmod(t, m, 0); nfree(t); }
                t = nmul(b, b, 0); nfree(b); b = nmod(t, m, 0); nfree(t);
                k >>= 1;
                if (!++cnt_ && check_break()) err("interrupted");
            }
            nfree(b); nfree(e); nfree(m);
            pushn(r);
            break;
        }
        case 'v': { num *a = popn(); num *r = nsqrt(a, scale); nfree(a); pushn(r); break; }
        case 'p': need(1); pval(stk[sp - 1]); outc('\n'); break;
        case 'n': { val v = pop(); pval(v); vfree(v); break; }
        case 'P': printP(); break;
        case 'f': { uint16_t i = sp; while (i) { pval(stk[--i]); outc('\n'); } break; }
        case 'c': while (sp) vfree(stk[--sp]); break;
        case 'd': { val v; need(1); v = stk[sp - 1]; vref(v); push(v); break; }
        case 'r': { val t; need(2); t = stk[sp - 1]; stk[sp - 1] = stk[sp - 2]; stk[sp - 2] = t; break; }
        case 'R': {                            /* rota los n de arriba */
            num *nn = popn(); int32_t k = ntoi(nn); uint16_t i; val t;
            nfree(nn);
            /* nR: la n-esima desde arriba sube arriba; con n negativo, al reves */
            if (k > 1 && k <= sp) { t = stk[sp - k]; for (i = k; i > 1; i--) stk[sp - i] = stk[sp - i + 1]; stk[sp - 1] = t; }
            else if (k < -1 && -k <= sp) { k = -k; t = stk[sp - 1]; for (i = 1; i < k; i++) stk[sp - i] = stk[sp - i - 1]; stk[sp - k] = t; }
            break;
        }
        case 'z': pushn(nfromu(sp)); break;
        case 'Z': {
            val v = pop();
            if (ISSTR(v)) pushn(nfromu(strlen(VS(v)->s)));
            else {
                num *n = VN(v);
                uint16_t l = n->len + n->scl, z = 0;
                if (!n->len) while (z < n->scl && DP(n)[z] == 0) z++;
                l -= z;
                pushn(nfromu(l ? l : 1));
            }
            vfree(v);
            break;
        }
        case 'X': { val v = pop(); pushn(nfromu(ISSTR(v) ? 0 : VN(v)->scl)); vfree(v); break; }
        case 'k': { num *n = popn(); int32_t k = ntoi(n); nfree(n); if (k < 0) err("negative scale"); scale = k > MAXSCALE ? MAXSCALE : k; break; }
        case 'K': pushn(nfromu(scale)); break;
        case 'i': { num *n = popn(); int32_t k = ntoi(n); nfree(n); if (k < 2 || k > 16) err("input base must be 2 to 16"); ibase = k; break; }
        case 'I': pushn(nfromu(ibase)); break;
        case 'o': { num *n = popn(); int32_t k = ntoi(n); nfree(n); if (k < 2 || k > 1000) err("output base must be 2 to 1000"); obase = k; break; }
        case 'O': pushn(nfromu(obase)); break;
        case '[': pushs(readstr(s)); break;
        case 'a': {                            /* numero -> cadena de un caracter */
            val v = pop();
            if (!ISSTR(v)) { char ch = (char)(ntoi(VN(v)) & 255); vfree(v); v = snew(&ch, 1); }
            push(v);
            break;
        }
        case 'x': runmac(pop()); break;
        case '<': case '>': case '=': cond(s, c, 0); break;
        case '!': {
            int16_t d = srcgetc(s);
            if (d == '<' || d == '>' || d == '=') cond(s, d, 1);
            else { while (d >= 0 && d != '\n') d = srcgetc(s); err("shell commands are not available"); }
            break;
        }
        case 's': case 'S': {
            int16_t r = srcgetc(s);
            reg *g;
            val v;
            if (r < 0) return;
            g = rget(r);
            v = pop();
            if (c == 's' && g->top) { vfree(g->top->v); g->top->v = v; }
            else { cell *k = zalloc(sizeof(cell)); k->v = v; k->up = g->top; g->top = k; }
            break;
        }
        case 'l': case 'L': {
            int16_t r = srcgetc(s);
            reg *g;
            if (r < 0) return;
            g = rget(r);
            if (!g->top) { if (c == 'l') { pushn(nref(zero)); break; } err("register stack empty"); }
            if (c == 'l') { val v = g->top->v; vref(v); push(v); }
            else { cell *k = g->top; push(k->v); g->top = k->up; zfree(k); }
            break;
        }
        case ':': case ';': {
            int16_t r = srcgetc(s);
            reg *g;
            num *ix;
            uint16_t i;
            if (r < 0) return;
            g = rget(r);
            ix = popn(); i = toidx(ix); nfree(ix);
            if (!g->a) { g->a = zalloc(sizeof(arr)); g->a->n = 0; g->a->e = 0; }
            if (c == ':') {
                val v = pop();
                if (i >= g->a->n) {
                    uint16_t nn = i + 8, k;
                    g->a->e = zrealloc(g->a->e, nn * sizeof(val));
                    for (k = g->a->n; k < nn; k++) g->a->e[k] = 0;
                    g->a->n = nn;
                }
                vfree(g->a->e[i]);
                g->a->e[i] = v;
            } else {
                if (i < g->a->n && g->a->e[i]) { val v = g->a->e[i]; vref(v); push(v); }
                else pushn(nref(zero));
            }
            break;
        }
        case '?': {                            /* una linea de la entrada, ejecutada */
            uint16_t n = 0;
            src in; int16_t d;
            in.ismac = 0; in.p = 0;
            while ((d = srcgetc(&in)) >= 0 && d != '\n') {
                if (n + 2 >= nbcap) { nbcap += 64; nb = zrealloc(nb, nbcap); }
                nb[n++] = d;
            }
            runmac(snew(nb ? nb : "", n));
            break;
        }
        case 'q': if (!s->ismac || depth <= 1) { out_flush(); plat_exit(); } quitlv = 2; if (s->ismac) quitlv--; return;
        case 'Q': {
            num *n = popn(); int32_t k = ntoi(n); nfree(n);
            /* (como GNU dc: 1Q no hace nada) */
            if (k > depth) { outs("dc: Q command argument exceeded string execution depth\n"); k = depth; }
            else if (k == 1) break;
            if (k > 0 && s->ismac) { quitlv = k; quitlv--; return; }
            break;
        }
        default: unimpl(c);
        }
    }
}

int bc_main(int argc, char **argv)
{
    uint8_t i;
    src in;
    plat_init();
    heap_init();
    for (i = 0; i < 100; i++) { dv10[i] = i / 10; md10[i] = i % 10; }
    ztab_init();
    zero = nalloc(0, 0); one = nfromu(1); two = nfromu(2);
    zero->ref = one->ref = two->ref = 30000;
    files = zalloc(argc * sizeof(char *) + 1);
    for (i = 1; i < argc; i++) {
        if (argv[i][0] == '-') {
            char c = argv[i][1] | 32;
            if (c == 'v' || (argv[i][1] == '-' && (argv[i][2] | 32) == 'v')) { outs("DC 1.0 for ZOS and CP/M (OLIVEROS 2026)\n"); out_flush(); return 0; }
            outs("Usage: DC [file ...]\n"); out_flush(); return 0;
        }
        files[nfiles++] = argv[i];
    }
    in.ismac = 0; in.p = 0;
    setjmp(jtop);
    depth = 0; quitlv = 0; pend = -2;
    exec(&in);
    out_flush();
    return 0;
}
