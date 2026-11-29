/* UUDECODE - arma el archivo de un texto de UUENCODE
   UUDECODE [archivo] [-O nombre]    sin archivo, de la entrada estandar
   El archivo se llama como dice la linea "begin" (o -O nombre).  (C) OLIVEROS 2026 */
#include "u.h"
static char l[130], nm[16];
#define D(c) (((c) - ' ') & 077)
void umain(void)
{
    UIN *f;
    UOUT *o;
    const char *in = 0, *on = 0;
    uint8_t i;
    for (i = 0; i < uargc; i++) {
        if (isopt(uargv[i], 'O') && i + 1 < uargc) on = uargv[++i];
        else if (isopt(uargv[i], 'H')) { pstr("Usage: UUDECODE [file] [-O name]\n"); return; }
        else in = uargv[i];
    }
    if (!(f = in_open(in, 0))) return;
    for (;;) {
        if (in_line(f, l, sizeof l) < 0) { pstr("No begin line\n"); return; }
        if (!strncmp(l, "begin ", 6)) break;
    }
    if (!on) {
        /* begin modo nombre: el nombre, en mayusculas y de 8.3 */
        char *p = l + 6, *d = nm;
        while (*p && *p != ' ') p++;
        while (*p == ' ') p++;
        { char *s = strrchr(p, '/'); if (s) p = s + 1; }
        while (*p && d < nm + 12) *d++ = up(*p++);
        *d = 0;
        on = nm;
    }
    if (!(o = out_create(on))) return;
    for (;;) {
        char *p = l;
        uint8_t n;
        if (in_line(f, l, sizeof l) < 0) { pstr("No end line\n"); break; }
        if (!strcmp(l, "end")) break;
        n = D(*p++);
        if (!n) continue;
        while (n) {
            uint8_t a = D(p[0]), b = D(p[1]), c = D(p[2]), d = D(p[3]);
            out_c(o, (a << 2) | (b >> 4));
            if (n > 1) out_c(o, (b << 4) | (c >> 2));
            if (n > 2) out_c(o, (c << 6) | d);
            n = n > 3 ? n - 3 : 0;
            p += 4;
        }
    }
    out_close(o);
    pf("%s\n", on);
}
