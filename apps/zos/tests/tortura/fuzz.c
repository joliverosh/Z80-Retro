/* FUZZ - llamadas a la BDOS con parametros al azar, para intentar romper el sistema
 *
 *   FUZZ d: [n [semilla]] [/B]
 *
 * d:   la unidad de prueba (los archivos al azar se crean ahi, nunca en otra)
 * n:   cuantas llamadas (5000)
 * /B:  ademas apunta el DMA y el FCB al puente del sistema (FC00-FFFF) y al
 *      borde de los 64 KB: el nucleo no deberia escribir alli
 * /V:  escribe cada llamada antes de hacerla
 * /Cn: comprueba el programa despues de cada llamada desde la n (lento; para ver cual fue)
 *
 * Cada 64 llamadas comprueba que el programa (0100 hasta el fin de sus datos)
 * sigue igual: si la BDOS escribio fuera de lo que se le paso, lo dice.
 * Las funciones que esperan una tecla, cambian la maquina (fecha, velocidades,
 * montar, formatear, reiniciar) o terminan el programa no se llaman.
 */
#include "cpm.h"

static uint8_t drv;               /* 1-16 */
static uint16_t seed = 12345;
static uint16_t xs;
static uint16_t rnd16(void) { xs ^= xs << 7; xs ^= xs >> 9; xs ^= xs << 8; return xs; }

static uint16_t ck_end;
static uint16_t data_start(void) __naked { __asm
    ld de,#s__DATA
    ret
__endasm; }

static uint16_t crc(void)
{
    uint8_t *p = (uint8_t *)0x0110;
    uint16_t c = 0xFFFF;
    while ((uint16_t)p < ck_end) { c ^= *p++; for (uint8_t k = 0; k < 8; k++) c = (c & 1) ? (c >> 1) ^ 0xA001 : c >> 1; }
    return c;
}

/* 1 = no se llama */
static uint8_t skip(uint8_t f)
{
    switch (f) {
    case 0: case 1: case 2: case 3: case 4: case 5: case 9: case 10: case 14: case 32:
    case 45:                                    /* el modo de error queda en FF (ver main) */
    case 47:                                    /* encadenar: como en CP/M 3, termina el programa */
    case 49:                                    /* poner el SCB: con basura (registros por lectura hasta 128,
                                                   los vectores de la consola) pisa la pila del programa */
    case 50:                                    /* la BIOS directa: un WRITE crudo iria a cualquier unidad
                                                   y MOVE copia memoria a cualquier lado (sin proteccion,
                                                   como en CP/M) */
    case 59:                                    /* cargar un overlay: con un FCB al azar cargaria un archivo
                                                   encima del programa (desde ZOS 0.8) */
    case 104:                                   /* poner la fecha: pondria el reloj de la placa con basura */
    case 141: case 143:
    case 0xD0: case 0xD1: case 0xD2: case 0xD5: case 0xD8: case 0xD9: case 0xDC:
    case 0xE0: case 0xE1: case 0xE3: case 0xE4: case 0xE5: case 0xE6: case 0xE8: case 0xE9:
    case 0xED: case 0xEE:                       /* XSUB del shell: el programa se quedaria con las lineas
                                                   de la consola y al salir el shell correria basura */
    case 0xEF: case 0xF0:                       /* ^P (eco a la impresora) y el redibujo del prompt: son
                                                   del shell */
        return 1;
    }
    return 0;
}

static uint16_t ptr(uint8_t big, uint8_t len)
{
    if (big && (rnd16() & 3) == 0) {
        /* el puente y el borde: FC00-FFFF y lo que cruza FFFF */
        return 0xFC06 + rnd16() % 0x3FA;            /* (FC00-FC05 se puede escribir y ahi esta el tope de la pila) */
    }
    return 0x2000 + rnd16() % (0xEF00 - 0x2000 - len);
}

static uint32_t cnt[8];           /* por resultado: A = 0, 1, 2, 3, 4-FE, FF */

