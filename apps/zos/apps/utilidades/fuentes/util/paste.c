/* PASTE - junta las lineas de varios archivos, una al lado de la otra
   PASTE [-D lista] [-S] archivo...    (- es la entrada estandar)
   -D: los separadores, por turno (\t al principio; \n \t \\ \0 = ninguno)
   -S: un archivo por linea         (C) OLIVEROS 2026 */
#include "u.h"
#define MAXF 3
static char dl[32];
static uint8_t nd = 1;
static void emit(char c) { if (c == '\n') putch('\r'); putch(c); }
static void delim(uint8_t k) { char d = dl[k % nd]; if (d) emit(d); }
void umain(void)
{
    UIN *f[MAXF];
    uint8_t eof[MAXF], i, n = 0, ser = 0;
    dl[0] = '\t';
    for (i = 0; i < uargc; i++) {
        if (isopt(uargv[i], 'S')) ser = 1;
        else if (isopt(uargv[i], 'D') && i + 1 < uargc) {
            char *s = uargv[++i];
            nd = 0;
            while (*s && nd < sizeof dl) {
                char c = *s++;
                if (c == '\\' && *s) {
                    c = *s++;
                    if (c == 'n') c = '\n'; else if (c == 't') c = '\t'; else if (c == '0') c = 0;
                }
                dl[nd++] = c;
            }
            if (!nd) { dl[0] = 0; nd = 1; }
        } else if (n == MAXF) { pstr("PASTE: at most 3 files\n"); return; }
        else {
            f[n] = in_open(uargv[i], 0);
            if (!f[n]) return;
            eof[n++] = 0;
        }
    }
    if (!n) { pstr("Usage: PASTE [-D list] [-S] file...\n"); return; }
    if (ser) {
        for (i = 0; i < n; i++) {
            int16_t c, prev = -1;
            uint8_t k = 0;
            while ((c = in_getc(f[i])) >= 0) {
                if (prev == '\n') delim(k++);
                if (c != '\n') emit(c);
                prev = c;
            }
            u_nl();
        }
        return;
    }
    for (;;) {
        uint8_t live = 0, got[MAXF];
        /* hay algo mas? se mira archivo por archivo al ir leyendo */
        for (i = 0; i < n; i++) got[i] = 0;
        for (i = 0; i < n; i++) {
            int16_t c;
            if (!eof[i]) {
                c = in_getc(f[i]);
                if (c < 0) eof[i] = 1;
                else {
                    if (!live) {
                        /* la primera linea de esta vuelta: los separadores de los anteriores */
                        uint8_t k;
                        for (k = 0; k < i; k++) delim(k);
                    }
                    live = 1; got[i] = 1;
                    while (c >= 0 && c != '\n') { emit(c); c = in_getc(f[i]); }
                    if (c < 0) eof[i] = 1;
                }
            }
            if (live && i + 1 < n) delim(i);
        }
        if (!live) break;
        u_nl();
        if (brk()) break;
    }
}
