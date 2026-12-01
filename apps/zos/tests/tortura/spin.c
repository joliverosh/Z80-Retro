/* SPIN - se queda vivo sin hacer nada (para llenar la tabla de procesos): SPIN [segundos] */
#include "cpm.h"
void main(void)
{
    char *a = args(), *w = nextarg(&a); uint16_t s = 0;
    if (w) while (*w >= '0' && *w <= '9') s = s * 10 + *w++ - '0';
    if (!s) s = 3600;
    while (s--) bdos(141, 60);      /* delay de MP/M, en tics de 60 Hz (ZOS duerme el doble de los suyos, de 120) */
}
