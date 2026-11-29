/* UUENCODE - un archivo (binario) en texto, para pasarlo por la consola o el correo
   UUENCODE archivo [nombre]    (sale por la pantalla: > ARCH.UUE)
   UUDECODE lo vuelve a armar.   (C) OLIVEROS 2026 */
#include "u.h"
#define E(c) ((c) ? ((c) & 077) + ' ' : '`')
static uint8_t b[45];
void umain(void)
{
    UIN *f;
    const char *nm;
    int16_t c;
    if (uargc < 1) { pstr("Usage: UUENCODE file [name]   (output to the screen: > FILE.UUE)\n"); return; }
    if (!(f = in_open(uargv[0], 1))) return;
    nm = uargc > 1 ? uargv[1] : uargv[0];
    if (strchr(nm, ':')) nm = strchr(nm, ':') + 1;
    pf("begin 644 %s\n", nm);
    for (;;) {
        uint8_t n = 0, i;
        while (n < 45 && (c = in_getc(f)) >= 0) b[n++] = c;
        if (!n) break;
        for (i = n; i < 45; i++) b[i] = 0;
        putch(E(n));
        for (i = 0; i < n; i += 3) {
            uint8_t x = b[i], y = b[i + 1], z = b[i + 2];
            putch(E(x >> 2));
            putch(E(((x << 4) & 060) | ((y >> 4) & 017)));
            putch(E(((y << 2) & 074) | ((z >> 6) & 03)));
            putch(E(z & 077));
        }
        u_nl();
        if (n < 45 || brk()) break;
    }
    pstr("`\nend\n");
}
