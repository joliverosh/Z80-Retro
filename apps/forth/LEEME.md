# Forth para CP/M y ZOS: F83 y CamelForth

Dos Forth que corren igual en CP/M 2.2, CP/M 3, MP/M y ZOS. Van en el disco 152 de la SD (la H:
cuando ZOS arranca con `BOS 5`; con ZOS en la flash, `MOUNT I: 152`). Son los del submódulo 4e
de OPIFEX: cada uno muestra una manera de hacer un Forth.

| | F83 (`f83/`) | CamelForth (`camel80/`) |
|---|---|---|
| Autores | Henry Laxen y Michael Perry, 1984 | Bradford J. Rodriguez, 1994-1995 |
| Versión | 2.1.0 para CP/M-80 (8080) | 1.01, para el Z80 |
| Licencia | Dominio público | GPL 3 (`copying`); para uso comercial, consultar al autor |
| Tamaño | `F83.COM`, 24 KB | `CAMEL80.COM`, 5,5 KB |
| Norma | Forth-83 | ANS Forth (casi todo el núcleo) |
| `SEE`, ensamblador, editor, archivos de pantallas | Sí | No |
| Fuentes | En Forth (`*.BLK`), se vuelve a armar a sí mismo | En ensamblador Z80 (`*.azm`), el de los artículos *Moving Forth* |
| `CRIBA` (8191 banderas, 10 pasadas) | 1899 diez veces, unos 42,6 s | 1899 diez veces, unos 30,4 s |
| `HANOI` (16 discos) | 65535, unos 22,2 s | 65535, unos 9,9 s |

Los tiempos son de zemu a 7,3728 MHz con ZOS 1.0.3, contra una corrida que solo define las
palabras (10-dic-2026). Falta la placa. CamelForth es más rápido porque es de hilo directo y usa
los registros del Z80 (BC es el tope de la pila); F83 es de hilo indirecto y para el 8080.

## F83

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
- `OPIFEX.BLK` es nuestro (la criba en la pantalla 1, Hanoi en la 2). Lo demás viene de
  `F83V2-80.ARK` (Forth Interest Group; copia en github.com/janaite/forth83-80), con los nombres
  en mayúsculas de CP/M. `README.80` explica cómo volver a armar F83 con `META80.BLK` y
  `EXTEND80.BLK`.

## CamelForth

```
CAMEL80 < OPIFEX.FTH
```

o a mano:

```
CAMEL80
: CUADRADO DUP * ;
7 CUADRADO .
WORDS
BYE
```

- Distingue mayúsculas: las palabras van en mayúsculas. Lo que se escribe después de `CAMEL80`
  en la línea de CP/M se ejecuta al arrancar (`CAMEL80 2 3 + .`).
- No lee archivos: el programa se escribe o se pega en la consola. En ZOS, la redirección hace
  de archivo: `CAMEL80 < OPIFEX.FTH` corre `OPIFEX.FTH` línea por línea (CamelForth lee con la
  BDOS 10). Los comentarios van entre `(` y `)`; `\` no existe en esta versión.
- Los fuentes son los originales de Brad Rodriguez (`camel80.azm`, `camel80d.azm` con lo que
  depende de la CPU, `camel80h.azm` con las palabras de alto nivel, `cameltst.azm`), de
  github.com/jamesbowman/camelforth-z80 (carpeta `og`), con `readme.z80` y los glosarios
  `glosslo.txt` y `glosshi.txt`. Están para el ensamblador Z80MR; `mk.sh` los arma con zmac
  pasándolos antes por `expcamel.py` (expande las macros `head` e `immed`, cuyos nombres tienen
  comillas, comas y `<`, y renombra las etiquetas que chocan con zmac: `AND`, `OR`, `XOR`, `ABS`,
  `MOD`, `TYPE`, `IF`, `ELSE`). El único cambio al programa: `BYE` en mayúsculas (el original
  lo tenía en minúsculas, aunque `readme.z80` dice `BYE`).

## Los otros Forth del archivo

Se probaron los de `cpm_archive/z80/por_probar/lenguajes/forth`: el F83 de los discos de Compupro
está dañado (el `.COM` empieza con texto del README), los dos de NorthStar vuelven a CP/M
enseguida (son para el hardware de la NorthStar) y el de Stackworks corre, pero es un fig-Forth sin
`CREATE` ni `RECURSE` que vuelve a CP/M ante un error de compilación.
