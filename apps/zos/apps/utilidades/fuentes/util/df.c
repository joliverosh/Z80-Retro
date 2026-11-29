/* DF - el espacio de cada unidad
   DF [d: ...]     sin unidades, todas las montadas (en CP/M, las que estan en uso)
   (C) OLIVEROS 2026 */
#include "u.h"
#ifndef __SDCC
#error solo para la Z80
#endif
static uint8_t b[128];
static uint16_t drives(void)
{
    uint16_t v = 0;
    uint8_t d;
    if (iszos()) {
        bdos(26, (uint16_t)b);
        for (d = 0; d < 16; d++) { bdos(0xDA, d); if (b[0]) v |= 1 << d; }
    } else v = bdos(24, 0) | (1 << (bdos(25, 0) & 0x0F));
    return v;
}
static void pk(uint32_t k, uint8_t w)       /* KB, o MB si es grande */
{
    char s[12], *p = s + 11;
    uint8_t n;
    *p = 0;
    if (k >= 100000UL) { *--p = 'M'; k = (k + 512) / 1024; } else *--p = 'K';
    do { *--p = '0' + k % 10; k /= 10; } while (k);
    for (n = strlen(p); n < w; n++) putch(' ');
    pstr(p);
}
void umain(void)
{
    uint16_t v = 0, have;
    uint8_t i, d, cur, z = iszos();
    for (i = 0; i < uargc; i++) {
        char *a = uargv[i];
        if (a[1] == ':' && a[0] >= 'A' && a[0] <= 'P') v |= 1 << (a[0] - 'A');
        else if (isopt(a, 'H') || isopt(a, 'K')) ;     /* (-h de Unix: ya sale en K y M) */
        else { pstr("Usage: DF [d: ...]\n"); return; }
    }
    cur = bdos(25, 0) & 0x0F;
    have = drives();
    if (!v) v = have;
    pstr("Drive     Size     Used     Free  Use%  Files  Device\n");
    for (d = 0; d < 16; d++) if (v & (1 << d)) {
        uint8_t *dpb, *alv, bsh;
        uint16_t dsm, drm, used = 0, k, files = 0;
        uint32_t tot, fr;
        if (!(have & (1 << d))) { pf("%c:  not mounted\n", 'A' + d); continue; }
        bdos(14, d);
        dpb = (uint8_t *)bdos(31, 0);
        bsh = dpb[2]; dsm = dpb[5] | (dpb[6] << 8); drm = dpb[7] | (dpb[8] << 8);
        alv = (uint8_t *)bdos(27, 0);
        for (k = 0; k <= dsm; k++) if (alv[k >> 3] & (0x80 >> (k & 7))) used++;
        /* archivos: las entradas del directorio con extension 0 */
        {
            FCB f;
            uint8_t r;
            memset(&f, 0, sizeof f); memset(f.f, '?', 11);
            bdos(26, (uint16_t)b);
            r = bdos(17, (uint16_t)&f);
            while (r != 0xFF) { if (b[(r & 3) * 32] != 0xE5 && !(b[(r & 3) * 32 + 12] & 0x1F) && !b[(r & 3) * 32 + 14]) files++; r = bdos(18, 0); }
        }
        tot = (uint32_t)(dsm + 1) << (bsh - 3);
        fr = (uint32_t)(dsm + 1 - used) << (bsh - 3);
        pf("%c:  ", 'A' + d);
        pk(tot, 9); pk(tot - fr, 9); pk(fr, 9);
        pf("  %3u%%  %5u  ", (uint16_t)((tot - fr) * 100 / tot), files);
        if (z) {
            bdos(26, (uint16_t)b);
            bdos(0xDA, d);
            if (b[0] == 2) pstr("flash");
            else if (b[0] == 3) pstr("RAM");
            else pf("SD%u:%u", b[1], (uint16_t)((((uint32_t)b[4] << 16) | ((uint16_t)b[3] << 8) | b[2]) >> 13));
        } else putch('-');
        (void)drm;
        u_nl();
        if (brk()) break;
    }
    bdos(14, cur);
}
