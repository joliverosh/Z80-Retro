/* BLKFCB - un FCB con numeros de bloque falsos: fuera del disco y en el directorio */
#include "cpm.h"
static FCB f;
static uint8_t b[128];
static uint8_t tryblk(uint16_t blk)
{
    uint8_t r;
    mkfcb(&f, "C:BLKFCB.$$$");
    fdelete(&f);
    fmake(&f);
    for (uint8_t i = 0; i < 128; i++) b[i] = 0xA5;
    fwrite(&f, b);                     /* un bloque de verdad */
    f.d[0] = blk; f.d[1] = blk >> 8;   /* y ahora uno falso */
    f.cr = 0;
    bdos(26, (uint16_t)b);
    r = bdos(34, (uint16_t)&f);        /* escritura directa en el registro 0 */
    f.d[0] = 0; f.d[1] = 0;            /* que close no deje el falso en el directorio */
    fclose(&f);
    fdelete(&f);
    return r;
}
void main(void)
{
    pf("block 7A00 (another disk): write -> %u\n", tryblk(0x7A00));
    pf("block 0001 (directory):    write -> %u\n", tryblk(0x0001));
    pstr("BLKFCB done\n");
}
