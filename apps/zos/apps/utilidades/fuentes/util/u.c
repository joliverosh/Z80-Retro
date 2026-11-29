/* u.c - ver u.h. (C) OLIVEROS 2026 */
#include "u.h"

uint8_t uargc;
char *uargv[UMAXARG];
char up(char c) { return c >= 'a' && c <= 'z' ? c - 32 : c; }
uint8_t isopt(const char *a, char c) { return a[0] == '-' && up(a[1]) == up(c) && !a[2]; }
uint16_t atou(const char *s) { uint16_t v = 0; while (*s >= '0' && *s <= '9') v = v * 10 + *s++ - '0'; return v; }
void u_nl(void) { pstr("\n"); }

#ifdef __SDCC
/* ------------------------------------------------------------ Z80 */
void u_args(void)
{
    char *a = args(), *w;
    uargc = 0;
    while (uargc < UMAXARG && (w = nextarg(&a))) uargv[uargc++] = w;
}

struct UIN { uint8_t isstd, bin, cpos, clen, ceof, used, redir; RD r; };
#define NIN 3
static struct UIN ins[NIN];
static char cline[130];

UIN *in_open(const char *name, uint8_t bin)
{
    uint8_t i;
    UIN *f = 0;
    for (i = 0; i < NIN; i++) if (!ins[i].used) { f = &ins[i]; break; }
    if (!f) { pstr("Too many files\n"); return 0; }
    memset(f, 0, sizeof(struct UIN) - sizeof(RD));
    f->bin = bin;
    if (!name || !strcmp(name, "-")) { f->isstd = 1; f->used = 1; f->clen = 0xFF; f->redir = zredir() & 2; return f; }
    if (!mkfcb(&f->r.f, name) || ropen(&f->r, &f->r.f)) { pf("%s: not found\n", name); return 0; }
    f->used = 1;
    return f;
}
static int16_t stdgetc(UIN *f)
{
    if (f->ceof) return -1;
    if (f->redir) {                      /* ZOS, entrada de un archivo o de una tuberia */
        int c = sgetc() & 0xFF;
        if (c == 0x1A) { f->ceof = 1; return -1; }
        return c;
    }
    /* el teclado, por lineas; ^Z al principio termina */
    if (f->clen == 0xFF || f->cpos > f->clen) {
        oflush();
        cline[0] = 127; cline[1] = 0;
        bdos(10, (uint16_t)cline);
        pstr("\n");
        f->clen = cline[1]; f->cpos = 0;
        if (f->clen && cline[2] == 0x1A) { f->ceof = 1; return -1; }
    }
    if (f->cpos < f->clen) return (uint8_t)cline[2 + f->cpos++];
    f->cpos++;
    return '\n';
}
int16_t in_getc(UIN *f)
{
    int16_t c;
    for (;;) {
        c = f->isstd ? stdgetc(f) : rgetc(&f->r);
        if (f->bin || c < 0) return c;
        if (c == 0x1A) { f->ceof = 1; if (!f->isstd) f->r.eof = 1, f->r.q = f->r.e; return -1; }
        if (c != '\r') return c;
    }
}
void in_close(UIN *f) { if (!f->isstd) fclose(&f->r.f); f->used = 0; }

