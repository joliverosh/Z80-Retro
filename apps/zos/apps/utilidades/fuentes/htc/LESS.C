/*
 * LESS - mira un archivo de texto hacia adelante y hacia atras.
 *
 *   LESS archivo
 *   orden | LESS          (o LESS < archivo)
 *
 * No carga el archivo ni lo recorre entero: la pantalla es una posicion
 * en el archivo, y para subir o bajar se buscan los saltos de linea a un
 * lado o al otro, leyendo del disco de a 1 KB. Ir al final (G) lee solo
 * el final, como TAIL. El numero de linea se sabe mientras se viene del
 * principio; despues de G o de buscar lejos se muestra solo el %. De una
 * tuberia, la entrada se copia primero a $LESS.$$$ (se borra al salir).
 * Con la salida redirigida (LESS X > Y) solo copia, como TYPE.
 *
 * Teclas:
 *   ESPACIO f ^F AvPag   pantalla siguiente       b ^B RePag  anterior
 *   RETURN j e ^N abajo  una linea abajo          k y ^P arriba  arriba
 *   d / u                media pantalla           g < Inicio / G > Fin
 *   /texto RETURN        buscar (sin distinguir mayusculas)   n  otra vez
 *   h ?                  ayuda                    q Q ESC ^C  salir
 *
 * Pantalla VT100 de 80x24 (la de ZOS). Las lineas de mas de 79 columnas
 * se cortan con '>'; los tabuladores van de 8 en 8.
 *
 * HI-TECH C 3.09-21:  C -O -N LESS.C ESCANEAR.AS
 * OLIVEROS 2026
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unixio.h>
#include <cpm.h>

#define FILAS   23              /* lineas de texto; la 24 es la de estado */
#define COLS    80
#define TROZO   1024
#define TEMP    "$LESS.$$$"

static int fd;
static long fin;                /* fin del texto (antes del ^Z) */
static char *nombre;

/* ---- lectura con un trozo en memoria ---- */
static char buf[TROZO];
static long bini;               /* posicion del trozo en el archivo */
static int blen, bi;            /* bytes validos del trozo y el siguiente */

/* Lee n bytes desde p (p multiplo de 128) a buf con la BDOS 33 directa:
   read() de HI-TECH C hace por cada registro de 128 bytes un _sigchk, dos
   cambios de usuario, la DMA y la lectura (6 llamadas); aqui son 2. */
static struct fcb *fc;

static int
leer(long p, int n)
{
    long r = p >> 7;
    int k, h = 0;
    for (k = 0; h < n; k++, r++) {
        fc->ranrec[0] = r;
        fc->ranrec[1] = r >> 8;
        fc->ranrec[2] = r >> 16;
        bdos(CPMSDMA, buf + h);
        if (bdos(CPMRRAN, fc) & 0xFF) break;
        h += 128;
    }
    return h < n ? h : n;
}

static void
cargar(long p)                  /* el trozo que contiene p */
{
    long q = (p >> 10) << 10;   /* TROZO = 1024; ~(long) no extiende bien */
    if (q != bini || blen == 0) {
        bini = q;
        blen = fin - bini > TROZO ? TROZO : (int)(fin - bini);
        if (blen > 0) blen = leer(bini, blen);
        if (blen < 0) blen = 0;
    }
    bi = (int)(p - bini);
}

static void
ira(long p)
{
    if (p >= bini && p < bini + blen) bi = (int)(p - bini);
    else cargar(p);
}

#define POS()   (bini + bi)

static int
rdsig(void)                     /* el trozo se acabo: el siguiente */
{
    if (bini + blen >= fin) return -1;
    cargar(bini + blen);
    if (bi >= blen) return -1;
    return buf[bi++] & 0xFF;
}

#define RD()    (bi < blen ? buf[bi++] & 0xFF : rdsig())

/* el byte de la posicion p (p < fin) */
static int
en(long p)
{
    ira(p);
    return buf[bi];
}

/* ---- lineas ---- */

/* despues del siguiente salto de linea desde p (o fin) */
static long
siguiente(long p)
{
    register char *q;
    int n;
    ira(p);
    for (;;) {
        if (bi >= blen) {
            if (bini + blen >= fin) return fin;
            cargar(bini + blen);
            if (bi >= blen) return fin;
        }
        q = buf + bi;
        n = blen - bi;
        while (n && *q != '\n') { q++; n--; }
        bi = (int)(q - buf);
        if (n) { bi++; return POS(); }
    }
}

