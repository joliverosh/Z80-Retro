# TORTURA en la placa (ZOS 0.8)

`TORTURA.SUB` (v2) y `BRIDGE8.COM` a A:, y `TORTURA`. Corre sola, unos 8 minutos. Usa
C: = disco 153 (FSTORM, SPIN) y D: = disco 154 (vacío, lo único que escribe).

Bien: BRIDGE8 dice `bridge intact` las tres veces; cada `CHKDSK D:` dice `No errors`; con
los siete SPIN, PS muestra los que cupieron y el resto dice `Not enough memory`; después
de los 25 s, PS ya no los tiene y MEM vuelve a lo del principio; CHKDSK A: sin errores y
DATE con la fecha de verdad.

**Sin FUZZ por ahora.** El FUZZ del disco 153 es de antes de CP/M 3 en ZOS y llama al azar
a funciones que en la 0.8 hacen de verdad lo que dicen: la 47 (encadenar) termina el
programa; la 50 (la BIOS directa) puede escribir crudo en cualquier unidad o copiar memoria
a cualquier lado; la 59 carga un archivo encima del programa; la 49 (poner el SCB) puede
dejar 128 registros por lectura y pisar la pila; la 104 pone el reloj con basura. Y como
el modo de error de CP/M 3 termina el programa, los errores que antes volvían con FF ahora
lo cortan. El FUZZ arreglado (`tests/tortura/fuzz.c`) todavía no termina con todas las
semillas en el emulador; cuando sí, va para la placa.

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
