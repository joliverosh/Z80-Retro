# Pruebas de ZOS 0.8 en la placa (camino a la 1.0)

Todo con ZOS 0.8 arrancado con `BOS 5` (ZOSBOOT.IMG nuevo en la pista de sistema del
disco 149). Guardar todo lo que sale en la consola y mandarlo.

## 0. Poner los archivos en A:

Los archivos de esta carpeta van a A:, usuario 0: FSTEST.COM, MSCTEST.COM, TRTEST.COM,
B3TEST.COM, OVTEST.COM, OVPRL.COM, OVL.DAT, OVL.PRL, P8.TXT, PRUEBA8.BAS, PRUEBA8.SUB,
LARGA8.SUB y CRONTAB8. Con la SD en el PC, o desde la placa con YMODEM:

```
XFER RB A:
```

(y en el PC mandar todos de una vez con `sb`). En A: ya tienen que estar SET, SHOW, ERASE,
SETDEF y TYPE3 (el TYPE de CP/M 3), que ya están.

## 1. PRUEBA8 (unos 2 minutos, sola)

```
PRUEBA8
```

No hay que tocar nada. Trabaja en G: en RAM (`RAMDISK 64`) y la quita al final; en A: no
deja nada nuevo. Lo que tiene que salir:

| Parte | Bien |
|---|---|
| FSTEST | make 01, close 02, open 01, read eof 01, 012C, rdrand 00, 00C8, size 00, 012C, delete 00 |
| MSCTEST / TRTEST | `MSC OK` / `00300 00 00100 00100 63 FF FF 00 00001` |
| CHKDSK G: | No errors |
| MBASIC PRUEBA8 | `MBASIC: suma 1..1000 = 500500` y vuelve a `A>` |
| DIR H: \| WC, GREP, WC < | tres líneas con números; WC < P8.TXT da `40 200 920` |
| CMP | Files are identical (1024 bytes) |
| B3TEST | D, MOVE, BDOS50, CRT, `FFFF FF 00`, B3 OK |
| OVTEST / OVPRL | `00` y las líneas del overlay, `FF` / `00desde el PRL: reubicado`, `FE` |
| ERA y REN de U.TXT con [RO] | `CP/M Error On G: Read/Only File`; con [RW] se borra |
| Claves | TYPE: `Password Error`; TYPE3 con `;CLAVE` muestra el archivo; ERA: `Password Error`; ERASE con `;CLAVE` lo borra; SHOW: Passwds Reqd `on`, con fecha |
| DATE | `2026-...`, `29/11/2026 ...` (UK), `2026-...` |
| 4 PRIMOS | PS con los cuatro (con ZOS arrancado desde la SD, ZOS ocupa 64 KB de RAM más que desde la flash: con `RAMDISK 128` el cuarto no cabía, por eso 64), después `[n] done` de los cuatro y PS sin ellos |
| XSUB | PIP copia W.TXT sin que se escriba nada; DIR G: lo muestra |
| Al final | CHKDSK A: No errors; MEM con lo mismo que al principio |

## 2. A mano (unos 5 minutos)

1. **MBASIC a mano**: `MBASIC`, escribir `PRINT 2+2`, después `SYSTEM`.
2. **^P**: en el indicador, `^P`, `VER`, `^P`, `DIR`. Con un terminal en la SIO B: el VER
   tiene que salir también ahí, el DIR no.
3. **CONIN: desde la SIO B**: `DEVICE CONIN:=CRT,SIOB`, después `PIP` y escribir la orden
   desde el terminal de la SIO B (`CON:=P8.TXT`). Volver con `DEVICE CONIN:=CRT`.
4. **[PAGE]**: `SETDEF [PAGE]`, `TYPE P8.TXT`: para en la línea 23 con `[more]`; una tecla
   sigue. `SETDEF [NO PAGE]`.
5. **SET [PROTECT=ON]** en un disco que no uses (por ejemplo `MOUNT K: 11`):
   `SET K:[NAME=X,PASSWORD=MAESTRA]`, `SET K:[PROTECT=ON]` (pide la clave: MAESTRA),
   `SHOW K:[LABEL]` (on), `SET K:[PROTECT=OFF]`.
6. **Segundo plano con el indicador**: `PRIMOS &` y escribir algo sin dar RETURN: lo de
   PRIMOS sale en su línea y vuelve `A>` con lo escrito.
