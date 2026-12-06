/*
 * TAIL - muestra las ultimas lineas de un archivo de texto o de la entrada.
 *
 *   TAIL [-n] [archivo]        n lineas (10 si no se dice)
 *   TAIL -n N [archivo]
 *
 * Con archivo, busca el final y lee hacia atras de a 1 KB: un archivo de
 * cientos de KB (un CRON.LOG de dias) sale enseguida y casi sin memoria.
 * Sin archivo, lee la entrada (tuberia o <) y guarda solo las ultimas n
 * lineas en un anillo.
 *
 * Fin de linea CR LF o solo LF; el archivo termina en el primer ^Z.
 * Con archivo, hasta 500 lineas, enteras. De la entrada, hasta 100 lineas,
 * cortadas a 159 caracteres.
 *
 * HI-TECH C 3.09-21:  C -O -N TAIL.C   (-N: sin el _getargs grande; en ZOS
 * el shell ya hace la redireccion; asi entra en los 6 bloques de la H:)
 * OLIVEROS 2026
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <unixio.h>
#include <cpm.h>

#define MAXN    500
#define LARGO   160
#define ANILLO  100
#define TROZO   1024

static char buf[TROZO];

static void
uso(void)
{
    fputs("Usage: TAIL [-n | -n N] [file]\n", stderr);
    exit(1);
}

static int
numero(char *s)
{
    int n = 0;
    if (!*s) uso();
    while (*s) {
        if (!isdigit(*s)) uso();
        n = n * 10 + (*s++ - '0');
        if (n > MAXN) n = MAXN;
    }
    return n;
}

/* Saca bytes del archivo desde 'desde' hasta el fin (o el primer ^Z). */
static void
sacar(int fd, long desde)
{
    int k, i;
    lseek(fd, desde, 0);
    while ((k = read(fd, buf, TROZO)) > 0)
        for (i = 0; i < k; i++) {
            if (buf[i] == 0x1A) return;
            if (buf[i] != '\r') putchar(buf[i]);
        }
}

/* Con archivo: hacia atras desde el final, contando saltos de linea. */
static int
con_archivo(char *nom, int n)
{
    int fd, k, i, vistos, hayfin;
    long tam, pos, fin;

    if ((fd = open(nom, 0)) < 0) {
        fputs("TAIL: can't open ", stderr); fputs(nom, stderr); fputs("\n", stderr);
        return 1;
    }
    tam = lseek(fd, 0L, 2);

    /* el fin real: antes del primer ^Z del ultimo trozo con datos */
    fin = tam;
    pos = tam > TROZO ? tam - TROZO : 0L;
    for (;;) {
        lseek(fd, pos, 0);
        k = read(fd, buf, (int)(fin - pos));
        for (i = 0; i < k && buf[i] != 0x1A; i++)
            ;
        if (i < k) {                    /* hay un ^Z en este trozo */
            fin = pos + i;
            if (i > 0 || pos == 0) break;
            /* ^Z al principio del trozo: el fin puede estar mas atras */
            pos = pos > TROZO ? pos - TROZO : 0L;
            continue;
        }
        break;
    }
    if (n == 0 || fin == 0) { close(fd); return 0; }

    /* n saltos de linea hacia atras (sin contar el que cierra el
       archivo) marcan el principio de las ultimas n lineas */
    lseek(fd, fin - 1, 0);
    read(fd, buf, 1);
    hayfin = buf[0] == '\n';
    vistos = 0;
    pos = fin;
    while (pos > 0) {
        long de = pos > TROZO ? pos - TROZO : 0L;
        lseek(fd, de, 0);
        k = read(fd, buf, (int)(pos - de));
        for (i = k - 1; i >= 0; i--)
            if (buf[i] == '\n' && de + i != fin - 1 && ++vistos == n) {
                sacar(fd, de + i + 1);
                if (!hayfin) putchar('\n');
                close(fd);
                return 0;
            }
        pos = de;
    }
    sacar(fd, 0L);                      /* tiene n lineas o menos */
    if (!hayfin) putchar('\n');
    close(fd);
    return 0;
}

/* Sin archivo: anillo con las ultimas n lineas de la entrada. Se lee con
   la BDOS 10 directamente: getchar() de HI-TECH C saca un salto de linea
   por la consola despues de cada linea (pensando en el eco del RETURN), y
   con la entrada redirigida eso llenaba la pantalla de lineas en blanco.
   La entrada termina con una linea que es solo ^Z. */
static char lin[ANILLO][LARGO];
static char lb[LARGO + 2];

static int
con_entrada(int n)
{
    int k = 0, total = 0, i, c;

    if (n > ANILLO) n = ANILLO;
    for (;;) {
        lb[0] = LARGO - 1;
        bdos(CPMRCOB, lb);
        c = lb[1] & 0xFF;
        if (c == 1 && lb[2] == 0x1A) break;
        for (i = 0; i < c && lb[2 + i] != 0x1A; i++)
            ;
        if (n) {
            memcpy(lin[k], lb + 2, i);
            lin[k][i] = 0;
            if (++k == n) k = 0;
        }
        total++;
        if (i < c) break;               /* ^Z a mitad de linea: fin */
    }
    if (n == 0) return 0;
    if (total < n) { i = 0; k = total; }
    else { i = k; k = n; }
    while (k--) {
        fputs(lin[i], stdout); putchar('\n');
        if (++i == n) i = 0;
    }
    return 0;
}

int
main(int argc, char **argv)
{
    int n = 10, a = 1;

    if (a < argc && argv[a][0] == '-') {
        if ((argv[a][1] == 'n' || argv[a][1] == 'N') && !argv[a][2]) {
            if (++a >= argc) uso();
            n = numero(argv[a]);
        } else
            n = numero(argv[a] + 1);
        a++;
    }
    if (a < argc - 1) uso();
    if (a == argc - 1) return con_archivo(argv[a], n);
    return con_entrada(n);
}
