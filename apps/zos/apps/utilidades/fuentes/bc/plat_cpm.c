/* plat_cpm.c - bc en ZOS, CP/M 2.2 y MP/M II (SDCC) */
#include <string.h>
#include "cpm.h"
#include "plat.h"

#ifndef RESERVA
#define RESERVA 4096             /* pila para las llamadas anidadas */
#endif
extern uint8_t heap[];
uint8_t *heap_base;
uint16_t heap_size;
static uint8_t *heap_end;
static uint8_t zos, redir;

void plat_init(void)
{
    uint16_t top = *(uint16_t *)6;       /* la entrada del BDOS: el fin del TPA */
    heap_base = heap;
    heap_end = (uint8_t *)(top - RESERVA);
    heap_size = heap_end - heap;
    zos = iszos();
    redir = zredir();
}

/* la consola, por lineas (BDOS 10) */
static char cline[130];
static uint8_t clen, cpos, cvalid, coneof;
static int16_t pend = -1;        /* una tecla que leyo check_break */
int16_t con_getc(void)
{
    if (coneof) return -1;
    if (!cvalid) {
        oflush();
        cline[0] = 127; cline[1] = 0;
        bdos(10, (uint16_t)cline);
        if (!(redir & 2)) { putch('\r'); putch('\n'); }   /* el eco del fin de linea */
        clen = cline[1]; cpos = 0; cvalid = 1;
        if (clen && cline[2] == 0x1A) { coneof = 1; return -1; }
    }
    if (cpos < clen) {
        uint8_t c = cline[2 + cpos++];
        if (c == 0x1A) { coneof = 1; return -1; }
        return c;
    }
    cvalid = 0;
    return '\n';
}

static RD rd;
uint8_t file_open(const char *name)
{
    if (!mkfcb(&rd.f, name)) return 1;
    return ropen(&rd, &rd.f);
}
int16_t file_getc(void)
{
    int c;
    for (;;) {
        c = rgetc(&rd);
        if (c < 0 || c == 0x1A) { fclose(&rd.f); return -1; }
        if (c != '\r') return c;
    }
}

void out_c(char c)
{
    if (!c) return;
    if (c == '\n') putch('\r');
    putch(c);
}
void out_flush(void) { oflush(); }
uint8_t interactive(void) { return !(redir & 2); }

/* ^C: ZOS mata el programa solo; en CP/M 2.2 hay que mirar */
uint8_t check_break(void)
{
    uint8_t k;
    if (zos) return 0;
    if (!(bdos(11, 0) & 0xFF)) return 0;
    k = bdos(6, 0xFF) & 0xFF;
    return k == 3;
}
uint8_t stack_low(void)
{
    uint8_t here;
    return (uint16_t)&here < (uint16_t)heap_end + 600;
}
void plat_exit(void) { oflush(); bdos(0, 0); }

void main(void)
{
    static char *av[12];
    char *a = args(), *w;
    int n = 1;
    av[0] = "BC";
    while (n < 12 && (w = nextarg(&a))) av[n++] = w;
    bc_main(n, av);
    plat_exit();
}
