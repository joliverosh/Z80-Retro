; ============================================================================
;  ZOS - sistema operativo para la Z80 CPU Rev 2.2 y la ZEPHYRUS
;  OLIVEROS 2026
;
;  Nucleo en la flash (pagina 0, ventana 0). Cada proceso tiene sus 64 KB:
;  las 4 ventanas de 16 KB son suyas; arriba (FC00-FFFF) va el puente con el
;  nucleo, igual en todos los procesos, con la entrada de la BDOS, la tabla de
;  la BIOS y los vectores de interrupcion. La TPA va de 0100 a FBFF.
;
;  En modo nucleo: ventana 0 = codigo (flash), 1 = datos del nucleo (RAM),
;  2 = ventana de trabajo, 3 = pagina alta del proceso que corre.
; ============================================================================

        DEVICE NOSLOT64K
        include "defs.inc"

        include "version.inc"

; --------------------------------------------------------------- variables
_v = VARS
        MACRO VAR name, size
name    equ _v
_v = _v + size
        ENDM

        VAR CURP, 2             ; entrada de la tabla del proceso que corre
        VAR KW2, 1              ; pagina en la ventana 2 del nucleo
        VAR TICKS, 4
        VAR IDLET, 2            ; tics ociosos en el segundo en curso
        VAR IDLELAST, 2         ; tics ociosos del ultimo segundo
        VAR SECCNT, 1
        VAR QUANT, 1
        VAR RESCHED, 1
        VAR NEXTPID, 1
        VAR RRIDX, 1            ; ultimo indice elegido por el planificador
        VAR INIDLE, 1
        VAR PGOWN, 256          ; dueno de cada pagina: 0 libre, 1 en uso, 2 cache, FF no hay
        VAR MAXPG, 1            ; ultima pagina de RAM
        VAR NFREE, 1
        VAR RDKEEP, 1           ; 1: f_rd deja tambien el registro en RECBUF (el cargador)
        VAR XMAP, 2             ; mapa para copy_in/copy_out
        VAR TTY0, 16
        VAR TTY1, 16
        VAR TTY2, 16            ; consolas virtuales 1-3 (en el SIO A)
        VAR TTY3, 16
        VAR TTY4, 16
        VAR VCPG, 1             ; pagina de las pantallas (0: sin consolas virtuales)
        VAR VCVIS, 1            ; consola virtual que se ve (0-3)
        VAR VCBUSY, 1           ; redibujando: los demas esperan
        VAR VCREQ, 1            ; init tiene que cambiar de pantalla
        VAR VCKST, 1            ; filtro del teclado: bytes del patron, FF tras Ctrl-\
        VAR VCKTMO, 1
        VAR VCNOF, 1            ; pid en E/S binaria: sin filtro
        VAR VCTTY, 2            ; consola de la pantalla que se ve
        VAR UPTIME, 4           ; segundos
        VAR RTCBUF, 8
        VAR TMPW, 2
        VAR TMPW2, 2
        VAR SPID, 1             ; pid devuelto por spawn
        VAR SPFLAG, 1
        VAR NEWP, 2
        VAR LINEMX, 1
        VAR LINEN, 1
        VAR LINEP, 2
        VAR BOOTDRV, 1
        VAR SHELLS, 5           ; pid del shell de cada consola (FF: ninguno)
        VAR KCPG, 1             ; pagina del codigo del nucleo
        VAR KCPG2, 1            ; segunda pagina de codigo (extensiones)
        VAR CURW0, 1            ; pagina que esta en la ventana 0 en modo nucleo
        VAR FA, 1
        VAR FH, 2
        VAR FT, 2
        VAR FNP, 1
        VAR FROMSYS, 1          ; 1 = arranco desde A:ZOS.SYS
        VAR SHPG, 1             ; pagina del shell
        VAR RXWK, 1             ; 1: hay que despertar a los que esperan la consola RXWKP
        VAR RXWKP, 2
        VAR CHTTY, 1            ; su consola + 1 (0: no hay)
        VAR RXTAB, 5*4          ; RSX guardados de cada consola (ver rsx.asm)
        VAR RXL, 3*8
        VAR RXHDR, 1
        VAR RXENT, 2
        VAR RXTOP, 1
        VAR RXCNT, 1
        VAR RXPG, 1
        VAR RXN, 1
        VAR RXR, 2
        VAR RXSRC, 2
        VAR RXLEN, 2
        VAR RXDST, 1
        VAR RXMAP, 2
        VAR RXMLEN, 2
        VAR RXP1, 2
        VAR RXP2, 2
        VAR RXK, 2
        VAR RXBITS, 1
        VAR RSXNEED, 1
        VAR CCP3F, 1            ; 1: el proceso nuevo es $CCP3
        VAR RXOLD, 2
        include "fsvars.inc"

        ASSERT _v <= 5C00h        ; 5C00-5EFF: anillos de las consolas virtuales
        ASSERT TTYDEF+45 <= 6000h

;  llamadas entre las dos paginas de codigo del nucleo (por el trampolin de
;  KD, que no esta en la ventana 0). Conservan todos los registros y banderas.
        MACRO FAR2 target
        call far2
        dw target
        ENDM
        MACRO CALL0 target
        call far0
        dw target
        ENDM
TRAMP   equ KTOP                ; 7C00: el trampolin
TRAMP2  equ KTOP+100h           ; 7D00: el de reinicio / ZOS.SYS

; campos de las consolas
TT_RXH  equ 0
TT_RXT  equ 1
TT_TXH  equ 2
TT_TXT  equ 3
TT_ACT  equ 4
TT_FG   equ 5
TT_DATA equ 6
TT_CTL  equ 7
TT_RXB  equ 8
TT_TXB  equ 9
TT_FLG  equ 10                  ; bit0 RTS bajado, bit1 alguien espera para escribir, bit2 salida parada (^S), bit3 eco a la impresora (^P),
                                ; bit4 otro escribio mientras el shell espera la orden, bit5 el shell espera la orden (F0h),
                                ; bit6 la linea de la pantalla es la del indicador
TT_CTC  equ 11
TT_COL  equ 12
TT_NUM  equ 13
TT_VC   equ 14                  ; 0: consola fisica; n: consola virtual n-1
TT_NL   equ 15                  ; 1 si lo ultimo que salio fue LF (el shell lo mira antes del indicador)

; ============================================================================
        org 0000h
        di
        jp boot
        org 0038h
        ei
        reti
        org 0066h
        retn

        org 0080h
        db "ZOS ", VERSTR, " OLIVEROS 2026", 0

; ============================================================================
;  arranque
; ============================================================================
        org 0100h
boot:   di
        ; desde zsys_boot (ZOS.SYS cargado en RAM): DE = 'ZO', HL = 'OS',
        ; B = pagina del nucleo, C = pagina del shell. Si no, de la flash.
        ld iy,0
        ld a,d
        cp 'Z'
        jr nz,.fl
        ld a,e
        cp 'O'
        jr nz,.fl
        ld a,h
        cp 'O'
        jr nz,.fl
        ld a,l
        cp 'S'
        jr nz,.fl
        ld ixh,b
        ld ixl,c
        ld iy,1
        ld a,b
        jr .pg
.fl:    ld ix,FLASH_SH
        ld a,FLASH_KC2
        ld i,a
        xor a
