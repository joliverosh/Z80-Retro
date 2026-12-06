# Utilidades de H:

Programas chicos para ZOS y CP/M 2.2 (también MP/M II), en el disco 152 (H: de ZOS). Los que leen texto aceptan uno o más archivos; sin archivo leen la entrada estándar (en ZOS, de `<` o de una tubería; en CP/M, del teclado hasta Ctrl-Z). En CP/M la línea de órdenes llega en mayúsculas: las opciones valen igual (`-w 40` o `-W 40`).

| Programa | Qué hace |
|---|---|
| `DIFF [-U [n]] [-Q] a b` | las líneas que cambian entre dos archivos |
| `FIND patrón [d: ...]` | busca archivos por nombre en todas las unidades |
| `CAT [archivos]` | muestra o junta archivos (con * y ?); sin archivos, la entrada estándar (`DIR \| CAT`) |
| `TEE [-A] archivo` | copia la entrada a la pantalla (o a la tubería) y a un archivo |
| `CAL [[mes] año]` | calendario |
| `DF [d: ...]` | tamaño, usado, libre y archivos de cada unidad |
| `FOLD [-W n] [-S] [archivos]` | corta las líneas largas |
| `FMT [-W n] [archivos]` | rellena los párrafos hasta un ancho |
| `PASTE [-D lista] [-S] archivos` | junta líneas de varios archivos, una al lado de otra |
| `JOIN [-T c] [-1 n] [-2 n] [-A 1\|2] [-V 1\|2] a b` | junta las líneas de dos archivos ordenados por un campo común |
| `STRINGS [-N n] archivos` | los textos legibles de un binario |
| `SPLIT [-L n \| -B kb] archivo [nombre]` | parte un archivo en NOMBRE.001, .002… |
| `BASE64 [archivo]` / `BASE64 -D [archivo] nuevo` | a base64 y de vuelta |
| `UUENCODE archivo [nombre]` / `UUDECODE [archivo]` | a texto uuencode y de vuelta |
| `DC [archivos]` | calculadora de notación polaca inversa (ver `DC.MD`) |
| `XFER RB [d:]` / `XFER SB archivos` | recibir y mandar varios archivos por YMODEM |
| `MAKE [-F arch] [-N] [-K] [-A] [objetivo...]` | rehace lo que cambió según MAKEFILE (ZOS y CP/M 2.2) |
| `ZHEX archivo` / `ZHEX -D d: [registro]` | editor hexadecimal de un archivo o de los registros de un disco |
| `CHKDIR [d:] [-V]` | revisa el directorio de un disco (no cambia nada) |
| `UNERA [d:]nombre [usuario]` / `UNERA d:` | recupera un archivo borrado / lista los borrados |
| `AT hh:mm orden` / `AT +n[H] orden` | corre una orden a una hora (solo ZOS) |
| `CRON [archivo] [-L log]` | corre órdenes a sus horas según CRONTAB (solo ZOS) |
| `LESS archivo` / `orden \| LESS` | mira un texto hacia adelante y hacia atrás, y busca |

## DIFF

```
DIFF VIEJO.TXT NUEVO.TXT
3c3
< la linea de antes
---
> la linea de ahora
8a9,10
> dos lineas
> nuevas
```

Como el `diff` de Unix: `3c3` cambia, `8a9,10` agrega, `5,6d4` borra; `<` son las del primero y `>` las del segundo. `-U` da el formato unificado (`@@ -47,17 +47,6 @@`, con 3 líneas de contexto, o n), que es el que entiende `patch`. `-Q` solo dice si son distintos. Busca la diferencia mínima (algoritmo de Myers). Los dos archivos tienen que caber en memoria: en ZOS, unos 40 KB entre los dos.

## FIND

```
FIND *.BAS            en todas las unidades
FIND PIP.COM
FIND *.MD A: H:       solo en A: y H:
FIND H:*.COM
```

En ZOS mira las unidades montadas; en CP/M, las que ya están en uso (y la actual). Muestra el tamaño de cada uno y el total. Busca en el área de usuario actual.

## TEE

```
DIR | TEE LISTA.TXT | WC
DIR *.COM | TEE -A LISTA.TXT        -A: agrega al final
```

## CAL

```
CAL             el mes de hoy (el día de hoy resaltado)
CAL 2026        el año
CAL 2 2024      febrero de 2024
```

La fecha la toma del reloj de ZOS (el DS1307), de MP/M o de CP/M 3. CP/M 2.2 no tiene reloj: ahí hay que darle el mes y el año. Calendario gregoriano, años 1 a 9999.

## DF

```
Drive     Size     Used     Free  Use%  Files  Device
A:      4032K      56K    3976K    1%      4  SD0:100
H:      4032K     560K    3472K   13%     70  SD0:152
```

En ZOS, `DF` corre este programa (el shell ya no tiene su propia `DF`). `-h` se acepta y no cambia nada: ya sale en K o M.

