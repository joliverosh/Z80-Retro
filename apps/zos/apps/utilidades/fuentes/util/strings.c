/* STRINGS - los textos legibles de un archivo (de 4 caracteres o mas)
   STRINGS [-N n] archivo...     (C) OLIVEROS 2026 */
#include "u.h"
static char buf[256];
void umain(void)
{
    uint8_t i, nf = 0, min = 4;
    for (i = 0; i < uargc; i++) if (isopt(uargv[i], 'N') && i + 1 < uargc) { min = atou(uargv[++i]); if (!min) min = 1; }
    for (i = 0; i < uargc; i++) {
        UIN *f;
        int16_t c;
        uint16_t n = 0;
        uint8_t big = 0;
        if (isopt(uargv[i], 'N')) { i++; continue; }
        nf++;
        if (!(f = in_open(uargv[i], 1))) continue;
        for (;;) {
            c = in_getc(f);
            if (c >= 0 && ((c >= 32 && c < 127) || c == '\t')) {
                if (big) putch(c);
                else {
                    buf[n++] = c;
                    if (n == sizeof buf) { uint16_t k; for (k = 0; k < n; k++) putch(buf[k]); big = 1; n = 0; }
                }
                continue;
            }
            if (big) u_nl();
            else if (n >= min) { uint16_t k; for (k = 0; k < n; k++) putch(buf[k]); u_nl(); }
            n = 0; big = 0;
            if (c < 0) break;
            if (brk()) break;
        }
        in_close(f);
    }
    if (!nf) pstr("Usage: STRINGS [-N min] file...\n");
}
