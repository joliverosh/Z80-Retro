/* FOLD - corta las lineas largas
   FOLD [-W n] [-S] [archivo...]    n columnas (80); -S: corta despues de un blanco
   (como fold de GNU: el tabulador va a la columna multiplo de 8)   (C) OLIVEROS 2026 */
#include "u.h"
static char buf[1024];
static uint16_t width = 80, n, col;
static uint8_t spaces;
static void out(const char *s, uint16_t k) { while (k--) { char c = *s++; if (c == '\n') putch('\r'); putch(c); } }
static uint16_t adv(uint16_t c, char ch)
{
    if (ch == '\b') return c ? c - 1 : 0;
    if (ch == '\r') return 0;
    if (ch == '\t') return c + 8 - c % 8;
    return c + 1;
}
static void fold(UIN *f)
{
    int16_t c;
    n = 0; col = 0;
    while ((c = in_getc(f)) >= 0) {
        if (c == '\n') { out(buf, n); u_nl(); n = 0; col = 0; continue; }
    again:
        col = adv(col, c);
        if (col > width) {
            if (spaces) {
                /* el ultimo blanco */
                uint16_t k = n;
                while (k && buf[k - 1] != ' ' && buf[k - 1] != '\t') k--;
                if (k) {
                    uint16_t i;
                    out(buf, k); u_nl();
                    memmove(buf, buf + k, n - k); n -= k;
                    col = 0;
                    for (i = 0; i < n; i++) col = adv(col, buf[i]);
                    goto again;
                }
            }
            if (n == 0) { buf[n++] = c; continue; }
            out(buf, n); u_nl(); n = 0; col = 0;
            goto again;
        }
        if (n < sizeof buf) buf[n++] = c;
        if (brk()) return;
    }
    out(buf, n);
}
void umain(void)
{
    uint8_t i, nf = 0;
    for (i = 0; i < uargc; i++) {
        if (isopt(uargv[i], 'W') && i + 1 < uargc) { width = atou(uargv[++i]); if (!width) width = 1; }
        else if (isopt(uargv[i], 'S')) spaces = 1;
        else if (isopt(uargv[i], 'H')) { pstr("Usage: FOLD [-W cols] [-S] [file...]\n"); return; }
    }
    for (i = 0; i < uargc; i++) {
        UIN *f;
        if (isopt(uargv[i], 'W')) { i++; continue; }
        if (uargv[i][0] == '-' && uargv[i][1]) continue;
        nf++;
        if ((f = in_open(uargv[i], 0))) { fold(f); in_close(f); }
    }
    if (!nf) { UIN *f = in_open(0, 0); fold(f); in_close(f); }
}
