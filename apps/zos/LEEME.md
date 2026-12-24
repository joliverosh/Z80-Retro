# ZOS 1.0.7 — sistema operativo para la Z80 CPU Rev 2.2 y la ZEPHYRUS

Hecho desde cero para nuestras placas: no usa ZLoader, ZIOS ni zlib. Arranca desde la flash, usa toda la RAM (y la de expansión del bus), la flash como disco y como memoria de programa, y la microSD con el mismo formato de siempre: los discos de CP/M 2.2 y de MP/M se leen y escriben tal cual.

**Versiones.** `VER` y el letrero de arranque dicen la versión y la fecha en que se armó (`kernel/version.inc`, la misma para el núcleo y el shell); la llamada 84h (sysinfo) da la versión en su primer byte y la firma en FFDC es `ZOS` más ese byte.

- **XFER del 11-dic-2026: ya no hace falta RTS/CTS.** En la placa, con un adaptador que no respeta CTS, XFER no pasaba ni el bloque 0, ni a 115200 ni a 230400. En zemu sin control de flujo (`NOFLOW=1`) pasaba lo mismo, y el registro de zemu (`DILOG`, ver abajo) mostró por qué: el núcleo tiene tramos de unos 2000 ciclos con las interrupciones apagadas (el tic, el bucle ocioso, la interrupción de la SIO que despierta al proceso), y a 115200 llega un carácter cada 640 ciclos con una FIFO de 3. Ahora XFER lee y escribe la SIO de su consola directamente (B si es la consola 1; si no, A), con las interrupciones apagadas desde que manda su respuesta (`C`, ACK o NAK) hasta que llega el bloque entero; las vuelve a prender para escribir en el disco, mientras el otro lado espera el ACK. La primera espera del principio también es directa (3 s); las siguientes van por el núcleo, para no parar el sistema si el PC tarda en empezar: si en una de esas llega algo, el bloque llegó a medias, se descarta y se pide de nuevo. Tres Ctrl-C mientras XFER espera (no dentro de un bloque), o uno mientras espera por el núcleo, cancelan. En zemu, sin RTS/CTS: 30 KB por YMODEM a 115200, a 230400 y a 9600, y FORTH.ZIP (126 KB) a 230400, iguales al original. Mientras llega un bloque (unos 90 ms el de 1 KB a 115200) las otras consolas y los programas en segundo plano se detienen, y lo que se escriba en la otra SIO en ese rato se pierde. `tests/xfer.sh` tiene casos nuevos (sin RTS/CTS a 230400, cancelar con Ctrl-C, mandar al PC con `XFER SB`, el PC que empieza tarde). zemu: `PTYBAUD` cambia la velocidad de la pseudoterminal (115200 si no se da), `DILOG=n` anota los tramos de más de n ciclos con las interrupciones apagadas y cada desborde de la SIO con dónde estaba la CPU.
- **1.0.7 (24-dic-2026): no se puede borrar un archivo que otro programa está escribiendo.** Probada solo en zemu.
  - Antes, `ERA` de un archivo a medio escribir dejaba libres sus bloques: el programa seguía escribiendo en ellos, otro archivo los podía tomar, y lo escrito se perdía. Ahora borrar (BDOS 19), renombrar (23), truncar (99) o crear otro con el mismo nombre (22) da `CP/M Error On A: File Currently Open`, con A = FF y H = 5. Con comodines, si uno de los archivos está en uso no se borra ninguno, como con los de solo lectura. `>` a un archivo así da `Cannot create the output file`.
  - Queda libre al cerrarlo, al terminar el programa (también con `KILL` o Ctrl-C) o si lo borra el mismo programa que lo escribe. Los que solo leen no estorban.
  - El núcleo (`uselock.asm`) anota hasta 18 archivos, al tomar un bloque y en la primera escritura después de abrir. **Lo que no cubre:** un archivo abierto en el que todavía no se ha escrito nada, y el mismo disco montado con dos letras.
  - `COPY` encima de un archivo de solo lectura o en uso da un solo error y para (antes seguía y terminaba en `Directory full`).
  - Los tiempos son los de la 1.0.6. Prueba nueva: `tests/lock.sh` (con `LKHOLD`); con la 1.0.6 da `LKHOLD BAD`. Página 0: 49 bytes libres.
- **1.0.6 (22-dic-2026): los temporales `.$$$` ya no van a la tarjeta si se borran enseguida, y caminos más cortos para la consola y los registros de 128 bytes.** Probada en zemu y en la placa (LARGA10, 26 horas; dos programas escribiendo a la vez).
  - **Los `.$$$` (tuberías, compiladores, editores).** Los datos y la entrada del directorio de un archivo con tipo `$$$` se quedan en la caché mientras corre el programa. Si se borra, sus bloques sucios se olvidan sin escribirlos (`x_discard`, para cualquier archivo que se borra). Si se renombra, primero van sus datos y después el directorio, como siempre. Si queda, se escribe en los segundos que siguen al próximo indicador del shell; `SYNC`, `REBOOT` y la BDOS 48 los escriben en el acto. **Lo que cambia:** un corte de luz antes de eso pierde el `.$$$`; los demás archivos siguen como en la 1.0.5. El borrado sí va a la tarjeta en el acto, porque sus bloques los puede tomar otro archivo. Si la tarjeta ya falló, los `.$$$` vuelven a ir en el acto, para que el programa se entere.
  - **Consola de a un carácter** (`c_quick`: BDOS 2 y 6, BIOS CONOUT), y registros de la SD (`blkof`, `bptr`): la cuenta del bloque es directa, sin las desviaciones generales del DPB.
  - **Renombrar (BDOS 23) y cambiar atributos (30) devuelven FF si la tarjeta no pudo grabar el directorio.** Antes decían que sí.
  - `BENCH` usa `BENCH.TMP`: con `BENCH.$$$` mediría la caché y no la tarjeta (87 KB/s al escribir). El `BENCH.COM` anterior da ese número en la 1.0.6; no es comparable.

  | zemu | 1.0.5 | 1.0.6 |
  |---|---|---|
  | BENCH: consola | 2887 car/s | 3155 car/s |
  | BENCH: leer / escribir 64 KB | 90,3 / 20,6 KB/s | 96,0 / 21,0 KB/s |
  | `DIR \| WC` | 0,20 s | 0,13 s |
  | `TYPE BIG.TXT \| WC` (64 KB) | 10,11 s | 8,20 s |
  | `TYPE BIG.TXT > T.$$$` | 6,45 s | 5,10 s |
  | `PIP` de 64 KB | 4,10 s | 3,80 s |
  | `COPY H:*.COM B:` | 19,10 s | 18,66 s |
  | Leer / escribir de a 128 bytes | 8,51 / 12,51 s | 8,18 / 12,20 s |
  | FSTORM (12 rondas) | 138,7 s | 129,5 s |

  Prueba nueva: `tests/tmp.sh`, con cortes de luz simulados en medio de tuberías, PIP, COPY, REN y ERA (80 cortes, y en ninguno quedó un bloque en dos archivos). Página 0: 72 bytes libres (borrar y renombrar pasaron a la segunda página, `ren.asm`).
- **1.0.5 (22-dic-2026): revisión del núcleo. Un error que cruzaba archivos, avisos que faltaban, y más rápido.** Probada solo en zemu. **Conviene actualizar:** el primer error daña datos y está desde antes de la 1.0.

  **Confiabilidad**
  - **Dos programas a la vez podían quedar con los mismos bloques (`alv.asm`).** Los bloques de un archivo que se está escribiendo están marcados solo en el vector de asignación hasta que se cierra o pasa de extensión. Si otro programa llamaba a la BDOS 13 o a la 37 (PIP lo hace al empezar), o si se usaban más de 12 unidades, el vector se rehacía del directorio y esos bloques se daban otra vez, sin aviso. Con dos programas escribiendo 64 KB y otro llamando a la 13, los datos quedaban mal y CHKDSK contaba 42 bloques usados por más de un archivo. Ahora cada proceso anota en qué unidades tomó bloques (`P_ALOC`, `P_ALOC2`) y el vector de una unidad no se olvida mientras otro proceso tenga los suyos ahí. Al matar un programa que escribía, lo que tomó sin cerrar vuelve a quedar libre (antes se perdía hasta la siguiente BDOS 13).
  - **Una tarjeta que acepta un bloque y no lo graba** ya no pasa en silencio: después de cada escritura (una por CMD25) se pide el estado con la CMD13 y, si hubo error, los bloques vuelven a quedar sucios y se reintentan; si no se puede, `disk error`. Si la CMD25 no terminaba, sus bloques se daban por escritos: ahora también se reintentan. Un token de error al leer se ve en el acto (antes, 4 s por intento).
  - **Un programa con su propia tabla de interrupciones (registro I o IM 1) ya no cuelga a ZOS** al llamar a la BDOS: el puente repone I = FFh e IM 2. La BIOS no lo hace (el puente quedó sin bytes libres).
  - **`>` a un disco lleno avisa:** `ZOS: disk full or error, output file incomplete`. Antes lo que no cabía se perdía sin decir nada.
  - **Leer el reloj ya no apaga las interrupciones** (2 ms: a 115200, unos 25 caracteres), ni el cambio de proceso va entero con ellas apagadas: lo más largo pasa de 15 800 ciclos a 2 900.
  - **Con `<`, el LF que sigue a un CR no llega al programa** (BDOS 1 y 10, BIOS CONIN), como si se tecleara. Un LF solo (archivos de Unix) sí.
  - `COPY` sin unidad en el destino mostraba basura en vez del nombre (la copia salía bien). El código de error de CP/M 3 (H) podía cambiar si el mensaje tenía que esperar a la consola.

  **Velocidad**
  - **La consola responde con la CPU ocupada:** al que le llega una tecla le toca el turno siguiente (`BOOST`). Con tres programas usando toda la CPU, de la tecla al eco pasa de 68 a 6 ms en promedio.
  - **La escritura diferida va de a 16 bloques** si alguien más quiere la CPU; antes se escribía toda la caché de una vez y las demás consolas esperaban.
  - Si una interrupción despertaba a un proceso justo antes del `HALT`, esperaba hasta la siguiente (hasta 8 ms).
  - **Buscar en el directorio:** las 16 entradas de un bloque se miran seguidas, sin pasar por la caché en cada una.
  - **Leer y escribir varios registros por llamada (BDOS 44)** y cargar programas: de a un bloque de 512 por copia (hasta 2 KB en la flash). Un bloque que se escribe entero no se lee antes.
  - **La salida a un archivo (`>`) va de a tramos**, como la consola desde la 1.0.4. La última ranura de la caché se mira primero, un registro por llamada no pasa por el lazo de varios, y buscar un bloque libre es más corto.

  | zemu, 7,3728 MHz | 1.0.4 | 1.0.5 |
  |---|---|---|
  | `FSTORM D: A 12` (crear, borrar, buscar, escribir al azar) | 212,6 s | 138,7 s |
  | `TYPE` de 64 KB `>` archivo | 21,2 s | 10,1 s |
  | Leer 64 KB 8 veces de a 2 KB (en la caché) | 3,3 s | 2,0 s |
  | Leer 64 KB 8 veces de a 128 | 8,9 s | 8,5 s |
  | Escribir 64 KB 4 veces de a 128 | 12,8 s | 12,5 s |
  | `COPY H:*.COM B:` | 21,5 s | 19,0 s |
  | Cargar MBASIC y salir | 0,20 s | 0,13 s |

  Para hacer lugar pasaron a la segunda página el arranque de la SIO y del CTC, `f_size`, `rd_open`, sysinfo, dfree y las BDOS 13 y 37 (`mover2.asm`, `alv.asm`). Quedan 287 bytes en la página 0 y 2970 en la segunda. De la pila del núcleo (256 bytes por proceso) sobraron siempre 140 o más en todas las pruebas.

  **zemu:** `!werr n k` y `!rerr n k` (los k bloques siguientes no se graban o no se leen), `KSTK=1` (pila del núcleo) y `KLAT=1` (de la tecla al eco).

  **Pruebas:** la regresión, `t_*` y `tests/*.sh` dan lo mismo que la 1.0.4, salvo el orden de lo que sale en segundo plano y las cuentas de la caché. FUZZ (también `/B`), BRIDGE y FSTORM, uno y dos a la vez con RST13, terminan bien y CHKDSK no ve errores. Nueva: `tests/alv.sh`. XFER R recibe 30 KB idénticos con RTS/CTS, sin él y con dos programas usando la CPU (con un emisor XMODEM-1K en Python), y `tests/xfer.sh`, con lrzsz, pasa sus 7 casos.

  **Queda sin resolver:** si un programa borra un archivo que otro está escribiendo, los bloques se liberan igual (no hay bloqueo de archivos como en MP/M), y el CRC de los bloques leídos de la SD no se revisa.

- **1.0.4 (11-dic-2026): la consola de a tramos, las escrituras con CMD25 y menos trabajo por llamada.** Probada solo en zemu, como la 1.0.2 y la 1.0.3.
  - **`c_run`: la salida de la consola de a tramos.** Los imprimibles seguidos (20h–7Eh) van de una vez: cada uno a la pantalla de la consola virtual y, si se ve, al puerto de la SIO esperando RR0, sin pasar por `c_out`, `tty_putc` y `vc_scr` por carácter. Lo que no es imprimible, el fin de línea (columna 80), una secuencia ESC a medias, `^P`, la salida redirigida, DEVICE, el aviso del shell o el anillo de la SIO con algo (`^S` o el transmisor atrasado) cortan el tramo y siguen por el camino de siempre. Los alternos son del programa: `c_run` los guarda y los usa como contadores. La usan la BDOS 9, la BDOS 111 (`c3_pblock`), el servicio 46 de ZIOS (`c_obk`) y `TYPE` del shell (los imprimibles seguidos con la BDOS 111; tabuladores, CR, LF y la paginación con la BDOS 2). La BDOS 2 sigue de a uno: preparar un tramo cuesta más que un carácter.
  - **`k_sysexit` mira de una vez si hay algo que hacer** (tarjeta cambiada, escritura pendiente, error de disco, RESCHED, PF_KILL) y si no vuelve en unos 170 ciclos; antes llamaba a `card_check`, `sync_due` y `k_retcheck` en cada llamada al sistema.
  - **Las escrituras de la caché en tramos con CMD25** (`flush.asm`, segunda página). `slot_flush` busca las ranuras sucias de los bloques de antes y de después en la misma tarjeta (un archivo que se escribe de seguido ocupa bloques seguidos) y las manda con una sola CMD25 (`FCh` y los datos por bloque, `FDh` al final), hasta 64 bloques por orden. Un bloque solo, una tarjeta sin iniciar o una CMD25 que falla van como antes por `sd_wr` (CMD24, con su reintento y su aviso). En zemu, `COPY` de 64 KB y `WRTEST` (64 KB, 4 veces) dejan 64 CMD24 y 26 CMD25 con 768 bloques, en vez de 834 CMD24. zemu no modela lo que tarda la tarjeta en grabar, así que la ganancia que muestra es poca; con una espera inventada de unos 3 ms por CMD24 y 0,3 ms por bloque de CMD25 (`BSY1=60 BSYM=6` en el zemu de pruebas), `WRTEST` pasa de 15,6 a 13,2 s. En la placa, `MEM` antes y después de una copia grande dice cuánto se espera ahora (`waits` de los escritos). zemu entiende CMD25.
  - **Las copias entre el núcleo y el programa sin pasar por variables** cuando no cruzan de página (`cpxf`): cada registro y cada FCB, unos 250 ciclos menos por copia.
  - Para hacer lugar en la página 0: `mem_probe`, `card_gone` y la BDOS de MOUNT (`n_mount`) pasaron a la segunda página (`mover.asm`), y el cuerpo de `slot_flush` a `flush.asm`. Quedan 30 bytes libres en la página 0.
  - Arreglo de zemu: la CMD25 (antes la rechazaba).
  - Lo que se probó y no se hizo: **leer adelantado** (pedir el bloque siguiente mientras nadie usa la CPU) no gana nada aquí, porque el SPI es por software: leer un bloque es la CPU moviendo bits (45 ciclos por bit), y adelantarlo cuesta lo mismo que leerlo después. **Copiar menos del FCB** a la vuelta tampoco es seguro: al pasar de extensión, `f_open2` copia la entrada del directorio entera (con los atributos de f1–t3) en el FCB.

  | zemu, 7,3728 MHz | 1.0.3 | 1.0.4 |
  |---|---|---|
  | 64 000 caracteres con la BDOS 2 | 20,3 s | 19,0 s |
  | 64 000 caracteres con la BDOS 9 | 13,1 s | 7,8 s (el puerto a 115200 pone el piso en 5,6 s) |
  | `TYPE` de 64 KB | 26,6 s | 13,3 s |
  | `CAT` de 64 KB (H:, servicio 46) | 18,2 s | 12,3 s |
  | `A:CAT` de 64 KB (cpmc, BDOS 2) | 24,6 s | 23,2 s |
  | BENCH: consola | 2744 car/s | 2914 car/s |
  | BENCH: leer 64 KB / de a 1 KB | 76,8 / 76,8 KB/s | 80,8 / 82,5 KB/s |
  | BENCH: escribir 64 KB | 19,5 KB/s | 20,1 KB/s |
  | Leer 64 KB 8 veces de a 128 (BDOS 20; la primera de la SD) | 9,3 s | 8,8 s |
  | Escribir 64 KB 4 veces de a 128 (BDOS 21) | 13,3 s | 12,8 s |

  La regresión, `t_fs`, `t_redir`, `t_ext`, `t_vc`…`t_vc4` y los `tests/*.sh` dan lo mismo que con la 1.0.3, salvo la hora (`sdfail.sh` cuenta un aviso de error menos, según cuándo cae el reintento). `TYPE` de 64 KB da el archivo idéntico; `VCTEST` y el cambio de consola con CO9 escribiendo en segundo plano dan la misma pantalla; `CMTEST P` con `^S`/`^Q` igual. Los archivos escritos con CMD25 (COPY de 64 KB, dos veces, y WRTEST) se leen idénticos desde la imagen. `tests/xfer.sh` (XMODEM y YMODEM con lrzsz) también da lo mismo, y LARGA10 corre 40 minutos emulados sin errores (CHKDSK sin errores).