## FOLD y FMT

`FOLD -W 40 ARCH.TXT` corta cada línea a 40 columnas (80 si no se dice); con `-S` corta después del último blanco, para no partir palabras. Los tabuladores van a la columna múltiplo de 8, como en `fold` de GNU.

`FMT -W 60 ARCH.TXT` junta las líneas de cada párrafo y las vuelve a cortar a 60 columnas (75 si no se dice). Un párrafo son las líneas seguidas con la misma sangría; las líneas en blanco y la sangría quedan.

## PASTE y JOIN

```
PASTE NOMBRES.TXT NOTAS.TXT          ana<tab>4.5
PASTE -D , A.TXT B.TXT C.TXT         separados por coma
PASTE -S -D , LISTA.TXT              un archivo en una línea
JOIN CLIENTES.TXT PEDIDOS.TXT        por el primer campo
JOIN -T , -1 2 -2 1 A.CSV B.CSV      campos con coma; el 2 de A con el 1 de B
JOIN -A 1 A.TXT B.TXT                también las de A sin pareja
```

Hasta 3 archivos en PASTE. JOIN necesita los dos ordenados por ese campo (`SORT`).

## STRINGS y SPLIT

`STRINGS PROG.COM` muestra las secuencias de 4 o más caracteres legibles (`-N 8`: de 8 o más).

`SPLIT -L 500 GRANDE.TXT` deja GRANDE.001, GRANDE.002… de 500 líneas (1000 si no se dice). `SPLIT -B 16 PROG.COM P` deja P.001, P.002… de 16 KB cada uno, tal cual. Para juntarlos:

```
PIP GRANDE.TXT=GRANDE.001,GRANDE.002,GRANDE.003
PIP PROG.COM=P.001[O],P.002[O]
```

## BASE64, UUENCODE y UUDECODE

```
BASE64 PROG.COM > PROG.B64          (líneas de 76, como base64 de GNU)
BASE64 -D PROG.B64 PROG.COM
UUENCODE PROG.COM > PROG.UUE
UUDECODE PROG.UUE                   arma el archivo que dice la línea "begin"
UUDECODE PROG.UUE -O OTRO.COM       con otro nombre
```

Sirven para pasar un binario como texto: pegándolo en la consola, por correo o con un programa que solo pasa texto. En CP/M los archivos van de a 128 bytes, así que lo que sale tiene el relleno del último registro.

## XFER: YMODEM

```
XFER RB           recibe los archivos que se manden (en el PC: sb archivos...)
XFER RB D:        y los deja en D:
XFER SB *.TXT X.COM   manda varios (en el PC: rb)
```

Con picocom: Ctrl-A Ctrl-S y `sb -k archivos` para mandar a la placa; Ctrl-A Ctrl-R y `rb` para recibir. Los nombres se pasan a 8.3 en mayúsculas al recibir y a minúsculas al mandar. Al recibir se usa el tamaño que manda el PC: el último registro se completa con 1Ah. Al mandar, el tamaño es el del archivo en registros (múltiplo de 128). Los nombres se muestran al final, porque durante la transferencia la consola es la línea. `XFER R` y `XFER S` siguen siendo XMODEM de un archivo.

## MAKE

```
# MAKEFILE
CF = -N -O
HOLA.COM: HOLA.C CPM.LIB
        C $(CF) $< CPM.LIB
```

Las órdenes empiezan con espacio o TAB; `$@` el objetivo, `$<` la primera dependencia, `$^` todas, `$*` el objetivo sin extensión. Un objetivo sin punto (`TODO:`) no es un archivo. CP/M no guarda fechas: MAKE anota en `MAKE.DAT` el CRC de cada dependencia cuando el objetivo sale bien, y rehace lo que cambió. Órdenes propias: `ERA`, `REN nuevo=viejo`, `ECHO`; `>`, `>>` y `<` como en el shell. En ZOS corre cada orden y espera; si falla o no queda el objetivo, para (`-K` sigue con lo demás). En CP/M 2.2 escribe `A:$$$.SUB` y lo corre el CCP. `-N` muestra lo que haría, `-A` rehace todo.

## ZHEX

Flechas o `^E ^X ^S ^D` para moverse, `^R ^C` una pantalla; se escribe en hexadecimal o (con TAB) en texto. `^G` va a un desplazamiento en hex, `^F` busca texto o bytes (`$C3 00 01`), `^L` busca otra vez, `^W` escribe lo cambiado, `^U` deshace lo no escrito del registro, `^Q` sale (pregunta si hay cambios). No agranda ni achica el archivo. Con `-D d:` muestra los registros del disco por la BIOS (`-D B: D` empieza en el directorio); ahí escribir pide confirmación.

## CHKDIR y UNERA

CHKDIR lee el directorio entero por la BIOS y avisa de usuarios o nombres malos, más de 128 registros en una entrada, bloques fuera del disco o dentro del directorio, bloques que usan dos archivos y extensiones que faltan; `-V` lista cada archivo con sus entradas y su tamaño. No cambia nada. (El `CHKDSK` del shell de ZOS mira menos; CHKDIR corre también en CP/M 2.2.)

