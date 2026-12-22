; variables del sistema de archivos (se incluyen en VARS)
        VAR SDHC, 2             ; tarjeta SDHC (direccion por bloque)
        VAR SDOK, 2             ; tarjeta iniciada
        VAR SDLBA, 4
        VAR SDTMP, 2
        VAR CNPG, 1             ; paginas de la cache
        VAR CMAX, 1
        VAR CPAGES, 16
        VAR CLOCKH, 2
        VAR CG_DEV, 1
        VAR CG_LBA, 3
        VAR CG_MODE, 1
        VAR CG_HASH, 2
        VAR CHITS, 4
        VAR CMISS, 4
; los contadores de la SD (cstat) van al final del lugar del trampolin, en
; KD: en VARS ya no hay lugar (desde la 1.0.3)
SDRD    equ TRAMP2-16           ; bloques leidos de la SD (desde la ultima cstat)
SDWR    equ TRAMP2-12           ; bloques escritos
SDTOK   equ TRAMP2-8            ; vueltas esperando el FEh de cada lectura
SDBSY   equ TRAMP2-4            ; vueltas esperando que la tarjeta termine de grabar
; c_run (bdos.asm): de trabajo, solo hasta que entra al bucle (no duerme antes)
CRDL    equ TRAMP2-20           ; delimitador
CRSC    equ TRAMP2-19           ; VCPG si va a la pantalla virtual, si no 0
CRPH    equ TRAMP2-18           ; 0 no sale, 1 a TTY0, 2 a la consola misma
CRVC    equ TRAMP2-17           ; numero de la consola virtual
RFLBA   equ TRAMP2-24           ; flush.asm: el bloque (3 bytes)
RFDEV   equ TRAMP2-25           ; la tarjeta
RFKW2   equ TRAMP2-26           ; la ventana 2 de antes
RFST    equ TRAMP2-29           ; el primer bloque de la CMD25 (3 bytes)
RFCNT   equ TRAMP2-30           ; cuantos bloques lleva
RFMX    equ TRAMP2-31           ; 0: todo el tramo; n: no mas de n bloques (sync_due)
SYND    equ TRAMP2-32           ; 1: hay que ir escribiendo lo sucio (lo pone el tic)
SYNP    equ TRAMP2-34           ; por donde va (0: desde el principio)
WOKEN   equ TRAMP2-36           ; el ultimo que desperto wakeup
BOOST   equ TRAMP2-38           ; el que corre primero: le llego una tecla (0 ninguno)
RUNMX   equ TRAMP2-39           ; registros seguidos que quiere quien llama a f_rd o f_wr
RUNN    equ TRAMP2-40           ; los que hizo
WRLEN   equ TRAMP2-42           ; f_wr: bytes a copiar
CLAST   equ TRAMP2-44           ; la ultima ranura que dio cache_get
TMPF    equ TRAMP2-45           ; 1: la entrada que va a dir_write es de un .$$$
SKM     equ TRAMP2-46           ; card_sync: que bits mira (D3h salta los temporales, C3h todos)
SYTA    equ TRAMP2-47           ; 1: sync_due escribe tambien los temporales
HAST    equ TRAMP2-48           ; 1: puede haber temporales sin escribir
KDLAST  equ HAST               ; la mas baja
        VAR DRVT, 128           ; 16 unidades x 8
        VAR ALVOWN, NALV        ; unidad de cada vector de asignacion (FF libre)
        VAR ALVRR, 1
        VAR FDRV, 1
        VAR FDT, 2
        VAR FDPB, 2
        VAR FALV, 2
        VAR FBSH, 1
        VAR FBLM, 1
        VAR FEXM, 1
        VAR FDSM, 2
        VAR FDRM, 2
        VAR FOFF, 2
        VAR FBIG, 1
        VAR FTYPE, 1
        VAR FDEV, 1
        VAR FBASE, 3
        VAR PAT, 15
        VAR PATMODE, 1          ; 0 normal, 1 todo ('?' en la unidad), 2 libre
        VAR SIDX, 2
        VAR FRESH, 2            ; bloque recien asignado
        VAR SEQW, 1
        VAR LREC, 2
        VAR FERR, 1
        VAR VNS, 2
        VAR FRESHD, 1
        VAR NXM, 1
        VAR DRVHW, 32           ; ultima entrada usada + 1 de cada unidad
        VAR FHWP, 2
        VAR SLIM, 2
        VAR SDOP, 1
        VAR SDCARD, 1
        VAR SDHL, 2
        VAR SDSAV, 4
        VAR IOERR, 1
        VAR DIRTYN, 1
        VAR DIRTYT, 2
        VAR PRESL, 1
        VAR PRESC, 1            ; lo ultimo que se leyo de los contactos
        VAR PRESN, 1            ; tics que lleva igual
        VAR FGDN, 2             ; cache_forget: ranuras sucias perdidas
        VAR FGDZ, 1             ; cur_dec: ya salio una cifra
        VAR CARDCHG, 1
        VAR TRE, 2              ; BDOS 99: extension logica del registro que queda ultimo
        VAR TRX, 2              ;          la ultima extension logica de la entrada
        VAR TRRC, 1             ;          registros que quedan en esa extension
        VAR TRF, 1              ;          una entrada lo cubre
        VAR SIDXP, 2            ;          la entrada que miro .rng
        VAR TRDPB, 15           ;          copia del DPB de la unidad
        VAR TODBUF, 5           ; tod_calc: dias desde 1978 (2), hora, minutos, segundos (BCD)
        VAR LBLN, 1             ; BDOS 100: el byte de la etiqueta nuevo
        VAR STOP, 1             ; x_stamp: 1 crear, 2 escribir, 3 abrir
        VAR ROFLAG, 1           ; rof_scan: 1 tambien mira el R/O
        VAR DEFPW, 40           ;   la clave por defecto de cada consola (BDOS 106)
        VAR SBCLAIM, 1          ; procesos que esperan de la SIO B por CONIN:/AUXIN: (su shell no lee)
        VAR STSIDX, 2           ; x_stamp: SIDX de quien llamo
