/* FMT - rellena los parrafos hasta un ancho
   FMT [-W n] [archivo...]     n columnas (75)
   Un parrafo son las lineas seguidas con la misma sangria; las lineas en
   blanco y la sangria quedan como estan.   (C) OLIVEROS 2026 */
#include "u.h"
#define LMAX 512
static char line[LMAX], ind[LMAX], word[LMAX];
static uint16_t width = 75, col, ni;
static uint8_t inpar;
static void emitn(const char *p, uint16_t n) { while (n--) putch(*p++); }
static uint16_t indcols(const char *s, uint16_t n)
{
    uint16_t c = 0;
    while (n--) c = *s++ == '\t' ? c + 8 - c % 8 : c + 1;
    return c;
}
static void endpar(void) { if (inpar && col) u_nl(); inpar = 0; col = 0; }
static void addword(const char *w, uint16_t n)
{
    if (col && col + 1 + n > width) { u_nl(); col = 0; }
    if (!col) { emitn(ind, ni); col = indcols(ind, ni); }
    else { putch(' '); col++; }
    emitn(w, n); col += n;
}
static void fmt(UIN *f)
{
    int16_t c = 0;
    for (;;) {
        uint16_t k = 0, n;
        /* la sangria de la linea */
        while ((c = in_getc(f)) == ' ' || c == '\t') if (k < LMAX) line[k++] = c;
        if (c < 0 && !k) break;
        if (c < 0 || c == '\n') { endpar(); u_nl(); if (c < 0) break; continue; }
        if (inpar && (k != ni || memcmp(line, ind, k))) endpar();
        if (!inpar) { memcpy(ind, line, k); ni = k; inpar = 1; col = 0; }
        /* las palabras */
        /* (escrito con break: SDCC 4.2 no volvia a mirar c en el while de afuera) */
        n = 0;
        for (;;) {
            if (c < 0 || c == '\n' || c == ' ' || c == '\t') {
                if (n) { addword(word, n); n = 0; }
                if (c < 0 || c == '\n') break;
            } else if (n < LMAX) word[n++] = c;
            c = in_getc(f);
        }
        if (c < 0) break;
        if (brk()) return;
    }
    endpar();
}
void umain(void)
{
    uint8_t i, nf = 0;
    for (i = 0; i < uargc; i++) {
        UIN *f;
        if (isopt(uargv[i], 'W') && i + 1 < uargc) { width = atou(uargv[++i]); if (width < 10) width = 10; continue; }
        if (isopt(uargv[i], 'H')) { pstr("Usage: FMT [-W cols] [file...]\n"); return; }
        nf++;
        if ((f = in_open(uargv[i], 0))) { fmt(f); in_close(f); }
    }
    if (!nf) { UIN *f = in_open(0, 0); fmt(f); in_close(f); }
}