.pg:    out (PG0),a
        ld a,KDPG
        out (PG1),a
        ld a,NOPAGE
        out (PG2),a
        ld a,P0TOP
        out (PG3),a
        ld a,LATCH_IDLE
        out (L65),a             ; paginacion encendida, I2C en reposo
        ld sp,8000h
        ld hl,4000h             ; RAM del nucleo en cero
        ld de,4001h
        ld bc,3FFFh
        ld (hl),0
        ldir
        ld a,ixh
        ld (KCPG),a
        ld a,ixl
        ld (SHPG),a
        ld a,iyl
        ld (FROMSYS),a
        ld a,i
        ld (KCPG2),a
        ld a,(KCPG)
        ld (CURW0),a
        ld hl,tramp_img         ; el trampolin a KD
        ld de,TRAMP
        ld bc,tramp_len
        ldir
        call mem_probe
        call vc_init0           ; la pagina de las pantallas virtuales
        ; proceso 0 (init): el contexto del arranque
        ld ix,PTAB
        ld (CURP),ix
        ld (ix+P_STATE),ST_READY
        ld (ix+P_PID),0
        ld (ix+P_MAP),NOPAGE
        ld (ix+P_MAP+1),NOPAGE
        ld (ix+P_MAP+2),NOPAGE
        ld (ix+P_MAP+3),P0TOP
        ld hl,n_init
        call set_pname
        ld a,P0TOP
        call shim_init_cur      ; puente en la pagina alta de init
        ld a,1
        ld (SH_KMODE),a
        ld sp,KSTK+100h
        ld a,0FFh
        ld i,a
        im 2
        call tty_init
        FAR2 x_nv_apply         ; velocidades y reloj guardados en la NVRAM
        in a,(IN64)             ; tarjetas puestas al arrancar
        and 18h
        ld (PRESL),a
        ld (PRESC),a
        call ctc_init
        ld a,QUANTUM
        ld (QUANT),a
        ei
        ld hl,s_banner
        call kputs
        ld a,(FROMSYS)
        or a
        ld hl,s_fromsys
        call nz,kputs
        call mem_report
        call rtc_read
        call show_date
        FAR2 x_fsinit           ; tarjetas, unidades, cache (segunda pagina)
        FAR2 x_zsys_try         ; A:ZOS.SYS, si hay uno
        ; los shells
        ld hl,SHELLS
        ld b,5
.sf:    ld (hl),0FFh
        inc hl
        djnz .sf
        ld a,0
        call spawn_shell
        ld (SHELLS),a
        ld a,1
        call spawn_shell
        ld (SHELLS+1),a
        ; init: recoge a los huerfanos, vuelve a abrir un shell que termina
        ; y cambia de pantalla virtual
init_loop:
        ld a,(VCREQ)
        or a
        call nz,vc_service
        ld e,0FDh
        call k_wait             ; sin esperar; vuelve con DI si no hay nada
        ld a,h
        inc a
        jr nz,.reap
        ld a,l
        cp 0FEh
        jr nc,.idle
.reap:  ld a,l
        ld hl,SHELLS
        ld b,0
.f:     cp (hl)
        jr z,.re
        inc hl
        inc b
        ld c,a
        ld a,b
        cp 5
        ld a,c
        jr c,.f
        jr init_loop
.re:    push hl
        ld a,b
        call spawn_shell
        pop hl
        ld (hl),a
        jr init_loop
.idle:  di
        ld a,(VCREQ)
        or a
        jr nz,.go
        ld hl,PTAB
        call sleep
.go:    ei
        jr init_loop

n_init: db "init",0
n_sh:   db "sh",0

; ---------------------------------------------------------------------------
; spawn_shell: A = consola. Devuelve A = pid (o FF)
spawn_shell:
        push af
        call proc_alloc         ; IX = entrada libre, carry si no hay
        pop bc                  ; B = consola
        ld a,0FFh
        ret c
        ld (ix+P_TTY),b
        call alloc_page
        jr c,.nomem
        ld (ix+P_MAP+3),a
        ld a,(SHPG)
        ld (ix+P_MAP),a
        ld (ix+P_MAP+1),NOPAGE
        ld (ix+P_MAP+2),NOPAGE
        ld (ix+P_NPG),1
        set PF_ROM,(ix+P_FLAGS)
        ld (ix+P_PPID),0
        ld (ix+P_DRV),0
        ld (ix+P_USER),0
        ld hl,n_sh
        call set_pname
        ; pagina alta: puente y pila del programa
        ld a,(ix+P_MAP+3)
        call shim_init_new      ; deja la pagina en la ventana 2
        FAR2 x_devnew           ; los dispositivos de su consola
        ld hl,0100h             ; entrada del shell
        ld (TPATOP-4-4000h),hl  ; (en la ventana 2: C000 -> 8000)
        ld hl,0
        ld (TPATOP-2-4000h),hl
        ld hl,TPATOP-4
        ld (SH_USP-4000h),hl
        call proc_ready
        ; consola: el shell es el de primer plano
        ld a,(ix+P_TTY)
        call tty_ptr
        ld a,(ix+P_PID)
        ld (iy+TT_FG),a
        ret
.nomem: ld (ix+P_STATE),ST_FREE
        ld a,0FFh
        ret

; ---------------------------------------------------------------------------
; set_pname: HL = nombre (termina en 0), IX = proceso
set_pname:
        push ix
        pop de
        ld a,e
        add a,P_NAME
        ld e,a
        jr nc,$+3
        inc d
        ld b,8
.l:     ld a,(hl)
        or a
        jr z,.pad
        ld (de),a
        inc hl
        inc de
        djnz .l
        ret
.pad:   ld a,' '
.p2:    ld (de),a
        inc de
        djnz .p2
        ret

; ============================================================================
;  memoria
; ============================================================================
; mem_probe: marca la RAM de la placa (20h-3Fh) y busca RAM de expansion (40h-FFh)
mem_probe:
        ld hl,PGOWN
        ld b,0
.f:     ld (hl),0FFh
        inc hl
        djnz .f
        ; etiqueta en el byte 0 de cada pagina candidata, de FFh a 20h: en la
        ; placa (BA21SEL en MREQ) las paginas 80h-BFh son las mismas 00h-3Fh;
        ; de arriba hacia abajo, las de la placa se escriben al final y ganan
        ld b,0FFh
.t:     ld a,b                  ; 80h-9Fh son la flash: no se escribe
        and 0E0h
        cp 80h
        jr z,.tn
        call .skip
        jr z,.tn
        ld a,b
        out (PG2),a
        ld (8000h),a
        cpl
        ld (8001h),a
.tn:    dec b
        ld a,b
        cp RAM0-1
        jr nz,.t
        ; verifica en orden: la primera que falla termina la RAM
        ld b,RAM0
.v:     call .skip
        jr z,.vok
        ld a,b
        out (PG2),a
        ld a,(8000h)
        cp b
        jr nz,.end
        ld a,(8001h)
        cpl
        cp b
        jr nz,.end
.vok:   ld e,b
        ld d,0
        ld hl,PGOWN
        add hl,de
        ld (hl),0
        inc b
        jr nz,.v
.end:   dec b
        ld a,b
        ld (MAXPG),a
        ld a,NOPAGE
        out (PG2),a
        ld (KW2),a
        ld hl,PGOWN+KDPG
        ld (hl),1
        inc hl
        ld (hl),1               ; P0TOP
        ld a,(FROMSYS)          ; las paginas de ZOS.SYS
        or a
        jr z,.cf
        ld a,(KCPG)
        ld e,a
        ld d,0
        ld hl,PGOWN
        add hl,de
        ld (hl),1
        ld a,(SHPG)
        ld e,a
        ld hl,PGOWN
        add hl,de
        ld (hl),1
        ld a,(KCPG2)
        ld e,a
        ld hl,PGOWN
        add hl,de
        ld (hl),1
.cf:    ; cuenta las libres
        call count_free
        ret
