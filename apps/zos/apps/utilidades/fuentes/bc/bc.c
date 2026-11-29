/* bc.c - calculadora de precision arbitraria (el lenguaje bc de POSIX, con
 * algunas cosas de GNU bc) para ZOS y CP/M en la Z80-Retro / ZEPHYRUS.
 * El mismo fuente compila en Linux (plat_host.c) para compararlo con GNU bc.
 * (C) OLIVEROS 2026
 *
 * Numeros: cifras decimales (una por byte), con signo, cifras enteras y
 * decimales; se comparten con un contador de referencias.
 * El programa se traduce a codigo de una maquina de pila: cada orden del
 * nivel de arriba se traduce y se ejecuta enseguida; las funciones se guardan.
 * Las variables tienen alcance dinamico (como en bc): los parametros y las
 * auto de una funcion tapan a las del mismo nombre mientras la funcion corre.
 */
#include <stdint.h>
#include <string.h>
#include <setjmp.h>
#include <stddef.h>
#include "plat.h"
#include <stdint.h>

#define LINEW 68                 /* cifras por linea antes de "\" (como GNU bc) */
#define VSTK 600                 /* valores en la pila */
#define ASTK 16                  /* arreglos pasados como parametro, en espera */
#define BSTK 250                 /* variables tapadas por las llamadas en curso */
#define MAXDEPTH 250             /* llamadas anidadas (y que la pila alcance) */
#define MAXIDX 16383             /* indice maximo de un arreglo */
#define MAXSCALE 9999

#include "num.inc"

/* ================================================================ nombres */
typedef struct vcell { num *v; struct vcell *up; } vcell;
typedef struct arr { uint16_t n; num **e; } arr;
typedef struct acell { arr *a; struct acell *up; } acell;
typedef struct fn {
    uint8_t np, na;              /* parametros, auto */
    uint8_t *ids;                /* np+na nombres; bit 7 de flags: arreglo */
    uint8_t *fl;
    uint8_t *code;
    uint16_t clen;
} fn;
typedef struct name { char *s; vcell *v; acell *a; fn *f; } name;
#define NNAMES 255
static name *names[NNAMES];
static uint8_t nnames;
enum { V_SCALE, V_IBASE, V_OBASE, V_LAST };   /* los primeros nombres */

static char *zstrdup(const char *s)
{
    char *r = zalloc(strlen(s) + 1);
    strcpy(r, s);
    return r;
}
static uint8_t lookup(const char *s)
{
    uint8_t i;
    name *n;
    for (i = 0; i < nnames; i++) if (!strcmp(names[i]->s, s)) return i;
    if (nnames == NNAMES) err("too many names");
    n = zalloc(sizeof(name));
    n->s = zstrdup(s);
    n->v = zalloc(sizeof(vcell)); n->v->v = 0; n->v->up = 0;
    n->a = zalloc(sizeof(acell)); n->a->a = 0; n->a->up = 0;
    n->f = 0;
    names[nnames] = n;
    return nnames++;
}

/* ================================================================ entrada */
static uint8_t infile;           /* leyendo un archivo de la linea de ordenes */
static int16_t chr = -2;         /* el caracter que sigue (-2: hay que leer) */
static uint16_t lineno = 1;

static int16_t srcc(void);
static int16_t rawc(void)
{
    int16_t c;
    if (infile) {
        c = file_getc();
        if (c >= 0) return c;
        infile = 0;
        return '\n';             /* el fin de un archivo termina la orden */
    }
    c = con_getc();
    return c;
}
static int16_t peekc(void) { if (chr == -2) chr = srcc(); return chr; }
static int16_t getc_(void)
{
    int16_t c = peekc();
    chr = -2;
    if (c == '\n') lineno++;
    return c;
}

/* ================================================================ lexico */
enum {
    T_EOF, T_NL, T_NUM, T_NAME, T_STR, T_OP,
    /* palabras */
    T_DEFINE, T_AUTO, T_BREAK, T_CONTINUE, T_QUIT, T_HALT, T_RETURN, T_FOR,
    T_IF, T_ELSE, T_WHILE, T_PRINT, T_LENGTH, T_SQRT, T_SCALE, T_IBASE,
    T_OBASE, T_LAST, T_LIMITS
};
static const char *const kw[] = {
    "define", "auto", "break", "continue", "quit", "halt", "return", "for",
    "if", "else", "while", "print", "length", "sqrt", "scale", "ibase",
    "obase", "last", "limits", 0
};
/* operadores de dos caracteres: codigos de 128 en adelante */
enum { O_EQ = 128, O_NE, O_LE, O_GE, O_AND, O_OR, O_INC, O_DEC,
       O_ADDA, O_SUBA, O_MULA, O_DIVA, O_MODA, O_POWA };

static uint8_t tok, op;          /* el token, y el operador si es T_OP */
static char *tbuf;               /* texto del numero, nombre o cadena */
static uint16_t tcap, tlen;
static void tput(char c)
{
    if (tlen + 1 >= tcap) { tcap += 64; tbuf = zrealloc(tbuf, tcap); }
    tbuf[tlen++] = c; tbuf[tlen] = 0;
}