7. **Consolas virtuales**: `^\ 2`, `PRIMOS &`, `^\ 1`, y al volver a la 2 está lo que escribió.

## 3. TORTURA (disco 153)

Con los `.COM` originales del disco 153 (`MOUNT T: 153`), las de la pasada de noviembre:
FUZZ con varias semillas (también `/B`), FSTORM (también dos a la vez), BRIDGE y BLKFCB.
Después de cada una, `CHKDSK` y `MEM`.

## 4. LARGA8 (uno o dos días)

```
LARGA8
```

Deja CRON en segundo plano con CRONTAB8: DF A: cada 5 minutos y un PRIMOS cada 15, todo a
A:CRON.LOG. Dejar la placa prendida y, mientras tanto, usarla normal (las consolas
virtuales, algún PRIMOS más). Al volver:

```
TYPE CRON.LOG | TAIL
PS
MEM
CHKDSK A:
```

Bien: CRON sigue en PS, CRON.LOG tiene las entradas hasta ahora (sin `not found` ni
`not enough memory`), MEM vuelve a lo del principio y CHKDSK no da errores. `KILL n`
(el pid de CRON) lo para.

## 5. Lo que nunca se probó en la placa

- La segunda tarjeta SD: `MOUNT J: 1 1` (disco 1 de la tarjeta 2), `DIR J:`, `COPY P8.TXT J:`, `CHKDSK J:`.
- La ZEPHYRUS: el arranque y PRUEBA8.
- ZOS grabado en la flash (`zos-0.8.bin` con la T48) con `ZOS.SYS` en A:.

## 6. LARGA10 (la prueba larga de la 1.0.1)

Hacen falta en A: `CRON10`, `LARGA10.SUB`, `P8.TXT` y `FSTEST.COM`. CRON, DF y CHKDIR están en
el disco 152: con ZOS arrancado desde la flash, antes `MOUNT I: 152` y `SETDEF H:,I:,*`; con
BOS 5, el 152 ya es H:. El log va a `CRON10.LOG`, aparte del `CRON.LOG` de la prueba de la 0.8.

```
LARGA10
```

Lo que hace CRON con la tabla `CRON10`:

| Cuándo | Orden | Qué prueba |
|---|---|---|
| cada 5 min | `DF A:` | el espacio de A: |
| cada 15 min | `PRIMOS` | cálculo, 6–7 s |
| min 2, 12, 22… | `FSTEST` | crear, escribir, leer, aleatorio y borrar `A:TEST.DAT` (37,5 KB): la caché con escritura diferida |
| min 7 y 37 | `PIP` y `CAT … >` de `P8.TXT` | dos copias, por la BDOS y por la redirección |
| min 8 y 38 | `CMP` y `WC <` | las dos copias iguales; la entrada redirigida (F1h) |
| min 3 | `SHA256 A:P8.TXT` | lectura; el resultado tiene que ser siempre el mismo |
| min 53 | `WC A:CRON10.LOG` | leer un archivo que crece |
| cada 6 h | `CHKDIR A:` | el directorio entero |

Al volver (por día, desde que arrancó):

```
TAIL CRON10.LOG
GREP -C 78498 CRON10.LOG          96 por día (PRIMOS)
GREP -C DELETE.00 CRON10.LOG      144 por día (FSTEST completo)
GREP -C IDENTICAL CRON10.LOG      48 por día
GREP -C 200.*920 CRON10.LOG      48 por día (WC <)
GREP -C NO.PROBLEMS CRON10.LOG    4 por día (CHKDIR)
GREP -C BAD CRON10.LOG            0
GREP -C ERR CRON10.LOG            0
GREP -C NOT.FOUND CRON10.LOG      0
GREP -C MEMORY CRON10.LOG         0
GREP -C DIFFER CRON10.LOG         0
PS
MEM
CHKDSK A:
```

Bien: los conteos como arriba (puede faltar uno en la hora en que se arrancó), CRON sigue en
PS, MEM vuelve a lo del principio y CHKDSK no da errores. En zemu, 42 minutos emulados dan
todo bien (DF, 3 PRIMOS, 4 FSTEST, CMP `Files are identical (1024 bytes)`, WC `40 200 920`,
CHKDIR `No problems found`).