; .skip: Z si la pagina B es de ZOS.SYS (no se prueba: tiene codigo), o
; su copia en 80h-BFh (B and 7Fh)
.skip:  ld a,(FROMSYS)
        or a
        jr z,.nz
        push bc
        ld a,b
        and 7Fh
        ld b,a
        ld a,(KCPG)
        cp b
        jr z,.sk
        ld a,(KCPG2)
        cp b
        jr z,.sk
        ld a,(SHPG)
        cp b
.sk:    pop bc
        ret
.nz:    or 1
        ret

count_free:
        ld hl,PGOWN+RAM0
        ld a,(MAXPG)
        sub RAM0-1
        ld b,a
        ld c,0
.c:     ld a,(hl)
        or a
        jr nz,.u
        inc c
.u:     inc hl
        djnz .c
        ld a,c
        ld (NFREE),a
        ret

; alloc_page: devuelve A = pagina. Carry si no hay (ni en la cache)
alloc_page:
        push hl
        push bc
.again: ld hl,PGOWN+RAM0
        ld a,(MAXPG)
        sub RAM0-1
        ld b,a
        ld c,RAM0
.s:     ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc c
        djnz .s
        call cache_shrink       ; devuelve una pagina de la cache, carry si no puede
        jr nc,.again
        pop bc
        pop hl
        scf
        ret
.got:   ld (hl),1
        ld a,(NFREE)
        dec a
        ld (NFREE),a
        ld a,c
        pop bc
        pop hl
        or a
        ret

; free_page: A = pagina. Pasa a la cache si esta quiere crecer
free_page:
        push hl
        push de
        push bc
        ld e,a
        ld d,0
        ld hl,PGOWN
        add hl,de
        ld (hl),0
        ld hl,NFREE
        inc (hl)
        call cache_grow         ; A = pagina; la toma si le falta
        pop bc
        pop de
        pop hl
        ret

; ============================================================================
;  puente (FC00-FFFF): plantilla e instalacion
; ============================================================================
; shim_init_cur: copia la plantilla en la ventana 3 (proceso que corre)
shim_init_cur:
        FAR2 x_shim_cur
        ret

; shim_init_new: A = pagina alta de un proceso nuevo (IX). La deja en la
; ventana 2, copia la plantilla y pone los datos del puente.
shim_init_new:
        call map2
        call proc_index         ; A = indice (para su pila del nucleo)
        FAR2 x_shim_new
        ret

; map2: A = pagina en la ventana 2 del nucleo
map2:   ld (KW2),a
        out (PG2),a
        ret


; ============================================================================
;  interrupciones
; ============================================================================
; numeros: 0 SIO B tx, 1 B ext, 2 B rx, 3 B esp, 4 A tx, 5 A ext, 6 A rx, 7 A esp,
;          8-11 CTC canal 0-3, 12 otras
k_irq_u:
        push ix
        push iy
        call irq_disp
        call rx_wkflush
        ; vuelta al programa: matar o ceder la CPU
        call k_retcheck
        pop iy
        pop ix
        ret
k_irq_k:
        push ix
        push iy
        call irq_disp
        call rx_wkflush
        pop iy
        pop ix
        ret

irq_disp:
        ld a,(SH_ID)
        cp 9
        jp z,tick_isr
        cp 6
        jr z,.arx
        cp 4
        jr z,.atx
        cp 2
        jr z,.brx
        or a
        jr z,.btx
        cp 7
        jr z,.aesp
        cp 3
        jr z,.besp
        ret
.arx:   ld iy,TTY0
        jp tty_rxisr
.brx:   ld iy,TTY1
        jp tty_rxisr
.atx:   ld iy,TTY0
        jp tty_txisr
.btx:   ld iy,TTY1
        jp tty_txisr
.aesp:  ld c,SIOA_C
        jr .esp
.besp:  ld c,SIOB_C
.esp:   ld a,30h                ; error reset (desborde): se pierde el caracter
        out (c),a
        ld iy,TTY0
        ld a,c
        cp SIOA_C
        jp z,tty_rxisr
        ld iy,TTY1
        jp tty_rxisr

; k_retcheck: antes de volver al programa
k_retcheck:
        ld ix,(CURP)
        bit PF_KILL,(ix+P_FLAGS)
        jr z,.nk
        ld a,0FEh
        ld (ix+P_EXIT),a
        jp k_exit_cur
.nk:    ld a,(RESCHED)
        or a
        ret z
        jp yield

; k_sysexit: al volver de una llamada al sistema (no desde una interrupcion):
; tarjetas cambiadas, escritura diferida, errores de disco, y k_retcheck
k_sysexit:
        push hl
        push de
        push af
        call card_check
        call sync_due
        ld a,(IOERR)
        or a
        jr z,.ne
        push af
        xor a
        ld (IOERR),a
        ld hl,s_ioerr
        call cur_puts
        pop af
        ld hl,s_ioerrd          ; "drive A"
        bit 7,a
        jr z,.dl
        and 1                   ; 80h + tarjeta: "SD1"
        add a,'0'
        ld hl,s_ioerrc
.dl:    push af
        call cur_puts
        pop af
        call cur_putc
        ld hl,s_ioerr2
        call cur_puts
.ne:    call k_retcheck
        pop af
        pop de
        pop hl
        ret
cur_puts:
        ld a,(hl)
        or a
        ret z
        push hl
        call cur_putc
        pop hl
        inc hl
        jr cur_puts
cur_putc:
        push af
        call cur_tty
        pop af
        ld c,a
        jp tty_putc
s_ioerr:  db CR,LF,"ZOS: disk error on ",0
s_ioerrc: db "SD",0
s_ioerrd: db "drive ",0
s_ioerr2: db ":",CR,LF,0

; ---------------------------------------------------------------------------
tick_isr:
        ld a,(CLK2X)            ; con 14,7456 MHz se cuenta un tic de cada dos
        or a
        jr z,.t0
        ld hl,TKODD
        inc (hl)
        bit 0,(hl)
        ret nz
.t0:    ld hl,TICKS
        inc (hl)
        jr nz,.t1
        inc hl
        inc (hl)
        jr nz,.t1
        inc hl
        inc (hl)
        jr nz,.t1
        inc hl
        inc (hl)
.t1:    ld a,(INIDLE)
        or a
        jr z,.t2
        ld hl,(IDLET)
        inc hl
        ld (IDLET),hl
        jr .t3
.t2:    ld ix,(CURP)
        inc (ix+P_TICKS)
        jr nz,.t3
        inc (ix+P_TICKS+1)
        jr nz,.t3
        inc (ix+P_TICKS+2)
.t3:    ld hl,SECCNT
        inc (hl)
        ld a,(hl)
        cp TICKHZ
        jr c,.t4
        ld (hl),0
        ld hl,(IDLET)
        ld (IDLELAST),hl
        ld hl,0
        ld (IDLET),hl
        ld hl,UPTIME
        inc (hl)
        jr nz,.t4
        inc hl
        inc (hl)
        jr nz,.t4
        inc hl
        inc (hl)
.t4:    in a,(IN64)          ; tarjetas puestas o sacadas
        and 18h
        ld hl,PRESC             ; el cambio vale si dura CDDEB tics (un
        cp (hl)                 ; contacto que parpadea no saca la tarjeta)
        ld (hl),a
        ld hl,PRESN
        jr z,.t4s
        ld (hl),0
        jr .t4b
.t4s:   ld b,a
        ld a,(hl)
        cp CDDEB
        jr nc,.t4c
        inc (hl)
        jr .t4b
.t4c:   ld a,b
        ld hl,PRESL
        cp (hl)
        jr z,.t4b
        ld b,a
        xor (hl)
        ld (hl),b
        ld hl,CARDCHG
        or (hl)
        ld (hl),a
