/* BRIDGE - el nucleo no debe escribir en el puente (FC00-FFFF) aunque se lo pidan */
#include "cpm.h"
static uint8_t save[0x200 + 0x40 + 0x20];
static void snap(uint8_t *s) {
    uint8_t *p = (uint8_t *)0xFC00; for (uint16_t i = 0; i < 0x200; i++) *s++ = i < 6 ? 0 : p[i];   /* codigo del puente (FC01-FC05: datos) */
    p = (uint8_t *)0xFF00; for (uint8_t i = 0; i < 0x40; i++) *s++ = p[i];            /* tabla de la BIOS */
    p = (uint8_t *)0xFFE0; for (uint8_t i = 0; i < 0x20; i++) *s++ = p[i];            /* vectores IM 2 */
}
static uint8_t now[sizeof save];
static uint16_t addr(uint16_t i) { return i < 0x200 ? 0xFC00 + i : i < 0x240 ? 0xFF00 + i - 0x200 : 0xFFE0 + i - 0x240; }
static uint8_t same(void) { uint8_t n = 0; snap(now); for (uint16_t i = 0; i < sizeof save; i++) if (now[i] != save[i]) { if (n++ < 4) pf(" [%X %x>%x]", addr(i), save[i], now[i]); } return n == 0; }
static FCB f;
void main(void)
{
    static const uint16_t dmas[] = {0x2000, 0xFC06, 0xFDD4, 0xFF80, 0xFFE0, 0xF000};   /* FC00-FC05 se puede escribir (como en CP/M) y ahi esta el tope de la pila de este programa */
    uint8_t bad = 0;
    bdos(45, 0xFF);     /* errores de CP/M 3: que vuelvan (ZOS 0.8 termina el programa si no) */
    snap(save);
    mkfcb(&f, "BRIDGE.$$$");
    fmake(&f); { static uint8_t b[128]; for (uint8_t i = 0; i < 128; i++) b[i] = i; fwrite(&f, b); fwrite(&f, b); } fclose(&f);
    for (uint8_t k = 0; k < sizeof dmas / 2; k++) {
        uint16_t d = dmas[k];
        bdos(26, d);
        fopen(&f); bdos(20, (uint16_t)&f); fclose(&f);       /* leer un registro al DMA */
        bdos(17, (uint16_t)&f);                               /* buscar: la entrada al DMA */
        bdos(155, d); bdos(105, d);                           /* fecha */
        bdos(26, 0x80);
        pf("DMA %X: %s\n", d, same() ? "bridge intact" : "BRIDGE CHANGED");
        if (!same()) { bad = 1; snap(save); }
    }
    /* el FCB en el puente */
    bdos(26, 0x80);
    bdos(17, 0xFF00); bdos(35, 0xFFE0); bdos(33, 0xFDF0);
    pf("FCB in bridge: %s\n", same() ? "bridge intact" : "BRIDGE CHANGED");
    if (!same()) bad = 1;
    fdelete(&f);
    pstr(bad ? "BRIDGE FAIL\n" : "BRIDGE OK\n");
}