static void synerr(void);
static void next(void)
{
    int16_t c;
again:
    c = peekc();
    while (c == ' ' || c == '\t' || c == '\r' || c == 0x0C) { getc_(); c = peekc(); }
    if (c == '\\') {                           /* \ y fin de linea: sigue */
        getc_();
        if (peekc() == '\n') { getc_(); goto again; }
        synerr();
    }
    if (c < 0 || c == 0x1A) { tok = T_EOF; return; }
    if (c == '#') { while ((c = peekc()) >= 0 && c != '\n') getc_(); goto again; }
    getc_();
    tlen = 0; if (tbuf) tbuf[0] = 0;
    if (c == '\n') { tok = T_NL; return; }
    if ((c >= '0' && c <= '9') || (c >= 'A' && c <= 'F') || c == '.') {
        uint8_t dot = c == '.';
        for (;;) {
            tput(c);
            for (;;) {                         /* \ y fin de linea: el numero sigue */
                c = peekc();
                if (c != '\\') break;
                getc_();
                if (peekc() != '\n') synerr();
                getc_();
            }
            if (!((c >= '0' && c <= '9') || (c >= 'A' && c <= 'F') || (c == '.' && !dot))) break;
            if (c == '.') dot = 1;
            getc_();
        }
        if (tlen == 1 && tbuf[0] == '.') synerr();   /* (el "." de GNU no esta) */
        tok = T_NUM; return;
    }
    if (c >= 'a' && c <= 'z') {
        uint8_t i;
        tput(c);
        while (((c = peekc()) >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_') { getc_(); tput(c); }
        for (i = 0; kw[i]; i++) if (!strcmp(kw[i], tbuf)) { tok = T_DEFINE + i; return; }
        tok = T_NAME; return;
    }
    if (c == '"') {
        while ((c = getc_()) != '"') { if (c < 0) synerr(); tput(c); }
        if (!tbuf) tput(0), tlen = 0;
        tok = T_STR; return;
    }
    tok = T_OP; op = c;
    {
        int16_t d = peekc();
        if (c == '/' && d == '*') {            /* comentario */
            int16_t p = 0;
            getc_();
            for (;;) {
                c = getc_();
                if (c < 0) synerr();
                if (p == '*' && c == '/') break;
                p = c;
            }
            goto again;
        }
        if (d == '=') {
            switch (c) {
            case '=': op = O_EQ; break;  case '!': op = O_NE; break;
            case '<': op = O_LE; break;  case '>': op = O_GE; break;
            case '+': op = O_ADDA; break; case '-': op = O_SUBA; break;
            case '*': op = O_MULA; break; case '/': op = O_DIVA; break;
            case '%': op = O_MODA; break; case '^': op = O_POWA; break;
            default: return;
            }
            getc_(); return;
        }
        if (c == '&' && d == '&') { getc_(); op = O_AND; return; }
        if (c == '|' && d == '|') { getc_(); op = O_OR; return; }
        if (c == '+' && d == '+') { getc_(); op = O_INC; return; }
        if (c == '-' && d == '-') { getc_(); op = O_DEC; return; }
    }
}
static uint8_t isop(uint8_t o) { return tok == T_OP && op == o; }

/* ================================================================ codigo */
enum {
    C_K, C_STR, C_PSTR, C_0, C_1,
    C_LV, C_SV, C_LA, C_SA, C_INC, C_ARGA,
    C_ADD, C_SUB, C_MUL, C_DIV, C_MOD, C_POW, C_NEG,
    C_EQ, C_NE, C_LT, C_LE, C_GT, C_GE, C_NOT, C_BOOL,
    C_JMP, C_JZ, C_JNZ, C_DUP, C_POP, C_PRINT, C_PVAL,
    C_CALL, C_RET, C_LEN, C_SCL, C_SQRT, C_HALT
};
#define PSZ ((uint8_t)sizeof(void *))
static uint8_t clen_(uint8_t c)
{
    switch (c) {
    case C_K: case C_STR: case C_PSTR: return 1 + PSZ;
    case C_LV: case C_SV: case C_LA: case C_SA: case C_ARGA: return 2;
    case C_INC: case C_JMP: case C_JZ: case C_JNZ: return 3;
    case C_CALL: return 5;
    }
    return 1;
}

typedef struct kc { num *n; uint16_t base; char s[1]; } kc;

static uint8_t *cb;              /* el codigo que se esta armando */
static uint16_t cn, ccap;
static void emit(uint8_t b)
{
    if (cn == ccap) { ccap += 64; cb = zrealloc(cb, ccap); }
    cb[cn++] = b;
}
static void emit2(uint8_t a, uint8_t b) { emit(a); emit(b); }
static void emitw(uint16_t w) { emit(w); emit(w >> 8); }
static void emitp(void *p) { uint8_t k; void *q = p; for (k = 0; k < PSZ; k++) emit(((uint8_t *)&q)[k]); }
static void patch(uint16_t at, uint16_t to) { cb[at] = to; cb[at + 1] = to >> 8; }
static void *getp(uint8_t *c) { void *p; memcpy(&p, c, PSZ); return p; }

/* libera las constantes y cadenas de un codigo */
static void freecode(uint8_t *c, uint16_t n)
{
    uint16_t i = 0;
    while (i < n) {
        uint8_t o = c[i];
        if (o == C_K) { kc *k = getp(c + i + 1); nfree(k->n); zfree(k); }
        else if (o == C_STR || o == C_PSTR) zfree(getp(c + i + 1));
        i += clen_(o);
    }
    zfree(c);
}

/* ================================================================ traductor */
static uint8_t indef;            /* traduciendo una funcion */
static uint8_t nest;             /* llaves abiertas */
static uint8_t topasg;           /* la ultima operacion fue una asignacion */
typedef uint16_t LV;             /* tipo (byte alto: 0 valor en la pila, 1 variable, 2 elemento con el indice en la pila) y nombre */
#define LVK(l) ((uint8_t)((l) >> 8))
#define LVID(l) ((uint8_t)(l))
#define MKLV(k, id) ((LV)(((uint16_t)(k) << 8) | (id)))
#define LV_VAL 0
#define LV_VAR 1
#define LV_ARR 2

static void synerr(void) { err(0); }
static void expect(uint8_t o) { if (!isop(o)) synerr(); next(); }
static void skipnl(void) { while (tok == T_NL) next(); }

static void rv(LV l)             /* que el valor quede en la pila */
{
    if (LVK(l) == 3) synerr();
    if (LVK(l) == LV_VAR) emit2(C_LV, LVID(l));
    else if (LVK(l) == LV_ARR) emit2(C_LA, LVID(l));
}
static LV val(void) { return MKLV(LV_VAL, 0); }

static LV p_or(void);
static void expr(void) { rv(p_or()); }

static uint8_t argctx;           /* al principio de un argumento: a[] vale */
#define LV_ARG 3                 /* a[] como argumento (ya se emitio C_ARGA) */

static void p_args(uint8_t id)
{
    uint8_t n = 0;
    uint16_t mask = 0;
    next();                                    /* despues de ( */
    if (!isop(')')) {
        for (;;) {
            LV l;
            if (n == 16) err("too many arguments");
            argctx = 1;
            l = p_or();
            argctx = 0;
            if (LVK(l) == LV_ARG) mask |= 1 << n;
            else rv(l);
            n++;
            if (isop(')')) break;
            expect(',');
            skipnl();
        }
    }
    next();
    emit(C_CALL); emit(id); emit(n); emitw(mask);
}

static void emitk(const char *s)
{
    kc *k = zalloc(sizeof(kc) + strlen(s));
    strcpy(k->s, s);
    k->n = 0; k->base = 0;
    emit(C_K); emitp(k);
}

static void builtin(uint8_t c)
{
    next();
    expect('(');
    expr();
    expect(')');
    emit(c);
}

static LV p_primary(void)
{
    LV l = val();
    uint8_t ac = argctx;
    argctx = 0;
    switch (tok) {
    case T_NUM:
        emitk(tbuf); next(); break;
    case T_OP:
        if (op != '(') synerr();
        next(); expr(); expect(')');
        break;
    case T_NAME: {
        uint8_t id = lookup(tbuf);
        next();
        if (isop('(')) { p_args(id); break; }
        if (isop('[')) {
            next();
            if (isop(']') && ac) { next(); emit2(C_ARGA, id); l = MKLV(LV_ARG, 0); break; }
            expr(); expect(']');
            l = MKLV(LV_ARR, id); break;
        }
        l = MKLV(LV_VAR, id); break;
    }
    case T_SCALE:
        next();
        if (isop('(')) { next(); expr(); expect(')'); emit(C_SCL); break; }
        l = MKLV(LV_VAR, V_SCALE); break;
    case T_IBASE: next(); l = MKLV(LV_VAR, V_IBASE); break;
    case T_OBASE: next(); l = MKLV(LV_VAR, V_OBASE); break;
    case T_LAST:  next(); l = MKLV(LV_VAR, V_LAST); break;
    case T_LENGTH: builtin(C_LEN); break;
    case T_SQRT:   builtin(C_SQRT); break;
    default: synerr();
    }
    topasg = 0;
    return l;
}

/* ++ y -- */
static LV p_inc(void)
{
    LV l;
    if (isop(O_INC) || isop(O_DEC)) {
        uint8_t d = op == O_DEC;
        next();
        l = p_primary();
        if (LVK(l) != LV_VAR && LVK(l) != LV_ARR) synerr();
        emit(C_INC); emit(d | (LVK(l) == LV_ARR ? 4 : 0)); emit(LVID(l));
        topasg = 0;
        return val();
    }
    l = p_primary();
    if ((isop(O_INC) || isop(O_DEC)) && (LVK(l) == LV_VAR || LVK(l) == LV_ARR)) {
        uint8_t d = op == O_DEC;
        next();
        emit(C_INC); emit(d | 2 | (LVK(l) == LV_ARR ? 4 : 0)); emit(LVID(l));
        topasg = 0;
        return val();
    }
    return l;
}
static LV p_unary(void)
{
    if (isop('-')) {
        next();
        rv(p_unary());
        emit(C_NEG); topasg = 0;
        return val();
    }
    return p_inc();
}
static LV p_pow(void)
{
    LV l = p_unary();
    if (isop('^')) {
        rv(l); next();
        rv(p_pow());
        emit(C_POW); topasg = 0;
        return val();
    }
    return l;
}
static LV p_mul(void)
{
    LV l = p_pow();
    while (isop('*') || isop('/') || isop('%')) {
        uint8_t c = op == '*' ? C_MUL : op == '/' ? C_DIV : C_MOD;
        rv(l); next();
        rv(p_pow());
        emit(c); topasg = 0; l = val();
    }
    return l;
}
static LV p_add(void)
{
    LV l = p_mul();
    while (isop('+') || isop('-')) {
        uint8_t c = op == '+' ? C_ADD : C_SUB;
        rv(l); next();
        rv(p_mul());
        emit(c); topasg = 0; l = val();
    }
    return l;
}
static LV p_assign(void)
{
    LV l = p_add();
    if (tok == T_OP && (op == '=' || (op >= O_ADDA && op <= O_POWA))) {
        uint8_t o = op, c = 0;
        if (LVK(l) != LV_VAR && LVK(l) != LV_ARR) synerr();
        next();
        if (o != '=') {
            static const uint8_t m[] = { C_ADD, C_SUB, C_MUL, C_DIV, C_MOD, C_POW };
            c = m[o - O_ADDA];
            if (LVK(l) == LV_ARR) { emit(C_DUP); emit2(C_LA, LVID(l)); }
            else emit2(C_LV, LVID(l));
        }
        rv(p_assign());
        if (c) emit(c);
        emit2(LVK(l) == LV_ARR ? C_SA : C_SV, LVID(l));
        topasg = 1;
        return val();
    }
    return l;
}
static LV p_rel(void)
{
    LV l = p_assign();
    for (;;) {
        uint8_t c;
        if (tok != T_OP) break;
        switch (op) {
        case '<': c = C_LT; break; case '>': c = C_GT; break;
        case O_LE: c = C_LE; break; case O_GE: c = C_GE; break;
        case O_EQ: c = C_EQ; break; case O_NE: c = C_NE; break;
        default: return l;
        }
        rv(l); next();
        rv(p_assign());
        emit(c); topasg = 0; l = val();
    }
    return l;
}
static LV p_not(void)
{
    if (isop('!')) {
        next();
        rv(p_not());
        emit(C_NOT); topasg = 0;
        return val();
    }
    return p_rel();
}
static LV p_and(void)
{
    LV l = p_not();
    while (isop(O_AND)) {
        uint16_t at;
        rv(l); next(); skipnl();
        emit(C_BOOL); emit(C_DUP); emit(C_JZ); at = cn; emitw(0);
        emit(C_POP);
        rv(p_not());
        emit(C_BOOL);
        patch(at, cn);
        topasg = 0; l = val();
    }
    return l;
}
static LV p_or(void)
{
    LV l = p_and();
    while (isop(O_OR)) {
        uint16_t at;
        rv(l); next(); skipnl();
        emit(C_BOOL); emit(C_DUP); emit(C_JNZ); at = cn; emitw(0);
        emit(C_POP);
        rv(p_and());
        emit(C_BOOL);
        patch(at, cn);
        topasg = 0; l = val();
    }
    return l;
}

/* ---------------------------------------------------------------- ordenes */
typedef struct loop { uint16_t cont; uint16_t brk; struct loop *up; } loop;  /* brk: cadena de saltos por arreglar */
static loop *lp;

static void stmt(void);

/* print a, "texto", b: los textos con \n \t ... */
static void escape(char *s)
{
    char *d = s;
    while (*s) {
        if (*s == '\\' && s[1]) {
            s++;
            switch (*s) {
            case 'n': *d++ = '\n'; break; case 't': *d++ = '\t'; break;
            case 'a': *d++ = 7; break;   case 'b': *d++ = 8; break;
            case 'f': *d++ = 12; break;  case 'r': *d++ = 13; break;
            case 'q': *d++ = '"'; break; case 'e': *d++ = 27; break;
            case '\\': *d++ = '\\'; break;
            default: *d++ = '\\'; *d++ = *s;
            }
            s++;
        } else *d++ = *s++;
    }
    *d = 0;
}
static void emitstr(uint8_t c, uint8_t esc)
{
    char *s = zstrdup(tbuf ? tbuf : "");
    if (esc) escape(s);
    emit(c); emitp(s);
}

static uint8_t atenl;            /* un if dentro de llaves se comio los saltos de linea */
static void body(void)           /* una orden despues de if/while/for: puede venir en otra linea */
{
    skipnl();
    stmt();
}

static void stmt(void)
{
    switch (tok) {
    case T_NL: case T_EOF:
        return;
    case T_OP:
        if (op == ';') return;
        if (op == '{') {
            nest++;
            next();
            for (;;) {
                while (tok == T_NL || isop(';')) next();
                if (isop('}')) break;
                if (tok == T_EOF) synerr();
                atenl = 0;
                stmt();
                if (!isop('}') && !isop(';') && tok != T_NL && !atenl) synerr();
            }
            nest--;
            next();
            return;
        }
        break;
    case T_STR:
        emitstr(C_PSTR, 0); next(); return;
    case T_PRINT:
        next();
        for (;;) {
            if (tok == T_STR) { emitstr(C_PSTR, 1); next(); }
            else { expr(); emit(C_PVAL); }
            if (!isop(',')) break;
            next();
        }
        return;
    case T_IF: {
        uint16_t at, at2;
        next(); expect('('); expr(); expect(')');
        emit(C_JZ); at = cn; emitw(0);
        body();
        if (tok == T_ELSE || (nest && tok == T_NL)) {
            /* else: en la misma linea, o (dentro de llaves) en la siguiente */
            if (tok == T_NL) {
                /* mirar si viene else sin perder la orden siguiente: los saltos de
                   linea dentro de llaves no importan */
                skipnl();
                if (tok != T_ELSE) { patch(at, cn); atenl = 1; return; }
            }
            next();
            emit(C_JMP); at2 = cn; emitw(0);
            patch(at, cn);
            body();
            patch(at2, cn);
        } else patch(at, cn);
        return;
    }
    case T_WHILE: {
        loop L;
        uint16_t top = cn, at;
        next(); expect('('); expr(); expect(')');
        emit(C_JZ); at = cn; emitw(0);
        L.cont = top; L.brk = 0; L.up = lp; lp = &L;
        body();
        emit(C_JMP); emitw(top);
        patch(at, cn);
        while (L.brk) { uint16_t nx = cb[L.brk] | (cb[L.brk + 1] << 8); patch(L.brk, cn); L.brk = nx; }
        lp = L.up;
        return;
    }
    case T_FOR: {
        loop L;
        uint16_t lcond, lincr, atz = 0, atb;
        next(); expect('(');
        if (!isop(';')) { LV l = p_or(); rv(l); emit(C_POP); }
        expect(';');
        lcond = cn;
        if (!isop(';')) { expr(); emit(C_JZ); atz = cn; emitw(0); }
        expect(';');
        emit(C_JMP); atb = cn; emitw(0);
        lincr = cn;
        if (!isop(')')) { expr(); emit(C_POP); }
        expect(')');
        emit(C_JMP); emitw(lcond);
        patch(atb, cn);
        L.cont = lincr; L.brk = 0; L.up = lp; lp = &L;
        body();
        emit(C_JMP); emitw(lincr);
        if (atz) patch(atz, cn);
        while (L.brk) { uint16_t nx = cb[L.brk] | (cb[L.brk + 1] << 8); patch(L.brk, cn); L.brk = nx; }
        lp = L.up;
        return;
    }
    case T_BREAK:
        if (!lp) err("break outside a loop");
        next();
        emit(C_JMP); { uint16_t at = cn; emitw(lp->brk); lp->brk = at; }
        return;
    case T_CONTINUE:
        if (!lp) err("continue outside a loop");
        next();
        emit(C_JMP); emitw(lp->cont);
        return;
    case T_QUIT:
        out_flush(); plat_exit();
        return;
    case T_HALT:
        next(); emit(C_HALT); return;
    case T_RETURN:
        if (!indef) err("return outside a function");
        next();
        if (tok == T_NL || tok == T_EOF || isop(';') || isop('}')) emit(C_0);
        else expr();
        emit(C_RET);
        return;
    case T_LIMITS:
        next();
        outs("BC_BASE_MAX     = 1000\nBC_DIM_MAX      = 16384\nBC_SCALE_MAX    = 9999\nBC_STRING_MAX   = 65535\n");
        return;
    default:
        break;
    }
    /* una expresion: se muestra, salvo que sea una asignacion */
    topasg = 0;
    expr();
    emit(topasg ? C_POP : C_PRINT);
}

/* ---------------------------------------------------------------- define */
static void p_define(void)
{
    uint8_t id, ids[40], fl[40], np = 0, na = 0, k;
    fn *f;
    next();
    if (tok != T_NAME) synerr();
    id = lookup(tbuf);
    next(); expect('(');
    while (!isop(')')) {
        if (tok != T_NAME || np == 40) synerr();
        ids[np] = lookup(tbuf); fl[np] = 0;
        next();
        if (isop('[')) { next(); expect(']'); fl[np] = 0x80; }
        np++;
        if (isop(',')) next(); else if (!isop(')')) synerr();
    }
    next(); skipnl();
    if (!isop('{')) synerr();
    next(); skipnl();
    while (tok == T_AUTO) {
        next();
        for (;;) {
            if (tok != T_NAME || np + na == 40) synerr();
            ids[np + na] = lookup(tbuf); fl[np + na] = 0;
            next();
            if (isop('[')) { next(); expect(']'); fl[np + na] = 0x80; }
            na++;
            if (!isop(',')) break;
            next();
        }
        if (isop(';') || tok == T_NL) next(); else synerr();
        skipnl();
    }
    /* el cuerpo: como un bloque, sin la llave de apertura */
    indef = 1; nest = 1;
    for (;;) {
        while (tok == T_NL || isop(';')) next();
        if (isop('}')) break;
        if (tok == T_EOF) synerr();
        atenl = 0;
        stmt();
        if (!isop('}') && !isop(';') && tok != T_NL && !atenl) synerr();
    }
    emit(C_0); emit(C_RET);
    indef = 0; nest = 0;
    f = zalloc(sizeof(fn));
    f->np = np; f->na = na;
    f->ids = zalloc(np + na + 1); memcpy(f->ids, ids, np + na);
    f->fl = zalloc(np + na + 1); memcpy(f->fl, fl, np + na);
    f->code = cb; f->clen = cn;
    cb = 0; cn = ccap = 0;
    if (names[id]->f) {
        fn *o = names[id]->f;
        freecode(o->code, o->clen); zfree(o->ids); zfree(o->fl); zfree(o);
    }
    names[id]->f = f;
    (void)k;
    next();                                    /* despues de } */
}

/* ================================================================ maquina */
static num *vs[VSTK];
static uint16_t vsp;
static arr *as_[ASTK];
static uint8_t asp;
typedef struct { uint8_t id, isarr; } bnd;
static bnd bs[BSTK];
static uint8_t bsp, depth;

static void push(num *n) { if (vsp == VSTK) err("expression too complex"); vs[vsp++] = n; }
static num *pop(void) { return vs[--vsp]; }

static arr *anew(void) { arr *a = zalloc(sizeof(arr)); a->n = 0; a->e = 0; return a; }
static void afree(arr *a)
{
    uint16_t i;
    if (!a) return;
    for (i = 0; i < a->n; i++) nfree(a->e[i]);
    if (a->e) zfree(a->e);
    zfree(a);
}
static arr *acopy(arr *a)
{
    arr *r = anew();
    uint16_t i;
    if (!a || !a->n) return r;
    r->e = zalloc(a->n * sizeof(num *));
    r->n = a->n;
    for (i = 0; i < a->n; i++) r->e[i] = a->e[i] ? nref(a->e[i]) : 0;
    return r;
}
static arr *aget(uint8_t id) { acell *c = names[id]->a; if (!c->a) c->a = anew(); return c->a; }

static void aset(arr *ar, uint16_t i, num *v)   /* se queda con v */
{
    if (i >= ar->n) {
        uint16_t nn = i + 1 + (i >> 2), k;
        if (nn > MAXIDX + 1) nn = MAXIDX + 1;
        ar->e = zrealloc(ar->e, nn * sizeof(num *));
        for (k = ar->n; k < nn; k++) ar->e[k] = 0;
        ar->n = nn;
    }
    nfree(ar->e[i]); ar->e[i] = v;
}
static uint16_t index_(num *n)
{
    int32_t i = ntoi(n);
    if (i < 0 || i > MAXIDX) err("array subscript out of range");
    return (uint16_t)i;
}

static void setspecial(uint8_t id, num *v)
{
    int32_t i = ntoi(v);
    if (id == V_SCALE) {
        if (i < 0) err("negative scale");
        if (i > MAXSCALE) i = MAXSCALE;
        scale = i;
    } else if (id == V_IBASE) {
        if (i < 2) i = 2;
        if (i > 16) i = 16;
        ibase = i;
    } else if (id == V_OBASE) {
        if (i < 2) i = 2;
        if (i > 1000) i = 1000;
        obase = i;
    }
}
static void setvar(uint8_t id, num *v)    /* se queda con v */
{
    vcell *c = names[id]->v;
    if (id < V_LAST) {
        setspecial(id, v);
        nfree(v);
        v = nfromu(id == V_SCALE ? scale : id == V_IBASE ? ibase : obase);
    }
    nfree(c->v);
    c->v = v;
}
static num *getvar(uint8_t id)
{
    num *v = names[id]->v->v;
    return v ? nref(v) : nref(zero);
}

/* tapar y destapar nombres en una llamada */
static void bind(uint8_t id, uint8_t isarr, void *val)
{
    if (bsp == BSTK) err("too many local names");
    bs[bsp].id = id; bs[bsp].isarr = isarr; bsp++;
    if (isarr) {
        acell *c = zalloc(sizeof(acell));
        c->a = val; c->up = names[id]->a; names[id]->a = c;
    } else {
        vcell *c = zalloc(sizeof(vcell));
        c->v = val; c->up = names[id]->v; names[id]->v = c;
    }
}
static void unbind(uint8_t to)
{
    while (bsp > to) {
        bnd *b = &bs[--bsp];
        name *n = names[b->id];
        if (b->isarr) { acell *c = n->a; n->a = c->up; afree(c->a); zfree(c); }
        else {
            vcell *c = n->v; n->v = c->up; nfree(c->v); zfree(c);
            if (b->id < V_LAST && n->v->v) setspecial(b->id, n->v->v);
            else if (b->id < V_LAST) setspecial(b->id, zero);
        }
    }
}

static num *k2num(kc *k)
{
    if (!k->n || k->base != ibase) {
        nfree(k->n);
        k->n = 0;
        k->n = str2num(k->s, ibase);
        k->base = ibase;
    }
    return nref(k->n);
}

static uint16_t cnt;
static void exec(uint8_t *c);

static void call(uint8_t id, uint8_t nargs, uint16_t mask)
{
    fn *f = names[id]->f;
    uint8_t i, b0 = bsp;
    if (!f) {
        static char m[48];
        strcpy(m, "function "); strncat(m, names[id]->s, 30); strcat(m, " not defined");
        err(m);
    }
    if (nargs != f->np) err("parameter number mismatch");
    for (i = 0; i < nargs; i++)
        if (((mask >> i) & 1) != (f->fl[i] >> 7)) err("parameter type mismatch");
    if (depth == MAXDEPTH || stack_low()) err("too many nested calls");
    /* los argumentos salen al reves */
    {
        uint8_t nv = 0, na = 0;
        for (i = 0; i < nargs; i++) { if (f->fl[i]) na++; else nv++; }
        if (nv > vsp || na > asp) err("internal stack");
        {
            uint16_t vi = vsp - nv; uint8_t ai = asp - na;
            for (i = 0; i < nargs; i++) {
                if (f->fl[i]) bind(f->ids[i], 1, as_[ai++]);
                else bind(f->ids[i], 0, vs[vi++]);
            }
            vsp -= nv; asp -= na;
        }
    }
    for (i = 0; i < f->na; i++) {
        uint8_t k = f->np + i;
        if (f->fl[k]) bind(f->ids[k], 1, anew());
        else bind(f->ids[k], 0, 0);
    }
    depth++;
    exec(f->code);                             /* deja el valor en la pila */
    depth--;
    unbind(b0);
}

static uint8_t halted;
static void exec(uint8_t *c)
{
    uint8_t *pc = c;
    num *a, *b, *r;
    for (;;) {
        uint8_t o = *pc++;
        if (!++cnt && check_break()) err("interrupted");
        switch (o) {
        case C_K: push(k2num(getp(pc))); pc += PSZ; break;
        case C_PSTR: { char *s = getp(pc); pc += PSZ; while (*s) outc(*s++); break; }
        case C_0: push(nref(zero)); break;
        case C_1: push(nref(one)); break;
        case C_LV: push(getvar(*pc++)); break;
        case C_SV:
            a = pop(); setvar(*pc, nref(a));
            if (*pc < V_LAST) { nfree(a); push(getvar(*pc)); } else push(a);
            pc++;
            break;
        case C_LA: {
            arr *ar = aget(*pc++);
            uint16_t i;
            a = pop(); i = index_(a); nfree(a);
            push(i < ar->n && ar->e[i] ? nref(ar->e[i]) : nref(zero));
            break;
        }
        case C_SA: {
            arr *ar = aget(*pc++);
            r = pop(); a = pop();
            aset(ar, index_(a), nref(r)); nfree(a);
            push(r);
            break;
        }
        case C_INC: {
            uint8_t f = *pc++, id = *pc++;
            num *old, *nw;
            uint16_t i = 0;
            arr *ar = 0;
            if (f & 4) {
                ar = aget(id);
                a = pop(); i = index_(a); nfree(a);
                old = i < ar->n && ar->e[i] ? nref(ar->e[i]) : nref(zero);
            } else old = getvar(id);
            nw = nadd(old, one, f & 1);
            if (f & 4) aset(ar, i, nref(nw)); else setvar(id, nref(nw));
            if (f & 2) { push(old); nfree(nw); }
            else if (f & 4) { nfree(old); push(nw); }
            else { nfree(old); nfree(nw); push(getvar(id)); }
            break;
        }
        case C_ARGA: {
            if (asp == ASTK) err("too many array arguments");
            as_[asp++] = acopy(aget(*pc++));
            break;
        }
        case C_ADD: case C_SUB: case C_MUL: case C_DIV: case C_MOD: case C_POW:
            b = pop(); a = pop();
            switch (o) {
            case C_ADD: r = nadd(a, b, 0); break;
            case C_SUB: r = nadd(a, b, 1); break;
            case C_MUL: r = nmul(a, b, scale); break;
            case C_DIV: r = ndiv(a, b, scale); break;
            case C_MOD: if (niszero(b)) err("modulo by zero"); r = nmod(a, b, scale); break;
            default:
                if (b->scl && !niszero(b)) { /* GNU avisa; aqui se corta en silencio */ }
                r = npow(a, b, scale); break;
            }
            nfree(a); nfree(b); push(r);
            break;
        case C_NEG:
            a = pop();
            if (niszero(a)) { push(a); break; }
            r = nalloc(a->len, a->scl); memcpy(DP(r), DP(a), a->len + a->scl);
            r->neg = !a->neg; nfree(a); push(r);
            break;
        case C_EQ: case C_NE: case C_LT: case C_LE: case C_GT: case C_GE: {
            int8_t cc, t;
            b = pop(); a = pop();
            cc = ncmp(a, b);
            nfree(a); nfree(b);
            switch (o) {
            case C_EQ: t = cc == 0; break; case C_NE: t = cc != 0; break;
            case C_LT: t = cc < 0; break;  case C_LE: t = cc <= 0; break;
            case C_GT: t = cc > 0; break;  default: t = cc >= 0;
            }
            push(nref(t ? one : zero));
            break;
        }
        case C_NOT: a = pop(); push(nref(niszero(a) ? one : zero)); nfree(a); break;
        case C_BOOL: a = pop(); push(nref(niszero(a) ? zero : one)); nfree(a); break;
        case C_JMP: pc = c + (pc[0] | (pc[1] << 8)); break;
        case C_JZ: case C_JNZ: {
            uint8_t z;
            a = pop(); z = niszero(a); nfree(a);
            if (z == (o == C_JZ)) pc = c + (pc[0] | (pc[1] << 8)); else pc += 2;
            break;
        }
        case C_DUP: a = vs[vsp - 1]; push(nref(a)); break;
        case C_POP: nfree(pop()); break;
        case C_PRINT:
            a = pop(); nprint(a); outc('\n');
            setvar(V_LAST, a);
            break;
        case C_PVAL:
            a = pop(); nprint(a);
            setvar(V_LAST, a);
            break;
        case C_CALL: {
            uint8_t id = pc[0], n = pc[1];
            uint16_t m = pc[2] | (pc[3] << 8);
            pc += 4;
            call(id, n, m);
            if (halted) return;
            break;
        }
        case C_RET: return;
        case C_LEN: {
            uint16_t l;
            a = pop();
            if (a->len == 0) l = a->scl ? a->scl : 1;
            else l = a->len + a->scl;
            nfree(a); push(nfromu(l));
            break;
        }
        case C_SCL: a = pop(); push(nfromu(a->scl)); nfree(a); break;
        case C_SQRT: a = pop(); r = nsqrt(a, scale); nfree(a); push(r); break;
        case C_HALT: halted = 1; return;
        default: err("bad code");
        }
    }
}

/* ================================================================ arriba */
#include "lib.h"
static const char *lp_;          /* leyendo la biblioteca */
static char **files;
static uint8_t nfiles, fidx;

static void err(const char *m)
{
    uint8_t wasnl = tok == T_NL;
    out_c(0);                                  /* (nada: que la salida siga en orden) */
    if (col) outc('\n');
    if (!m) { outs("Syntax error on line "); outu(lineno - wasnl); outc('\n'); }
    else {
        if (m[0] == ' ') outs(m + 1); else { outs("Runtime error: "); outs(m); }
        outc('\n');
    }
    /* el resto de la linea no sirve */
    if (!m) {
        if (!wasnl) { int16_t c; while ((c = getc_()) >= 0 && c != '\n') ; }
        tok = T_NL;
    }
    longjmp(jtop, 1);
}

static int16_t srcc(void)
{
    if (lp_) {
        if (*lp_) return (uint8_t)*lp_++;
        lp_ = 0;
        return '\n';
    }
    while (fidx < nfiles && !infile) {
        if (file_open(files[fidx])) { outs("File "); outs(files[fidx]); outs(" not found\n"); }
        else infile = 1;
        fidx++;
    }
    return rawc();
}

static void recover(void)
{
    unbind(0);
    depth = 0;
    while (vsp) nfree(vs[--vsp]);
    while (asp) afree(as_[--asp]);
    if (cb) { freecode(cb, cn); cb = 0; cn = ccap = 0; }
    indef = 0; nest = 0; lp = 0; halted = 0; argctx = 0;
}

static uint8_t have;             /* tok ya es el principio de la orden que sigue */
static void run(void)
{
    setjmp(jtop);
    recover();
    have = 0;
    for (;;) {
        if (!have) next();
        have = 0;
        if (tok == T_EOF) return;
        if (tok == T_NL || isop(';')) continue;
        if (tok == T_DEFINE) {
            p_define();
            if (!(tok == T_NL || tok == T_EOF || isop(';'))) have = 1;
        } else {
            atenl = 0;
            stmt();
            if (!(tok == T_NL || tok == T_EOF || isop(';') || atenl)) synerr();
            emit(C_RET);
            exec(cb);
            freecode(cb, cn); cb = 0; cn = ccap = 0;
            while (vsp) nfree(vs[--vsp]);
            if (halted) return;
            if (atenl) have = 1;
        }
        if (tok == T_EOF) return;
    }
}

int bc_main(int argc, char **argv)
{
    uint8_t i, uselib = 0, quiet = 0;
    plat_init();
    heap_init();
    for (i = 0; i < 100; i++) { dv10[i] = i / 10; md10[i] = i % 10; }
    ztab_init();
    zero = nalloc(0, 0); one = nfromu(1); two = nfromu(2);
    zero->ref = one->ref = two->ref = 30000;
    lookup("scale"); lookup("ibase"); lookup("obase"); lookup("last");
    files = zalloc(argc * sizeof(char *) + 1);
    for (i = 1; i < argc; i++) {
        char *a = argv[i];
        if (a[0] == '-') {
            char *p = a + 1;
            if ((p[0] | 32) == 'v' || (p[0] == '-' && (p[1] | 32) == 'v')) {
                outs("BC 1.0 for ZOS and CP/M (OLIVEROS 2026)\n"
                     "POSIX bc with some GNU bc extensions\n");
                out_flush();
                return 0;
            }
            if (p[0] == '-' && (p[1] | 32) == 'h') p = (char *)"h";
            for (; *p; p++) {
                if (*p == 'l' || *p == 'L') uselib = 1;
                else if (*p == 'q' || *p == 'Q') quiet = 1;
                else if (*p == 'h' || *p == 'H') {
                    outs("Usage: BC [-L] [-Q] [-V] [file ...]\n"
                         "  -L  math library: s(x) c(x) a(x) l(x) e(x) j(n,x), scale=20\n"
                         "  -Q  no banner\n"
                         "  -V  version\n");
                    out_flush();
                    return 0;
                }
            }
        } else files[nfiles++] = a;
    }
    if (interactive() && !quiet && !nfiles) {
        outs("BC 1.0 for ZOS and CP/M (OLIVEROS 2026)\n");
    }
    if (uselib) lp_ = libsrc;
    run();
    out_flush();
    return 0;
}