/* el principio de la linea que termina justo antes de p */
static long
anterior(long p)
{
    register int i;
    if (p <= 0) return 0;
    if (en(p - 1) == '\n') p--;
    while (p > 0) {
        ira(p - 1);
        for (i = bi; i >= 0 && buf[i] != '\n'; i--)
            ;
        if (i >= 0) return bini + i + 1;
        p = bini;               /* sigue en el trozo anterior */
    }
    return 0;
}

/* ---- pantalla ---- */
static int cpm3;
static char lin[COLS + 8];

static void
sal(char *s, int n)
{
    static struct { char *p; int n; } pb;
    if (cpm3) {                 /* BDOS 111: un bloque de una vez */
        pb.p = s; pb.n = n;
        bdos(111, &pb);
    } else
        while (n--) bdos(CPMWCON, *s++);
}

static void
ss(char *s)
{
    sal(s, strlen(s));
}

static void
irxy(int f, int c)
{
    char e[12];
    sprintf(e, "\033[%d;%dH", f, c);
    ss(e);
}

/* arma en lin la linea donde esta la lectura (que queda en la siguiente) */
static int
armar(void)
{
    int c, n = 0, corta = 0;
    while ((c = RD()) != -1 && c != '\n') {
        if (c == '\r') continue;
        if (c == '\t') {
            do { if (n < COLS - 1) lin[n++] = ' '; else corta = 1; }
            while (n & 7 && n < COLS - 1);
            continue;
        }
        if (n < COLS - 1) lin[n++] = (c < 32 || c > 126) ? '.' : c;
        else corta = 1;
    }
    if (corta) lin[n++] = '>';
    return n;
}

static long arriba;             /* posicion de la primera linea en pantalla */
static long abajo;              /* posicion despues de la ultima en pantalla */
static long nlin = 1;           /* su numero (0: no se sabe) */
static long ultima = -1;        /* la 'arriba' de la ultima pantalla */
static char aviso[64];

static long
ultarriba(void)
{
    int k;
    if (ultima < 0) {
        ultima = fin;
        for (k = 0; k < FILAS && ultima > 0; k++)
            ultima = anterior(ultima);
    }
    return ultima;
}

static void
estado(void)
{
    char e[80];
    int pc = fin ? (int)(abajo * 100L / fin) : 100;
    irxy(FILAS + 1, 1);
    if (aviso[0]) {
        sprintf(e, "\033[7m%s\033[0m\033[K", aviso);
        aviso[0] = 0;
    } else if (nlin)
        sprintf(e, "\033[7m%.20s  line %ld  %d%%%s\033[0m\033[K", nombre, nlin,
                pc, abajo >= fin ? "  (END)" : "");
    else
        sprintf(e, "\033[7m%.20s  %d%%%s\033[0m\033[K", nombre, pc,
                abajo >= fin ? "  (END)" : "");
    ss(e);
}

static void
dibujar(void)
{
    int f, n;
    ss("\033[H");
    ira(arriba);
    for (f = 0; f < FILAS; f++) {
        n = 0;
        if (POS() < fin) n = armar();
        if (n) sal(lin, n);
        ss("\033[K\r\n");
    }
    abajo = POS() < fin ? POS() : fin;
    estado();
}

/* una linea abajo: se escribe en la 24 y la pantalla sube */
static void
bajar1(void)
{
    int n = 0;
    irxy(FILAS + 1, 1);
    ira(abajo);
    if (POS() < fin) n = armar();
    if (n) sal(lin, n);
    ss("\033[K\r\n");
    abajo = POS() < fin ? POS() : fin;
    arriba = siguiente(arriba);
    if (nlin) nlin++;
    estado();
}

static void
bajar(int k)                    /* k lineas, sin pasar de la ultima pantalla */
{
    long u = ultarriba();
    while (k-- > 0 && arriba < u) {
        arriba = siguiente(arriba);
        if (nlin) nlin++;
    }
}

static void
subir(int k)
{
    while (k-- > 0 && arriba > 0) {
        arriba = anterior(arriba);
        if (nlin) nlin--;
    }
    if (arriba == 0) nlin = 1;
}