.t4b:   ld a,(VCKST)            ; ESC sola: al programa pasado un rato
        dec a
        cp 5
        jr nc,.t4d
        ld hl,VCKTMO
        dec (hl)
        jr nz,.t4d
        ld iy,(VCTTY)
        ld c,SIOA_C
        call vc_flush
.t4d:   ld a,(TSLEEP)           ; los que duermen por tiempo: solo al llegar
        or a                    ; el plazo mas cercano (TNEXT, ver sleep_t)
        jr z,.t5
        ld hl,(TICKS)
        ld de,(TNEXT)
        or a
        sbc hl,de
        bit 7,h
        jr nz,.t5
        ld hl,(TICKS)
        ld de,7FFFh             ; los que vuelven a dormir lo ponen de nuevo
        add hl,de
        ld (TNEXT),hl
        ld hl,TICKS
        call wakeup
.t5:    ld hl,QUANT
        dec (hl)
        ret nz
        ld (hl),QUANTUM
        ld a,1
        ld (RESCHED),a
        ret

; ============================================================================
;  procesos y planificador
; ============================================================================
; proc_alloc: IX = entrada libre (en cero, con pid). Carry si no hay
proc_alloc:
        ld ix,PTAB
        ld b,NPROC
        ld de,PSIZE
.l:     ld a,(ix+P_STATE)
        or a
        jr z,.got
        add ix,de
        djnz .l
        scf
        ret
.got:   push ix
        pop hl
        ld d,h
        ld e,l
        inc de
        ld (hl),0
        ld bc,PSIZE-1
        ldir
        ld (ix+P_STATE),ST_SLEEP  ; reservada hasta proc_ready
        ld (ix+P_CHAN),0FFh
        ld (ix+P_CHAN+1),0FFh
        ; pid nuevo, distinto de los que existen
.np:    ld a,(NEXTPID)
        inc a
        cp 0FDh                 ; 1-FC: FD, FE y FF son marcas de wait (con un
                                ; hijo FD, wait FD no lo esperaba y quedaba zombie)
        jr c,$+4
        ld a,1
        ld (NEXTPID),a
        call proc_find
        jr nc,.np
        ld a,(NEXTPID)
        ld (ix+P_PID),a
        ld hl,(TICKS)
        ld (ix+P_START),l
        ld (ix+P_START+1),h
        ld hl,(TICKS+2)
        ld (ix+P_START+2),l
        ld (ix+P_START+3),h
        or a
        ret

; proc_find: A = pid -> IY = entrada (sin carry). Carry si no existe
proc_find:
        ld iy,PTAB
        ld b,NPROC
        ld de,PSIZE
        ld c,a
.l:     ld a,(iy+P_STATE)
        or a
        jr z,.n
        ld a,(iy+P_PID)
        cp c
        ret z
.n:     add iy,de
        djnz .l
        scf
        ret

; proc_index: IX -> A = indice en la tabla
proc_index:
        push hl
        push de
        push ix
        pop hl
        ld de,PTAB
        or a
        sbc hl,de               ; indice * 64
        add hl,hl
        add hl,hl
        ld a,h
        pop de
        pop hl
        ret

; proc_ready: prepara la pila del nucleo de IX para que su primer swtch vaya
; a sh_start, y lo pone en la cola de listos
proc_ready:
        call proc_index
        inc a
        ld h,a
        ld l,0
        ld de,KSTK
        add hl,de               ; tope de su pila
        ; marco de swtch: ret, af,bc,de,hl,ix,iy, af',bc',de',hl'
        ld de,-22
        add hl,de
        ld (ix+P_SP),l
        ld (ix+P_SP+1),h
        push hl
        ld b,20
        xor a
.z:     ld (hl),a
        inc hl
        djnz .z
        ld de,k_childinit
        ld (hl),e
        inc hl
        ld (hl),d
        pop hl
        ld (ix+P_KW2),NOPAGE
        ld (ix+P_STATE),ST_READY
        ret

; ---------------------------------------------------------------------------
; swtch: con DI. Guarda el contexto del proceso que corre y pasa al siguiente
; listo. Si no hay ninguno, espera con HALT.
swtch:  push af
        push bc
        push de
        push hl
        push ix
        push iy
        ex af,af'
        push af
        exx
        push bc
        push de
        push hl
        exx
        ld ix,(CURP)
        ld hl,0
        add hl,sp
        ld (ix+P_SP),l
        ld (ix+P_SP+1),h
        ld a,(KW2)
        ld (ix+P_KW2),a
.pick:  call sched_pick         ; IX = siguiente o carry
        jr nc,.go
        ei
        call sync_due           ; sin nada que hacer: lo pendiente a la SD
        ld a,1
        ld (INIDLE),a
        halt
        di
        xor a
        ld (INIDLE),a
        jr .pick
.go:    ld (CURP),ix
        xor a
        ld (RESCHED),a
        ld a,QUANTUM
        ld (QUANT),a
        ld a,(ix+P_MAP+3)
        out (PG3),a
        ld a,(ix+P_KW2)
        ld (KW2),a
        out (PG2),a
        ld l,(ix+P_SP)
        ld h,(ix+P_SP+1)
        ld sp,hl
        exx
        pop hl
        pop de
        pop bc
        exx
        pop af
        ex af,af'
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        pop af
        ret

; sched_pick: busca un proceso listo a partir del ultimo elegido (turno
; rotativo). IX = proceso; carry si no hay ninguno.
sched_pick:
        ; (con DI: se recorre la tabla sumando PSIZE, sin multiplicar en cada
        ; vuelta; antes eran ~2300 ciclos con 12 procesos y a 115200 la SIO
        ; perdia caracteres)
        ld a,(RRIDX)
        ld c,a
        add a,a
        add a,a                 ; *4 (cabe: 11*4)
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; *64
        ld de,PTAB
        add hl,de
        push hl
        pop ix
        ld de,PSIZE
        ld b,NPROC
.l:     inc c
        add ix,de
        ld a,c
        cp NPROC
        jr c,.ok
        ld c,0
        ld ix,PTAB
.ok:    ld a,(ix+P_STATE)
        cp ST_READY
        jr z,.got
        djnz .l
        scf
        ret
.got:   ld a,c
        ld (RRIDX),a
        or a
        ret

; yield: cede la CPU (sigue listo)
yield:  di
        call swtch
        ei
        ret

; sleep: HL = canal. Llamar con DI; vuelve con DI
sleep:  ld ix,(CURP)
        ld (ix+P_CHAN),l
        ld (ix+P_CHAN+1),h
        ld (ix+P_STATE),ST_SLEEP
        ; lo de la llamada al sistema que esta a medias va en la pila del nucleo
        ; de este proceso: mientras duerme, las llamadas de los otros procesos
        ; usan las mismas variables (antes, una linea de la BDOS 10 o lo que
        ; mandaba el servicio 46 se perdia o caia en otro lugar)
        ld hl,(XMAP)
        push hl
        ld hl,(BPARAM)
        push hl
        ld hl,(TMPW)
        push hl
        ld hl,(MSDMA)
        push hl
        ld hl,(LMX)             ; LMX y LN
        push hl
        ld hl,(RRP)
        push hl
        ld hl,(RRN)
        push hl
        ld hl,(RRDL)
        push hl
        ld hl,(RRC)
        push hl
        ld a,(BFN)
        push af
        call swtch
        pop af
        ld (BFN),a
        pop hl
        ld (RRC),hl
        pop hl
        ld (RRDL),hl
        pop hl
        ld (RRN),hl
        pop hl
        ld (RRP),hl
        pop hl
        ld (LMX),hl
        pop hl
        ld (MSDMA),hl
        pop hl
        ld (TMPW),hl
        pop hl
        ld (BPARAM),hl
        pop hl
        ld (XMAP),hl
        ret

