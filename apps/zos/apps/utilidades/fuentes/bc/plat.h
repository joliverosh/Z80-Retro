/* plat.h - lo que bc.c necesita de la maquina (plat_cpm.c o plat_host.c) */
#include <stdint.h>
extern uint8_t *heap_base;       /* memoria libre para bc */
extern uint16_t heap_size;
void plat_init(void);
int16_t con_getc(void);          /* la consola, por lineas; -1 al final */
uint8_t file_open(const char *name);   /* 0 bien */
int16_t file_getc(void);         /* -1 al final del archivo (y lo cierra) */
void out_c(char c);              /* \n: fin de linea */
void out_flush(void);
uint8_t interactive(void);       /* la entrada es el teclado */
uint8_t check_break(void);       /* 1 si se pulso ^C */
void plat_exit(void);
uint8_t stack_low(void);         /* 1 si queda poca pila */
int bc_main(int argc, char **argv);
