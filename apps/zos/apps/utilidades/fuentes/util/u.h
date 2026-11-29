/* u.h - lo comun de las utilidades de H: (DIFF, FOLD, PASTE...): argumentos,
   archivos de entrada y salida, la entrada estandar de ZOS.
   En la Z80 va sobre cpm.c; en Linux (para probarlas) sobre stdio (u.c). */
#ifndef U_H
#define U_H
#include <stdint.h>
#include <string.h>
#ifdef __SDCC
#include "cpm.h"
#else
void putch(char c);
void pstr(const char *s);
void pf(const char *fmt, ...);
void oflush(void);
uint8_t brk(void);
uint8_t iszos(void);
uint8_t zredir(void);
#endif

#define UMAXARG 24
extern uint8_t uargc;
extern char *uargv[UMAXARG];
void u_args(void);                       /* parte la linea de ordenes */
uint8_t isopt(const char *a, char c);    /* a es -c (sin importar mayusculas) */
uint16_t atou(const char *s);            /* numero decimal (0 si no hay) */
char up(char c);

/* entrada: archivo o la entrada estandar (name 0 o "-"). bin: tal cual;
   si no, se detiene en ^Z y quita los CR */
typedef struct UIN UIN;
UIN *in_open(const char *name, uint8_t bin);   /* 0: no esta (ya lo dijo) */
int16_t in_getc(UIN *f);                 /* -1 al final */
int16_t in_line(UIN *f, char *b, uint16_t max);   /* sin el \n; -1 al final */
void in_close(UIN *f);

/* salida a un archivo nuevo (se borra si existe) */
typedef struct UOUT UOUT;
UOUT *out_create(const char *name);
UOUT *out_append(const char *name);   /* sigue despues del ^Z (lo crea si no esta) */
void out_c(UOUT *o, uint8_t c);          /* tal cual */
void out_t(UOUT *o, char c);             /* texto: \n -> CR LF */
uint8_t out_close(UOUT *o);              /* rellena el ultimo registro con ^Z; 0 bien */

/* memoria libre (del fin del programa hasta la pila, menos 2 KB) */
void *u_alloc(uint16_t n);              /* 0 si no hay */
uint16_t u_free(void);

/* la salida estandar: putch / pstr / pf (con \n -> CR LF) */
void u_nl(void);
void u_exit(void);
#endif
