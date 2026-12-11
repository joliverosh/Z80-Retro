# ZIOS v6: SD más rápida y caché de 16 KB (10-dic-2026)

Probado solo en zemu (el emulador de ZOS, que arranca ZLoader v6 tal cual), con CP/M 2.2 (`BOS 1`). Falta la placa, CP/M 3 y MP/M.

## Cambios

1. **SDA en alto con los CS del SPI** (`zlib/defs.asm`): `SPICS0_E`… pasan de 05h, 09h, 11h, 21h, 41h y 01h a 07h, 0Bh, 13h, 23h, 43h y 03h. El puerto 64h es el mismo para los CS y el SDA del I2C: cada acceso a la SD dejaba SDA en bajo (el problema que esquiva `I2C_REC`). Es lo que hace ZOS (`LATCH_IDLE` = 03h).
2. **Lectura de bloques más rápida** (`SPI_BRD`, `zlib/libspi.asm`): si SDA está alto, un bucle de 45 ciclos por bit en vez de 49 (el bit 1 que se lee del puerto sirve como MOSI = 1 para el bit siguiente). Si no, el bucle de siempre.
3. **La caché en una página de RAM de 16 KB** (`zios/sdblk.asm`): 32 bloques en vez de 8 (4 KB dentro de ZIOS). `MD_INI` reserva la página libre más alta (`CPAGE`) antes del disco en RAM, que por omisión baja de 12 a 11 páginas (G: 174 KB). La página va al banco 2 cuando se usa; `cpout`/`cpin` copian directo si el DMA no pasa del banco 1 y por `CBNC` (128 bytes en ZIOS) si cruza.
4. **La búsqueda en la caché**: primero la última ranura usada (cuatro registros de CP/M seguidos son el mismo bloque); si no, solo el byte bajo del sector de cada entrada, y la entrada entera si coincide.
5. **LRU de verdad**: un sello de 16 bits por ranura (`STAMP`, `STMPC`). Antes era un byte por ranura que se incrementaba en todas a cada acceso y se quedaba en FF: con 32 ranuras casi todas llegaban a FF y el empate lo decidía el número de ranura (la primera prueba con 32 ranuras leía *más* de la SD que con 8).
6. `cpout`/`cpin` con `LDI` de a 16 en vez de `LDIR`.

## Medido en zemu (CP/M 2.2, sin los 4 s del arranque)

| | Antes | Ahora | Lecturas de la SD |
|---|---|---|---|
| Leer 12 KB ocho veces (BDOS 20) | 8,6 s | 3,1 s | 294 → 118 |
| `PIP` de 20 archivos chicos, A:→B: y B:→C: | 23,7 s | 20,9 s | 508 → 441 |
| Leer 64 KB ocho veces (no cabe en la caché) | 38,7 s | 36,6 s | 1159 → 1156 |
| `PIP` de 64 KB | 14,1 s | 13,5 s | |
| Escribir 64 KB cuatro veces | 28,0 s | 26,9 s | |
| `DIR` y `STAT *.*` seis veces | 12,3 s | 12,2 s | 52 → 50 |

## Comprobado en zemu

- `XTEST`: 200 registros escritos con el DMA en 3FC0 y leídos con el DMA en 7FC0 (los dos cruzan de banco), iguales; `X.DAT` en la imagen de la SD, igual.
- `PIP` A:→B:→C: de 64 KB y de 12 KB, y A:→G:→B:: iguales byte a byte leyendo la imagen desde el PC.
- `I2C` encuentra el reloj (D0); `BOS 1` arranca; G: con 174 KB.

## En la placa, probar

- El reloj desde ZLoader y desde CP/M 2.2 (`CLOCK`), ahora sin los START falsos.
- La SD 1, CP/M 3 (`BOS 3`) y MP/M (MP/M tiene su propio driver de la SD en `apps/mpm/xios.asm`: no usa estos cambios).
- Al primer arranque el disco G: cambia de tamaño y se vuelve a formatear (se pierde lo que tenía).
