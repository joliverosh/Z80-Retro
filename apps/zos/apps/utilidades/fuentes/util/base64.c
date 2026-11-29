/* BASE64 - un archivo en base64 (RFC 4648), o al reves
   BASE64 archivo          codifica (lineas de 76, como base64 de GNU)
   BASE64 -D archivo nuevo decodifica
   Sin archivo, de la entrada estandar.   (C) OLIVEROS 2026 */
#include "u.h"
static const char t[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
static int8_t val(char c)
{
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+') return 62;
    if (c == '/') return 63;
    return -1;
}
void umain(void)
{
    uint8_t i, dec = 0;
    const char *in = 0, *on = 0;
    UIN *f;
    int16_t c;
    for (i = 0; i < uargc; i++) {
        if (isopt(uargv[i], 'D')) dec = 1;
        else if (isopt(uargv[i], 'H')) { pstr("Usage: BASE64 [file]   or   BASE64 -D [file] newfile\n"); return; }
        else if (!in) in = uargv[i];
        else on = uargv[i];
    }
    if (dec) {
        UOUT *o;
        uint8_t q[4], n = 0;
        if (in && !on) { on = in; in = 0; }     /* BASE64 -D nuevo  (de la entrada) */
        if (!on) { pstr("BASE64 -D needs the name of the new file\n"); return; }
        if (!(f = in_open(in, 0)) || !(o = out_create(on))) return;
        while ((c = in_getc(f)) >= 0 && c != '=') {
            int8_t v = val(c);
            if (v < 0) continue;
            q[n++] = v;
            if (n == 4) {
                out_c(o, (q[0] << 2) | (q[1] >> 4));
                out_c(o, (q[1] << 4) | (q[2] >> 2));
                out_c(o, (q[2] << 6) | q[3]);
                n = 0;
            }
        }
        if (n >= 2) out_c(o, (q[0] << 2) | (q[1] >> 4));
        if (n >= 3) out_c(o, (q[1] << 4) | (q[2] >> 2));
        out_close(o);
        return;
    }
    if (!(f = in_open(in, 1))) return;
    {
        uint8_t b[3], col = 0;
        for (;;) {
            uint8_t n = 0;
            while (n < 3 && (c = in_getc(f)) >= 0) b[n++] = c;
            if (!n) break;
            putch(t[b[0] >> 2]);
            putch(t[((b[0] & 3) << 4) | (n > 1 ? b[1] >> 4 : 0)]);
            putch(n > 1 ? t[((b[1] & 15) << 2) | (n > 2 ? b[2] >> 6 : 0)] : '=');
            putch(n > 2 ? t[b[2] & 63] : '=');
            col += 4;
            if (col == 76) { u_nl(); col = 0; }
            if (n < 3) break;
        }
        if (col) u_nl();
    }
}
