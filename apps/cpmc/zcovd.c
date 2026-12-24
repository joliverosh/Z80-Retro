/* zcovd.c - parte de ZCALC que se carga de ZCALC.OVL: /UA, de que celdas depende una
   formula, cuales la usan y cuales forman una referencia circular
   (C) OLIVEROS 2026 */
/* mk: --max-allocs-per-node 200000 */
#include "zcalc.h"

static uint8_t ln, stop, any;

/* una linea de la lista; a pantalla llena espera una tecla */
static void line(const char *s, cell *x)
{
    if (stop) return;
    any = 1;
    if (ln == 20) {
        pstr("\n-- more -- (ESC: stop)");
        if (getk() == 27) { stop = 1; return; }
        pstr(CLS "\n\n"); ln = 0;
    }
    ln++;
    pstr("  "); pstr(s);
    for (hb = strlen(s); hb < 10; hb++) putch(' ');
    if (x) { celltext(x, sb, 64); pstr(sb); }
    pstr("\n");
}
/* la referencia que sigue en la formula t: 0 fin; deja el rango en q1-q4 */
static uint8_t q1, q2, q3, q4;
static uint8_t *t;
static uint8_t nextref(void)
{
    for (;;)
        switch (*t) {
        case TK_END: return 0;
        case TK_NUM: t += 6; break;
        case TK_REF:
            q1 = q3 = t[1] & 63; q2 = q4 = t[2]; t += 3;
            return TK_REF;
        case TK_RNG:
            q1 = t[1] & 63; q2 = t[2]; q3 = t[3] & 63; q4 = t[4]; t += 5;
            return TK_RNG;
        case TK_FN: case TK_I8: case TK_NM: t += 2; break;
        case TK_STR: t += 2 + t[1]; break;
        default: t++;
        }
}
#define INQ(x) ((x)->c >= q1 && (x)->c <= q3 && (x)->r >= q2 && (x)->r <= q4)
/* la formula y usa alguna celda marcada? */
static uint8_t usesmk(cell *y)
{
    static cell *x;
    static uint8_t h, k;
    t = TOK(y);
    while ((k = nextref())) {
        if (k == TK_REF) { x = find(q1, q2); if (x && (x->fl & F_MARK)) return 1; }
        else for (h = 0; h < NH; h++) for (x = ht[h]; x; x = x->nx) if ((x->fl & F_MARK) && INQ(x)) return 1;
    }
    return 0;
}
/* la celda x la usa alguna formula marcada? */
static uint8_t usedmk(cell *x)
{
    static cell *y;
    static uint8_t h;
    for (h = 0; h < NH; h++)
        for (y = ht[h]; y; y = y->nx)
            if (y->fl & F_MARK) { t = TOK(y); while (nextref()) if (INQ(x)) return 1; }
    return 0;
}
/* quedan marcadas las formulas de los ciclos: se quitan las que no usan ninguna marcada
   y las que ninguna marcada usa, hasta que no cambie nada */
static void cycles(void)
{
    static cell *x;
    static uint8_t ch, p;
    FOR_CELLS(x) { x->fl &= ~F_MARK; if (KIND(x) == K_FRM) x->fl |= F_MARK; }
    for (p = 0; p < 2; p++)
        do {
            ch = 0;
            FOR_CELLS(x)
                if ((x->fl & F_MARK) && !(p ? usedmk(x) : usesmk(x))) { x->fl &= ~F_MARK; ch = 1; }
        } while (ch);
}
void ovl_entry(uint8_t op)
{
    static uint8_t k, h, n;
    static cell *x, *y;
    static char b[16];
    (void)op;
    k = ask("Audit: U(ses) B(used by) C(ircular references)");
    x = find(cc, cr);
    if (k == 'U' && (!x || KIND(x) != K_FRM)) { msg("Not a formula"); return; }
    if (k == 'C') {
        if (!circ) { msg("No circular references"); return; }
        msg("Looking...");
        oflush();
        cycles();
    } else if (k != 'U' && k != 'B') return;
    ln = stop = any = 0;
    refname(b, cc, cr, 0);
    pstr(CLS);
    if (k == 'C') pstr("Formulas in a circular reference\n\n");
    else { pstr(k == 'U' ? "Cells used by " : "Formulas that use "); pstr(b); pstr("\n\n"); }
    if (k == 'U') {
        y = x;
        for (t = TOK(y); (n = nextref()); ) {
            h = refname(b, q1, q2, 0);
            if (n == TK_RNG) { b[h] = ':'; refname(b + h + 1, q3, q4, 0); x = 0; }
            else x = find(q1, q2);
            line(b, x);
        }
    } else
        for (h = 0; h < NH; h++)
            for (y = ht[h]; y; y = y->nx) {
                if (KIND(y) != K_FRM) continue;
                if (k == 'C') { n = y->fl & F_MARK; y->fl &= ~F_MARK; }
                else {
                    n = 0;
                    for (t = TOK(y); nextref(); ) if (cc >= q1 && cc <= q3 && cr >= q2 && cr <= q4) { n = 1; break; }
                }
                if (n) { refname(b, y->c, y->r, 0); line(b, y); }
            }
    if (!any) pstr("  (none)\n");
    if (!stop) { pstr("\nPress any key."); getk(); }
    pstr(CLS);
    dirty = 1;
}
