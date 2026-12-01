# TORTURA: pruebas para intentar romper ZOS

Los programas están en este disco (153). Escriben **solo** en la unidad que se les da: usa el disco 154, que está vacío, como unidad de prueba.

```
MOUNT C: 153
MOUNT D: 154
C:BRIDGE
C:FUZZ D: 4000 7
CHKDSK D:
C:FSTORM D: A 30
CHKDSK D:
```

Después de cada prueba, `CHKDSK D:` tiene que decir `No errors`, y `PS` y `MEM` tienen que mostrar lo mismo que antes (nada colgado, la memoria de vuelta).

## Los programas

| Programa | Qué hace |
|---|---|
| `FUZZ d: [n [semilla]] [/B]` | n llamadas a la BDOS con funciones y parámetros al azar (5000). Los archivos al azar van solo a d:. Cada 64 llamadas y al final comprueba que el programa no cambió. Pone el modo de error de CP/M 3 en FF y no llama a las funciones que terminan el programa o hacen de verdad algo peligroso (47, 49, 50, 59, 104, las de procesos y las del shell: EDh–F0h); los valores chicos van de 0040 a 00BF para no pisar la página cero ni el programa. `/B` también apunta el DMA y el FCB al puente del sistema (FC00–FFFF) |
| `FSTORM d: [letra] [rondas] [/F]` | llena el directorio, crea y borra archivos de tamaños al azar y verifica cada registro, y escritura directa en lugares al azar. `/F` también llena el disco entero (4 MB, lento). Con otra letra se pueden correr dos a la vez |
| `BRIDGE` | pide a la BDOS que escriba en el puente (DMA y FCB en FC00, FF80, FFE0…) y comprueba que el puente sigue igual |
| `SPIN [s]` | se queda dormido s segundos (BDOS 141): para llenar la tabla de procesos |

`/V` en FUZZ escribe cada llamada antes de hacerla y `/Cn` comprueba el programa después de cada llamada desde la n: sirven para encontrar cuál fue.

## Más pruebas, desde el shell

- **Procesos:** `C:SPIN 600 &` siete veces: la séptima tiene que decir `Not enough memory`. Después `KILL` de cada uno, `PS` y `MEM`.
- **Matar a medias:** `C:FSTORM D: K 200 &`, `SLEEP 6`, `KILL n`, `CHKDSK D:`.
- **Dos a la vez:** `C:FSTORM D: A 15 &` y `C:FSTORM D: B 15`.
- **Ctrl-C:** `H:PRIMOS` y Ctrl-C varias veces seguidas; el shell tiene que seguir.
- **Basura por la consola:** pegar texto con bytes raros; el shell tiene que seguir.
- **Sacar la tarjeta** mientras FSTORM escribe (solo en la placa): ZOS tiene que avisar `disk error` y seguir.

## Lo que encontraron (19-nov-2026)

- **Un FCB con basura leía cualquier lugar de la tarjeta.** Los números de bloque del FCB no se revisaban: un bloque más allá del disco leía otro disco virtual de la SD, y escribiendo lo habría pisado; uno del directorio, el directorio. Ahora la lectura da fin de archivo y la escritura da error.
- **La BDOS escribía en el puente si se lo pedían.** Con el DMA o un FCB en FC00 o más arriba, la lectura, la búsqueda y la fecha escribían encima de la entrada de la BDOS y de los vectores de interrupción del proceso, y el programa moría. Ahora no se escribe nada de FC00 en adelante.

Lo que no se puede evitar en esta placa: el Z80 no tiene protección de memoria. Un programa que hace `OUT` a las páginas (60h–63h), o `DI` y `HALT`, puede tumbar el sistema. Se sale con RESET.