; wakeup: HL = canal. Despierta a todos los que lo esperan (DI o desde una IRQ)
wakeup: push ix
        push de
        push bc
        ld ix,PTAB
        ld b,NPROC
        ld de,PSIZE
.l:     ld a,(ix+P_STATE)
        cp ST_SLEEP
        jr nz,.n
        ld a,(ix+P_CHAN)
        cp l
        jr nz,.n
        ld a,(ix+P_CHAN+1)
        cp h
        jr nz,.n
        ld (ix+P_STATE),ST_READY
.n:     add ix,de
        djnz .l
        pop bc
        pop de
        pop ix
        ret

; ---------------------------------------------------------------------------
; k_exit_cur: termina el proceso que corre (codigo en P_EXIT). No vuelve.
k_exit_cur:
        ei
        ld ix,(CURP)
        bit PF_SBC,(ix+P_FLAGS) ; suelta la SIO B (CONIN:/AUXIN:)
        jr z,.nsb
        FAR2 x_sbrel
.nsb:
        ld a,(ix+P_EXIT)        ; RSX de CP/M 3: guarda los que siguen
        sub 0FEh                ; (si lo mataron, ninguno)
        jr z,.k1
        ld a,0FFh
.k1:    inc a
        FAR2 x_rsxsv
        ld ix,(CURP)
        ld a,(ix+P_EXIT)        ; CP/M 3: codigo de retorno FF00-FFFE = error
        or a
        jr nz,.rc
        ld a,(SCB+11h)          ; (el puente del proceso esta en la ventana 3)
        inc a
        jr nz,.rc
        ld a,(SCB+10h)
        inc a
        jr z,.rc
        ld (ix+P_EXIT),1
.rc:
        ld a,(VCNOF)
        cp (ix+P_PID)
        jr nz,.nb
        ld a,0FFh
        ld (VCNOF),a
.nb:
        call rd_close           ; la salida redirigida, al archivo
        call fs_sync            ; lo escrito queda en la tarjeta
        di
        ld ix,(CURP)
        ; libera sus paginas de RAM, salvo la alta (la usa el nucleo hasta el cambio)
        ld b,3
        push ix
        pop hl
        ld de,P_MAP
        add hl,de
.f:     ld a,(hl)
        cp RAM0
        jr c,.nf
        push hl
        push bc
        call free_page
        pop bc
        pop hl
        ld (hl),NOPAGE
.nf:    inc hl
        djnz .f
        ; su consola vuelve al padre
        ld a,(ix+P_TTY)
        call tty_ptr
        ld a,(iy+TT_FG)
        cp (ix+P_PID)
        jr nz,.nofg
        ld a,(ix+P_PPID)
        ld (iy+TT_FG),a
        push iy
        pop hl
        ld de,TT_FG
        add hl,de
        call wakeup             ; quien esperaba el primer plano
.nofg:  ; los hijos pasan a init
        ld a,(ix+P_PID)
        ld iy,PTAB
        ld b,NPROC
        ld de,PSIZE
.h:     ld c,a
        ld a,(iy+P_STATE)
        or a
        ld a,c
        jr z,.hn
        cp (iy+P_PPID)
        jr nz,.hn
        ld (iy+P_PPID),0
.hn:    add iy,de
        djnz .h
        ld (ix+P_STATE),ST_ZOMBIE
        ; despierta al padre (espera en su propia entrada)
        ld a,(ix+P_PPID)
        call proc_find
        jr c,.np
        push iy
        pop hl
        call wakeup
.np:    call swtch              ; no vuelve
        jr $

; k_wait: E = pid (FF = cualquiera, FE sin esperar, FD sin esperar y con DI). Devuelve L = pid, H = codigo; HL=FFFF si no hay hijos
k_wait: di
.again: ld ix,(CURP)
        ld c,(ix+P_PID)
        ld iy,PTAB
        ld b,NPROC
        ld d,0                  ; hay hijos
.l:     ld a,(iy+P_STATE)
        or a
        jr z,.n
        ld a,(iy+P_PPID)
        cp c
        jr nz,.n
        ld a,(iy+P_PID)
        cp c
        jr z,.n                 ; init es su propio padre
        ld a,e
        cp 0FDh
        jr nc,.any              ; FF, FE o FD: cualquiera
        cp (iy+P_PID)
        jr nz,.n
.any:   inc d
        ld a,(iy+P_STATE)
        cp ST_ZOMBIE
        jr z,.reap
.n:     push de
        ld de,PSIZE
        add iy,de
        pop de
        djnz .l
        ld a,d
        or a
        jr z,.none
        ld a,e
        cp 0FDh
        jr c,.blk
        cp 0FFh
        jr c,.nob               ; FE, FD: sin esperar
.blk:        ld hl,(CURP)            ; duerme en su propia entrada
        push ix
        pop iy
        bit PF_KILL,(iy+P_FLAGS)
        jr nz,.none             ; lo mataron: no espera mas
        FAR2 x_xspend           ; XSUB: un programa de su consola pide una linea
        jr nz,.xsr
        call sleep
        jr .again
.xsr:   ei
        ld hl,0FCFFh
        ret
.none:  ei
        ld hl,0FFFFh
        ret
.nob:   cp 0FDh
        jr z,.nobdi             ; FD: vuelve con DI (init)
        ei
.nobdi: ld hl,0FFFEh
        ret
.reap:  ; libera la pagina alta y la entrada
        ld a,(iy+P_MAP+3)
        call free_page
        ld l,(iy+P_PID)
        ld h,(iy+P_EXIT)
        ld (iy+P_STATE),ST_FREE
        ei
        ret

; k_kill: A = pid. Carry si no existe
k_kill: call proc_find
        ret c
        ld a,(iy+P_PID)
        or a
        scf
        ret z                   ; a init no
        di
        set PF_KILL,(iy+P_FLAGS)
        ld a,(iy+P_STATE)
        cp ST_SLEEP
        jr nz,.r
        ld (iy+P_STATE),ST_READY
.r:     ei
        or a
        ret

; ============================================================================
;  consolas (SIO)
; ============================================================================
tty_init:
        ld iy,TTY0
        ld (iy+TT_DATA),SIOA_D
        ld (iy+TT_CTL),SIOA_C
        ld (iy+TT_RXB),high T0RX
        ld (iy+TT_TXB),high T0TX
        ld (iy+TT_NUM),0
        ld iy,TTY1
        ld (iy+TT_DATA),SIOB_D
        ld (iy+TT_CTL),SIOB_C
        ld (iy+TT_RXB),high T1RX
        ld (iy+TT_TXB),high T1TX
        ld (iy+TT_NUM),1
        call vc_ttyinit
        ld hl,sio_tab_a
        ld c,SIOA_C
        call sio_prog
        ld hl,sio_tab_b
        ld c,SIOB_C
        call sio_prog
        ret
sio_prog:
        ld b,(hl)
        inc hl
        otir
        ret
sio_tab_a:
        db .e-$-1
        db 18h                  ; reset del canal
        db 04h, 0C4h            ; WR4: x64, 1 bit de parada (115200 con 7,3728 MHz)
        db 03h, 0C1h            ; WR3: rx 8 bits
        db 05h, 0EAh            ; WR5: tx 8 bits, DTR, RTS
        db 01h, 18h             ; WR1: int rx (todos); la de tx se prende cuando hace falta (tx_int)
        db 30h                  ; error reset