void main(void)
{
    char *a = args(), *w;
    uint16_t n = 5000, i, c0;
    uint8_t big = 0, verb = 0;
    uint16_t every = 0xFFFF;
    ck_end = data_start();
    w = nextarg(&a);
    if (!w || w[1] != ':' || w[0] < 'A' || w[0] > 'P') { pstr("Usage: FUZZ d: [calls [seed]] [/B]\n"); return; }
    drv = w[0] - 'A' + 1;
    {
        uint8_t k = 0;
        while ((w = nextarg(&a))) {
            if (w[0] == '/' && (w[1] == 'B' || w[1] == 'b')) { big = 1; continue; }
            if (w[0] == '/' && (w[1] == 'C' || w[1] == 'c')) { every = 0; w += 2; while (*w >= '0' && *w <= '9') every = every * 10 + *w++ - '0'; continue; }
            if (w[0] == '/' && (w[1] == 'V' || w[1] == 'v')) { verb = (w[2] == '2') ? 2 : 1; continue; }
            uint16_t v = 0; while (*w >= '0' && *w <= '9') v = v * 10 + *w++ - '0';
            if (k++ == 0) n = v; else seed = v;
        }
    }
    if (!seed) seed = 1;
    xs = seed;
    bdos(45, 0xFF);     /* los errores de CP/M 3 vuelven con A = FF (desde ZOS 0.8, como en CP/M 3,
                           si no el programa termina: R/O, unidad que no hay, clave...) */
    pf("FUZZ %c: %u calls, seed %u%s\n", '@' + drv, n, seed, big ? ", bridge too" : "");
    c0 = crc();
    for (i = 1; i <= n; i++) {
        uint8_t f;
        uint16_t de;
        do f = rnd16() >> 8; while (skip(f));
        switch (f) {
        case 6:  de = 0xFE + (rnd16() & 1); break;          /* solo estado y lectura sin espera */
        case 11: case 12: case 13: case 25: case 27: case 31: case 24: case 29: de = rnd16(); break;
        case 26: de = ptr(big, 4096); break;
        case 111: case 112:                                  /* un bloque a la consola o a la impresora: con texto */
            de = ptr(0, 4 + 255);                            /* que se puede imprimir (con basura, el terminal de la */
            {                                                /* placa quedaba en una secuencia ESC P o ESC ] y no */
                uint8_t *p = (uint8_t *)de, k, n = rnd16();  /* mostraba nada mas: parecia colgado) */
                *(uint16_t *)p = de + 4; *(uint16_t *)(p + 2) = n;
                for (k = 0; k < n; k++) p[4 + k] = ' ' + rnd16() % 95;
            }
            break;                 /* el DMA (y lo que lea la BDOS 44: hasta 31 registros) */
        case 37: de = 1 << (drv - 1); break;                 /* solo la unidad de prueba */
        case 28: de = 0; break;
        case 44: de = rnd16() & 0x1F; break;                 /* registros por llamada (0-31: ZOS admite 1-16) */
        default:
            if (f >= 15 && f <= 40 || f == 152) {           /* un FCB al azar, en la unidad de prueba */
                de = ptr(big && f != 152, 36);              /* (152 lee dos punteros de ahi: del puente serian basura) */
                if (de < 0xFC00) {
                    uint8_t *p = (uint8_t *)de;
                    for (uint8_t k = 0; k < 36; k++) p[k] = rnd16();
                    p[0] = (f == 152) ? p[0] : drv;
                    if (rnd16() & 1) for (uint8_t k = 1; k < 12; k++) p[k] = 'A' + (rnd16() & 7);  /* a veces un nombre que existe */
                    if (rnd16() & 1) { p[12] = 0; p[13] = 0; p[14] = 0; p[32] = 0; }
                    if (f == 152) { *(uint16_t *)p = 0x2000 + (rnd16() & 0x3FFF); *(uint16_t *)(p + 2) = ptr(big, 36); }
                }
            } else de = (rnd16() & 1) ? ptr(big, 64) : 0x40 + rnd16() % 0x80;  /* un valor chico, pero 0040-00BF: si la
                                                                  funcion escribe en DE (un FCB de la 102, hasta 64 bytes)
                                                                  no pisa la pagina cero del programa (0005, la RST 30h)
                                                                  ni su codigo desde 0100 (como en CP/M, nada lo protege) */
        }
        if (verb) { pf("[%u %u %X]", i, f, de); if (verb > 1 && (f >= 15 && f <= 40) && de < 0xFC00) { uint8_t *p = (uint8_t *)de; pstr("{"); for (uint8_t k = 0; k < 36; k++) pf("%02x", p[k]); pstr("}"); } }
        bdos(f, de);
        bdos(14, drv - 1);                                  /* que la unidad actual siga siendo la de prueba */
        if (i >= every || (i & 63) == 0) {
            if (crc() != c0) { pf("\nFAIL: the program changed after call %u (function %u, DE=%X)\n", i, f, de); return; }
            bdos(44, 1);                                    /* antes que el DMA vuelva a 0080: */
            bdos(26, 0x2000);                               /* con 16 registros por llamada pisaria el programa */
            bdos(32, 0);
        }
        if (i % 500 == 0) pf("%u ", i);
        if (brk()) { pstr("\nstopped\n"); break; }
    }
    if (crc() != c0) { pf("\nFAIL: the program changed at the end\n"); return; }
    bdos(44, 1);
    bdos(26, 0x80);
    bdos(32, 0);
    bdos(13, 0);
    pf("\nFUZZ OK: %u calls, program intact\n", i - 1);
}
