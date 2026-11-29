/* TEE - copia la entrada a la pantalla (o a la tuberia) y a un archivo
   TEE [-A] archivo     -A: agrega al final del archivo
   Ej.: DIR | TEE LISTA.TXT | WC      (C) OLIVEROS 2026 */
#include "u.h"
void umain(void)
{
    UIN *in;
    UOUT *o;
    uint8_t app = 0, i;
    int16_t c;
    char *name = 0;
    for (i = 0; i < uargc; i++) {
        if (isopt(uargv[i], 'A')) app = 1;
        else name = uargv[i];
    }
    if (!name) { pstr("Usage: TEE [-A] file   (input to the screen and to the file)\n"); return; }
    o = app ? out_append(name) : out_create(name);
    if (!o) return;
    in = in_open(0, 0);
    while ((c = in_getc(in)) >= 0) {
        if (c == '\n') putch('\r');
        putch(c);
        out_t(o, c);
    }
    out_close(o);
}
