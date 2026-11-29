/* SPLIT - parte un archivo en trozos: NOMBRE.001, NOMBRE.002...
   SPLIT [-L n] archivo [nombre]    n lineas por trozo (1000)
   SPLIT -B k archivo [nombre]      k KB por trozo, tal cual (para binarios)
   Para juntarlos: PIP X.TXT=X.001,X.002   (binarios: PIP X.COM=X.001[O],X.002[O])
   (C) OLIVEROS 2026 */
#include "u.h"
static char base[16], oname[20];
static UOUT *open_piece(uint16_t k)
{
    char *p = oname;
    strcpy(oname, base);
    p += strlen(p);
    *p++ = '.';
    *p++ = '0' + k / 100 % 10; *p++ = '0' + k / 10 % 10; *p++ = '0' + k % 10; *p = 0;
    return out_create(oname);
}
void umain(void)
{
    uint8_t i, bin = 0;
    uint16_t lines = 1000, kb = 0, piece = 0;
    const char *in = 0, *nm = 0;
    UIN *f;
    UOUT *o = 0;
    int16_t c;
    for (i = 0; i < uargc; i++) {
        if (isopt(uargv[i], 'L') && i + 1 < uargc) lines = atou(uargv[++i]);
        else if (isopt(uargv[i], 'B') && i + 1 < uargc) { kb = atou(uargv[++i]); bin = 1; }
        else if (!in) in = uargv[i];
        else nm = uargv[i];
    }
    if (!in || (bin ? !kb : !lines)) { pstr("Usage: SPLIT [-L lines | -B kb] file [name]\n"); return; }
    /* el nombre de los trozos: el que se da, o el del archivo sin extension */
    {
        const char *s = nm ? nm : in, *d = strchr(s, ':');
        uint8_t n = 0;
        if (d && !nm) { base[0] = s[0]; base[1] = ':'; n = 2; s = d + 1; }
        else if (d) { base[0] = s[0]; base[1] = ':'; n = 2; s = d + 1; }
        while (*s && *s != '.' && n < 10) base[n++] = *s++;
        base[n] = 0;
    }
    if (!(f = in_open(in, bin))) return;
    if (bin) {
        uint32_t per = (uint32_t)kb * 1024, k = 0;
        while ((c = in_getc(f)) >= 0) {
            if (!o) { if (!(o = open_piece(++piece))) return; k = 0; }
            out_c(o, c);
            if (++k == per) { if (out_close(o)) return; pf("%s\n", oname); o = 0; }
        }
    } else {
        uint16_t k = 0;
        while ((c = in_getc(f)) >= 0) {
            if (!o) { if (!(o = open_piece(++piece))) return; k = 0; }
            out_t(o, c);
            if (c == '\n' && ++k == lines) { if (out_close(o)) return; pf("%s\n", oname); o = 0; }
            if (brk()) break;
        }
    }
    if (o) { out_close(o); pf("%s\n", oname); }
    if (piece > 999) pstr("Warning: more than 999 pieces\n");
}
