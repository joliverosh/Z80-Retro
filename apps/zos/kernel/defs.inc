; ZOS - definiciones del hardware y del mapa de memoria
; Z80 CPU Rev 2.2 / ZEPHYRUS (Z80-Retro). OLIVEROS 2026.

; ---------------------------------------------------------------- hardware
PG0         equ 60h         ; registros de pagina de las ventanas 0-3
PG1         equ 61h
PG2         equ 62h
PG3         equ 63h
L64         equ 64h         ; latch: bit0 paginacion, bit1 SDA, bits 2-6 CS SPI (SCL bajo)
L65         equ 65h         ; mismo latch con SCL alto
IN64        equ 64h         ; lectura: bit0 MISO, bit1 SDA, bit3/4 SD0/SD1 presente
SPIL        equ 68h         ; SPI: D0 = MOSI, SCLK bajo
SPIH        equ 69h         ; SPI: SCLK alto
SIOA_D      equ 81h
SIOA_C      equ 83h
SIOB_D      equ 80h
SIOB_C      equ 82h
CTC0        equ 40h
CTC1        equ 41h
CTC2        equ 42h
CTC3        equ 43h

LATCH_IDLE  equ 03h         ; paginacion encendida, SDA alto, ningun CS
CS_SD0      equ 04h
CS_SD1      equ 08h

; ---------------------------------------------------------------- paginas
FLASH_KC    equ 00h         ; codigo del nucleo (flash, ventana 0)
FLASH_SH    equ 01h         ; el shell (flash)
FLASH_KC2   equ 02h         ; segunda pagina de codigo del nucleo
FLASH_ROMD  equ 03h         ; primera pagina del disco en flash (H:)
FLASH_NROM  equ 29          ; paginas del disco en flash (464 KB)
ZOSH_DISK   equ 152         ; disco de la SD que es H: cuando ZOS arranca desde la RAM
RAM0        equ 20h
KDPG        equ 20h         ; datos del nucleo (ventana 1 en modo nucleo)
P0TOP       equ 21h         ; pagina alta del proceso 0 (init)
NOPAGE      equ 00h         ; ventana sin memoria: la pagina 0 de la flash (solo lectura)

; ---------------------------------------------------------------- nucleo
NPROC       equ 12
TICKHZ      equ 120
CDDEB       equ TICKHZ/10       ; 100 ms con el contacto quieto para dar por sacada o puesta una tarjeta
QUANTUM     equ 3           ; tics por turno

; ---------------------------------------------------------------- RAM del nucleo (ventana 1)
KSTK        equ 4000h       ; pilas del nucleo, 256 bytes por proceso
PTAB        equ 4C00h       ; tabla de procesos, 64 bytes por entrada
PSIZE       equ 64
HASH        equ 5000h       ; cabezas de las cadenas de la cache (256 x 2)
T0RX        equ 5200h       ; anillos de las consolas (256 bytes, alineados)
T0TX        equ 5300h
T1RX        equ 5400h
T1TX        equ 5500h
RECBUF      equ 5600h       ; 128: registro de paso
KFCB        equ 5680h       ; 64: copia del FCB del programa
DENT        equ 56C0h       ; 32: entrada de directorio de trabajo
XBUF        equ 5700h       ; 256: linea de ordenes, nombres
VARS        equ 5800h       ; variables (hasta 5BFF; 5C00-5EFF: anillos de las consolas virtuales)
TTYVEC      equ 5F00h       ; 50: vectores de dispositivos de CP/M 3 de cada consola (5 x CI CO AI AO LO)
TTYDEF      equ 5F32h       ; 45: lo de SETDEF de cada consola (5 x 9 campos del SCB, ver KEEPOF)
XSBUF       equ 5F60h       ; 128: XSUB, la linea que va al programa
XSOWN       equ 5FE0h       ; 5 x 2: XSUB, el shell que lo tiene en cada consola (su entrada, 0 nadie)
XSREQ       equ 5FEAh       ; 5 x 2: XSUB, el programa que pidio la linea
XSST        equ 5FF4h       ; 5: XSUB, 0 nada, 1 pedida, 2 en XSBUF, 3 no hay
XSBOWN      equ 5FF9h       ; 1: XSUB, consola+1 que usa XSBUF (0 libre)
SLOTS       equ 6000h       ; 512 ranuras de cache x 8 bytes
NSLOTMAX    equ 512
ALVS        equ 7000h       ; 12 vectores de asignacion x 256
NALV        equ 12
KTOP        equ 7C00h       ; 7C00-7FFF: pila de arranque y reservas
RSXB        equ 7E00h       ; 128: paso para los RSX (rsx.asm); 7C00 y 7D00 son los trampolines
RSXH        equ 7E80h       ; 128: cabecera de un .COM con RSX
PWOLD       equ 7F80h       ; claves (CP/M 3, passwd.asm): 8 la del DMA (0-7)
PWNEW       equ 7F88h       ;   8 la nueva (DMA 8-15)
PWTMP       equ 7F90h       ;   8 la de la entrada, descifrada
PWNAME      equ 7F98h       ;   11 el nombre que se mira
PWSAV       equ 7FA3h       ;   18 PAT, PATMODE y SIDX de quien llamo
PWMASK      equ 7FB5h
PWFIDX      equ 7FB6h       ;   2 (hasta 7FB7; lo de arriba es la pila del arranque)
CHBUF       equ 7F00h       ; 128: BDOS 47, la orden que sigue (7F00-7FFF es la pila del arranque, antes de los procesos)
SCB         equ 0FD9Ch      ; 100: el SCB de CP/M 3 de cada proceso, en su puente (FD9C-FDFF)

