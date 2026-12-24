/* zcovc.c - parte de ZCALC que se carga de ZCALC.OVL: las herramientas de /U: la suma
   de lo que hay arriba (S, ^T) y llenar una serie (F)
   (C) OLIVEROS 2026 */
/* mk: --max-allocs-per-node 200000 */
#include "zcalc.h"

/* una celda con valor numerico */
static uint8_t isval(uint8_t c, uint8_t r)
{
    static cell *x;
    x = find(c, r);
    return x && KIND(x) >= K_NUM && VT(x) != V_STR;
}
/* @SUM de los numeros seguidos de arriba, o si no hay, de los de la izquierda */
static void sum_(void)
{
    static uint8_t c, r, f;
    static cell *x;
    c = cc; r = cr;
    while (r > 1 && isval(cc, r - 1)) r--;
    if (r == cr) while (c > 1 && isval(c - 1, cr)) c--;
    if (r == cr && c == cc) { msg("No numbers above or to the left"); return; }
    strcpy(sb, "@SUM(");
    refname(sb + strlen(sb), c, r, 0);
    strcat(sb, ":");
    if (r == cr) c = cc - 1; else r = cr - 1;
    refname(sb + strlen(sb), c, r, 0);
    strcat(sb, ")");
    x = find(cc, cr);
    f = x ? x->f : 0;
    if (setcell(cc, cr, sb, 0)) msg("Memory full");
    else if ((x = find(cc, cr))) x->f = f;
}

/* ---- /UF: series */
static const char *const names[] = {
    "\014January\0February\0March\0April\0May\0June\0July\0August\0September\0October\0November\0December",
    "\007Monday\0Tuesday\0Wednesday\0Thursday\0Friday\0Saturday\0Sunday",
    "\014Enero\0Febrero\0Marzo\0Abril\0Mayo\0Junio\0Julio\0Agosto\0Septiembre\0Octubre\0Noviembre\0Diciembre",
    "\007Lunes\0Martes\0Miercoles\0Jueves\0Viernes\0Sabado\0Domingo" };
static const char *nth(uint8_t l, uint8_t i)
{
    static const char *p;
    for (p = names[l] + 1; i; i--) p += strlen(p) + 1;
    return p;
}
/* s es el nombre p? 1 entero, 2 sus tres primeras letras */
static uint8_t isname(const char *s, const char *p)
{
    static uint8_t i;
    for (i = 0; s[i]; i++) if ((s[i] & 0xDF) != (p[i] & 0xDF)) return 0;
    return !p[i] ? 1 : i == 3 ? 2 : 0;
}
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
static void fill(void)
{
    static uint8_t c1, r1, c2, r2, c, r, l, i, m, n, k, f, w;
    static char s[MAXE + 1];
    static num v, st;
    static int16_t j, d;
    static cell *x;
    static const char *p;
    curref(sb);
    if (!input("Fill range: ", sb) || !prange(eb, &c1, &r1, &c2, &r2)) return;
    celltext(find(c1, r1), sb, 60);
    if (!input("Start (number, month, day, or text ending in a number): ", sb[0] == '"' ? sb + 1 : sb) || !eb[0]) return;
    strcpy(s, eb);
    if (!input("Step: ", "1") || !getnum(eb, &st)) return;
    d = ntoi(&st);
    k = 0;                                         /* 1 numero, 2 nombre, 3 texto y numero */
    w = 0;
    if (getnum(s, &v)) k = 1;
    else {
        for (l = 0; l < 4 && !k; l++) {
            n = *names[l];
            for (i = 0; i < n && !k; i++) if ((m = isname(s, nth(l, i)))) { k = 2; j = i; break; }
            if (k) break;
        }
        if (!k) {
            for (i = strlen(s); i && isdig(s[i - 1]) && w < 4; i--) w++;
            if (!w) { msg("Can't make a series from that"); return; }
            for (j = 0, n = i; s[n]; n++) j = j * 10 + s[n] - '0';
            n = i; k = 3;
        }
    }
    for (c = c1; c <= c2; c++) for (r = r1; r <= r2 && r >= r1; r++)
        if ((x = find(c, r)) && (x->f & F_PROT)) { msg("Locked cell in the range"); return; }
    for (c = c1; c <= c2; c++)
        for (r = r1; r <= r2 && r >= r1; r++) {
            x = find(c, r);
            f = x ? x->f : 0;
            if (k == 1) {
                if (!(x = newcell(c, r, K_NUM, 5))) goto full;
                memcpy(NUMP(x), &v, 5);
                nadd(&v, &v, &st);
            } else {
                if (k == 2) {
                    p = nth(l, j);
                    strcpy(sb, p);
                    if (m == 2) sb[3] = 0;
                    for (i = 0; sb[i]; i++)        /* como la escribio: MAR, Mar o mar */
                        if (s[1] < 'a') sb[i] &= 0xDF; else if (s[0] >= 'a') sb[i] |= 0x20;
                    for (j += d; j < 0; ) j += *names[l];
                    while (j >= *names[l]) j -= *names[l];     /* (sin division) */
                } else {
                    memcpy(sb, s, n);
                    if (j < 0) j = 0;
                    for (i = ndig(j); i < w && n < 80; i++) sb[n + i - ndig(j)] = '0';
                    i = w > ndig(j) ? w - ndig(j) : 0;
                    utoa_(j, sb + n + i); sb[n + i + ndig(j)] = 0;
                    j += d;
                }
                if (setcell(c, r, sb, 1)) goto full;
                x = find(c, r);
            }
            x->f = f;
        }
    CHANGED();
    return;
full:
    CHANGED();
    msg("Memory full");
}

void ovl_entry(uint8_t op)
{
    if (op == 1) sum_(); else fill();
}
