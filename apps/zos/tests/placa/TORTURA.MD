# TORTURA en la placa (ZOS 0.8)

`TORTURA.SUB` (v3), `BRIDGE8.COM` y `SPIN8.COM` a A:, `FORMAT D:` (154 vacío) y `TORTURA`. Corre sola, unos 15 a 20 minutos: FSTORM solo tarda unos 5, los dos a la vez de 8 a 10, y mientras llena el directorio no escribe nada por un buen rato. No es un cuelgue: no apretar Ctrl-C (mata al de primer plano y para el `.SUB`). Usa
C: = disco 153 (FSTORM) y D: = disco 154 (vacío, lo único que escribe).

Bien: BRIDGE8 dice `bridge intact` las tres veces; cada `CHKDSK D:` dice `No errors`; con
los siete SPIN, PS muestra los que cupieron y el resto dice `Not enough memory`; después
de los 25 s, PS ya no los tiene y MEM vuelve a lo del principio; CHKDSK A: sin errores y
DATE con la fecha de verdad.

SPIN8 es el SPIN del 153 con la espera bien: la BDOS 141 cuenta tics de 60 Hz y el de
antes dormía el doble.

## FUZZ (aparte: `FUZZ8.SUB`)

`FUZZ8.COM` y `FUZZ8.SUB` a A:, `FORMAT D:` (154 vacío) y `SUBMIT FUZZ8` (solo `FUZZ8` corre el `.COM`, que va primero). Siete semillas, unos
5 minutos cada una: en total de 35 a 45 minutos. La pantalla se llena de letras al azar (la BDOS 111 con texto que se puede imprimir; con
bytes al azar, el terminal quedaba dentro de una secuencia `ESC P` o `ESC ]` y no mostraba nada
más, y parecía colgado) y entre medio salen los números (500, 1000…). A ratos se queda quieta
uno o dos minutos: no es un cuelgue, no apretar Ctrl-C.

Bien: cada semilla termina con `FUZZ OK: 4000 calls, program intact` (3000 las dos con
`/B`), cada `CHKDSK D:` dice `No errors`, MEM al final igual que al principio y CHKDSK A:
sin errores. Un `FAIL: the program changed after call n (function f, DE=x)` es lo que hay
que mandar.

El FUZZ del disco 153 es de antes de CP/M 3 en ZOS y llama al azar a funciones que en la
0.8 hacen de verdad lo que dicen (la 47 termina el programa, la 50 es la BIOS directa, la
59 carga un archivo encima, la 49 pone el SCB, la 104 el reloj) y además el modo de error
de CP/M 3 lo corta en el primer error. FUZZ8 pone el modo de error en FF y no llama a
esas, ni a las propias del shell (XSUB EDh/EEh: se quedaba con las líneas de la consola y
al salir el shell corría basura; ^P EFh; el redibujo del prompt F0h). Tampoco le pasa
direcciones 0000–003F ni 00C0–00FF: una 102 con el FCB en 00F3 escribía las fechas encima
de su propio código en 0100 (como en CP/M: nada lo protege, es el programa el que lo pide).
En el emulador pasan las siete semillas, con CHKDSK D: limpio y MEM igual.

Lo que FUZZ encontró en ZOS (ya arreglado): con el reloj puesto con basura (la BDOS 104 lo
aceptaba), la BDOS 100 (y todo lo que pone fechas) se quedaba colgada para siempre
calculando el año. Ahora una fecha que no puede ser cuenta como "sin reloj", y la 104 no
acepta fechas fuera de 2000–2099 ni horas y minutos que no sean BCD.

## A mano, después (unos 5 minutos)

1. **Matar a medias:** `C:FSTORM D: K 200 &`, `SLEEP 6`, `PS` (ver su número), `KILL n`,
   `CHKDSK D:` (No errors).
2. **Ctrl-C en ráfaga:** `PRIMOS` y Ctrl-C varias veces seguidas: el shell sigue.
3. **Basura por la consola:** pegar un texto con bytes raros (por ejemplo un pedazo de un
   `.COM` abierto como texto): el shell sigue.
4. **Sacar la tarjeta** (si quieres; solo escribe en D:): `C:FSTORM D: A 30 &`, sacar la SD
   unos segundos y volver a ponerla. ZOS tiene que avisar `disk error` y seguir; después
   `CHKDSK D:` (puede tener errores: es el disco de prueba) y `CHKDSK A:` (No errors).
