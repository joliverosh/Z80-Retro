/* FIND - busca archivos por nombre en todas las unidades
   FIND patron [d: ...]     ej.: FIND *.BAS    FIND PIP.COM    FIND *.MD A: H:
   En ZOS mira las unidades montadas; en CP/M, las que estan en uso.
   Con d: en el patron, solo esa unidad.    (C) OLIVEROS 2026 */
#include "u.h"
#ifndef __SDCC
#error solo para la Z80
#endif
#define MAXN 128
static NAME12 nm[MAXN];
static uint16_t recs[MAXN];
static uint8_t dma[128];
static uint32_t total;
static uint16_t found;
static char pat[16];

static uint16_t drives(void)            /* las unidades que hay (bit 0 = A:) */
{
    uint16_t v = 0;
    uint8_t d;
    static uint8_t b[128];
    if (iszos()) {
        bdos(26, (uint16_t)b);
        for (d = 0; d < 16; d++) { bdos(0xDA, d); if (b[0]) v |= 1 << d; }
    } else v = bdos(24, 0) | (1 << (bdos(25, 0) & 0x0F));
    return v;
}
static void sortn(uint8_t n)
{
    uint8_t i, j;
    NAME12 t;
    uint16_t r;
    for (i = 1; i < n; i++)
        for (j = i; j > 0 && memcmp(nm[j - 1] + 1, nm[j] + 1, 11) > 0; j--) {
            memcpy(t, nm[j], 12); memcpy(nm[j], nm[j - 1], 12); memcpy(nm[j - 1], t, 12);
            r = recs[j]; recs[j] = recs[j - 1]; recs[j - 1] = r;
        }
}
/* los que casan, con su tamano, en una sola pasada por el directorio: todas
   las extensiones (ex y s2 = ?); el tamano es (s2*32+ex)*128+rc de la ultima */
static void search(uint8_t d)
{
    FCB f;
    char spec[20];
    uint8_t n = 0, i, r, over = 0;
    spec[0] = 'A' + d; spec[1] = ':'; strcpy(spec + 2, pat);
    if (!mkfcb(&f, spec)) { pstr("Bad pattern\n"); u_exit(); }
    f.ex = '?'; f.s2 = '?';
    bdos(26, (uint16_t)dma);
    r = bdos(17, (uint16_t)&f);
    while (r != 0xFF) {
        uint8_t *e = dma + (r & 3) * 32, k;
        uint16_t sz = (((uint16_t)(e[14] & 0x3F) << 5 | (e[12] & 0x1F)) << 7) + e[15];
        for (k = 0; k < n; k++) {
            uint8_t j;
            for (j = 0; j < 11 && nm[k][j + 1] == (e[j + 1] & 0x7F); j++) ;
            if (j == 11) break;
        }
        if (k == n) {
            if (n < MAXN) { nm[n][0] = d + 1; for (k = 0; k < 11; k++) nm[n][k + 1] = e[k + 1] & 0x7F; recs[n] = sz; n++; }
            else over = 1;
        } else if (sz > recs[k]) recs[k] = sz;
        r = bdos(18, 0);
    }
    sortn(n);
    for (i = 0; i < n; i++) {
        FCB g;
        char s[16];
        uint16_t kb = (recs[i] + 7) / 8;
        nm2fcb(nm[i], &g);
        fname(&g, s);
        pf("%5uK  %s\n", kb, s);
        total += kb; found++;
        if (brk()) u_exit();
    }
    if (over) pf("(%c: more than %u, not all shown)\n", 'A' + d, MAXN);
}
void umain(void)
{
    uint16_t v = 0, have;
    uint8_t i, d, cur;
    const char *p = 0;
    for (i = 0; i < uargc; i++) {
        char *a = uargv[i];
        if (a[1] == ':' && !a[2] && a[0] >= 'A' && a[0] <= 'P') v |= 1 << (a[0] - 'A');
        else p = a;
    }
    if (!p) { pstr("Usage: FIND pattern [d: ...]   (* and ? allowed, e.g. FIND *.BAS)\n"); return; }
    if (p[1] == ':') { v = 1 << (up(p[0]) - 'A'); p += 2; }
    if (strlen(p) > 12) { pstr("Pattern too long\n"); return; }
    strcpy(pat, p);
    cur = bdos(25, 0) & 0x0F;
    have = drives();
    if (!v) v = have;
    for (d = 0; d < 16; d++) if (v & (1 << d)) {
        if (!(have & (1 << d))) { pf("%c: not mounted\n", 'A' + d); continue; }
        search(d);
    }
    bdos(14, cur);
    if (found > 1) pf("%5luK  %u files\n", total, found);
    else if (!found) pstr("Not found\n");
}
