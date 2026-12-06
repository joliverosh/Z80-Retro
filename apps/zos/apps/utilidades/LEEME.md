# Utilidades de H: que no están en la flash de ZOS 0.8

La H: de la flash (páginas 3-31, 464 KB) ya está llena: de 232 bloques de 2 KB usa 231.
Estos 23 programas suman unos 241 KB más, así que no caben ahí. Viven en el disco 152 de
la SD (`0152_ZOSH`), que es la H: cuando ZOS arranca desde la SD con `BOS 5` (ZOSBOOT).
Con ZOS en la flash, se usan montando ese disco: `MOUNT I: 152` e `I:DF`, etc.

## H/ (los binarios, tal como están en el disco 152)

| Programa | Qué hace | Fuente |
|---|---|---|
| AT, CRON | órdenes a una hora y según CRONTAB (solo ZOS) | `fuentes/cpmc/at.c`, `cron.c`, `zrun.h` |
| MAKE | rehace lo que cambió según MAKEFILE | `fuentes/cpmc/make.c` |
| ZHEX | editor hexadecimal de archivos y de discos | `fuentes/cpmc/zhex.c` |
| CHKDIR, UNERA | revisa el directorio y recupera borrados | `fuentes/cpmc/chkdir.c`, `unera.c`, `dskdir.h` |
| BC, DC | calculadoras de precisión arbitraria (`BC.MD`, `DC.MD`, `LIB.B`) | `fuentes/bc/` |
| DF | espacio de cada unidad (el `DF` del shell llama a `H:DF`) | `fuentes/util/df.c` |
| DIFF, FIND, TEE, CAL, FOLD, FMT, PASTE, JOIN, STRINGS, SPLIT | utilidades de texto y archivos | `fuentes/util/` |
| BASE64, UUENCODE, UUDECODE | binario a texto y de vuelta | `fuentes/util/` |
| TAIL | las últimas líneas: `TAIL [-n \| -n N] [archivo]`; con archivo lee hacia atrás desde el final (un log de cientos de KB sale en 1 s); de la entrada guarda solo las últimas en un anillo. También va en la H: de la flash (`build.sh` lo toma de aquí) | `fuentes/htc/TAIL.C` |
| LESS | mira un texto hacia adelante y hacia atrás, y busca: `LESS archivo` o `orden \| LESS`; no carga el archivo (ir al final de 200 KB es inmediato). Las teclas en `UTIL.MD`. También va en la H: de la flash | `fuentes/htc/LESS.C`, `ESCANEAR.AS` |

## Juegos y demostraciones

Desde el 6-dic-2026 la H: de la flash lleva solo el sistema; estos pasaron al disco 152. No se copian
aquí: se toman de donde se arman (los de `apps/cpmc`, con `apps/cpmc-zos.patch`, como estaban en la
flash).

| Programa | De |
|---|---|
| TETRIS, SNAKE, LIFE, MANDEL, BENCH, FACTOR | `apps/cpmc` |
| PI1K | `apps/pi` |
| ADIVINA.BAS, ALUNIZAJ.BAS, MANDEL.BAS, PIEDRA.BAS (para MBASIC) | `apps/basic/bas` |

PRIMOS, HANOI.BAS y PALITOS.BAS se quedan en la flash porque los usan las pruebas (PRUEBA8, TORTURA,
la regresión de zemu).

`UTIL.MD` es el manual de todas.

Ojo: `CHKDIR`, `UNERA` y `ZHEX -D` usan la BIOS de disco: con ZOS 0.3 solo andan bien en A:
(el error de BC que arregló la 0.4); con la 0.4 o posterior, en cualquier unidad.

## fuentes/

- `cpmc/`: los de este año que ya están en `apps/cpmc` del repositorio (rama v6); se arman con
  `mk.sh` de `apps/cpmc` (SDCC) o con HI-TECH C en la placa (disco 156).
- `htc/`: `TAIL.C`, `LESS.C` y `ESCANEAR.AS`, para HI-TECH C 3.09-21 (disco 157): `C -O -N TAIL.C`. Con `-N` queda en
  11 KB (6 bloques, lo mismo que el TAIL anterior), y por eso entra en la H: llena; la
  redirección la hace el shell de ZOS. `LESS.C` y `ESCANEAR.AS` (el ciclo de la búsqueda en
  ensamblador): `C -O -N LESS.C ESCANEAR.AS`; 17 KB; va en la H: de la flash (`build.sh` lo toma de aquí) y en el disco 152.
- `util/` y `bc/`: no están en el repositorio. Cada carpeta trae su `mk.sh` (SDCC, como
  `apps/cpmc`) y su `cpm.c`/`cpm.h`.