; entrada de la tabla de procesos
P_STATE     equ 0           ; 0 libre, 1 listo, 2 dormido, 3 zombi
P_PID       equ 1
P_PPID      equ 2
P_SP        equ 3           ; 2: pila del nucleo guardada
P_MAP       equ 5           ; 4: paginas de las ventanas 0-3
P_KW2       equ 9           ; ventana 2 del nucleo al cambiar
P_CHAN      equ 10          ; 2: lo que espera
P_TTY       equ 12
P_DRV       equ 13
P_USER      equ 14
P_DMA       equ 15          ; 2
P_EXIT      equ 17
P_TICKS     equ 18          ; 4
P_FLAGS     equ 22          ; bit0 matar, bit1 imagen en flash, bit2 segundo plano, bit3 crudo
P_NAME      equ 23          ; 8
P_SRCH      equ 31          ; 2: indice para la busqueda siguiente
P_SRCHD     equ 33          ; unidad de la busqueda
P_SRCHP     equ 34          ; 15: patron de la busqueda
P_NPG       equ 49
P_START     equ 50          ; 4: tic de arranque
P_IOERR     equ 54          ; (modo de la busqueda)
P_ALOC  equ 55                  ; unidades A-H donde tomo bloques que pueden no estar en el directorio
P_WAKE  equ 56          ; 2: tic para despertar
P_RDF       equ 58          ; redireccion: bit0 salida, bit1 entrada, bit2 fin de la entrada
P_RDOC      equ 59          ; caracteres en el bufer de salida
P_MSC       equ 61          ; registros por lectura/escritura (BDOS 44; 0 = 1)
P_RDIC      equ 60          ; siguiente caracter del bufer de entrada (128 = vacio)
P_CMODE     equ 62          ; modo de consola de CP/M 3 (BDOS 109, byte bajo)
P_ALOC2 equ 63                  ; lo mismo, I-P (ver alv.asm)

PF_KILL     equ 0
PF_ROM      equ 1
PF_BG       equ 2
PF_RAW      equ 3
PF_BIN      equ 4           ; E/S binaria (XFER): Ctrl-C es un dato mas
PF_DEV      equ 5           ; la salida de la consola va a otros dispositivos (DEVICE, COVEC)
PF_DEVI     equ 6           ; la entrada de la consola viene de otros dispositivos (CIVEC)
PF_SBC      equ 7           ; tiene la SIO B por CONIN:/AUXIN: (su shell no lee) hasta terminar

ST_FREE     equ 0
ST_READY    equ 1
ST_SLEEP    equ 2
ST_ZOMBIE   equ 3

; ---------------------------------------------------------------- pagina alta de cada proceso
SHIM        equ 0FC00h      ; FC00-FFFF: puente con el nucleo (igual en todos)
TPATOP      equ 0FC00h      ; la TPA va de 0100 a FBFF
BDOSE       equ 0FC06h
ALVCOPY     equ 0FE00h      ; 256: copia del vector de asignacion (funcion 27)
BIOSTAB     equ 0FF00h      ; tabla de la BIOS (17 entradas)
DPBCOPY     equ 0FF90h      ; copia del DPB (funcion 31)
SH_USP      equ 0FFB0h      ; 2: pila del programa
SH_KSP      equ 0FFB2h      ; 2: pila del nucleo de este proceso (vacia)
SH_KMODE    equ 0FFB4h      ; 1 = en el nucleo
SH_ID       equ 0FFB5h
SH_UM       equ 0FFB6h      ; 4: mapa de las ventanas del programa
SH_TMP      equ 0FFBAh
SH_KPG      equ 0FFBCh      ; pagina del codigo del nucleo (flash 0, o RAM si arranco ZOS.SYS)
BD_DSK      equ 0FFBDh      ; BIOS de disco: unidad, pista, sector, DMA
BD_TRK      equ 0FFBEh
BD_SEC      equ 0FFC0h
BD_DMA      equ 0FFC2h
DPHCOPY     equ 0FFC4h      ; 24 (FFC4-FFDB): DPH para SELDSK, que sirve a CP/M 2.2 y a CP/M 3
BCBCOPY     equ 0FFA1h      ; 15 (FFA1-FFAF): BCB del directorio para CP/M 3 (detras del DPB,
                            ; que con PSH y PHM llega a FFA0)
VECTAB      equ 0FFE0h      ; tabla de vectores IM 2 (I = FFh)

; ---------------------------------------------------------------- caracteres
CR          equ 0Dh
LF          equ 0Ah
BS          equ 08h
ESC         equ 1Bh