- **1.0.3 (10-dic-2026): la SD se lee más rápido, y MEM dice cuánto se espera a la tarjeta.** Probada solo en zemu, como la 1.0.2.
  - **`sd_read` con 45 ciclos por bit en vez de 49** (`SPIRF`): después de `IN` y `RRA`, el bit 0 de A es SDA (bit 1 del puerto 64h), que con `LATCH_IDLE` está en 1, así que A sirve tal cual de MOSI = 1 para el bit siguiente y sobra el `LD A,D`. Solo si SDA está alto al empezar el bloque; si no, el bucle de antes. En zemu, la primera pasada de 64 KB (de la SD) baja de unos 3,6 a 3,3 s.
  - **Contadores de la SD en `cstat` (DFh)**: después de aciertos y fallos de la caché vienen bloques leídos, bloques escritos, vueltas esperando el FEh de cada lectura y vueltas esperando que la tarjeta termine de grabar (cada vuelta es un byte por el SPI, unos 60 µs). Los de la SD vuelven a 0 en cada `cstat`. Esto solo con E = 1: con E = 0 la llamada da los 8 bytes de antes y no toca los contadores, así un programa hecho para la 1.0.2 (con un buffer de 8 bytes) no se pisa. **MEM** los muestra: `SD since last MEM: 160 blocks read (waits 320), 136 written (waits 272)`. En la placa, `MEM`, una copia grande, `SYNC` y `MEM` dicen cuánto de cada escritura es la tarjeta grabando: si es mucho, vale la pena escribir los bloques seguidos con CMD25. Los contadores están en KD, al final del lugar del trampolín (7CF0–7CFF): en VARS ya no hay lugar.
  - Para hacer lugar en la página 0: `fs_init` (solo al arrancar) pasó a la segunda página (`x_fsinit`, en `sdinit.asm`) y la BDOS 152 (parse) también (`parse.asm`); las dos llaman a lo de la página 0 con `CALL0`. Quedan 138 bytes libres en la página 0.
  - La regresión, `t_fs`, `t_redir`, `t_ext`, `t_vc`…`t_vc4` y los `tests/*.sh` (también `xfer.sh`) dan lo mismo que con la 1.0.2, salvo la hora, el orden de la salida en segundo plano y la línea nueva de MEM.