.e:
sio_tab_b:
        db .e-$-1
        db 18h
        db 04h, 0C4h
        db 03h, 0C1h
        db 05h, 0EAh
        db 02h, 0E0h            ; WR2: vector base E0
        db 01h, 1Ch             ; WR1: int rx, estado en el vector (la de tx: tx_int)
        db 30h
.e:

; tty_ptr: A = consola (0-4) -> IY
; (las cinco estructuras van seguidas, de a 16 bytes)
tty_ptr:
        ld iy,TTY0
        or a
        ret z
        cp 5
        ret nc
        push af
        push de
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        add iy,de
        pop de
        pop af
        ret
        ASSERT TTY1 = TTY0+16 && TTY2 = TTY0+32 && TTY4 = TTY0+64

; tty_rxisr: IY = consola
tty_rxisr:
        ld c,(iy+TT_CTL)
.more:  xor a
        out (c),a
        in a,(c)
        rrca
        ret nc
        dec c
        dec c
        in a,(c)                ; dato
        inc c
        inc c
        ld e,a
        ld a,(iy+TT_VC)
        or a
        jr z,.p
        ; SIO A: lo comun va directo a la consola que se ve; ESC, Ctrl-\,
        ; Ctrl-C o un patron a medias, por vc_key. (Al pegar texto a 115200
        ; esta vuelta corre una vez por caracter: tiene que tardar menos de
        ; 640 ciclos o la FIFO de la SIO se desborda)
        ld a,(VCKST)
        or a
        jr nz,.vk
        ld a,e
        cp 1Bh
        jr z,.vk
        cp 1Ch
        jr z,.vk
        cp 3
        jr z,.vk
        push iy
        ld iy,(VCTTY)
        call rx_put
        pop iy
        jr .more
.vk:    push iy
        call vc_key             ; SIO A: teclas de las consolas virtuales
        pop iy
        jr .more
.p:     call rx_put
        jr .more

; rx_put: IY = consola, E = caracter, C = puerto de control del SIO.
; Conserva C, E e IY
rx_put: ld a,e
        cp 13h
        jr z,.xo
        cp 11h
        jr z,.xo
        cp 3
        jp nz,.nc
        ; Ctrl-C: mata al de primer plano (si no esta en modo crudo, o a la tercera)
        inc (iy+TT_CTC)
        ld a,(iy+TT_FG)
        push iy
        push bc
        push de
        call proc_find          ; IY = proceso
        push iy
        pop ix
        pop de
        pop bc
        pop iy
        jp c,.put
        ld a,(ix+P_PID)         ; a init no (primer plano mientras no hay shell)
        or a
        jp z,.put
        bit PF_ROM,(ix+P_FLAGS) ; a los shells no
        jp nz,.put
        bit PF_BIN,(ix+P_FLAGS) ; ni en E/S binaria
        jp nz,.put
        bit 3,(ix+P_CMODE)      ; ni si lo apago con la BDOS 109
        jp nz,.put
        bit PF_RAW,(ix+P_FLAGS)
        jr z,.kill
        ld a,(iy+TT_CTC)
        cp 3
        jp c,.put
.kill:  ld (iy+TT_CTC),0
        set PF_KILL,(ix+P_FLAGS)
        push iy                 ; y la salida sigue, si estaba parada
        ld iy,TTY0
        ld a,c
        cp SIOA_C
        jr z,.kp
        ld iy,TTY1
.kp:    bit 2,(iy+TT_FLG)
        call nz,tty_resume
        pop iy
        ld a,(ix+P_STATE)
        cp ST_SLEEP
        ret nz
        ld (ix+P_STATE),ST_READY
        ret
.xo:    ; ^S / ^Q: para y sigue la salida (como CP/M), salvo que el programa
        ; los lea: E/S binaria, BDOS 109 bit 1, o un programa en crudo
        push iy
        push bc
        push de
        ld a,(iy+TT_FG)
        call proc_find
        push iy
        pop ix
        pop de
        pop bc
        pop iy
        jr c,.xs
        bit PF_BIN,(ix+P_FLAGS)
        jr nz,.nc
        bit 1,(ix+P_CMODE)
        jr nz,.nc
        bit PF_ROM,(ix+P_FLAGS)
        jr nz,.xs
        bit PF_RAW,(ix+P_FLAGS)
        jr nz,.nc
.xs:    push iy
        ld iy,TTY0              ; el puerto: SIO A o B
        ld a,c
        cp SIOA_C
        jr z,.xp
        ld iy,TTY1
.xp:    ld a,e
        cp 13h
        jr nz,.xq
        set 2,(iy+TT_FLG)       ; ^S: para
        pop iy
        ret
.xq:    bit 2,(iy+TT_FLG)       ; ^Q: sigue (si estaba parada)
        call nz,tty_resume
        pop iy
        ret
.nc:    ld (iy+TT_CTC),0
.put:   ; al anillo
        ld a,(iy+TT_RXH)
        ld l,a
        inc a
        cp (iy+TT_RXT)
        ret z                   ; lleno: se pierde
        ld (iy+TT_RXH),a
        ld h,(iy+TT_RXB)
        ld (hl),e
        ; control de flujo: baja RTS con 192 en el anillo
        sub (iy+TT_RXT)
        cp 192
        jr c,.wk
        bit 0,(iy+TT_FLG)
        jr nz,.wk
        set 0,(iy+TT_FLG)
        ld a,5
        out (c),a
        ld a,0E8h
        out (c),a
.wk:    ; despertar a los que esperan la consola: al final de la interrupcion,
        ; una sola vez (wakeup recorre la tabla de procesos; por cada caracter
        ; era mas lento que lo que tarda en llegar el siguiente a 115200)
        ld a,(RXWK)
        or a
        jr z,.wk1
        push iy
        pop hl
        ld a,(RXWKP)
        cp l
        jr nz,.wkx
        ld a,(RXWKP+1)
        cp h
        ret z                   ; ya esta pendiente para esta consola
.wkx:   push bc
        push de
        ld hl,(RXWKP)           ; otra consola: la anterior ya
        call wakeup
        pop de
        pop bc
.wk1:   ld (RXWKP),iy
        ld a,1
        ld (RXWK),a
        ret

; rx_wkflush: lo pendiente de rx_put (al final de cada interrupcion)
rx_wkflush:
        ld a,(RXWK)
        or a
        ret z
        xor a
        ld (RXWK),a
        ld hl,(RXWKP)
        jp wakeup

; ---------------------------------------------------------------------------
;  salida por la SIO. Con el anillo vacio la salida es directa y SIN la
;  interrupcion de tx: el caracter va al puerto si el transmisor esta libre
;  (RR0 bit 2). Solo cuando hay que esperar (el transmisor ocupado, o ^S) va
;  al anillo, y entonces se prende la interrupcion de tx hasta que el anillo
;  se vacia. Antes cada caracter costaba una interrupcion (unos 650 ciclos,
;  casi lo mismo que tarda en salir a 115200).
;  TT_ACT = 1: interrupcion de tx prendida, el anillo se esta vaciando.

; tty_txisr: el transmisor quedo vacio (interrupcion)
tty_txisr:
        ld c,(iy+TT_CTL)
        in a,(c)                ; RR0: bit 2 = buffer de tx vacio
        bit 2,a
        jr nz,tx_next
        ld a,28h                ; (lleno: la proxima vez)
        out (c),a
        ret