Un archivo borrado queda en el directorio con E5h en el lugar del usuario, y sus bloques libres. `UNERA d:` lista los que hay y si se pueden recuperar; `UNERA nombre [usuario]` (admite `*` y `?`) lo devuelve al usuario dado o al actual, solo si ningún bloque suyo lo usa ya otro archivo y no hay otro con ese nombre. Hay que hacerlo antes de escribir en ese disco.

## AT y CRON

```
AT 17:30 ECHO hora de salir      ECHO sale en la consola
AT +10 PRIMOS > P.TXT            dentro de 10 minutos (+2H: 2 horas)
CRON                             lee CRONTAB y queda en segundo plano
```

AT y CRON quedan en segundo plano: `PS` los muestra y `KILL n` los para (cada uno es un proceso de 64 KB). La salida de la orden va al final de `AT.LOG` o `CRON.LOG`, salvo que la orden traiga su `>`; las órdenes son programas (`.COM`), no órdenes del shell como `DIR`. CRON vuelve a leer el archivo cada minuto y corre las órdenes que tocan una tras otra. El CRONTAB, como en Unix:

```
# minuto hora dia mes semana orden
*/15 * * * * DF A: B:
0 8 * * 1-5 ECHO buenos dias
30 23 * * * MAKE -K
@reboot ECHO CRON empezo
```

Cada campo: `*`, un número, `a-b`, una lista `a,b,c`, y `/k` (cada k) después de `*` o de un rango. Semana 0-6 (0 y 7 domingo). Si día y semana no son `*`, basta con que case uno. En el log va una línea con la fecha y la orden antes de su salida.

## LESS

```
LESS CRON.LOG          un archivo
DIR | LESS             la salida de una orden (se copia a $LESS.$$$ y se borra al salir)
```

| Teclas | |
|---|---|
| `ESPACIO` `f` `^F` AvPág | pantalla siguiente |
| `b` `^B` RePág | pantalla anterior |
| `RETURN` `j` `e` `^N` ↓ | una línea abajo |
| `k` `y` `^P` ↑ | una línea arriba |
| `d` / `u` | media pantalla abajo / arriba |
| `g` `<` Inicio / `G` `>` Fin | principio / final |
| `/texto RETURN` | busca hacia abajo, sin distinguir mayúsculas; `n` busca otra vez |
| `h` `?` | ayuda en la línea de abajo |
| `q` `Q` `ESC` `^C` | sale |

No carga el archivo: la pantalla es una posición, y para moverse busca los saltos de línea a un lado o al otro leyendo de a 1 KB. Abrir o ir al final de un archivo de 200 KB es inmediato; buscar de punta a punta lleva unos 20 s (casi todo es leer la SD), y cualquier tecla para la búsqueda. Abajo dice el nombre, la línea y el porcentaje; después de `G` o de buscar desde lejos, solo el porcentaje (no sabe el número de línea sin contar desde el principio). Pantalla VT100 de 80×24; las líneas de más de 79 columnas se cortan con `>` y los TAB van de 8 en 8. Con la salida redirigida (`LESS A > B`) solo copia. Hecho con HI-TECH C 3.09-21 (`fuentes/htc/LESS.C` y `ESCANEAR.AS`).

## Probado

En Linux, contra los programas de GNU: FOLD, STRINGS, PASTE y JOIN dan la misma salida byte a byte en todos los casos de prueba; DIFF, en 600 pares al azar, da un parche que `patch` aplica bien y nunca más largo que el de GNU (la mitad sale idéntica; la otra mitad elige otras líneas cuando hay empate); CAL coincide con el calendario de Python en 120 meses y 10 años, del año 1 al 9999; BASE64 y UUENCODE coinciden con `base64` y con el uuencode de Python, y vuelven al original. En la Z80 (zemu con ZOS) dan lo mismo que en Linux. FIND, DF y XFER se probaron en zemu: XFER mandó y recibió tres archivos por YMODEM con `sb` y `rb` de lrzsz, y XMODEM sigue igual. FIND, DF, CAL, DIFF y PASTE también en CP/M 2.2 (retroemu23). MAKE, ZHEX, CHKDIR, UNERA, AT y CRON en zemu con ZOS, compilados con SDCC y con HI-TECH C: MAKE arma CPM.LIB y los programas del disco 156 y rehace solo lo que cambió; CHKDIR encuentra un bloque compartido y una extensión que falta puestos a mano en la imagen; UNERA recupera un borrado y se niega cuando PIP ya usó sus bloques; AT y CRON corren sus órdenes al minuto que toca.

En ZOS, `TIME orden` ya está en el shell (mide también las órdenes internas). `DF` y `CAT` ya no son órdenes del shell: corren estos programas de H:.

OLIVEROS 2026
