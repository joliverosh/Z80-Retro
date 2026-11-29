/* plat_host.c - bc en Linux, para probarlo contra GNU bc */
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include "plat.h"
static uint8_t mem[60000];
uint8_t *heap_base;
uint16_t heap_size;
static FILE *fin;
void plat_init(void) { heap_base = mem; heap_size = getenv("HEAP") ? atoi(getenv("HEAP")) : sizeof mem; }
int16_t con_getc(void) { int c = getchar(); return c == EOF ? -1 : c; }
uint8_t file_open(const char *n) { fin = fopen(n, "r"); return !fin; }
int16_t file_getc(void) { int c = fgetc(fin); if (c == EOF) { fclose(fin); return -1; } return c; }
void out_c(char c) { if (c) putchar(c); }
void out_flush(void) { fflush(stdout); }
uint8_t interactive(void) { return isatty(0); }
uint8_t check_break(void) { return 0; }
void plat_exit(void) { fflush(stdout); exit(0); }
int main(int argc, char **argv) { return bc_main(argc, argv); }
uint8_t stack_low(void) { return 0; }