; tx_next: IY, C = control, transmisor vacio: el siguiente del anillo, o se
; apaga la interrupcion si no hay mas (o si esta parada con ^S)
tx_next:
        bit 2,(iy+TT_FLG)
        jr nz,.off
        ld a,(iy+TT_TXT)
        cp (iy+TT_TXH)
        jr z,.off
        ld l,a
        inc a
        ld (iy+TT_TXT),a
        ld h,(iy+TT_TXB)
        ld a,(hl)
        dec c
        dec c
        out (c),a
        ; despierta a quien espera, con la mitad libre
        ld a,(iy+TT_TXH)
        sub (iy+TT_TXT)
        cp 128
        ret nc
        jr .wk
.off:   xor a
        call tx_int
        ld a,28h                ; reset de la interrupcion de tx
        out (c),a
        ld (iy+TT_ACT),0
        bit 2,(iy+TT_FLG)       ; parada: no se despierta a nadie
        ret nz
.wk:    bit 1,(iy+TT_FLG)
        ret z
        res 1,(iy+TT_FLG)
        push iy
        pop hl
        inc hl
        inc hl                  ; canal: consola+2
        jp wakeup

; tx_int: IY = consola fisica, A = 0 apaga, 2 prende la interrupcion de tx
; (WR1: 18h en la A, 1Ch en la B, que lleva el estado en el vector). Con DI.
; Deja C = control
tx_int: ld c,(iy+TT_CTL)
        ld b,a
        ld a,1
        out (c),a
        ld a,c
        cp SIOA_C
        ld a,18h
        jr z,.a
        ld a,1Ch
.a:     or b
        out (c),a
        ret

; tx_kick: IY = consola fisica, con DI, hay algo en el anillo: prende la
; interrupcion y, si el transmisor ya esta vacio, manda el primero (si se
; vacio justo despues de prenderla, la interrupcion pendiente se borra al
; escribir el dato)
tx_kick:
        ld (iy+TT_ACT),1
        ld a,2
        call tx_int
        in a,(c)
        bit 2,a
        ret z                   ; lleno: la interrupcion llega cuando se vacie
        jr tx_next

; tty_resume: IY = puerto (TTY0/TTY1), parado con ^S: sigue (con DI)
tty_resume:
        res 2,(iy+TT_FLG)
        ld a,(iy+TT_ACT)
        or a
        ret nz
        ld a,(iy+TT_TXT)
        cp (iy+TT_TXH)
        ret z
        push bc
        push de
        push hl
        call tx_kick
        pop hl
        pop de
        pop bc
        ret

; tty_putc_phys: IY = consola fisica, C = caracter (en modo nucleo, con EI)
tty_putc_phys:
        di
        bit 2,(iy+TT_FLG)       ; parada: al anillo
        jr nz,.q
        ld a,(iy+TT_ACT)
        or a
        jr nz,.q
        ld a,c                  ; directa, si el transmisor esta libre
        ld c,(iy+TT_CTL)
        push af
        in a,(c)
        bit 2,a
        jr z,.full
        pop af
        dec c
        dec c
        out (c),a
        ei
        ret
.full:  pop af                  ; ocupado: al anillo, con la interrupcion
        ld c,a
.q:     ld a,(iy+TT_TXH)
        inc a
        cp (iy+TT_TXT)
        jr nz,.room
        ld ix,(CURP)
        bit PF_KILL,(ix+P_FLAGS)
        jr z,.wq
        ei                      ; lo mataron: se descarta
        ret
.wq:    set 1,(iy+TT_FLG)
        push bc
        push iy
        pop hl
        inc hl
        inc hl
        push iy
        call sleep
        pop iy
        pop bc
        jr .q
.room:  ld l,(iy+TT_TXH)
        ld (iy+TT_TXH),a
        ld h,(iy+TT_TXB)
        ld (hl),c
        ld a,(iy+TT_ACT)        ; sin la interrupcion prendida (y sin ^S): se prende
        or a
        jr nz,.x
        bit 2,(iy+TT_FLG)
        jr nz,.x
        push bc
        call tx_kick
        pop bc
.x:     ei
        ret

; tty_avail: IY = consola -> Z si no hay nada
tty_avail:
        ld a,(iy+TT_RXH)
        cp (iy+TT_RXT)
        ret

; tty_getc: IY = consola -> A (espera). Solo el de primer plano lee.
; Carry si al proceso lo mataron mientras esperaba.
tty_getc:
        di
.w:     ld ix,(CURP)
        bit PF_KILL,(ix+P_FLAGS)
        jr nz,.killed
        ld a,(iy+TT_FG)
        cp (ix+P_PID)
        jr z,.fg
        push iy
        pop hl
        ld de,TT_FG
        add hl,de
        push iy
        call sleep
        pop iy
        jr .w
.fg:    ld a,(iy+TT_NUM)        ; la SIO B: si alguien la toma por CONIN: o
        dec a                   ; AUXIN:, su shell espera
        jr nz,.fg1
        ld a,(SBCLAIM)
        or a
        jr nz,.slp
.fg1:   ld a,(iy+TT_FLG)        ; el shell espera la orden y otro proceso
        and 30h                 ; escribio: una tecla 0, para que vuelva a
        cp 30h                  ; mostrar el indicador
        jr nz,.fg2
        res 4,(iy+TT_FLG)
        ei
        xor a
        ret
.fg2:   call tty_avail
        jr nz,.got
.slp:
        push iy
        pop hl
        push iy
        call sleep
        pop iy
        jr .w
.got:   ld l,(iy+TT_RXT)
        ld h,(iy+TT_RXB)
        ld a,(hl)
        inc l
        ld (iy+TT_RXT),l
        ld e,a
        ; vuelve a subir RTS con menos de 64
        bit 0,(iy+TT_FLG)
        jr z,.r
        ld a,(iy+TT_RXH)
        sub l
        cp 64
        jr nc,.r
        res 0,(iy+TT_FLG)
        ld c,(iy+TT_CTL)
        ld a,5
        out (c),a
        ld a,0EAh
        out (c),a
.r:     ei
        ld a,e
        or a
        ret
.killed:
        ei
        scf
        ret

; consola del proceso que corre -> IY
cur_tty:
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        jp tty_ptr

; ---------------------------------------------------------------------------
; salida del nucleo a la consola 0 (arranque)
kputc:  push iy
        push bc
        push hl
        push de
        push ix
        ld c,a
        ld iy,TTY0
        call tty_putc
        pop ix
        pop de
        pop hl
        pop bc
        pop iy
        ret
kputs:  ld a,(hl)
        or a
        ret z
        call kputc
        inc hl
        jr kputs
kcrlf:  ld a,CR
        call kputc
        ld a,LF
        jr kputc
; kdec: HL en decimal
kdec:   ld bc,-10000
        call .d
        ld bc,-1000
        call .d
        ld bc,-100
        call .d
        ld bc,-10
        call .d
        ld a,l
        add a,'0'
        jr kputc
.d:     ld a,'0'-1
.d1:    inc a
        add hl,bc
        jr c,.d1
        sbc hl,bc
        cp '0'
        jr nz,.pr
        ld a,(kdecz)
        or a
        ret z
        ld a,'0'
.pr:    push af
        ld a,1
        ld (kdecz),a
        pop af
        jr kputc
kdecz:  equ TMPW2
kdec0:  xor a
        ld (kdecz),a
        jr kdec

; ============================================================================
;  CTC: tic de 120 Hz en el canal 1
; ============================================================================
ctc_init:
        ld a,0F0h               ; vector base F0 (canal 0)
        out (CTC0),a
        ld a,3                  ; canal 0: reloj de la SIO para 9600 (por si un puente lo usa)
        call ctc0_set
        ld a,03h                ; canales 2 y 3 detenidos
        out (CTC2),a
        out (CTC3),a
        ld a,0B7h               ; int, temporizador, /256, constante a continuacion
        out (CTC1),a
        ld a,240                ; 7372800/256/240 = 120 Hz
        out (CTC1),a
        ret