- **1.0.2 (10-dic-2026): la consola y las copias del disco, más rápidas.** Probada solo en zemu (falta la placa); `tests/xfer.sh` (XMODEM y YMODEM por la SIO B, con lrzsz) da lo mismo que con la 1.0.1, y LARGA10 corre 40 minutos emulados sin errores. Cuatro cambios, medidos en zemu con 64 000 caracteres (líneas de 64) y un archivo de 64 KB:
  - **La salida por la SIO sin una interrupción por carácter.** Con el anillo vacío, el carácter va directo al puerto si el transmisor está libre (RR0 bit 2) y la interrupción de tx queda apagada (WR1 18h en la A, 1Ch en la B). Solo cuando hay que esperar (el transmisor ocupado o `^S`) el carácter va al anillo y se prende la interrupción (`tx_kick`) hasta que el anillo se vacía (`tx_next`). Antes cada carácter costaba una interrupción de unos 650 ciclos, casi lo que tarda en salir a 115200. Si el transmisor se vacía justo después de prender la interrupción, `tx_kick` lo ve en RR0 y manda el primero (escribir el dato borra la interrupción pendiente); `tty_txisr` mira RR0 antes de escribir.
  - **La pantalla de las consolas virtuales es un anillo de 24 líneas** (`VS_TOP`): un LF en la última línea ya no mueve 1840 bytes con LDIR (unos 39 000 ciclos), solo avanza `VS_TOP` y borra una línea. ESC [ J y ESC [ K se hacen por líneas; `x_vcdraw` redibuja igual. De paso: una línea de más de 80 columnas en la última fila dejaba un 00 en lugar de su carácter 81 (vc_lf no conservaba C).
  - **La BDOS 9 recorre el texto de a una página** (la del programa queda en la ventana 2 y solo se vuelve a poner si `c_out` la cambió) en vez de `ufetch` por carácter; `vc_scr` no guarda AF, HL ni IX (tty_putc no los necesita) y calcula IX en línea.
  - **Las copias entre el núcleo y el programa por la ventana 0** (`cpx0` y `kcopy`, que vive en KD junto al trampolín y pone la página del programa en la ventana 0 con CURW0, así una interrupción la vuelve a dejar). La ventana 2 ya no se toca, así que cada registro va directo de la caché al DMA (y del DMA a la caché) sin pasar por RECBUF: una copia de 128 bytes menos por registro. Lo que viene de la página 0 del núcleo (los DPB de la BDOS 31, `ccp3_img`) sigue por el camino de antes. El cargador de `.PRL` y el de `ZOS.SYS` miran el registro en RECBUF: lo piden con `RDKEEP`.
  - Para hacer lugar en la página 0: `sd_init` pasó a la segunda página (`sdinit.asm`, con sus copias de las rutinas del SPI), y salieron `sd_arg0` y `vc_ix`, que ya no se usaban.

  | zemu, 7,3728 MHz | 1.0.1 | 1.0.2 |
  |---|---|---|
  | 64 000 caracteres con la BDOS 2 | 34,3 s | 20,3 s |
  | 64 000 caracteres con la BDOS 9 | 25,8 s | 13,1 s |
  | `TYPE` de 64 KB | 41,6 s | 26,9 s |
  | BENCH (el de `apps/cpmc`): consola | 2000 car/s | 2744 car/s |
  | BENCH: leer de a 1 KB | 65,6 KB/s | 76,8 KB/s |
  | Leer 64 KB 8 veces de a 128 (BDOS 20; la primera de la SD) | 10,8 s | 9,6 s |
  | Escribir 64 KB 4 veces de a 128 (BDOS 21) | 13,7 s | 13,1 s |

  La regresión, `t_fs`, `t_redir`, `t_ext`, `t_vc`…`t_vc4` y los `tests/*.sh` dan lo mismo que con la 1.0.1, salvo la hora y el orden en que se mezcla la salida de un programa en segundo plano (`sdfail.sh` cuenta un aviso de error más o menos, según cuándo cae el reintento). `VCTEST` (`ESC [ H J K A B C D`, `ESC 7 8`, 30 líneas y líneas de 85 caracteres, y cambio de consola para redibujar) da la misma pantalla, salvo el 00 de la línea larga. Arranque desde `A:ZOS.SYS`, `SDIR.PRL`, `STAT DSK:`, `COPY`, `PIP`, `CMP` y `SHA256` de 64 KB, iguales.

- **1.0.1 (6-dic-2026): la entrada redirigida, de a 128 bytes.** En la placa, `WC A:CRON.LOG` (50 KB) tardaba 3,8 s y `WC < A:CRON.LOG` 16,3 s: GREP, WC y MORE leen la entrada redirigida con `sgetc` (`apps/cpmc/cpm.c`), que pedía cada carácter con la BDOS 1. La llamada nueva **F1h** (sread) da de una vez lo que queda del registro de la entrada (hasta 128 bytes) en el DMA; `sgetc` la usa y, si no está (ZOS anterior) o la entrada no está redirigida, sigue con la BDOS 1. En zemu, `WC < LOG.TXT` (152 KB, con la caché ya llena): de 49,6 s a 15,9 s (`WC LOG.TXT`, 10,9 s); GREP, de 101 a 67 s. La salida de WC, GREP y MORE (con tuberías, `<` y paginando) es la misma que con la 1.0. Los filtros de Semilla (SORT, SED, AWK…) leen por líneas con la BDOS 10 y no cambian. `apps/cpmc-zos.patch` rehecho (la parte de `delay` ya no se aplicaba).
- **1.0 (6-dic-2026).** La versión que se usa todos los días en la Z80 CPU Rev 2.2. Sobre la 0.8.4, solo `TIME` con redirección: `TIME WC < ARCHIVO` corría WC sin la entrada (la redirección se la quedaba TIME) y `TIME DIR > X` mandaba también el tiempo al archivo. Ahora la redirección es de la orden y el tiempo sale en la consola; con una tubería (`TIME TYPE X | WC`) se mide la primera etapa. La firma (FFDF, la llamada 84h, el número de serie) pasa a 10h.

  Lo que la 1.0 trae, en resumen: multitarea con hasta 512 KB y más con RAM de expansión, cuatro consolas virtuales en la SIO A y un shell en la SIO B; la BDOS de CP/M 2.2 entera y casi toda la de CP/M 3 (modo de consola, edición de línea, errores, claves, overlays, la BIOS de 33 entradas); redirección y tuberías; `.SUB`, XSUB, SETDEF; la flash como disco H: y la caché de disco con escritura diferida; arranque desde la flash, desde la SD (BOS 5) o desde `A:ZOS.SYS`; XFER por XMODEM y YMODEM; CRON y AT en el disco 152. Con una tarjeta que falla o que se saca a media escritura avisa y no pierde en silencio lo ya escrito (0.8.2–0.8.3). Ctrl-C para a cualquier programa que no apague las interrupciones ni pise FC00–FFFF.

  **Probado en la placa** (Z80 CPU Rev 2.2, flash SST39SF040): PRUEBA8, TORTURA v3, FUZZ8 (siete semillas), la prueba larga con CRON de 23 h, la SD2 (sacar en caliente a media copia, 0.8.3), CLOCK con la 0.8.4. **No probado a mano en la placa** (pasa en zemu): matar FSTORM a la mitad y la ráfaga de Ctrl-C de TORTURA; de PRUEBA8, MBASIC interactivo, `^P`, `CONIN:` desde la SIO B, `[PAGE]`, `SET [PROTECT=ON]` y el indicador con un programa en segundo plano. Tampoco en la ZEPHYRUS.
- **XFER del 6-dic-2026 (H: de la flash y disco 152):** recibe en `XFERTMP.$$$` y solo al terminar bien reemplaza el archivo que ya estaba; antes lo borraba al empezar y, si la transferencia fallaba, no quedaba ninguno. El aviso de `Too many errors` sugiere RTS/CTS, que es lo que falta cuando se pierden bloques. zemu: `NOFLOW=1` hace que la pseudoterminal no mire RTS, y al final dice cuántos bytes se perdieron por desborde de la SIO.
- **build.sh (6-dic-2026):** los programas de `apps/cpmc` que van en H: se toman de `apps/zos/apps/hflash`, armados con `apps/cpmc-zos.patch`. `build.sh` los tomaba de `$ZR/apps/cpmc`, cuyos `.COM` no traen el parche: una flash armada así (la primera 0.8.4) tenía GREP, WC, MORE y los filtros sin la entrada redirigida ni el camino rápido de ZOS, y 25 programas distintos de los probados en la placa. Ahora `build.sh` da la misma H: que la flash.
- **0.8.4 (6-dic-2026): los que duermen por tiempo ya no se despiertan 120 veces por segundo.** La BDOS 141 (delay) y `SLEEP` dormían en el canal del tic, y el tic los despertaba a todos en cada tic para que miraran si ya era la hora: un programa que duerme a ratos costaba un cambio de proceso por tic. Ahora el núcleo guarda el plazo más cercano (`TNEXT`) y el tic despierta solo cuando llega; XFER, que mira la consola en cada tic, sigue igual. Además CLOCK (`asm/clock.z80`): en ZOS no dormía (solo en MP/M; ahora reconoce ZOS por la firma de FFDC y duerme también), duerme 1/2 s entre vistazos al reloj, redibuja solo los dígitos que cambian, junta lo que escribe y lo manda de una vez con la BDOS 9 (antes, un carácter por llamada a la BDOS 6), escribe la fecha solo cuando cambia el día, y abajo dice `OPIFEX 2026`. En zemu, con CLOCK en primer plano (5 minutos): la CPU ocupada pasa de 98 % a 10,5 % (sin nada corriendo, 3,5 %); lo que queda es sobre todo la salida por la consola, carácter por carácter en el núcleo (la pantalla de la consola virtual y la interrupción de la SIO). La regresión da lo mismo que la 0.8.3; tres SPIN8 de 3, 6 y 9 s terminan igual que antes.
- **0.8.3 (6-dic-2026): sacar una tarjeta a media copia ya no deja archivos dañados ni escribe en otra unidad.** En la placa, con la 0.8.2, sacando SD1 mientras `PIP L:=H:*.COM` copiaba, ZOS avisó `49 block(s) not written` y CHKDSK no vio errores, pero TAIL, TALK y CLOCK estaban en el directorio con basura adentro: la entrada del directorio se escribía en el acto y los datos hasta 2 s después. Ahora `dir_write` primero escribe los datos pendientes de esa tarjeta (`card_sync`) y después la entrada; si los datos no se pueden escribir, la entrada queda pendiente. En zemu (`t_sdsaca`), sacando la tarjeta a media copia: con la 0.8.1, 3 de los 23 archivos del directorio dañados; con la 0.8.2, 4; con la 0.8.3, ninguno. Copiar los 38 archivos de H: tarda un 2 % más.
  Y la BDOS 14 deja la unidad elegida aunque no se pueda usar (antes devolvía FF y quedaba la de antes). PIP no mira ese FF y sus FCB llevan la unidad 0: con L: fuera, `PIP L:=A:ASM.COM` desde `B>` dejaba `ASM.$$$` en B: (`t_sdsel`), y por eso el error de CP/M 3 nombraba otra unidad (`CP/M Error On H:`). Ahora falla en L: y lo dice. El shell, si la unidad nueva no anda, vuelve a la de antes.
- **0.8.2 (6-dic-2026): las tarjetas que fallan ya no se llevan datos en silencio.** Con una microSD de 32 GB en SD1, PIP copiaba unos archivos, decía `NO DIRECTORY SPACE` y, al reiniciar, K: estaba vacía, sin ningún aviso. Esa tarjeta resultó dañada (acepta las escrituras y no guarda nada: leída en Linux es toda FF; ZOS veía bien lo que seguía en la caché y FF al volver a leer, y una entrada FF no está libre), pero buscando la causa salieron cuatro cosas que sí eran de ZOS:
  - El contacto de detección de cada zócalo se lee en cada tic; un solo tic distinto bastaba para dar la tarjeta por sacada, olvidar su caché (lo no escrito incluido) y desmontar sus unidades. Ahora el cambio tiene que durar 100 ms (`CDDEB`). En zemu, 11 cortes de 60 ms (`!blip 1 60`) durante `PIP K:=H:*.COM`: con la 0.8.1 la copia se corta (`Invalid Drive`); con la 0.8.2 los 38 archivos quedan idénticos.
  - Si una tarjeta se saca con bloques todavía sin escribir, lo dice: `ZOS: SD1 removed, 27 block(s) not written`.
  - La caché ya no reemplaza una ranura sucia que no se pudo escribir (antes la botaba): prueba otras hasta 8 y, si ninguna sirve, da error de disco; `cache_shrink` tampoco devuelve una página con algo que no se pudo escribir. Lo pendiente se vuelve a intentar cada 2 s y llega a la tarjeta cuando vuelve a responder (`!dead 1` / `!alive 1`: los 38 archivos quedan bien).
  - `dir_write` miraba FERR sin borrarlo antes: un error viejo de otra tarjeta hacía fallar el directorio de una buena (con SD1 sin responder, `PIP B:=…` en SD0 daba `NO DIRECTORY SPACE`). Y el aviso de error dice la tarjeta cuando lo que falló fue escribir la caché de otra: `ZOS: disk error on SD1:` (antes decía la unidad actual, `drive A:`).
  
  zemu tiene `!cdoff n` / `!cdon n` (solo el contacto), `!blip n ms` y `!dead n` / `!alive n` (la tarjeta deja de responder con el contacto puesto). `tests/regresion.txt` espera 200 ms después de `!eject 0`. La regresión, `t_fs`, `t_redir`, `t_ext`, `t_vc`…`t_vc4` y los `tests/*.sh` dan lo mismo que con la 0.8.1.
- **H: del 6-dic-2026 (núcleo 0.8.1):** la H: de la flash lleva solo el sistema, con LESS; los juegos y demostraciones van en el disco 152 (`apps/utilidades/LEEME.md`).
- **H: del 1-dic-2026 (mismo núcleo 0.8.1):** TAIL guardaba todas las líneas de la entrada en memoria (hasta 2000, sin mirar si malloc fallaba): con un archivo grande, como un CRON.LOG de dos días, no mostraba nada o pisaba la memoria. Ahora guarda solo las últimas *n* en un anillo y lee archivos de cualquier tamaño (probado con 318 KB y 6000 líneas). TAC y SORT, que sí necesitan todas las líneas, dicen `too many lines` en vez de seguir. Para que entren, HOLA.Z80 ya no va en H: (H: queda con 0 KB libres). Los cambios a `zr/apps/cpmc/semilla` están al final de `apps/cpmc-zos.patch`.
- **0.8.1 (30-nov-2026):** los pid van de 1 a FC. La prueba larga en la placa (CRON toda la noche) llegó al pid FD: CRON lanzó un PRIMOS con ese pid y lo esperó con `wait` E = FD, que es la marca de "cualquier hijo, sin esperar" (la que usa `init`). El wait volvió enseguida, CRON siguió y el PRIMOS quedó zombie para siempre, con su memoria. Pasaba con cualquier programa que espera a un hijo por su pid, incluido el shell. `tests/pidtest.sh` lanza 300 procesos y espera a cada uno por su pid: con la 0.8 queda el 253 zombie, con la 0.8.1 no queda ninguno.
- **0.8 (2-dic-2026):** lo que faltaba de CP/M 3. El modo de consola (BDOS 109: ^C solo como estado, ^S/^Q, tabuladores, ^C que no termina); la edición de línea de CP/M 3 en la BDOS 10 (^A ^B ^E ^F ^G ^H ^K ^R ^U ^W ^X); los errores de CP/M 3 con su modo (BDOS 45: `CP/M Error On B: Read/Only Disk` y el programa termina, o solo vuelve con el código en H); disco y archivo de solo lectura que de verdad no se escriben; las claves de los archivos (XFCB, BDOS 103 y 106, `ARCHIVO.TXT;CLAVE`, la orden `PROTECT` del shell); CONIN: y AUXIN: desde la SIO B; `SETDEF [DISPLAY]`; la BIOS de CP/M 3 entera (33 entradas: MOVE, DEVTBL, DRVTBL, TIME, FLUSH…); los overlays (BDOS 59, también `.PRL` reubicados); ^P; `SETDEF [PAGE]` y `[UK]`/`[US]`/`[YMD]` en el shell; y `SET [PROTECT=ON]` y la fecha de la etiqueta, que no andaban porque el SET de CP/M 3 trae un RSX (DIRLBL) que es solo para CP/M 3 sin bancos y ZOS lo cargaba igual. Para que la tabla de 33 entradas entrara en el puente se juntó el código repetido de la vuelta al programa; las 17 de CP/M 2.2 siguen siendo `JP` a destinos distintos, porque MBASIC (y otros) copian esos destinos y los llaman directo. Además: `PROG < ARCHIVO` le dejaba al programa la cola de la orden con un espacio (el que estaba antes del `<`), y WC y MORE, que miran si la cola está vacía para leer la entrada redirigida, no hacían nada (GREP sí, porque trae el patrón); ahora la cola va sin los espacios del final. Y MORE lee la tubería (`DF | MORE`): las teclas siguen saliendo del teclado. Y la TORTURA en la placa encontró que con el reloj puesto con basura (la BDOS 104 lo aceptaba) todo lo que pone fechas (la BDOS 100, crear, cerrar) se quedaba colgado calculando el año: ahora una fecha imposible cuenta como "sin reloj" y la 104 solo acepta 2000–2099 y horas y minutos en BCD. Y en un `.SUB`, los programas en segundo plano que terminan se recogen antes de cada línea (antes su memoria volvía recién al final del `.SUB`). Y cuando un programa en segundo plano (`PRIMOS &`, un `AT`) escribe en la consola mientras el shell espera la orden, el shell vuelve a mostrar el indicador, con lo que se llevaba escrito, cuando el programa deja de escribir (100 ms); antes había que dar RETURN.
- **0.7 (1-dic-2026):** XSUB y lugar en la página 0. Con `XSUB` en un `.SUB`, las líneas que siguen le contestan a los programas que leen una línea (BDOS 10: PIP, ED, DDT…), como el XSUB de CP/M 2.2. La plantilla del puente (FC00–FFFF, 1 KB) pasó de la página 0 a la segunda página: a la primera le quedaban 66 bytes y ahora le quedan 1117.
- **0.6 (30-nov-2026):** DEVICE y SETDEF de CP/M 3, y `!` entre órdenes. DEVICE conoce dos dispositivos, CRT (la consola del programa) y SIOB, y reasigna CONOUT:, AUXOUT: y LST: (`DEVICE CONOUT:=CRT,SIOB` copia la consola a la SIO B, `DEVICE LST:=CRT` manda la impresora a la pantalla). SETDEF pone la cadena de unidades donde se buscan los programas (la de siempre es H: y la actual), el orden COM/SUB, la unidad de los temporales de las tuberías, el formato de la fecha y el modo de página. Lo de DEVICE y SETDEF vale para la consola donde se dio, incluido el shell, hasta que se cambie o se reinicie. Además: el shell corre `A!B!C` como el CCP de CP/M 3. Y un arreglo que venía de antes: las variables de `bdos.asm`, `ext.asm` y `redir.asm` se agregan después de las del núcleo, y su ASSERT las dejaba llegar hasta 6000h, encima de los anillos de teclas de las consolas virtuales (5C00–5EFF). Con la 0.5 sobraban unos 60 bytes; los vectores de DEVICE los llevaron al límite y las variables de SETDEF lo pasaron (en la consola virtual 2 se perdían las teclas). Ahora los ASSERT dicen 5C00h y las tablas de DEVICE y SETDEF están en 5F00.
- **0.5 (29-nov-2026):** fechas y etiqueta del directorio de CP/M 3. Con un disco preparado por INITDIR y la etiqueta puesta con SET (`[CREATE=ON]`, `[ACCESS=ON]`, `[UPDATE=ON]`, `[NAME=...]`), ZOS anota la fecha de creación (o de acceso) y la de cambio de cada archivo, y DIR `[DATE]` y SHOW `[LABEL]` las muestran (BDOS 100, 101 y 102). Además, el PIP de CP/M 3 copiaba archivos más grandes de lo que eran (uno de 1 registro quedaba de 17): pide 128 registros por lectura y, al cortarse, toma todo H, y ZOS le daba la cuenta repetida en las dos mitades. Ahora, si se pidieron más de 16, H es la cuenta tal cual. Y la BIOS de disco deja leer al búfer del directorio de CP/M 3 (FE00, en el puente), que SET usa para ver si el disco pasó por INITDIR.
- **0.4 (29-nov-2026):** la BIOS de disco de los programas iba siempre a A:. Desde la 0.3, la copia del DPB que se hace antes de pasar a la segunda página (`bd_dpb`) dejaba BC en 0, y con eso la unidad que traía SELDSK en C y el tipo de escritura de WRITE: lo que se leía o escribía por la BIOS en B:, C:… se leía o escribía en A: (ZHEX -D, CHKDIR y UNERA en otra unidad miraban A:; un INITDIR B: escribía el directorio de B: encima del de A:). Además: el DPH que da SELDSK sirve ahora a CP/M 2.2 y a CP/M 3 a la vez (antes el búfer del directorio de CP/M 3 quedaba en 0000 y `SET [CREATE=ON]` leía el directorio sobre la página cero); los discos de la SD se ven con pistas de 128 registros y 4 reservadas (en el disco es lo mismo que 512 y 1: el directorio sigue en el registro 512), porque SET e INITDIR de CP/M 3 dividen por el byte bajo de SPT y con 512 se colgaban; la BDOS 50 hace también la BIOS de disco (INITDIR la usa así); y la BDOS 99 trunca.
- **0.3 (27-nov-2026):** las llamadas de CP/M 3 (la BDOS da la versión 3.1); los `.COM` con RSX de CP/M 3 (GET, PUT, SAVE, el SUBMIT de CP/M 3); TAB completa nombres; en los `.SUB`, las líneas con `:`. Tres arreglos que salieron compilando con HI-TECH C y probando ZHEX: una interrupción justo cuando el núcleo volvía al programa (después de cambiar de proceso) guardaba la pila del núcleo como la del programa, y el shell volvía a empezar (`sh: pid 1` otra vez); y la lectura directa (BDOS 33) de una extensión que no existe dejaba el FCB de modo que la escritura directa siguiente (BDOS 34) fallaba: ahora queda como en CP/M 2.2 (s2 = C0h), y el LINK de HI-TECH arma bien los `.COM` de más de 16 KB; y la BIOS de disco que ven los programas (SELDSK, READ, WRITE por la tabla de FF00) daba un DPB en ceros para la SD y la flash, porque la segunda página del núcleo no ve los DPB que están en la primera: ahora los copia la primera antes de pasar a la segunda (ZHEX -D, CHKDIR y UNERA leen el directorio así).
- **0.2 (25-nov-2026):** archivos de órdenes `.SUB` y `SUBMIT`; el indicador siempre en una línea nueva (llamada EAh); abrir y crear ponen s2 en cero; FC00–FC05 se puede escribir; `DF` y `CAT` pasan a ser programas de H:; XFER con YMODEM; `TIME`.
- **0.1 (nov-2026):** la primera que corrió en la placa.

Los mensajes en pantalla están en inglés; los comentarios de los fuentes y esta documentación, en español.

## Qué ofrece

| | |
|---|---|
| Multitarea | Preventiva, turno rotativo, tic de 120 Hz (CTC canal 1), 3 tics por turno. Hasta 12 procesos |
| Memoria por programa | **64 KB propios**: las 4 ventanas de 16 KB son del programa. **TPA de 0100 a FBFF (63 KB)**, contra 48 KB en MP/M. MBASIC da 38 968 bytes libres |
| Aislamiento | Cada proceso tiene sus páginas; uno no puede escribir en la memoria de otro ni en la del núcleo |
| Programas a la vez | Con los 512 KB de la placa, **6 programas de 64 KB** más los dos shells. Con RAM de expansión, más (se detecta sola) |
| Núcleo | En la flash, corre desde ahí: no gasta RAM en código. Página 0 (15,3 KB de 16) con todo lo que va rápido, y una segunda página (9,2 KB de 16) para lo que se usa poco (NVRAM, disco en RAM, BIOS de disco, ZOS.SYS, FORMAT, las pantallas de las consolas virtuales, CP/M 3 —edición de línea, errores, claves, dispositivos, overlays—, RSX, XSUB y la plantilla del puente), con llamadas lejanas por un trampolín en la RAM del núcleo |
| Caché de disco | Toda la RAM libre, hasta 256 KB, bloques de 512 con reemplazo por reloj. **Crece cuando un programa termina y se achica sola** cuando un programa nuevo necesita memoria (mínimo 32 KB) |
| Disco | A:–P: discos virtuales de 4 MB de la SD (A: = disco 1 … P: = disco 16, como ZIOS), H: = disco en flash de 464 KB, solo lectura, **G: disco en RAM** opcional (`RAMDISK`). SD y SDHC; dos tarjetas |
| Escrituras | Diferidas en la caché; el directorio va a la tarjeta en el acto; lo demás, al terminar el programa, con `SYNC`, cuando la CPU está ociosa o a más tardar a los 2 s en la siguiente llamada al sistema. Un bloque nuevo escrito en orden no se lee antes |
| Confiabilidad de la SD | Si una lectura o escritura falla, la tarjeta se vuelve a iniciar y se reintenta. Si se saca la tarjeta, la caché la olvida; al ponerla se inicia sola. Los errores se avisan en la consola del programa (`ZOS: disk error on drive A:`) y la BDOS devuelve el código de error |
| Consolas | SIO A y SIO B, por interrupción y con RTS. Anillos de 256 bytes. Velocidades guardadas en la NVRAM del DS1307 (`BAUD`), compatibles con las de ZLoader |
| Consolas virtuales | **Cuatro en la SIO A**, cada una con su shell (el de la 2, 3 y 4 se abre la primera vez que se va a ella). Se cambia con **Ctrl-F1…F4** o con **Ctrl-\\ 1…4** (`Ctrl-\ Ctrl-\` manda un Ctrl-\). La que no se ve sigue corriendo; lo que escribe queda en su pantalla (80×24) y se redibuja al volver |
| Primer y segundo plano | `prog &`, `FG n`, `KILL n`; **Ctrl-C** detiene al de primer plano (a los que leen la consola en crudo, como VI, con tres Ctrl-C), aunque no llame nunca a la BDOS: un lazo, un `HALT` o un programa que pisa toda su memoria (`tests/ctrlc.sh`). No se pueden detener, y solo queda el reset: un programa que hace `DI` y se queda en un lazo (sin interrupciones no hay Ctrl-C, y el NMI solo puede venir de una tarjeta del bus; además 0066h cae en el FCB de CP/M) y uno que escribe en FC00-FFFF, el puente con el núcleo (la placa no protege la memoria) |
| Redirección y tuberías | `prog > archivo`, `>> archivo`, `< archivo`, `a | b | c`; también con las órdenes internas (`DIR > LISTA.TXT`, `PS >> LOG`) |
| Pasar archivos | `XFER R archivo` / `XFER S archivo` por XMODEM (128 y 1K, CRC o suma); `XFER RB` / `XFER SB archivos` varios por YMODEM |
| Reloj | DS1307 por I2C; `DATE` lo lee y lo cambia (hora local, la misma que usa ZLoader) |
| Actualizar sin grabar la flash | Si A: tiene `ZOS.SYS` (las dos páginas del núcleo y el shell), ZOS arranca con él desde la RAM |
| Arranque | `A:ZOS.RC`: órdenes que el shell de la consola 0 corre al empezar |
| Compatibilidad | BDOS de CP/M 2.2 completa (0–40) y las llamadas de CP/M 3 (45–112, ver "CP/M 3"), BIOS de consola **y de disco** (SELDSK, SETTRK, SETSEC, SETDMA, READ, WRITE: STAT y utilidades de disco), con las 33 entradas de CP/M 3 desde la 0.8, los servicios de ZIOS por `RST 30h` que usan nuestros programas (0, 4, 5, 6, 28, 31, 44, 45, 46) y lo de MP/M que usan nuestros programas: lectura y escritura de varios registros (BDOS 44), `delay` (141), terminar (143), `parse` (152), número de consola (153), fecha (155) y **programas `.PRL`** (se cargan en 0100h). Corren SDIR.PRL, SHOW.PRL y DIR.PRL; TOD.PRL y STAT.PRL miran por dentro de MP/M y no |
| Herramientas del sistema de archivos | `COPY` (rápida, con comodines y patrón de destino), `CHKDSK` (punteros fuera de rango, bloques compartidos por dos archivos, ocupado y libre) y `FORMAT` |
| Ensamblador | **ZAS**, el de MP/M, corre tal cual en H: (con el camino rápido de ZOS: BDOS 44 y servicio 46): ensambla XFER (1179 líneas) en 13,9 s, idéntico byte a byte al de zmac. También ASM y LOAD de DRI |

### Velocidad (emulador, 7,3728 MHz)

| | ZOS 0.5 | MP/M 1.3/1.4 en la placa |
|---|---|---|
| PRIMOS (78 498 primos) | 7 s | 7 s |
| PI1K | 26 s | 27 s |
| 6 × PRIMOS a la vez | 37 s cada uno | — (48 KB por banco) |
| Copiar MBASIC.COM (24 KB) de H: a A: | 0,64 s con `COPY`, 1,75 s con PIP | — |
| Copiar MBASIC.COM a G: (RAM) | 0,54 s con `COPY`, 0,84 s con PIP | — |
| ZAS, ensamblar XFER.ASM (1179 líneas) | 13,9 s | — |
| BENCH: consola / leer / escribir | 3690 car/s (5020 sin las pantallas de las consolas virtuales), 89 KB/s, 72 KB/s (1 KB por llamada) | — |
| XFER, 30 KB por XMODEM-1K a 115200 | 11 s (recibir, con escritura en la SD), 8 s (mandar) | 844 BPS |

- El cálculo corre a la velocidad de la CPU: el tic y los cambios de proceso cuestan poco.
- La búsqueda en el directorio llega solo hasta la última entrada usada de cada unidad (no recorre las 512): abrir, cerrar y crear archivos es varias veces más rápido.
- Cada carácter que sale por la SIO A también se anota en la pantalla de su consola virtual; eso le quita a la consola alrededor de un cuarto de su velocidad, y es lo que permite redibujarla al volver.
- La SD queda en lo que da el SPI por software (≈27 ms por bloque de 512). La primera vez que se usa una unidad se lee su directorio entero (16 KB, ≈0,9 s); después todo sale de la caché.

## Shell

```
ZOS 0.3 (2026-11-26) - Z80 multitasking OS (OLIVEROS 2026)
512 KB RAM
Time: 2026-11-10 19:33:52
SD0: SDHC
SD1: -
240 KB disk cache
ZOS 0.3 (2026-11-26) shell. HELP lists the commands.
sh: pid 1
A>PRIMOS &
[3]
A>DIR H:*.BAS | SORT -r > ORDEN.TXT
A>TYPE HANOI.BAS | GREP PRINT | WC
      3      25     179
A>PS
  PID PPID  S   TTY   MEM     CPU  NAME
    0    0  S   0    16K     0s  init
    1    0  R   0    16K     1s  sh
    2    0  S   1    16K     0s  sh
    3    1  R&  0    64K     2s  primos
```

| Orden | |
|---|---|
| `d:` | cambia de unidad |
| `DIR` / `LS [patrón]` | lista |
| `TYPE archivo` | muestra un texto (`CAT` es el programa H:CAT desde el 20-nov-2026) |
| `ERA` / `RM patrón` | borra |
| `REN nuevo=viejo` | renombra |
| `USER n` | área de usuario |
| `PS`, `TOP` | procesos (TOP se actualiza cada segundo hasta una tecla) |
| `KILL pid`, `FG pid` | detener / traer al primer plano |
| `MEM` / `FREE` | memoria y caché |
| `DF [d: ...]` | el programa H:DF: tamaño, usado, libre, archivos y disco de cada unidad (desde el 20-nov-2026 ya no es una orden del shell). Con ZOS en la flash, donde H:DF no está (vive en el disco 152), desde la 0.8 el shell hace uno igual |
| `MOUNT` / `MOUNT d: n [tarjeta]` | mapa de unidades / pone el disco virtual n en d: (`n` = 0 la deja sin disco) |
| `RAMDISK [KB]` | G: en RAM (múltiplo de 16 KB; 0 lo quita y G: vuelve a ser el disco 7 de la SD). Se pierde al apagar |
| `BAUD [A\|B velocidad]` | velocidades de las SIO: 230400, 115200, 9600, 4800, 2400, 1200, 600, 300 (las de 9600 o menos, con el reloj del CTC: puente en CLK0_OUT). Se guardan en la NVRAM, igual que en ZLoader |
| `SYNC` | lo pendiente a la SD |
| `DATE [AAAA-MM-DD HH:MM:SS]` | fecha y hora (local) |
| `TIME orden` | cuánto tarda (la redirección es de la orden: `TIME WC < X`; desde la 1.0) |
| `REBOOT` | escribe todo y arranca de nuevo |
| `COPY` / `CP origen destino` | copia de a 6 KB (lecturas y escrituras de 16 registros). Destino: `B:`, `B:NOMBRE.EXT` o un patrón (`COPY *.BAS B:*.BAK`). No copia un archivo sobre sí mismo; si el disco se llena, no deja el destino a medias |
| `CHKDSK [d:]` | archivos, entradas del directorio, KB usados y libres; avisa de punteros fuera del disco y de bloques que usan dos archivos |
| `FORMAT d:` | deja vacío el directorio de la unidad (pregunta antes). H: no |
| `UPTIME`, `SLEEP s`, `CLS`, `VER`, `HELP` | |
| `prog [args] [&]` | corre un programa; `&` lo deja en segundo plano |
| `SUBMIT archivo [args]` / `archivo [args]` | corre las órdenes de `archivo.SUB`, como el SUBMIT de CP/M (ver abajo) |
| `orden > f`, `>> f`, `< f`, `a \| b` | redirección y tuberías (los temporales `$PIPE0.$$$` y `$PIPE1.$$$` van en la unidad de `SETDEF [TEMPORARY=]`, si se puso; si no, en la actual, o en A: si es H:; se borran al terminar) |
| `PROTECT d: ON\|OFF [clave]` | pide (o deja de pedir) las claves de los archivos en d:, como `SET d:[PROTECT=ON]` (ver "Claves"). Desde la 0.8 |
| `XSUB` | en un `.SUB`: las líneas que siguen van a los programas que piden una línea (ver "Archivos de órdenes"). Desde la 0.7 |
| `a ! b ! c` | varias órdenes en una línea, una después de la otra, como en CP/M 3 (desde la 0.6). Si una termina con Ctrl-C, las que siguen no corren. Sirve también dentro de los `.SUB` |

Teclas: flechas arriba y abajo (o `^W`) para el historial (8 órdenes), TAB completa el nombre (ver abajo), BS/DEL, `^U`/`^X` borra la línea, `^C` la cancela, `^P` copia la consola a la impresora (desde la 0.8). En la SIO A, Ctrl-F1…F4 o `^\ 1`…`^\ 4` cambian de consola virtual.

Si un programa en segundo plano escribe en la consola mientras el shell espera la orden, lo suyo empieza en una línea nueva (no pegado al `A>`) y, cuando termina de escribir (100 ms sin nada), el shell vuelve a mostrar el indicador y lo que ya estaba escrito (desde la 0.8). Vale también para la consola de la SIO B: lo que otra consola manda a la impresora (LST: es la SIO B) aparece así en la del shell de la SIO B.

Los programas se buscan en la unidad dada o, sin unidad, por la cadena de SETDEF (la de siempre: H: y después la actual; ver "SETDEF"); con el usuario actual y después con el 0.

**`A:ZOS.RC`** (usuario 0): una orden por línea; las que empiezan con `;` se saltan. Ejemplo:

```
; al arrancar
RAMDISK 128
PIP G:=H:MBASIC.COM
MOUNT I: 20
```

**TAB.** Completa la última palabra con los nombres de archivo que empiezan así (en la unidad que diga, o en la actual). En la primera palabra, los programas: los `.COM` y `.SUB` de la unidad actual y de H:, sin la extensión. Si hay uno solo, lo completa y deja un espacio; si hay varios, agrega lo que tienen en común, y si no hay nada que agregar, los muestra. Con nada que coincida, suena la campana.

### CP/M 3

Desde la 0.3 la BDOS da la versión 3.1 (BDOS 12 → 0031h) y tiene las llamadas de CP/M 3 que usan los programas (`kernel/cpm3.asm`):

| BDOS | | En ZOS |
|---|---|---|
| 44 | varios registros por lectura | 1 a 128 (antes 1 a 16). Si se cortó, los que se hicieron van en H: con 16 o menos pedidos, en las dos mitades (`n·11h`: MP/M II los da en la mitad alta y SLR Z80ASM toma la baja con `AND 0Fh`); con más de 16 (solo CP/M 3 deja), H es la cuenta tal cual, como la usa el PIP de CP/M 3 (desde la 0.5) |
| 45 | modo de error | desde la 0.8: FF solo vuelve (A = FF, H = el código), FE muestra el error y vuelve, cualquier otro lo muestra y termina el programa (ver "Errores") |
| 46 | espacio libre | 3 bytes en el DMA, en registros |
| 47 | encadenar | la orden del DMA corre cuando el programa termina (el shell la pide con EBh) |
| 48 | escribir lo pendiente | como `SYNC` |
| 49 | SCB | se arma con lo del proceso: versión, ancho y largo de la consola (80×24), columna, modo de consola, delimitador, DMA, unidad, usuario, registros por lectura, modo de error, fecha y hora. Al poner: código de retorno, modo de consola, delimitador y modo de error. Desde la 0.6, los vectores de dispositivos (+22..+2B) y lo de SETDEF (+0C fecha, +18 orden COM/SUB, +2C y +2D página, +4C..+4F cadena de unidades, +50 temporales) se guardan en la consola: los ven los programas que se corran después en ella |
| 50 | BIOS directa | lo mismo que la tabla de FF00 (ver "La BIOS"): consola, impresora y auxiliar por donde diga DEVICE, los discos (desde la 0.4), DEVTBL (desde la 0.6) y desde la 0.8 el resto de CP/M 3: AUXIST, DRVTBL, FLUSH, MOVE, TIME |
| 59 | cargar un overlay | desde la 0.8: DE = FCB (con el tipo puesto), la dirección de carga en r0–r1; lee el archivo entero ahí y da 0, FF si no está o FE si pasa de FBFF. Un `.PRL` se reubica como en CP/M 3: la dirección tiene que estar en comienzo de página (si no, FE), la cabecera de 256 bytes se saca y a cada byte marcado en el mapa se le suma la página menos 1. Con DE = 0 es la llamada que hace el CCP antes de cada programa (pasa por los RSX: así se arma SAVE) |
| 60 | RSX | da A = FF si ningún RSX la toma |
| 99 | truncar | desde la 0.4: el registro de r0–r2 queda último; las entradas de después se borran y en la que lo tiene se ponen la extensión y RC y se liberan los bloques que sobran. Error si el archivo no existe, el disco es de solo lectura o el registro está después del final |
| 100 | poner la etiqueta | desde la 0.5: el FCB trae el nombre y el byte de la etiqueta (bit 4 fecha de creación, 5 de cambio, 6 de acceso, 7 claves). Crea la entrada (20h) o la cambia, con su fecha de creación y de cambio. Las fechas solo se aceptan si el disco tiene las entradas de fechas de INITDIR. Desde la 0.8, con claves: si la etiqueta tiene clave hay que darla en el DMA, y con el bit 0 de FCB+12 los bytes 8–15 del DMA son la clave nueva |
| 101 | el byte de la etiqueta | de la unidad E; 0 si no hay etiqueta |
| 102 | fechas del archivo | en el FCB: +24 creación o acceso, +28 cambio (días desde 1978, hora y minutos BCD), +12 modo de clave; en 0 si el disco no tiene fechas |
| 103 | poner la clave de un archivo | desde la 0.8: el XFCB (ver "Claves"); el DMA trae la clave actual (8) y la nueva (8), FCB+12 el modo |
| 106 | clave por defecto | desde la 0.8: 8 bytes en DE, para la consola; se usa cuando el DMA no trae la que hace falta |
| 152 | analizar un nombre | también `;CLAVE` (a FCB+16..23 y su largo en +26) |
| 98 | bloques libres | da 0 |
| 104, 105 | poner y leer la fecha y la hora | del DS1307 (días desde 1978, horas y minutos BCD; 105 da los segundos en A) |
| 107 | número de serie | `ZOS` y la versión |
| 108 | código de retorno | de cada programa; FF00–FFFE es error (para `:` en los `.SUB`) |
| 109 | modo de consola | desde la 0.8 se usa (ver "La consola") |
| 110 | delimitador de la 9 | se guarda; la 9 lo usa |
| 111, 112 | un bloque a la consola o a la impresora | |

**El DPH de SELDSK** (por la tabla de FF00 o por la BDOS 50) tiene los campos de las dos versiones a la vez: CP/M 2.2 en +8 (DIRBUF), +10 (DPB) y +14 (ALV); CP/M 3 en +12 (DPB), +14 (CSV), +16 (ALV), +18 (DIRBCB, con su BCB en FFA1 y el búfer en FE00), +20 (DTABCB = FFFF) y +22 (HASH = FFFF). Ocupa FFC4–FFDB. Los discos de la SD dicen SPT = 128 y OFF = 4 (antes 512 y 1: es el mismo lugar en la tarjeta); un programa que tenía "pista 1, sector 0" escrito a mano para el directorio tiene que tomar OFF del DPB (así quedó `tests/biostest.asm`).

**DEVICE (desde la 0.6).** Hay dos dispositivos: CRT, la consola del programa (la física o la virtual donde corre, con su columna y sus tabuladores), y SIOB, la SIO B. Cada consola tiene sus vectores, como el SCB de CP/M 3: CONIN: = CONOUT: = CRT, AUXIN: = AUXOUT: = SIOB y LST: = SIOB al arrancar. La consola (BDOS 2, 6, 9, 111), el auxiliar (BDOS 4, BIOS 6) y la impresora (BDOS 5, 112, BIOS 5) salen por cada dispositivo de su vector.

Desde la 0.8 también la entrada: la consola (BDOS 1, 6, 10, 11, BIOS 2 y 3) lee de los de CONIN:, y el auxiliar (BDOS 3, BIOS 7) de los de AUXIN:. Con `CONIN:=CRT,SIOB` se toma lo que llegue primero por cualquiera de los dos. Mientras un programa lee de la SIO B, se queda con ella hasta que termina (o hasta que cambia CONIN:): el shell de la consola 1 (la de la SIO B) no le saca las teclas. Sin ningún dispositivo, la entrada da 1Ah. `PIP T.TXT=RDR:` copia lo que llega por la SIO B hasta un ^Z.

```
A>A:DEVICE CONOUT:=CRT,SIOB     (todo lo que sale en esta consola, también por la SIO B)
A>A:DEVICE LST:=CRT             (PIP LST:=T.TXT lo muestra en pantalla)
A>A:DEVICE CONOUT:=CRT
```

**SETDEF (desde la 0.6).** `SETDEF B:,*,H:` hace que un programa sin unidad se busque en B:, en la actual y en H:, en ese orden (hasta cuatro; `*` es la actual). La de siempre es `H:,*`: primero H:, para que los filtros de las tuberías sean los de ZOS. Un programa con unidad (`B:XREF`) se busca solo ahí. `[ORDER=(COM)]` no busca `.SUB`, `[ORDER=(COM,SUB)]` (la de siempre) busca el `.SUB` si no está el programa, y `[ORDER=(SUB,COM)]` lo busca antes (solo si el nombre no trae extensión). `[TEMPORARY=B:]` lleva los temporales de las tuberías a B:. `[UK]`/`[US]`/`[YMD]` es el formato de la fecha: DATE del shell la muestra así (`29/11/2026`, `11/29/2026`, `2026-11-29`; para ponerla sigue siendo `AAAA-MM-DD`), igual que DIR y SHOW de CP/M 3. `[PAGE]` hace que TYPE, DIR y HELP del shell (y TYPE, DIR y HELP de CP/M 3) paren cada pantalla con `[more]`: cualquier tecla sigue y ^C corta lo que queda; con la salida redirigida no paran. En ZOS lo de siempre es `[YMD]` y `[NO PAGE]` (en CP/M 3 es `[US]` y `[PAGE]`), para que todo siga como antes. Con `[DISPLAY]` (desde la 0.8), antes de correr un programa o un `.SUB` buscado por la cadena se muestra dónde se encontró (`H:XREF.COM`, `B:T.SUB`), como el CCP de CP/M 3; `[NO DISPLAY]` lo apaga.

**Fechas (desde la 0.5).** Como en CP/M 3: `INITDIR B:` deja en B: una entrada de fechas (SFCB, 21h) en cada cuarta entrada del directorio, con lugar para las fechas de las tres de antes; después `SET B:[CREATE=ON,UPDATE=ON]` (o `ACCESS=ON` en vez de `CREATE`) pone la etiqueta (20h) que dice cuáles se llevan, y `SET B:[NAME=MIDISCO]` le cambia el nombre.

```
A>A:INITDIR B:
A>A:SET B:[CREATE=ON,UPDATE=ON]
A>COPY T.TXT B:
A>A:PIP B:NUEVO.TXT=T.TXT
A>A:DIR B:[DATE]
    Name     Bytes   Recs   Attributes   Prot      Update          Create
NUEVO    TXT     2k      1 Dir RW       None   26-11-29 10:15  26-11-29 10:15
T        TXT     2k      1 Dir RW       None   26-11-29 10:15  26-11-29 10:15
X        ASM     2k      1 Dir RW       None
```

(Con `SETDEF [US]` las fechas salen como en CP/M 3: `11/29/26`.)

- ZOS anota la fecha de creación al crear la extensión 0 (crear con la BDOS 22, también COPY y PIP), la de acceso al abrirla (BDOS 15, también TYPE) y la de cambio al cerrar un archivo en el que se escribió. Las fechas son del DS1307; sin reloj no se anota nada.
- Las fechas van con la entrada de la extensión 0, en la SFCB de su mismo registro del directorio: escribirlas es una escritura más de ese registro, que ya está en la caché. Sin etiqueta con fechas (o en un disco sin INITDIR) no se escribe nada de más.
- La etiqueta se lee al registrar la unidad. El límite de la búsqueda en el directorio llega al final del registro de la última entrada usada, para que la búsqueda con `?` (la que usan DIR y SET) devuelva también su SFCB; las SFCB solas no lo agrandan.
- El shell (DIR, CHKDSK, COPY, ERA, FORMAT) salta las entradas de fechas y la etiqueta. FORMAT las borra: el disco queda como antes de INITDIR.
- Las claves (desde la 0.8) están en "Claves", más abajo.

Corren las utilidades de CP/M 3 de Digital Research que no dependen de su BIOS: DIR (con sus opciones), SHOW, SETDEF, PIP 3, ERASE, RENAME, TYPE, DUMP, PATCH, INITDIR, MAC, RMAC, LINK y HEXCOM (las que se probaron). Las órdenes del shell van primero: `A:DIR`, `A:TYPE`, `A:HELP` para las de CP/M 3. Los `.COM` con RSX también corren (ver "RSX" más abajo). DEVICE y SETDEF funcionan desde la 0.6 (ver arriba). Los de una máquina en particular (los de la Morrow MD-11, por ejemplo) se quejan de que no es su máquina, como en cualquier otra.

**La consola (desde la 0.8).** El modo de consola (BDOS 109, SCB+33h) es de cada programa:

- bit 0: la BDOS 11 dice que hay una tecla solo si hay un ^C esperando (los programas que miran si se quiere parar sin comerse las teclas);
- bit 1: ^S y ^Q son teclas como las demás. Si no, ^S para la salida de la consola (también la de los programas en segundo plano que escriben en ella) y ^Q la sigue; ^C también la sigue;
- bit 2: la salida sin expandir los tabuladores;
- bit 3: ^C no termina el programa: le llega como una tecla más.

**^P** (desde la 0.8) prende o apaga la copia de la consola a la impresora (LST:, la SIO B si DEVICE no dice otra cosa), como en CP/M: se da en una línea que se está escribiendo (el indicador del shell o la BDOS 10 de un programa) y vale para esa consola hasta el siguiente ^P. Copia lo que sale por la BDOS 2, 9 y 111; la BDOS 6 (la consola en crudo) no.

La BDOS 10 edita la línea como CP/M 3: ^A y ^F mueven el cursor a la izquierda y a la derecha, ^B lo lleva al principio (o al final, si ya está ahí), ^G borra la letra del cursor, ^H y DEL la de la izquierda, ^K del cursor al final, ^X lo que está a la izquierda del cursor, ^U toda la línea, ^W trae la línea anterior (la que quedó en el búfer) si no hay nada escrito, ^R la vuelve a escribir en una línea nueva y ^E pasa de línea sin terminar. Con DE = 0, el búfer es el DMA y trae una línea para editar. ^C al principio de la línea termina el programa (salvo con el bit 3). La pantalla se arregla con BS y reescribiendo: no hace falta ningún terminal en particular. La entrada desde un archivo (`<`) va sin eco ni edición.

**Errores (desde la 0.8).** Las llamadas con FCB dan los errores de CP/M 3: 2 disco de solo lectura, 3 archivo de solo lectura, 4 unidad que no hay, 5 lo está escribiendo otro programa (desde la 1.0.7; el código de MP/M), 7 clave equivocada. Con el modo de error de siempre se muestran y el programa termina (código de retorno FFFD), como CP/M 3:

```
CP/M Error On A: Read/Only File
BDOS Function = 19 File = T       .TXT
```

Con `BDOS 45` en FEh se muestra y la llamada vuelve; en FFh solo vuelve, con A = FF y el código en H. El shell no termina: muestra el error y sigue (ERA y REN, que ya lo dicen, no repiten "No file"). Un archivo con `$R/O` (STAT o SET) ya no se puede borrar, renombrar ni escribir, y un disco R/O (H:, o la BDOS 28) no se puede escribir; antes algunas de esas llamadas lo hacían igual.

**Claves (desde la 0.8).** Como en CP/M 3: valen solo en un disco cuya etiqueta tiene el bit 7. Cada archivo con clave tiene su XFCB (una entrada del directorio con el usuario 16 + el del archivo), con la clave y el modo: READ la pide para todo, WRITE para escribir (sin ella el archivo se abre de solo lectura), DELETE para borrar y renombrar. La clave se da en el nombre (`TYPE B:T.TXT;CLAVE`, analizado por la BDOS 152), en el DMA o como clave por defecto (BDOS 106). Se guardan como CP/M 3 (al revés y con XOR de su suma): un disco con claves de CP/M 3 se lee igual. Borrar o renombrar el archivo hace lo mismo con su XFCB.

Todo con el SET de CP/M 3, que pide la clave de la etiqueta cuando hace falta:

```
A>A:SET B:[NAME=SEGURO,PASSWORD=MAESTRA]
A>A:SET B:[PROTECT=ON]           (Password ? MAESTRA)
A>A:SET B:T.TXT [PASSWORD=CLAVE,PROTECT=READ]
A>TYPE B:T.TXT                  (Password Error)
A>A:TYPE B:T.TXT;CLAVE
A>A:SET B:[PROTECT=OFF]
```

La orden `PROTECT d: ON|OFF [clave]` del shell hace lo mismo que `SET d:[PROTECT=ON]` u `OFF`, con la clave en la línea.

El SET de CP/M 3 trae un RSX, DIRLBL, marcado "solo sin bancos": en el CP/M 3 sin bancos, que no tiene claves, hace la BDOS 100 escribiendo la etiqueta por la BIOS. Hasta la primera 0.8 que se mandó, ZOS lo cargaba, y por eso `[PROTECT=ON]` no hacía nada y la etiqueta quedaba sin fecha de creación (SHOW mostraba 01/00/78). Ahora ZOS no carga los RSX marcados así (hace la BDOS 100 entera, como el CP/M 3 con bancos).

**La BIOS (desde la 0.8).** La tabla de FF00 tiene las 33 entradas de CP/M 3. Las 17 de CP/M 2.2 son `JP` a un destino distinto cada una (MBASIC copia los de CONST, CONIN y CONOUT y los llama directo); las 16 nuevas son `CALL` a un despachador que saca el número de la dirección de vuelta. Todas van a la BIOS del núcleo, igual que la BDOS 50:

| BIOS | | En ZOS |
|---|---|---|
| 0–16 | las de CP/M 2.2 | consola e impresora por DEVICE; los discos como hasta ahora (SETTRK, SETSEC, SETDMA y SECTRAN pasan al núcleo) |
| 17, 19 | CONOST, AUXOST | FFh (siempre lista) |
| 18 | AUXIST | FFh si llegó algo por la SIO B |
| 20 | DEVTBL | la tabla de CRT y SIOB |
| 22 | DRVTBL | FFFFh: no hay tabla de unidades (los programas usan SELDSK) |
| 24 | FLUSH | escribe en la SD lo que está en la caché |
| 25 | MOVE | BC bytes de DE a HL, en la memoria del programa |
| 26 | TIME | con C = 0, la fecha y la hora del DS1307 al SCB (+58h) |
| 21, 23, 27–32 | DEVINI, MULTIO, SELMEM, SETBNK, XMOVE, USERF… | no hacen nada (no hay bancos) |

**RSX.** Los `.COM` de CP/M 3 que empiezan con `RET` (los que arma GENCOM) traen uno o más RSX: módulos que se quedan arriba en la memoria y se meten en la cadena de la BDOS. ZOS los carga como CP/M 3 (`kernel/rsx.asm`): cada RSX va debajo del anterior, se reubica con su mapa de bits, su `JP` siguiente apunta al que estaba y `(0006)` al nuevo; el programa se corre de 0200h a 0100h. Antes de empezar, el programa llama a la BDOS 59, que pasa por toda la cadena (así se arma SAVE).

- Cuando el programa termina, los RSX que no pidieron irse (byte de quitar en 0) se guardan con la consola, en una página propia, junto con la tabla del BIOS y el SCB del puente; el siguiente programa de esa consola los recibe. Si los quitan todos, la página se libera (`MEM` vuelve a lo mismo).
- Con RSX puestos, la BDOS 0 y el arranque en caliente del BIOS no terminan el programa de una vez: van primero por la cadena (como en CP/M 3, donde PUT y GET se enteran de que terminó un programa) y después termina.
- Mientras haya RSX en una consola, el shell corre antes de leer cada orden un pequeño CCP de CP/M 3 incorporado (`$CCP3`, llamada nativa ECh): pone el bit de "CCP residente" del SCB, lee la línea con la BDOS 10 (que GET puede contestar desde un archivo) y la devuelve con la BDOS 47. Así GET y PUT cuentan las órdenes como lo hacen con el CCP de Digital Research.

Probado en zemu, con las utilidades de la Morrow MD-11 (las de AdvancedDigitalCorp están dañadas):

- `PUT CONSOLE OUTPUT TO FILE OUT.TXT` y `SHOW`: la salida va a la pantalla y al archivo; con `[NO ECHO]` solo al archivo (también con `A:DIR`).
- `GET CONSOLE INPUT FROM FILE IN.TXT` y `PIP`: PIP lee sus órdenes del archivo.
- `GET CONSOLE INPUT FROM FILE CMDS.TXT [SYSTEM]`: las órdenes del archivo van al shell como si se escribieran.
- `SAVE`, un programa y al terminar: pide el nombre y las direcciones y guarda la memoria del programa (el `.COM` que sale corre).
- `A:SUBMIT T HM.ASM`: el SUBMIT de CP/M 3, con `$1`.
- `SET HM.ASM [RO]` y `[RW]`: cambia los atributos (DIR lo muestra). SID 3 también arranca.


Probado en zemu: los 43 paquetes de la pasada de noviembre dan lo mismo con la versión 3.1 (SLR Z80ASM pide 8 registros por lectura y toma los que se hicieron de la parte baja de H: así se encontró lo de `n·11h`); los programas del disco 147 dan lo mismo, con tuberías; y 20 utilidades de CP/M 3 que en CP/M 2.2 decían que necesitaban CP/M 3 ahora arrancan.

**Archivos de órdenes (`.SUB`).** Los mismos de SUBMIT en CP/M: una orden por línea, `$1`…`$9` son las palabras que se dan después del nombre, `$0` el nombre y `$$` un `$`. Las líneas que empiezan con `;` se saltan. Cada orden se muestra con el indicador antes de correr, como en CP/M.

```
HAZ.SUB:
ZAS $1
$1
ERA $1.PRN

A>HAZ HOLA             (o SUBMIT HAZ HOLA)
```

- Se buscan como los programas: si no hay `HAZ.COM`, el shell busca `HAZ.SUB` en la unidad dada, o en la actual y después en H:, con el usuario actual y después con el 0. Un `.COM` con el mismo nombre va primero.
- Un `.SUB` puede llamar a otro, hasta 3 anidados (`ZOS.RC` cuenta como uno); el de afuera sigue con su línea siguiente.
- Si un programa termina con Ctrl-C, se para todo el archivo.
- Las líneas que empiezan con `:` corren solo si el programa anterior no terminó con error (como en CP/M 3: código de retorno FF00–FFFE, BDOS 108).
- Las órdenes van al shell, salvo después de `XSUB` (desde la 0.7): entonces, cuando un programa de la consola lee una línea con la BDOS 10, la línea sale del `.SUB` (con los `$n`) y se muestra como si se hubiera escrito; lo que los programas no toman lo corre el shell. Si el `.SUB` se acaba mientras un programa pide, ese programa lee del teclado. Vale hasta que termina el `.SUB` de más afuera. Solo la BDOS 10: un programa que lee de a una tecla (BDOS 1 o 6) sigue leyendo del teclado.
- No hay `^x` para los caracteres de control (y un 1Ah corta el archivo, así que no se le puede dar `^Z` a ED), ni un `.SUB` en segundo plano (`&`) o redirigido.
- `ZOS.RC` ahora es un `.SUB` más (con `$0`): al arrancar corre `A:ZOS.RC`, usuario 0.

```
COPIA.SUB:
XSUB
PIP
B:=A:*.TXT
B:=A:*.BAS

DIR B:
```

PIP toma las dos copias y la línea vacía (que lo termina); `DIR B:` la corre el shell.

**Cómo va XSUB por dentro** (`kernel/xsub.asm`). El que lee el `.SUB` es el shell, y el programa es otro proceso, así que van y vuelven: `XSUB` le dice al núcleo (llamada EDh) que ese shell lo tiene en su consola; la BDOS 10 de un programa de esa consola anota el pedido, despierta al shell y se duerme; el shell, que estaba en `wait`, vuelve con H = FCh, lee la línea siguiente y la entrega con EEh; el núcleo la pasa al búfer del programa y lo despierta. Si el `.SUB` no tiene más, EEh con DE = 0 y el programa lee del teclado.

### Disco H: (flash)

Solo el sistema: MBASIC, PIP, STAT, ED, DUMP, ASM, LOAD, DDT, SUBMIT; ZAS; XFER; SDIR.PRL y SHOW.PRL; VI, MD, MORE, LESS, GREP, WC, CAT, HEXDUMP, CMP, SHA256, ZIP, UNZIP; los filtros SORT, UNIQ, SED, AWK, TR, CUT, NL, TAC, REV, HEAD, TAIL; CALC, CLOCK, TALK; PRIMOS, HANOI.BAS y PALITOS.BAS (los usan las pruebas). Quedan 40 KB. Desde el 6-dic-2026 los juegos y demostraciones (TETRIS, SNAKE, LIFE, MANDEL y MANDEL.BAS, PI1K, BENCH, FACTOR, ADIVINA.BAS, ALUNIZAJ.BAS, PIEDRA.BAS) van en el disco 152 con las demás utilidades (`apps/utilidades/LEEME.md`).

Los filtros de Semilla, GREP, WC y (desde la 0.8) MORE leen la entrada redirigida (sin unidad, los programas se buscan primero en H:) (`< archivo` o después de `|`) si no se les da archivo. Para eso hay cambios pequeños en `apps/cpmc` (`cpm.c`, `cpm.h`, `filtro.c`, `grep.c`, `wc.c`, `more.c`): `apps/cpmc-zos.patch`. `iszos()` reconoce ZOS por la firma y, como en MP/M, los programas usan el camino rápido (servicio 46 para la salida, BDOS 44 para leer y escribir de a 1 KB, `delay` por la BDOS 141). En CP/M y MP/M siguen igual.

### XFER

```
XFER R archivo     recibe   (en el PC, con picocom: Ctrl-A Ctrl-S, sx -k archivo)
XFER S archivo     manda    (en el PC: Ctrl-A Ctrl-R, rx archivo)
XFER RB [d:]       recibe varios por YMODEM (en el PC: sb -k archivos...)
XFER SB archivos   manda varios por YMODEM, con * y ? (en el PC: rb)
```

YMODEM (20-nov-2026): cada archivo va con un bloque 0 con el nombre y el tamaño. Al recibir, el nombre pasa a 8.3 en mayúsculas y se escriben los registros que pide el tamaño (el último se completa con 1Ah); al mandar, el tamaño es el del archivo en registros. Los nombres se muestran al final: durante la transferencia la consola es la línea (al principio se mostraban antes del ACK del bloque 0 y `sb` los tomaba por la respuesta). Probado en zemu con `sb` y `rb` de lrzsz por la SIO B (`-P`): tres archivos para cada lado, iguales al original; XMODEM sigue igual.

XMODEM con CRC (o suma si el otro lado manda NAK), bloques de 128 y de 1K. Mientras espera al otro lado, tres Ctrl-C seguidos cancelan; dentro de un bloque Ctrl-C es un dato más. Lo que llega se escribe en `XFERTMP.$$$` de la misma unidad; solo cuando terminó bien se borra el archivo que ya estaba con ese nombre y el nuevo toma su lugar. Si falla o se cancela, se borra `XFERTMP.$$$` y el archivo de antes queda como estaba (`Partial file discarded; the old one, if any, is unchanged`). Hasta el 6-dic-2026 XFER borraba el de antes al empezar: un `XFER R A:ZOS.SYS` fallido dejaba A: sin ZOS.SYS.

**Sin RTS/CTS también** (desde el 11-dic-2026). XFER lee la SIO directamente mientras llega cada bloque, con las interrupciones apagadas: así no pierde caracteres aunque el adaptador no respete CTS, a 115200 o a 230400. Con RTS/CTS sigue funcionando igual. Mientras llega un bloque el resto del sistema se detiene un momento (unos 90 ms por bloque de 1 KB a 115200). `tests/xfer.sh` (con lrzsz) prueba recibir sobre un archivo que ya estaba, con y sin RTS/CTS, YMODEM (también a 230400 sin RTS/CTS y con el PC que empieza tarde), cancelar con Ctrl-C y mandar al PC.

### Arrancar con BOS 5 (ZOSBOOT)

Lo más directo: en ZLoader, `BOS 5`. Tarda unos 5 s.

ZLoader carga `ZOSBOOT.IMG` (49 KB) de la pista de sistema del disco 149 en 0000–C3FF: el núcleo, el shell y la segunda página quedan cada uno en su ventana, y el cargador en C000 comprueba la firma y la suma, averigua qué páginas de RAM son y arranca ZOS sin copiar nada. ZLoader pone `JP C000` en 0000–0002 para arrancar una imagen sin sus servicios; el cargador vuelve a poner esos 3 bytes del núcleo, que van guardados en la imagen. Si algo falla lo dice y vuelve a ZLoader.

- La entrada de la tabla es `WB 5 0012A000 0000 C400 C000 00 ZOS` (sector absoluto 149 × 8192).
- `tools/arranque_zos.py` pone la imagen y la entrada desde Linux, con la SD en el lector (primero solo dice lo que haría; con `--escribir` escribe y relee). Solo escribe si la pista de sistema del 149 está vacía o ya tiene un ZOSBOOT, y no toca una entrada 5 que no sea esta.
- `ZOSBOOT.IMG` se arma con `tools/mkboot.py build/ZOS.SYS ZOSBOOT.cim ZOSBOOT.IMG` (fuente: `apps/zosboot.asm`, zmac). Si cambia ZOS.SYS hay que rearmarla y volver a escribirla.
- Probado en retroemu23 con ZLoader v6: BOS 5, MEM, MOUNT, DIR H:, PRIMOS, XFER.

### H: cuando ZOS corre desde la RAM

Arrancado con BOS 5, ZOSLOAD o `A:ZOS.SYS`, la flash puede ser la de ZLoader, así que H: es el disco 152 de la SD (`ZOSH_DISK` en `defs.inc`), de solo lectura, con los mismos programas que el H: de la flash de ZOS (VI, MD, GREP, los filtros, MBASIC, PIP, ZAS, XFER…). `MOUNT` lo muestra como `H: SD0:152`. Arrancado desde la flash de ZOS, H: sigue siendo la flash.

El disco 152 tiene además 22 programas que no caben en la flash (la H: de la flash usa 231 de sus 232 bloques; estos suman unos 224 KB): AT, CRON, MAKE, ZHEX, CHKDIR, UNERA, BC, DC, DF, DIFF, FIND, TEE, CAL, FOLD, FMT, PASTE, JOIN, STRINGS, SPLIT, BASE64, UUENCODE y UUDECODE, con sus manuales (`UTIL.MD`, `BC.MD`, `DC.MD`, `LIB.B`). Los binarios y los fuentes están en `apps/utilidades/` (con su `LEEME.md`; BC, DC y las utilidades traen su `mk.sh`). Con ZOS en la flash se usan montando el disco: `MOUNT I: 152` e `I:DIFF A.TXT B.TXT`, o `SETDEF H:,I:,*` para que se busquen solos. `DF` funciona igual sin el disco: si no encuentra `DF.COM`, el shell hace el suyo, con la misma tabla.

### Arrancar desde la SD, sin grabar la flash (ZOSLOAD)

Con ZLoader en la flash, desde CP/M 2.2 (`BOS 1`), con ZOS.SYS y ZOSLOAD.COM en el disco 149 de la SD:

```
A>MOUNT C:=SD0:149
A>C:
C>ZOSLOAD
```

`ZOSLOAD` (o `ZOSLOAD d:archivo`) lee el archivo entero y comprueba la firma y la suma: si algo falla vuelve a CP/M sin haber tocado nada. Después busca qué páginas de RAM tiene la TPA (pone una marca en cada ventana y la busca pasando las páginas 20h–3Fh por la ventana 2), lo vuelve a leer y copia el núcleo, el shell y la segunda página a tres páginas libres desde arriba (3Fh, 3Eh y 3Dh), y arranca igual que el ZOS de la flash con `A:ZOS.SYS`: `(running from RAM: ZOS.SYS)`. Tarda unos 10 s porque lee el archivo dos veces.

- La flash sigue con ZLoader. `REBOOT` vuelve a ZLoader.
- H: es el disco 152 de la SD, con los programas de ZOS (ver más abajo).
- Solo en CP/M 2.2: en CP/M 3 y MP/M avisa y no hace nada.
- Fuente: `apps/zosload.asm` (zmac).
- Probado en retroemu23 con ZLoader v6: arranque, DIR, PS, MEM, MOUNT, PRIMOS, HOLA, DATE y REBOOT; un ZOS.SYS con un byte cambiado se rechaza.

### Actualizar ZOS desde la SD

`build/ZOS.SYS` (48 KB: las dos páginas del núcleo y el shell, más un registro con la firma y la suma) copiado a A:, usuario 0 — con `XFER R A:ZOS.SYS` o con la SD en el PC — y `REBOOT`. Al arrancar, el ZOS de la flash lo encuentra, comprueba la firma y la suma, lo carga en tres páginas de RAM, comprueba la firma de la segunda página del núcleo y arranca con él: `(running from RAM: ZOS.SYS)`. Si no es válido avisa y sigue con el de la flash. Para no usarlo: `ERA A:ZOS.SYS`, o los interruptores de arranque en 11 (como en ZLoader: también deja las velocidades de siempre).

## Cómo está hecho

### Memoria

- Páginas de 16 KB: 00h–1Fh flash, 20h–3Fh RAM de la placa, 40h en adelante RAM de expansión (se prueba al arrancar: etiqueta en cada página y la primera que no la guarda termina la RAM).
- Flash: página 0 núcleo, 1 shell, 2 segunda página del núcleo, 3–31 disco H:.
- **Modo programa:** las 4 ventanas son del programa. Arriba de su ventana 3 (FC00–FFFF) va el **puente**, igual en todos los procesos:
  - FC06: entrada de la BDOS (`JP` desde 0005); 0030: `RST 30h` para los servicios de ZIOS;
  - FF00: tabla de la BIOS, 33 entradas (0001 apunta a FF03; ver "La BIOS");
  - FFE0: vectores IM 2 (I = FFh): SIO E0–EE, CTC F0–F6;
  - FE00 y FF90: copias del vector de asignación y del DPB (funciones 27 y 31, SELDSK);
  - FFB0: datos del puente (pila del programa, pila del núcleo, mapa de ventanas, página del núcleo, pista/sector/DMA de la BIOS, DPH);
  - FFDC: la firma `ZOS` (con la que un programa sabe que corre en ZOS).
- **Modo núcleo:** ventana 0 = código (flash o la RAM de ZOS.SYS), 1 = datos del núcleo (página 20h), 2 = ventana de trabajo, 3 = la página alta del proceso.
- Como el puente es idéntico en todas las páginas altas, cambiar de proceso es cambiar la ventana 3 y la pila del núcleo.
- La memoria del programa se copia desde y hacia el núcleo por la ventana 2 (`copy_in`, `copy_out`).
- La redirección usa una página compartida (512 bytes por proceso: FCB y búferes de entrada y salida) que se toma con el primer `>` y se devuelve cuando nadie redirige.

### Procesos

- Cada proceso tiene su pila de núcleo (256 bytes). Una llamada al sistema o una interrupción desde el programa cambia a ella; el núcleo no se interrumpe para cambiar de proceso (solo al volver al programa o al dormir), así que el sistema de archivos nunca queda a medias.
- `swtch` guarda todos los registros (incluidos IX, IY y los alternos). Sin nadie listo, escribe lo pendiente en la SD y hace `HALT`.
- La interrupción hace `RETI` antes de poder cambiar de proceso, para que la cadena de prioridades de la SIO y el CTC no quede con una interrupción en servicio.
- `init` (pid 0) recoge a los huérfanos, vuelve a abrir un shell si uno termina y atiende los cambios de consola virtual (abre el shell la primera vez y redibuja la pantalla).
- Un proceso nuevo empieza en `k_childinit`, que abre su redirección y pasa al programa.

### Consolas virtuales

- TTY0 (consola virtual 1) y TTY2–TTY4 (2–4) comparten la SIO A; cada una tiene su anillo de entrada (5C00–5EFF en la página del núcleo) y su pantalla de 80×24 en una página de RAM que se toma al arrancar.
- La interrupción de recepción de la SIO A pasa cada byte por un filtro: retiene `ESC [ 1 ; 5` hasta ver si sigue `P`…`S` (Ctrl-F1…F4 en xterm, picocom, minicom); si no sigue, lo entrega tal cual; una ESC sola se entrega a los 10 tics (80 ms). Mientras un programa hace E/S binaria (XFER) el filtro no actúa.
- La salida de cada consola virtual pasa por un intérprete mínimo de ANSI (CR, LF con desplazamiento, BS, TAB, `ESC 7/8/c`, CSI `H f J K A B C D`; los colores se ignoran) que mantiene su pantalla; solo la que se ve sale por el puerto. Durante el redibujado, los demás esperan.

### Llamadas propias (CALL 5 con C = D0h…)

Van desde D0h para no chocar con las de MP/M (80h–A4h): SHOW.PRL usa la 152 y SDIR la 153.

| C | | |
|---|---|---|
| D0h | spawn | DE = {banderas, orden terminada en 0, [salida 0], [entrada 0]}; banderas: bit0 segundo plano, bit1 salida a archivo, bit2 entrada de archivo, bit3 `>>`. L = pid, o FF y H = error (1 procesos, 2 memoria, 3 no está, 4 muy grande) |
| D1h | wait | E = pid, FF cualquiera, FE sin esperar (FD: igual, para init) → L = pid, H = código (FE = lo mataron, FD = no se pudo abrir la redirección) |
| D2h | kill | E = pid |
| D3h | pinfo | E = índice → entrada de la tabla al DMA |
| D4h | sysinfo | al DMA: versión, procesos, tics/s, páginas, libres, caché, tics, segundos, ociosos |
| D5h | setfg | E = pid |
| D6h | sync | |
| D7h / D8h | fecha | leer / poner (7 bytes BCD del DS1307) |
| D9h | mount | DMA = {unidad, tipo, tarjeta, disco (2)} |
| DAh | drvinfo | E = unidad → 8 bytes |
| DBh | dfree | E = unidad → HL = KB libres |
| DCh | sleep | DE = tics |
| DDh | yield | |
| DEh | getpid | L = pid, H = padre |
| DFh | cstat | aciertos y fallos de la caché |
| E0h / E1h | redir / unredir | el que llama se redirige (mismo bloque que spawn, sin la orden) / cierra |
| E2h | stdio | L bit0 = salida a archivo, bit1 = entrada de archivo |
| E3h | ramdisk | E = páginas de 16 KB → HL = KB |
| E4h / E5h | rawread / rawwrite | DE = {búfer, cuántos, [espera en tics]}: la consola sin eco ni Ctrl-C (XFER) |
| E6h / E7h | setbaud / nvread | E = canal, D = velocidad (0–7) / los 16 bytes de la NVRAM |
| E8h | reboot | |
| E9h | format | E = unidad → HL = 0, o FFFF si no se puede (H:) |
| EAh | conlf | L = 1 si lo último que salió por la consola fue LF |
| EBh | chain | si un programa de la consola llamó a la BDOS 47: su orden (128 bytes) a DE y L = 1; si no, L = 0 |
| ECh | rsxq | L = 1 si la consola tiene RSX puestos (el shell corre entonces `$CCP3`) |
| EDh | xsub | E = 1: el shell que llama tiene XSUB en su consola; 0: ya no. Mientras tanto, `wait` vuelve con L = FF, H = FCh cuando un programa de la consola pide una línea |
| EEh | xline | DE = la línea para ese programa (terminada en 0, hasta 127 caracteres), o 0 si no hay más → HL = 0, o FFFF si nadie la pedía |
| F0h | promptw | E = 1: el shell va a leer la orden, con el indicador en la pantalla; si mientras tanto otro proceso escribe en la consola, primero se pasa de línea y la BDOS 6 del shell da una tecla 0 (para volver a mostrar el indicador). E = 2: solo pregunta. E = 0: ya no. L ≠ 0 si alguien escribió desde la llamada anterior |
| F1h | sread | lo que queda del registro de la entrada redirigida (hasta 128 bytes) al DMA; HL = cuántos, 0 al final (el 1Ah no se pasa), FFFFh si la entrada no está redirigida (desde la 1.0.1) |
| EFh | lstec | E = FF cambia el eco de la consola a la impresora (^P); otro valor solo pregunta → L = 1 si está prendido |

## Construir y probar

Hace falta `sjasmplus`, Python 3 y el árbol de la Z80-Retro (`ZR`, para los programas de H:).

```
ZR=~/z80-retro/zr6 ./build.sh          # build/zos.bin (512 KB) y build/ZOS.SYS
python3 tools/mksd.py sd.img 80        # imagen de SD con los discos 1-16 vacíos
python3 tools/mksd.py sd.img 80 -d 1 ARCHIVO.COM   # agrega a A:
```

**Emulador** (`emu/zemu`, en C, con el núcleo Z80 de superzazu, MIT): Z80, MMU, SIO A/B (con WR3/WR5: avisa si el transmisor queda apagado), CTC, SPI con tarjetas SD y DS1307 con NVRAM por I2C. `BRK=pagina:dir` muestra los registros cada vez que se ejecuta esa dirección con esa página en la ventana 0.

```
gcc -O2 -o emu/zemu emu/zemu.c emu/z80.c -lutil
./emu/zemu build/zos.bin -s sd.img                   # interactivo (Ctrl-] sale)
T=300 tests/run.sh tests/regresion.txt               # SD nueva y la prueba completa
./emu/zemu build/zos.bin -s sd.img -P /tmp/pty -r    # SIO B en una pseudoterminal (para sx/rx)
```

En los guiones, `~texto` espera a que aparezca el texto (después de que la salida se calme; `~~texto` lo espera enseguida); `!wait ms` hace una pausa; `!eject 0` / `!insert 0` sacan y ponen la tarjeta; `\x03` manda Ctrl-C, `\e` ESC y `\n` al final no manda CR. Sin `-P`, la SIO B sale a `siob.out` (`-b guion` para su entrada). `DUMP=1`, `TRACESYS=1` y `PROF=1` muestran la tabla de procesos, las llamadas a la BDOS/BIOS y un perfil.

**En la placa:** grabar `build/zos.bin` en la SST39SF040 con la T48. Reemplaza a ZLoader en la flash (para volver, se graba ZLoader de nuevo). La SD no cambia.

## Probado (en el emulador)

- Lo de CP/M 3 de la 0.8: `tests/cmtest.sh` (modo de consola), `tests/rbtest.sh` (edición de línea), `tests/rotest.sh` (solo lectura y los errores), `tests/devin.sh` (CONIN: y AUXIN:), `tests/pwtest.sh` (claves y PROTECT), `tests/b3test.sh` (la BIOS de CP/M 3, también llamando directo al destino del JP de CONOUT), `tests/ovtest.sh` (BDOS 59, con un `.PRL`), `tests/ctlp.sh` (^P) y `tests/page.sh` (`[PAGE]` y el formato de la fecha). El DF del shell da lo mismo que DF.COM (todas las unidades, unas dadas, la flash, el disco en RAM, en una tubería).
- Las fechas y la etiqueta: `tests/cpm3.sh` (con las utilidades de CP/M 3 de `$ZR/apps/cpm3/dri/util`).
- XSUB: `tests/xsub.sh`.
- DEVICE: `tests/device.sh` (al final muestra lo que salió por la SIO B, `siob.out`). SETDEF y `!`: `tests/setdef.sh`.
- La regresión completa (`tests/regresion.txt`), tres veces seguidas sin diferencias: sistema de archivos (`FSTEST`: crear, 300 registros, cerrar, abrir, leer, aleatorio, tamaño, borrar), BIOS de disco (`BIOSTEST`), PIP con comodines, MBASIC, Ctrl-C, segundo plano, redirección y tuberías, disco en RAM, sacar y poner la tarjeta, fecha, mapa de unidades.
- 6 programas de 64 KB a la vez; la caché cede memoria y el séptimo recibe "Not enough memory".
- XFER con `sx -k` y `rx` de lrzsz por una pseudoterminal, en tiempo real: 30 KB de ida y vuelta, idénticos.
- Arranque desde `A:ZOS.SYS`, y uno dañado rechazado.
- VI, STAT, CLOCK, MANDEL, PI1K, los filtros.
- ZAS ensambla XFER.ASM en ZOS y el resultado es idéntico al de zmac; ASM + LOAD de DRI; SDIR.PRL, SHOW.PRL y DIR.PRL.
- BDOS 44 con 1–16 registros (`MSCTEST`), en el límite del archivo y del disco.
- Consolas virtuales (`tests/t_vc.txt`, `tests/t_vc2.txt`): cambio con Ctrl-F y con `^\`, shells abiertos la primera vez, Ctrl-C y el historial (flecha arriba = `ESC [ A`, que pasa por el filtro) en la consola que se ve.
- Pantallas de las consolas virtuales comprobadas con un terminal VT100 emulado (`tools/screen.py`, con pyte): `tests/t_vc3.txt` (lo que había antes de cambiar vuelve igual; Ctrl-C justo después de cambiar) y `tests/t_vc4.txt` (un programa en segundo plano escribe en una consola que no se ve y al volver está).
- `COPY`, `CHKDSK` y `FORMAT` (`tests/t_fs.txt`): comodines, patrón de destino, copia sobre sí mismo rechazada, `CMP` idéntico, FORMAT de G: (RAM) y B: (SD), H: rechazada.

**Corregido en esta tanda (habría fallado en la placa):** las tablas que programan las SIO al arrancar tenían la cuenta de bytes equivocada; la SIO B quedaba con el registro 5 en 21h (sin transmisor ni RTS) y la A con el puntero de registros corrido. El emulador ahora modela el transmisor y el receptor de la SIO, así que esto se ve.

**Revisión detenida (después de las consolas virtuales).** Corregido:

- Ctrl-C en una consola cuyo primer plano era `init` (justo después de abrir una consola virtual, o cuando un shell terminaba y aún no había otro) marcaba a `init` para morir: la salida del redibujado se habría perdido. Ahora Ctrl-C nunca toca a `init`.
- Los pid FE y FF chocaban con las marcas de `wait` ("sin esperar", "no hay hijos"): ahora van de 1 a FD (desde la 0.8.1, de 1 a FC: FD también es una marca).
- Un proceso que espera a un hijo (`wait`) y al que le hacen `KILL` seguía esperando: ahora termina.
- `wait` con E = FD desde un programa volvía con las interrupciones apagadas (es la variante de `init`): se trata como FE.
- Escritura secuencial: la optimización que no lee de la tarjeta un bloque recién asignado podía, si el programa volvía atrás dentro de ese bloque y el sector ya había salido de la caché, rellenar con basura los registros vecinos. Ahora solo se salta la lectura más allá de lo escrito en la extensión.
- `.PRL` de más de 32 KB: el número de registros se calculaba con desborde.
- `SLEEP` y la BDOS 141 con más de 273 s volvían enseguida (cuenta de 15 bits): ahora van por trozos (hasta 65535 tics por llamada, y el shell parte en trozos de 500 s).
- Servicio 45 de ZIOS (salida a la SIO A) desde un programa en una consola virtual: salía en la consola 1; ahora sale en la suya.
- `COPY *.* d:*.BAK` y parecidos: un archivo que caería sobre sí mismo detenía la copia entera; ahora se salta y siguen los demás. `CHKDSK` limpia el mapa para discos de hasta 4096 bloques y rechaza los más grandes.
- `tty_ptr` más rápida (las cinco consolas van seguidas en memoria) y la pantalla virtual con la dirección de la línea del cursor guardada: la consola pasó de 2700 a 3690 car/s.

**Corregido al probar ZOSLOAD (19-nov-2026):** en la placa (BA21SEL en MREQ) las páginas 80h–BFh son las mismas 00h–3Fh: 80h–9Fh la flash y A0h–BFh la RAM. La prueba de memoria ponía las etiquetas de 20h hacia arriba, las de A0h–BFh pisaban las de la RAM y ZOS arrancaba con `0 KB RAM` y se quedaba ahí; también escribía en la flash. Pasaba igual arrancando desde la flash: la `zos-0.1.bin` anterior no habría arrancado en la placa. zemu no modela esas copias; retroemu23 sí. Ahora etiqueta de FFh a 20h (las de la placa se escriben al final y ganan), no escribe en 80h–9Fh y salta las copias de las páginas de ZOS.SYS. La imagen nueva tiene el mismo disco H:.

**Probado en la placa (19-nov-2026, ZOSLOAD desde CP/M 2.2):** arranque con 512 KB, MEM, PS, DIR, DIR H:, MOUNT, MBASIC, PRIMOS en primer y segundo plano (78 498 primos en 6 s), FSTEST en la SD, DATE, FIB y PI1K (26 s, igual que en el emulador), MANDEL (31 s).

**Corregido después (texto pegado en la consola):** al pegar una línea a 115200 se perdían dos de cada tres caracteres. La interrupción de recepción despertaba a los procesos (recorriendo la tabla) por cada carácter, y cada uno costaba más que los 640 ciclos que tarda en llegar el siguiente: la FIFO de la SIO (3 bytes) se desbordaba. Ahora se despierta una sola vez al final de la interrupción, lo común de la SIO A va directo a la consola sin pasar por el filtro de las consolas virtuales, y `sched_pick` recorre la tabla sin multiplicar (de unos 2300 ciclos con DI a unos 1100). Comprobado en retroemu23 con la línea modelada (un byte cada 640 ciclos, FIFO de 3): 3 líneas de 64 caracteres pegadas, también con dos PRIMOS corriendo, sin perder ninguno. La regresión de zemu da lo mismo que antes. `DATE` ya no dice UTC: el DS1307 tiene la hora local, como la pone ZLoader.

**TORTURA (19-nov-2026): pruebas para intentar romperlo** (`tests/tortura/`, disco 153 de la SD). FUZZ hace miles de llamadas a la BDOS con funciones y parámetros al azar; FSTORM llena el directorio y el disco, crea, borra y verifica cada registro, y escribe al azar; BRIDGE pide escribir en el puente; además: llenar la memoria y la tabla de procesos, matar procesos a mitad de una escritura, dos FSTORM a la vez, Ctrl-C en ráfaga y basura por la consola. Corregido con lo que encontraron:

- **Un FCB con basura leía y escribía cualquier lugar de la tarjeta.** Los números de bloque del FCB no se revisaban: uno más allá del disco leía (y escribiendo pisaba) otro disco virtual de la SD; uno del directorio pisaba el directorio (comprobado con la versión anterior: `BLKFCB` dejó A5h en el bloque 1). Ahora `blk_bad` los rechaza: la lectura da fin de archivo y la escritura error (FFh).
- **La BDOS escribía en el puente.** Con el DMA o un FCB en FC00 o más arriba, la lectura, la búsqueda y la fecha escribían encima de la entrada de la BDOS y de los vectores de interrupción del proceso, y el programa moría. Ahora `copy_out` no escribe de FC00 en adelante ni da la vuelta por FFFF (las funciones 27 y 31, que sí escriben ahí sus copias, usan `copy_outk`).

- **La BDOS 28 (proteger la unidad) quedaba para siempre.** Ni la BDOS 13 ni la 37 la quitaban, así que un programa que protegía una unidad la dejaba así para todos los demás hasta reiniciar (lo vio la prueba en la placa: después de FUZZ, FSTORM no podía crear archivos en D:). Ahora la 13 y la 37 la quitan, como en CP/M; el solo lectura de H: es otro bit (2) y no se quita.

Con eso pasan: FUZZ con 5 semillas × 4000 llamadas y 3 × 3000 con `/B`, FSTORM (también con el disco lleno y dos a la vez), BRIDGE, BLKFCB y las pruebas de procesos y consola; después de cada una CHKDSK da `No errors` y la memoria vuelve entera. La regresión de zemu da lo mismo que antes.

**Orden de búsqueda de programas (19-nov-2026):** sin unidad, ZOS busca primero en H: y después en la unidad actual. Así `DIR | WC` usa el WC de H:, que lee de la tubería, y no uno viejo de A:. Para usar el de otra unidad se escribe la unidad: `A:WC`.

**Pasada de los paquetes probados con ZOS (23-nov-2026).** Los 43 paquetes de `probados` (discos 101–147) corridos en zemu con ZOS, cada uno en A:, con las mismas órdenes que en CP/M. Corregido con lo que encontraron:

- **Abrir y crear no ponían s2 en cero.** CP/M 2.2 pone en cero el byte s2 del FCB (el número de módulo) al abrir y al crear (`clrmodnum` en las funciones 15 y 22). ZOS lo usaba como venía, así que un FCB con basura en s2 no encontraba el archivo: `Z80ASM HOLA/A` de SLR decía `HOLA.Z80 - File Not Found`. Ahora `f_open` y `f_make` lo ponen en cero.
- **FC00–FC05 se puede escribir.** Es el número de serie, como los 6 bytes antes de la entrada de la BDOS de CP/M, y hay programas que usan la memoria hasta (0006)−1. CC1 de BDS C 1.44 pone el FCB de CC2.COM en FBE5–FC05: como `copy_out` no escribía de FC00 en adelante, el registro actual (FC05) no avanzaba, CC1 leía el primer registro de CC2.COM para siempre y llenaba la memoria. Ahora `copy_out` no escribe de FC06 en adelante. FUZZ con `/B` sigue dando el programa intacto.

- **El indicador va siempre en una línea nueva.** El CCP de CP/M manda CR LF antes de cada `A>`. ZOS no lo hacía, así que el `A>` quedaba pegado a lo que un programa dejaba sin terminar (`Hola desde SLR Z80ASMB>`), o encima de una línea terminada solo con CR: CC2 y CLINK de BDS C escriben `41K to spare` y `52K left over` así, y el indicador los tapaba (`C>HOLAleft over`). Ahora el núcleo recuerda si lo último que salió por cada consola fue LF (`TT_NL`), y el shell lo pregunta con la llamada EAh (conlf): si no, pasa a la línea siguiente. Sin líneas en blanco de más después de las órdenes que ya terminan bien.

Compilan y corren su programa de prueba: SLR Z80ASM, RMAC y LINK, PL/I-80, FORTRAN-80, BASCOM, MS-COBOL, Aztec C, BDS C 1.44 y 1.50, C/80, Mix C, CB-80, CBASIC 2.8, CIS COBOL, RM/COBOL, Nevada FORTRAN, Pascal/MT+, Turbo Pascal 3, JRT Pascal (VERIFY da la suma de READTHIS), Janus/Ada, ALGOL-M, RML ALGOL, BASIC-E, S-BASIC, MITEK y ROFF4. Responden a lo que se les escribe: MBASIC, muLISP, MUMPS, APL/Z, dBase II, Kermit, Zork I y II. Arrancan, dibujan la pantalla y toman teclas (no se recorrió cada menú): Turbo Modula-2, WordStar 4, WordMaster, Multiplan, SuperCalc 2, T/Maker, Condor, Tiny-C, Sargon, CatChum, Othello, Star y Hunt. Los programas propios del disco 147 corren bien (PI1K, PRIMOS, FIB, SIEVE, BENCH, MANDEL, los de ACTIO y las herramientas). Los de TurboDOS (sus utilidades) no se probaron: son para TurboDOS.

Dos cosas para saber: el ZAS de H: tapa al de MITEK (el orden de búsqueda pone H: primero): para el de MITEK, `A:ZAS`. Y dBase II lee la fecha con la BDOS 6 y bota lo que llega muy seguido: tecleando, normal; pegando el texto, se pierden letras (ZOS las guarda todas: comprobado con un programa que lee con la BDOS 6).

**Más rápido en cada llamada (19-nov-2026).** El perfil de una lectura de a 128 bytes (BDOS 20) mostró que casi un tercio del tiempo se iba en copiar: el registro de la caché a RECBUF y de ahí al programa, y el FCB de ida y vuelta (36 bytes cada vez). Las copias ahora usan LDI desenrollado (`fldir`, `ldi128`: 16,5 ciclos por byte en vez de 21) y `fs_select` no recalcula todo si la unidad es la misma de la llamada anterior y sigue registrada. En zemu: leer 20 × 64 KB de a 128 bytes, de 2588 a 2289 tics (13 %); escribir, de 5752 a 5190 (11 %); BENCH de a 1 KB, leer de 86 a 102 KB/s y escribir de 70 a 81 KB/s. Lo que queda por llamada es sobre todo la copia doble del registro (la caché y el programa usan la misma ventana 2) y la entrada y salida del núcleo.

El "Disk read 64 KB" de BENCH (17,6 KB/s en la placa) no mide la BDOS: lee justo después de escribir, y en ese momento la caché manda a la SD los 64 KB que quedaron pendientes.

**Llamadas que duermen (19-nov-2026).** El núcleo no se interrumpe a sí mismo, pero algunas llamadas se quedan dormidas a la mitad: la lectura de una línea (BDOS 10) esperando teclas, la salida esperando lugar en el anillo de la consola, la espera de un hijo. Mientras tanto otros procesos entran al núcleo, y esas llamadas guardaban su estado en variables comunes (el mapa de páginas del programa, los parámetros, el puntero y la cuenta de lo que falta, el búfer de la línea). Si otro proceso llamaba a la BDOS mientras tanto, al despertar la primera seguía con datos ajenos: CALC a veces no mostraba el resultado y Ctrl-C no lo mataba, y la salida de `TYPE HANOI.BAS | GREP PRINT > G1.TXT` quedaba mezclada (la regresión tenía guardada esa salida rota: WC contaba 4 líneas en vez de 3). Ahora `sleep` guarda esas variables en la pila del núcleo y las repone al despertar; la BDOS 10 escribe cada carácter directo en el búfer del programa; el servicio 46 y la salida directa de la consola toman los caracteres de a uno desde la memoria del programa. Comprobado en zemu: CALC con un FSTORM y un PRIMOS en segundo plano, Ctrl-C ×1 y ×3, la regresión, y TORTURA entera.

**Probado con la 0.8 (zemu, 2-dic-2026):** `tests/cmtest.sh` (los cuatro bits del modo de consola), `tests/rbtest.sh` (la edición de línea, con DE = 0 y desde un archivo), `tests/rotest.sh` (ERA y REN de un archivo R/O dan `Read/Only File` y no lo tocan, PIP a H: da `Read/Only Disk` y PIP termina; el conteo de bytes de la BDOS 30), `tests/devin.sh` (RBTEST leyendo de la SIO B con `CONIN:=CRT,SIOB`, `PIP T.TXT=RDR:`), `tests/pwtest.sh` (SET pone las claves, PROTECT y `SET [PROTECT=ON]`/`OFF`, TYPE con y sin `;CLAVE`, ERA y REN rechazados, ERASE con la clave, la fecha de la etiqueta), `tests/b3test.sh` (MOVE directo y por la BDOS 50, DEVTBL, DRVTBL, CONOST, AUXIST, TIME y el destino del JP de CONOUT llamado directo), `tests/ovtest.sh` (un overlay de 2 registros en 8000h; uno que no está da FF; `OVL.PRL` en 8000h reubicado y llamado ahí, y en 8010h da FE), `tests/ctlp.sh` (^P en el indicador del shell y en PIP: lo que se escribió entre los dos ^P y lo que salió va también a la SIO B, lo de después no), `tests/page.sh` (DATE con `[UK]`, `[US]` y `[YMD]`; TYPE de 60 líneas con `[PAGE]` para en la 23 y en la 46, ^C corta, redirigida no para) y `tests/setdef.sh` con `[DISPLAY]`. La regresión (con MBASIC, que llama directo a la BIOS), `t_fs`, `t_redir`, `t_ext`, `t_vc`…`t_vc4`, `cpm3.sh`, `device.sh`, `MSCTEST`, `TRTEST` y `BIOSTEST` dan lo mismo que con la 0.7. BENCH: la consola da 2970 car/s (3075 con la 0.7: la mirada a CONIN:, al modo de consola, a ^P y al indicador del shell en cada carácter). `cpm3.sh` da lo mismo salvo el formato de la fecha (YMD) y la fecha de la etiqueta, que ahora es la de verdad.

**Probado con la 0.7 (zemu, 1-dic-2026):** `tests/xsub.sh`: un `.SUB` le da a PIP dos copias y la línea vacía y después corre `DIR B:`; otro le da una sola, PIP vuelve a pedir y la línea sale del teclado; `XSUB` fuera de un `.SUB` avisa. Arranque desde la flash y desde `A:ZOS.SYS` con el puente en la segunda página. La regresión, `t_fs`, `t_redir`, `t_ext`, `t_vc`…`t_vc4`, `cpm3.sh`, `device.sh`, `setdef.sh`, `MSCTEST`, `TRTEST` y `BIOSTEST` dan lo mismo que con la 0.6; BENCH igual (3075 car/s).

**Probado con la 0.6 (zemu, 30-nov-2026):** `DEVICE`, `DEVICE NAMES`, `DEVICE CONOUT:=CRT,SIOB` (el VER del shell y la salida de DEVICE aparecen también en la SIO B) y de vuelta `CONOUT:=CRT`; `PIP LST:=T.TXT` sale por la SIO B y, después de `DEVICE LST:=CRT`, en la pantalla. SETDEF sin nada muestra la cadena de siempre (H:, la actual); con `B:,*,H:` un XREF.COM que solo está en B: corre desde A:; `[ORDER=(SUB,COM)]` corre XREF.SUB antes que XREF.COM y `B:XREF.COM` el programa; `[ORDER=(COM)]` ya no corre T.SUB; `[TEMPORARY=B:]` con `DIR \| WC`; `VER!DIR T.SUB ! VER` y un `.SUB` con `!` adentro. La regresión, `t_fs`, `t_redir`, `t_ext`, `t_vc`…`t_vc4`, `tests/cpm3.sh`, `MSCTEST`, `TRTEST` y `BIOSTEST` dan lo mismo que con la 0.5 (salvo la hora y el orden en que se mezclan los programas en segundo plano). BENCH: la consola pasa de 3122 a 3075 car/s en zemu (1,5 %: una prueba de un bit más por carácter).

**Probado con la 0.5 (zemu, 29-nov-2026):** INITDIR B:, `SET [CREATE=ON,UPDATE=ON]`, `SET [NAME=]`, `SET [ACCESS=ON]`; DIR `[DATE]` con las fechas de creación, cambio y acceso de COPY, PIP y TYPE (cambiando la hora con `DATE` entre medio); SHOW `[LABEL]` con la fecha de la etiqueta; ERA y COPY sobre un disco con fechas y CHKDSK sin errores. El PIP de CP/M 3 copia HELP.HLP (63 488 bytes) e INITDIR.COM y CMP dice que son iguales; `MSCTEST` (BDOS 44 de a 8 y de a 16) pasa con la cuenta en las dos mitades (la prueba esperaba solo la mitad alta, de antes de la 0.3).

**Probado con la 0.4 (zemu, 29-nov-2026):** `tests/biostest.asm` toma OFF del DPB; un programa que escribe por la BIOS (tabla de FF00 y BDOS 50) en B: pista 4 sector 10 deja el registro en el disco 2, registro 522 (antes caía en el disco 1, A:); `TRTEST` (`tests/trtest.asm`, BDOS 99) en la SD y en G:; INITDIR B: con tres archivos, y después DIR, TYPE, COPY a B: y CHKDSK de B: y de A: sin errores; `SET [CREATE=ON]` responde en vez de colgarse; las 26 utilidades de CP/M 3 de `zr/apps/cpm3/dri/util`; la regresión y `t_fs`, `t_redir`, `t_ext` y `t_vc`…`t_vc4` dan lo mismo que con la 0.3. TORTURA, armada aquí con el `cpm.c` de `zr/apps/cpmc` (el de `tests/tortura` no viene en el paquete), da lo mismo con la 0.3 y con la 0.4, pero BRIDGE y FUZZ con las semillas 99, 1234 y 77 `/B` no terminan con ninguna de las dos: hay que correrla con los `.COM` del disco 153 para saber si es el `cpm.c` o algo de ZOS.

**Probado en la placa (29-nov-2026, la 0.7 con BOS 5, picocom a 115200 con RTS/CTS):** arranque desde la pista de sistema del disco 149 (`running from RAM`, H: en el disco 152), VER, MEM, PS, DIR H:, MOUNT, CHKDSK A: sin errores; PRIMOS en 6 s y PI1K en 26 s, como en zemu; cuatro PRIMOS a la vez en segundo plano (19–22 s cada uno) con el shell respondiendo y PS mostrándolos; texto pegado mientras corre uno en segundo plano; `!` entre órdenes; XSUB con PIP (con `SUBMIT X` y con `X`), tanto con la línea vacía en el `.SUB` como leyendo del teclado cuando el `.SUB` se acaba; las consolas virtuales con `Ctrl-\` desde Linux; REBOOT vuelve a ZLoader.

Desde el Mac no se puede cambiar de consola: macOS se queda con Ctrl-F1…F4 y en el teclado español `Ctrl-\` no da 1Ch. Sirve una tecla del terminal que mande `\034` (Terminal.app: "Enviar texto"; iTerm2: "Send Hex Code" 0x1c, o `ESC [1;5P`…`S`).

Sin tarjeta en la ranura 2, ZLoader dice `SDCard2 YES` (el bit de presencia se lee igual sin adaptador) y ZOS, que intenta iniciarla, `SD1: -`: lo de ZOS es lo correcto.

**La consola B (29-nov-2026, en la placa):** con un segundo FT232 en la SIO B a 115200 y RTS/CTS, su shell (pid 2) contesta, `BAUD` y `SUBMIT LARGA8` corren ahí, y MAZE en la B mientras CRON corre en la A; dos PRIMOS y dos MANDEL a la vez, uno en cada consola, y Ctrl-C en cada una corta solo el suyo (ni el de la otra consola ni CRON). Conectar el FTDI con la placa encendida y su pin VCC puesto la reinicia (se juntan los 5 V del USB con los de la placa): hay que dejar el VCC sin conectar.

**La segunda tarjeta (29-nov-2026, en la placa):** `SD1: SDHC` al arrancar; `MOUNT J: 1 1` y DIR, CHKDSK sin errores; `MOUNT K: 154 1`, COPY a K: y CMP idénticos. El disco 154 de esa tarjeta nunca se había formateado y su directorio tenía basura (CHKDSK: 62 entradas, `473 block pointers out of range`; DIR no las muestra): ZOS no usó esos bloques (las copias salieron idénticas) y después de `FORMAT K:` CHKDSK da `No errors`.

**Pruebas para la 1.0** (`tests/placa/`, con `PRUEBA8.MD`): `PRUEBA8.SUB` corre sola en la placa todo lo de la 0.8 sobre G: en RAM (sistema de archivos, MBASIC, tuberías, la BIOS de CP/M 3, overlays, solo lectura, claves, fechas, cuatro PRIMOS, XSUB); `LARGA8.SUB` deja CRON con `CRONTAB8` para la prueba de uno o dos días, y `LARGA10.SUB` con `CRON10` la de la 1.0.1 (FSTEST, copias comparadas con CMP, `WC <`, SHA256 y CHKDIR, a `CRON10.LOG`); y la lista de lo que se prueba a mano, TORTURA y lo que nunca se probó en la placa. En zemu, `PRUEBA8` da lo que dice `PRUEBA8.MD`.

## Pendiente

- Las pruebas a mano de TORTURA y PRUEBA8 que faltan en la placa (ver la 1.0) y la ZEPHYRUS.
- El aviso `SD1 removed, n block(s) not written` no salió una vez en la placa sacando la tarjeta a media copia (sí `disk error on SD1`); sale en zemu. Con la 0.8.3 lo que quedaba sin escribir era solo el archivo a medias.
- Una tarjeta que acepta las escrituras y no las guarda no se nota hasta que lo escrito sale de la caché. Se podría verificar escribiendo y releyendo un sector de prueba (`CHKDSK d: /V`, o al montar).
- Una tarjeta que deja de responder con el contacto puesto retiene sus bloques sucios en la caché hasta que vuelve o se saca; si llenan la caché, las otras unidades dan error de escritura mientras tanto.

- XSUB: `^x` en los `.SUB` (para darle `^Z` a ED).
- TORTURA: FUZZ8 (`tests/tortura/fuzz.c`, 29-nov-2026) pasa en el emulador las siete semillas (7, 5, 31337, 99, 1234 × 4000 y 77, 4242 × 3000 con `/B`), con CHKDSK D: `No errors` y MEM igual. Además de la 47, 49, 50, 59 y 104 y el modo de error en FF, salta las propias del shell (XSUB EDh/EEh: se quedaba con las líneas de la consola y al salir el shell corría basura como órdenes; ^P EFh; el redibujo del prompt F0h) y ya no pasa direcciones 0000–003F ni 00C0–00FF (una 102 con el FCB en 00F3 escribía las fechas sobre su propio código en 0100; una 155 en 002F pisaba la RST 30h). Todo eso era de la prueba, no de ZOS. La 111 y la 112 llevan texto que se puede imprimir: con bytes al azar, picocom quedaba dentro de una secuencia `ESC P`/`ESC ]` y no mostraba nada más. **En la placa (29-nov-2026): `FUZZ8.SUB` pasó entero** (las siete semillas `FUZZ OK`, cada `CHKDSK D:` y `CHKDSK A:` sin errores, programas y sistema 80 KB al principio y al final), en unos 22 minutos; también TORTURA v3.
- Probar en la Z80 CPU Rev 2.2 y en la ZEPHYRUS.
- Funciones internas de MP/M (las que usan TOD.PRL y STAT.PRL de MP/M).
- Colores en las pantallas de las consolas virtuales (hoy se redibuja solo el texto).
- BOREAS: el mismo diseño con el SPI rápido por hardware y las ASCI.
