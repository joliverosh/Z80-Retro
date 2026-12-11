# F83: Forth-83 para CP/M y ZOS

El Forth-83 de Henry Laxen y Michael Perry, versión 2.1.0 para CP/M-80 (8080), de dominio
público. Los archivos vienen de `F83V2-80.ARK` (Forth Interest Group; copia en
github.com/janaite/forth83-80), con los nombres en mayúsculas de CP/M. Corre igual en CP/M 2.2,
CP/M 3, MP/M y ZOS.

Va en el disco 152 de la SD (la H: cuando ZOS arranca con `BOS 5`; con ZOS en la flash,
`MOUNT I: 152`). Es el Forth del submódulo 4e de OPIFEX: trae `SEE` para ver cómo quedó
compilada una palabra, `RECURSE` y un ensamblador 8080 (`CODE` … `END-CODE`).

| Archivo | Qué es |
|---|---|
| `F83.COM` | El sistema (24 KB) |
| `OPIFEX.BLK` | La criba y Hanoi del módulo 4 (pantallas 1 y 2) |
| `KERNEL80.BLK`, `EXTEND80.BLK`, `CPU8080.BLK`, `UTILITY.BLK`, `META80.BLK` | Los fuentes de F83, para volver a armarlo (ver `README.80`) |
| `BASIC.BLK`, `CLOCK.BLK`, `HUFFMAN.BLK`, `EXPAND80.BLK` | Ejemplos y utilidades |
| `README.80`, `-READ.ME`, `F83-FIXS.TXT` | La documentación original |

## Uso

```
F83 OPIFEX.BLK
1 LOAD 2 LOAD
CRIBA
HANOI
SEE MOVER
BYE
```

- `F83 archivo.BLK` abre ese archivo de pantallas; `n LOAD` carga la pantalla n y `n LIST` la muestra.
- Una línea escrita en la consola no puede pasar de unos 80 caracteres; una definición puede
  seguir en la línea siguiente.
- El ensamblador es de notación postfija con los nombres del 8080:
  `CODE DOBLE  H POP  H DAD  H PUSH  NEXT END-CODE` y después `21 DOBLE .` da 42.

## Probado en zemu con ZOS 1.0.3 (10-dic-2026)

| Prueba | Resultado | Tiempo a 7,3728 MHz |
|---|---|---|
| `CRIBA` (8191 banderas, 10 pasadas) | `1899` diez veces | unos 42,6 s |
| `HANOI` (16 discos) | `65535` | unos 22,2 s |
| `SEE`, `RECURSE`, `CODE` | bien | |
| `UNZIP F83 B:` y `F83` desde B: | los 14 archivos con su CRC bien | |

Los tiempos son la diferencia contra una corrida que solo define las palabras. Falta la placa.

Se probaron también los Forth del archivo propio (`cpm_archive/z80/por_probar/lenguajes/forth`):
el F83 de los discos de Compupro está dañado (el `.COM` empieza con texto del README), los dos de
NorthStar vuelven a CP/M enseguida (son para el hardware de la NorthStar) y el de Stackworks corre
pero es un fig-Forth sin `CREATE` ni `RECURSE` que vuelve a CP/M ante un error de compilación.