; ============================================================================
;  informes del arranque
; ============================================================================
mem_report:
        ld a,(MAXPG)
        sub RAM0-1
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; *16 KB
        call kdec0
        ld hl,s_kbram
        call kputs
        ld a,(MAXPG)
        cp 40h
        ld hl,s_xram
        call nc,kputs
        jp kcrlf

s_banner:
        db CR,LF,"ZOS ",VERSTR," (",VERDATE,") - Z80 multitasking OS (OLIVEROS 2026)",CR,LF,0
s_zload: db "Loading A:ZOS.SYS",CR,LF,0
s_zbad: db "A:ZOS.SYS is not valid: using the flash",CR,LF,0
s_fromsys:
        db "(running from RAM: ZOS.SYS)",CR,LF,0
s_kbram:
        db " KB RAM",0
s_xram: db " (expansion)",0

        include "rtc.asm"
        include "fs.asm"
        include "bdos.asm"
        include "redir.asm"
        include "ext0.asm"
        include "vc0.asm"
        include "vcs.asm"

; stubs de lo que esta en la segunda pagina
n_ramdisk:  FAR2 x_ramdisk
            ret
n_setbaud:  FAR2 x_setbaud
            ret
n_nvread:   FAR2 x_nvread
            ret
n_reboot:   FAR2 x_reboot
            ret
n_format:   FAR2 x_format
            ret
; EAh conlf: L = 1 si lo ultimo que salio por la consola del que llama fue LF
n_conlf:    call cur_tty
            ld l,(iy+TT_NL)
            ld h,0
            ret
; EBh chain: si un programa de esta consola llamo a la BDOS 47, copia su orden
; (128 bytes, terminada en 0) a DE y devuelve L = 1; si no, L = 0
; ECh rsxq: L = 1 si hay RSX guardados en la consola del que llama (el shell
; entonces lee la orden con $CCP3, para que los RSX vean al "CCP")
n_rsxq:     ld ix,(CURP)
            ld a,(ix+P_TTY)
            add a,a
            add a,a
            ld e,a
            ld d,0
            ld hl,RXTAB
            add hl,de
            ld a,(hl)
            ld hl,0
            or a
            ret z
            inc l
            ret
; $CCP3: el programa que hace de CCP de CP/M 3 cuando hay RSX (GET, PUT...):
; marca "el CCP esta corriendo" en el SCB, lee la orden con la BDOS 10 (por la
; cadena de RSX) y se la deja al shell con la BDOS 47
ccp3_img:
        ld hl,SCB+18h
        set 5,(hl)
        ld a,7Eh
        ld (0080h),a
        ld de,0080h
        ld c,10
        call 5
        ld e,0Ah                ; la linea siguiente, como el CCP
        ld c,2
        call 5
        ld a,(0081h)
        ld l,a
        ld h,0
        ld de,0082h
        add hl,de
        ld (hl),0
        ld c,26
        call 5
        ld c,47
        call 5
        rst 0
ccp3_len equ $-ccp3_img
s_ccp3: db "$CCP3   "
n_chain:    ld ix,(CURP)
            ld a,(ix+P_TTY)
            inc a
            ld hl,CHTTY
            cp (hl)
            ld hl,0
            ret nz
            xor a
            ld (CHTTY),a
            ld hl,CHBUF
            ld bc,128
            call copy_out
            ld hl,1
            ret
bd_home:    FAR2 x_bd_home
            ret
bd_seldsk:  ld a,c
            and 0Fh
            ld (BD_DSK),a
            call bd_dpb
            FAR2 x_bd_seldsk
            ret
bd_read:    call bd_dpb
            FAR2 x_bd_read
            ret
bd_write:   call bd_dpb
            FAR2 x_bd_write
            ret
; bd_dpb: el DPB de la unidad de la BIOS a DPBCOPY (en el puente). Desde la
; pagina 0: los DPB de la SD y de la flash estan en el codigo de esta pagina,
; y la segunda no los ve (SELDSK daba un DPB en cero y SPT 0 para READ)
; Conserva BC: SELDSK lleva la unidad en C y WRITE el tipo de escritura (antes
; el LDIR los dejaba en 0 y la BIOS de disco iba siempre a A:)
bd_dpb:     push bc
            ld a,(BD_DSK)
            call fs_select
            jr c,.r
            ld hl,(FDPB)
            ld de,DPBCOPY
            ld bc,15
            ldir
.r:         pop bc
            ret

; ---------------------------------------------------------------------------
;  el trampolin (se copia a KD al arrancar)
tramp_img:
        DISP TRAMP
far2:   ld (FA),a
        ld a,(KCPG2)
        jr farc
far0:   ld (FA),a
        ld a,(KCPG)
farc:   ld (FNP),a
        ld (FH),hl
        pop hl                  ; -> dw destino
        ld a,(hl)
        ld (FT),a
        inc hl
        ld a,(hl)
        ld (FT+1),a
        inc hl
        push hl                 ; vuelta, despues del dw
        ld a,(CURW0)
        ld h,a
        push hl                 ; pagina del que llama
        ld a,(FNP)
        ld (CURW0),a
        out (PG0),a
        ld hl,farret
        push hl
        ld hl,(FT)
        push hl
        ld hl,(FH)
        ld a,(FA)
        ret                     ; al destino
farret: ld (FA),a               ; (sin tocar las banderas)
        ex (sp),hl
        ld a,h
        ld (CURW0),a
        out (PG0),a
        pop hl
        ld a,(FA)
        ret

; kcopy: A = pagina para la ventana 0, HL -> DE, BC bytes (> 0). Vive en KD
; porque cambia la ventana 0 (la del codigo del nucleo). Con CURW0 puesto,
; una interrupcion en medio la vuelve a dejar (isr_c). La usa copy_x para
; copiar entre el nucleo (ventana 1 o 2) y el programa sin tocar la ventana 2
kcopy:  ld (CURW0),a
        out (PG0),a
        ld a,c
        and 15
        jr z,.blk
.one:   ldi
        ld a,c
        and 15
        jr nz,.one
.blk:   ld a,b
        or c
        jr z,.fin
.b16:   ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        jp pe,.b16
.fin:   ld a,(KCPG)
        ld (CURW0),a
        out (PG0),a
        ret
        ENT
tramp_len equ $-tramp_img
        ASSERT TRAMP+tramp_len <= SDRD

kend:
        ASSERT kend <= 4000h
        DISPLAY "codigo del nucleo: ", /D, kend, " bytes"
        SAVEBIN "build/kernel.bin", 0, 4000h

; ============================================================================
;  segunda pagina de codigo (flash 2): se ensambla para 0000h
; ============================================================================
        org 4000h
        DISP 0
p2beg:
        db "ZOS2"
        include "ext.asm"
        include "cpm3.asm"
        include "rsx.asm"
        include "vc.asm"
        include "shimx.asm"
        include "xsub.asm"
        include "conmode.asm"
        include "readbuf.asm"
        include "errmode.asm"
        include "devin.asm"
        include "passwd.asm"
        include "bios3.asm"
        include "sdinit.asm"
        include "parse.asm"
shim_img:                       ; la plantilla del puente: 1024 bytes, aqui
        ENT
        include "shim.asm"
shim_len equ $-4000h-shim_img
        ASSERT shim_len == 1024
p2end   equ shim_img+shim_len
        ASSERT p2end <= 4000h
        DISPLAY "segunda pagina: ", /D, p2end, " bytes"
        SAVEBIN "build/kernel2.bin", 4000h, 4000h