/* ---- teclado (BDOS 6: sale del teclado aunque la entrada este redirigida) ---- */
static int
tecla(void)
{
    int c;
    for (;;) {
        c = bdos(CPMDCIO, 0xFF) & 0xFF;
        if (c) return c;
        bdos(0xDD);             /* ZOS: ceder la CPU (en CP/M no hace nada) */
    }
}

static int
tecla_o_nada(void)              /* para lo que sigue a un ESC */
{
    int c, i;
    for (i = 0; i < 200; i++) {
        c = bdos(CPMDCIO, 0xFF) & 0xFF;
        if (c) return c;
        bdos(0xDD);
    }
    return 0;
}

/* ---- buscar ---- */
static char patron[40];

static int
mayus(int c)
{
    return c >= 'a' && c <= 'z' ? c - 32 : c;
}

/* Cuantos bytes desde q (hasta n) antes de un salto de linea o del primer
   caracter del patron en cualquiera de sus dos formas (s1, s2). Es el
   ciclo de la busqueda: en ensamblador, unos 90 ciclos por byte (en C
   eran mas de 200). Esta en ESCANEAR.AS. */
char s1, s2;
extern int escanear(char *q, int n);

/* el patron esta en pos? (el primer caracter ya se vio) */
static int
igual(long pos)
{
    int j;
    for (j = 1; patron[j]; j++) {
        if (pos + j >= fin) return 0;
        if (mayus(en(pos + j)) != mayus(patron[j])) return 0;
    }
    return 1;
}

/* Recorre los bytes del trozo buscando el primer caracter del patron y
   contando los saltos de linea; no arma las lineas. Se usan indices y no
   punteros: HI-TECH C calcula mal bini + (q - buf) (sale de 16 bits).
   Recorrer 200 KB lleva unos 20 s, casi todo leer la SD; cualquier tecla
   para la busqueda. */
static void
buscar(void)
{
    long p, ini, l = nlin, b;
    register int i;
    int c, c1, c2, j, m;
    static char pm[40];
    if (!patron[0]) return;
    for (m = 0; patron[m]; m++) pm[m] = mayus(patron[m]);
    strcpy(aviso, "Searching...");
    estado();
    c1 = mayus(patron[0]);
    c2 = c1 >= 'A' && c1 <= 'Z' ? c1 + 32 : c1;
    s1 = c1; s2 = c2;
    ini = p = siguiente(arriba);
    if (l) l++;
    while (p < fin) {
        ira(p);
        for (i = bi; (i += escanear(buf + i, blen - i)) < blen; i++) {
            c = buf[i];
            if (c == '\n') {
                ini = bini + i + 1;
                if (l) l++;
            } else if (c == c1 || c == c2) {
                if (i + m <= blen) {            /* todo en el trozo: aqui */
                    for (j = 1; j < m; j++) {
                        c = buf[i + j];
                        if (c >= 'a' && c <= 'z') c -= 32;
                        if (c != pm[j]) break;
                    }
                    if (j == m) goto hallado;
                    continue;
                }
                b = bini;
                if (igual(b + i)) goto hallado;
                if (bini != b) cargar(b);       /* igual() cambio de trozo */
            }
        }
        p = bini + blen;
        if (bdos(CPMDCIO, 0xFF) & 0xFF) {       /* una tecla la para */
            strcpy(aviso, "Search stopped");
            estado();
            return;
        }
    }
    strcpy(aviso, "Pattern not found");
    estado();
    return;
hallado:
    arriba = ini;
    nlin = l;
    if (arriba > ultarriba()) {                 /* que llene la pantalla */
        arriba = ultarriba();
        nlin = 0;
    }
    dibujar();
}

static void
pedir(void)
{
    int c, n = 0;
    char ch;
    irxy(FILAS + 1, 1);
    ss("/\033[K");
    for (;;) {
        c = tecla();
        if (c == '\r' || c == '\n') break;
        if (c == 27 || c == 3) { estado(); return; }
        if (c == 8 || c == 127) {
            if (n) { n--; ss("\b \b"); }
            continue;
        }
        if (c >= 32 && c < 127 && n < sizeof patron - 1) {
            patron[n++] = c;
            ch = c;
            sal(&ch, 1);
        }
    }
    if (n) patron[n] = 0;
    buscar();
}

