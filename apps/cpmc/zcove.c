/* zcove.c - parte de ZCALC que se carga de ZCALC.OVL: /UG, buscar que valor de una celda
   hace que una formula de lo pedido (como el Backsolver de 1-2-3)
   (C) OLIVEROS 2026 */
/* mk: --max-allocs-per-node 200000 */
#include "zcalc.h"

/* un numero con signo; 0 si no es */
static uint8_t getnum(const char *s, num *x)
{
    static uint8_t neg;
    neg = *s == '-';
    if (neg || *s == '+') s++;
    if (!*s || *pnum(s, x)) return 0;
    if (neg) x->m = -x->m;
    return 1;
}
/* ---- /UG: que valor de una celda hace que una formula de lo pedido. El recalculo se
   hace fuera, entre un paso y el otro, y puede cargar otra parte encima de esta: lo
   que hay que recordar va en eb */
typedef struct {
    uint8_t fc, fr, vc, vr, n;   /* la formula, la celda que cambia, los pasos */
    num goal, x0, f0, x1, old, bx, bf;   /* lo pedido; dos puntos; lo que habia; el mejor */
} gst;
#define G ((gst *)eb)
static void nabs(num *x) { if (x->m < 0) x->m = -x->m; }
static uint8_t goal1(void)
{
    static uint8_t a, b, c, d, t;
    static num g;
    static cell *x;
    curref(sb);
    if (!input("Formula cell: ", sb) || !isarg(eb, &a, &b)) return 0;
    x = find(a, b);
    if (!x || KIND(x) != K_FRM || VT(x)) { msg("Not a formula with a number"); return 0; }
    if (!input("Wanted value: ", "") || !getnum(eb, &g)) return 0;
    if (!input("By changing cell: ", "") || !isarg(eb, &c, &d)) return 0;
    x = find(c, d);
    if (x && (x->f & F_PROT)) { msg("Locked cell"); return 0; }
    if (x && KIND(x) != K_NUM) { msg("That cell must have a number"); return 0; }
    if (!x) {
        if (!(x = newcell(c, d, K_NUM, 5))) { msg("Memory full"); return 0; }
        nset(NUMP(x), 0);
    }
    G->fc = a; G->fr = b; G->vc = c; G->vr = d; G->n = 0;
    G->goal = g; G->old = G->x1 = *NUMP(x);
    return 1;
}
/* despues de cada recalculo: 1 si hay que seguir */
static uint8_t goal2(void)
{
    static cell *x;
    static num f, t, s;
    static uint8_t i, bad;
    x = find(G->fc, G->fr);
    bad = VT(x);
    nerr = 0;
    if (!bad) {
        nsub(&f, NUMP(x), &G->goal);               /* f(x1) */
        t = f; nabs(&t);
        if (!G->n || ncmp(&t, &G->bf) < 0) { G->bf = t; G->bx = G->x1; }
        if (!f.m) goto end;
        if (!G->n) {                               /* el segundo punto: 1 % mas alla */
            nset(&s, 101); nset(&t, 100); ndiv(&s, &s, &t);
            nmul(&t, &G->x1, &s);
            if (!t.m) nset(&t, 1);
        } else {                                   /* secante */
            nsub(&s, &f, &G->f0);
            if (!s.m) goto end;
            nsub(&t, &G->x1, &G->x0);
            nmul(&t, &t, &f); ndiv(&t, &t, &s);
            nsub(&t, &G->x1, &t);
            if (nerr || !ncmp(&t, &G->x1)) goto end;
        }
        G->x0 = G->x1; G->f0 = f;
    } else {                                       /* se salio: a mitad de camino */
        if (!G->n) goto end;
        nadd(&t, &G->x1, &G->x0); nset(&s, 2); ndiv(&t, &t, &s);
    }
    G->x1 = t;
    if (++G->n < 50) {
        *NUMP(find(G->vc, G->vr)) = t;
        CHANGED();
        return 1;
    }
end:
    /* sirve si queda a menos de una millonesima de lo pedido */
    t = G->goal; nabs(&t);
    nset(&s, 1);
    if (ncmp(&t, &s) < 0) t = s;
    t.e -= 6;
    i = (bad && !G->n) || ncmp(&G->bf, &t) > 0;
    x = find(G->vc, G->vr);
    *NUMP(x) = i ? G->old : G->bx;
    CHANGED();
    if (i) msg("No solution found");
    else {
        refname(sb, G->vc, G->vr, 0);
        strcat(sb, " was ");
        s = G->old;
        i = strlen(sb);
        if (!nplain(sb + i, &s, -1, 22)) nsci(sb + i, &s, 22);
        cc = G->vc; cr = G->vr;
        msg(sb);
    }
    return 0;
}

void ovl_entry(uint8_t op)
{
    ovlret = op == 1 ? goal1() : goal2();
}