struct UOUT { FCB f; uint16_t n; uint8_t err; uint8_t b[512]; };
static struct UOUT outs1;
UOUT *out_create(const char *name)
{
    UOUT *o = &outs1;
    if (!mkfcb(&o->f, name) || fmake(&o->f)) { pf("%s: cannot create\n", name); return 0; }
    o->n = 0; o->err = 0;
    return o;
}
UOUT *out_append(const char *name)
{
    UOUT *o = &outs1;
    uint16_t nr;
    if (!mkfcb(&o->f, name)) { pf("%s: cannot create\n", name); return 0; }
    if (fopen(&o->f)) return out_create(name);
    o->n = 0; o->err = 0;
    nr = fsize(&o->f);
    if (nr) {
        /* el ultimo registro: lo que hay hasta el ^Z queda en el bufer y se reescribe */
        uint8_t k = 0;
        if (rread(&o->f, nr - 1, o->b)) { pf("%s: cannot read\n", name); return 0; }
        while (k < 128 && o->b[k] != 0x1A) k++;
        o->n = k;
        if (k == 128) {                  /* sin ^Z: sigue en el registro siguiente */
            o->n = 0;
            rread(&o->f, nr - 1, o->b);  /* (deja el archivo en ese registro) */
            fread(&o->f, o->b);          /* y pasa al siguiente */
        }
    }
    return o;
}
void out_c(UOUT *o, uint8_t c)
{
    o->b[o->n++] = c;
    if (o->n == 512) { if (fwriten(&o->f, o->b, 4)) o->err = 1; o->n = 0; }
}
uint8_t out_close(UOUT *o)
{
    if (o->n) {
        while (o->n & 127) o->b[o->n++] = 0x1A;
        if (fwriten(&o->f, o->b, o->n >> 7)) o->err = 1;
        o->n = 0;
    }
    fclose(&o->f);
    if (o->err) pstr("Write error (disk full?)\n");
    return o->err;
}
void u_exit(void) { oflush(); bdos(0, 0); }
extern uint8_t heap[];
static uint8_t *hp;
void *u_alloc(uint16_t n)
{
    uint8_t *r;
    if (!hp) hp = heap;
    if (n > u_free()) return 0;
    r = hp; hp += n;
    return r;
}
uint16_t u_free(void)
{
    uint16_t top = *(uint16_t *)6 - 2048;
    if (!hp) hp = heap;
    return (uint16_t)hp < top ? top - (uint16_t)hp : 0;
}
void umain(void);
void main(void) { u_args(); umain(); }
#else
/* ------------------------------------------------------------ Linux */
#include <stdio.h>
#include <stdlib.h>
#include <stdarg.h>
extern int h_argc; extern char **h_argv;
void putch(char c) { if (c != '\r') putchar(c); }
void pstr(const char *s) { while (*s) putch(*s++); }
void pf(const char *fmt, ...)
{
    va_list ap; char b[512];
    va_start(ap, fmt);
    /* %lu %ld de cpm.c son de 32 bits */
    char f2[256], *d = f2; const char *s = fmt;
    while (*s) { if (s[0] == '%' ) { *d++ = *s++; while (*s >= '0' && *s <= '9') *d++ = *s++; if (*s == 'l') { s++; } } else *d++ = *s++; }
    *d = 0;
    vsnprintf(b, sizeof b, f2, ap);
    pstr(b);
    va_end(ap);
}
void oflush(void) { fflush(stdout); }
uint8_t brk(void) { return 0; }
uint8_t iszos(void) { return 0; }
uint8_t zredir(void) { return 2; }
void u_args(void)
{
    int i;
    uargc = 0;
    for (i = 1; i < h_argc && uargc < UMAXARG; i++) uargv[uargc++] = h_argv[i];
}
struct UIN { FILE *fp; uint8_t bin, eof; };
UIN *in_open(const char *name, uint8_t bin)
{
    UIN *f = calloc(1, sizeof *f);
    f->bin = bin;
    if (!name || !strcmp(name, "-")) f->fp = stdin;
    else if (!(f->fp = fopen(name, "rb"))) { pf("%s: not found\n", name); free(f); return 0; }
    return f;
}
int16_t in_getc(UIN *f)
{
    int c;
    if (f->eof) return -1;
    for (;;) {
        c = fgetc(f->fp);
        if (c == EOF) { f->eof = 1; return -1; }
        if (f->bin) return c;
        if (c == 0x1A) { f->eof = 1; return -1; }
        if (c != '\r') return c;
    }
}
void in_close(UIN *f) { if (f->fp != stdin) fclose(f->fp); free(f); }
struct UOUT { FILE *fp; };
UOUT *out_create(const char *name)
{
    UOUT *o = calloc(1, sizeof *o);
    if (!(o->fp = fopen(name, "wb"))) { pf("%s: cannot create\n", name); return 0; }
    return o;
}
void out_c(UOUT *o, uint8_t c) { fputc(c, o->fp); }
uint8_t out_close(UOUT *o) { fclose(o->fp); free(o); return 0; }
UOUT *out_append(const char *name)
{
    UOUT *o = calloc(1, sizeof *o);
    if (!(o->fp = fopen(name, "ab"))) { pf("%s: cannot create\n", name); return 0; }
    return o;
}
void u_exit(void) { fflush(stdout); exit(0); }
static uint8_t hmem[60000];
static uint16_t hused;
void *u_alloc(uint16_t n) { void *r; if (n > u_free()) return 0; r = hmem + hused; hused += n; return r; }
uint16_t u_free(void) { return sizeof hmem - hused; }
int h_argc; char **h_argv;
void umain(void);
int main(int argc, char **argv) { h_argc = argc; h_argv = argv; u_args(); umain(); fflush(stdout); return 0; }
#endif

void out_t(UOUT *o, char c)
{
#ifdef __SDCC
    if (c == '\n') out_c(o, '\r');
#endif
    out_c(o, c);
}
int16_t in_line(UIN *f, char *b, uint16_t max)
{
    uint16_t n = 0;
    int16_t c;
    while ((c = in_getc(f)) >= 0 && c != '\n') if (n + 1 < max) b[n++] = c;
    b[n] = 0;
    if (c < 0 && n == 0) return -1;
    return n;
}