/* ---- el fin de verdad: antes del primer ^Z del final ---- */
static long
finreal(void)
{
    long tam = lseek(fd, 0L, 2), f = tam, p;
    int k, i;
    p = tam > TROZO ? tam - TROZO : 0L;
    for (;;) {
        k = leer(p, (int)(f - p));
        for (i = 0; i < k && buf[i] != 0x1A; i++)
            ;
        if (i < k) {
            f = p + i;
            if (i > 0 || p == 0) break;
            p = p > TROZO ? p - TROZO : 0L;
            continue;
        }
        break;
    }
    return f;
}

/* la entrada redirigida a un archivo temporal (BDOS 10 de a una linea) */
static int
espejar(void)
{
    static char lb[258];
    int t, c, i;
    if ((t = creat(TEMP, 0)) < 0) return -1;
    for (;;) {
        lb[0] = 255;
        bdos(CPMRCOB, lb);
        c = lb[1] & 0xFF;
        if (c == 1 && lb[2] == 0x1A) break;
        for (i = 0; i < c && lb[2 + i] != 0x1A; i++)
            ;
        lb[2 + i] = '\r';
        lb[3 + i] = '\n';
        write(t, lb + 2, i + 2);
        if (i < c) break;
    }
    close(t);
    return open(TEMP, 0);
}

int
main(int argc, char **argv)
{
    int c, red, tmp = 0, luid = getuid();

    cpm3 = (bdos(CPMVERS) & 0xFF) >= 0x30;
    red = bdos(0xE2) & 0xFF;            /* ZOS: bit0 salida, bit1 entrada */
    if (argc > 2 || (argc < 2 && !(red & 2))) {
        fputs("Usage: LESS file   (or: command | LESS)\n", stderr);
        return 1;
    }
    if (argc == 2) {
        nombre = argv[1];
        fd = open(nombre, 0);
    } else {
        nombre = "(input)";
        fd = espejar();
        tmp = 1;
    }
    if (fd < 0) {
        fputs("LESS: can't open ", stderr);
        fputs(argc == 2 ? argv[1] : TEMP, stderr);
        fputs("\n", stderr);
        return 1;
    }
    fc = &_fcb[fd];
    setuid(fc->uid);                    /* por si el nombre traia usuario */
    fin = finreal();

    if (red & 1) {                      /* salida a un archivo: solo copia */
        cargar(0L);
        while ((c = RD()) != -1)
            if (c != '\r') putchar(c);
        goto salir;
    }

    dibujar();
    for (;;) {
        c = tecla();
        if (c == 27) {                  /* flechas, Inicio/Fin y AvPag/RePag */
            c = tecla_o_nada();
            if (c != '[' && c != 'O') break;   /* ESC sola: salir */
            switch (tecla_o_nada()) {
            case 'A': c = 'k'; break;
            case 'B': c = 'j'; break;
            case 'H': c = 'g'; break;
            case 'F': c = 'G'; break;
            case '5': tecla_o_nada(); c = 'b'; break;
            case '6': tecla_o_nada(); c = ' '; break;
            case '1': tecla_o_nada(); c = 'g'; break;
            case '4': tecla_o_nada(); c = 'G'; break;
            default: continue;
            }
        }
        switch (c) {
        case 'q': case 'Q': case 3:
            goto salir;
        case ' ': case 'f': case 6: case 22:
            if (arriba < ultarriba()) { bajar(FILAS); dibujar(); }
            else estado();
            break;
        case 'b': case 2:
            if (arriba > 0) { subir(FILAS); dibujar(); }
            break;
        case '\r': case '\n': case 'j': case 'e': case 14:
            if (arriba < ultarriba()) bajar1();
            break;
        case 'k': case 'y': case 16:
            if (arriba > 0) { subir(1); dibujar(); }
            break;
        case 'd':
            bajar(FILAS / 2); dibujar();
            break;
        case 'u':
            subir(FILAS / 2); dibujar();
            break;
        case 'g': case '<':
            arriba = 0; nlin = 1; dibujar();
            break;
        case 'G': case '>':
            if (arriba != ultarriba()) { arriba = ultarriba(); nlin = 0; }
            dibujar();
            break;
        case '/':
            pedir();
            break;
        case 'n':
            buscar();
            break;
        case 'h': case '?':
            strcpy(aviso, "SPC/b page  RET/k line  d/u half  g/G ends  /text n  q quit");
            estado();
            break;
        default:
            break;
        }
    }
salir:
    if (!(red & 1)) {
        irxy(FILAS + 1, 1);
        ss("\033[K");
    }
    setuid(luid);
    close(fd);
    if (tmp) unlink(TEMP);
    return 0;
}
