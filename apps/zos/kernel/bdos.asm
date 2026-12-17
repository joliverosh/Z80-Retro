; ============================================================================
;  ZOS - llamadas al sistema: la BDOS de CP/M 2.2 y las propias (80h en adelante)
; ============================================================================
_v2 = _v
        VAR BFN, 1
        VAR BPARAM, 2
        VAR UADDR, 2
        VAR KADDR, 2
        VAR CLEN, 2
        VAR CDIR, 1
        VAR TAILP, 2
        VAR SPDRV, 1
        VAR SAVDMA, 2
        VAR SAVUSR, 1
        VAR LOADA, 2
        VAR TSLEEP, 1
        VAR TNEXT, 2            ; el plazo mas cercano de los que duermen por tiempo
        VAR LMX, 1
        VAR LN, 1               ; (LMX y LN seguidas: sleep las guarda juntas)
        VAR NAMEP, 2
        VAR DEFEXT, 1
        VAR SPDR0, 1
        VAR LOADN, 2
        VAR MSFN, 2
        VAR MSN, 1
        VAR MSI, 1
        VAR MSDMA, 2
        VAR FCBH, 1
        VAR ERRX, 1             ; error de CP/M 3 de la llamada (2 disco R/O, 3 archivo R/O, 4 unidad)
        ASSERT _v <= 5C00h        ; 5C00-5EFF: anillos de las consolas virtuales

; ---------------------------------------------------------------------------
; k_bdos: C = funcion, DE = parametro. Devuelve HL (el puente pone A = L, B = H)
k_bdos: ld (BPARAM),de
        ld a,c
        ld (BFN),a
        ld hl,(CURP)
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        call .disp
        jp k_sysexit
.disp:  ld a,(BFN)
        cp 41
        jr c,.std
        ld de,(BPARAM)
        cp 44
        jp z,b_setmsc
        cp 50
        jp z,b_bios3
        cp 99
        jp z,b_trunc
        cp 100
        jp z,b_slabel
        cp 102
        jp z,b_rstamp
        cp 103
        jp z,b_wxfcb
        cp 45
        jr c,.n3
        cp 113
        jr nc,.n3
        FAR2 x_cpm3
        ret
.n3:        cp 141
        jp z,b_delay
        cp 143
        jp z,b_exit
        cp 152
        jp z,b_parse
        cp 153
        jp z,b_getcon
        cp 155
        jp z,b_gettod
        sub 0D0h                ; las propias de ZOS: D0h en adelante (MP/M usa 80h-A4h)
        jr c,.bad
        cp NNAT
        jr nc,.bad
        ld hl,nat_tab
        jr .go
.std:   ld hl,bdos_tab
.go:    add a,a
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,(BPARAM)
        jp (hl)
.bad:   ld hl,0FFFFh
        ret

bdos_tab:
        dw b_exit0, b_conin, b_conout, b_reader, b_punch, b_list, b_rawio, b_getio
        dw b_setio, b_print, b_readbuf, b_const, b_version, b_reset, b_seldsk, b_open
        dw b_close, b_sfirst, b_snext, b_delete, b_read, b_write, b_make, b_rename
        dw b_loginv, b_curdsk, b_setdma, b_alloc, b_wprot, b_rov, b_attrib, b_dpb
        dw b_user, b_rdrand, b_wrrand, b_size, b_setrand, b_rstdrv, b_none, b_none
        dw b_wrrand

nat_tab:
        dw n_spawn, n_wait, n_kill, n_pinfo, n_sysinfo, n_setfg, n_sync, n_gettime
        dw n_settime, n_mount, n_drvinfo, n_dfree, n_sleep, n_yield, n_getpid, n_cstat
        dw n_redir, n_unredir, n_stdio, n_ramdisk, n_rawread, n_rawwrite, n_setbaud, n_nvread
        dw n_reboot, n_format, n_conlf, n_chain, n_rsxq, n_xsub, n_xline, n_lstec, n_promptw
        dw n_sread
NNAT    equ ($-nat_tab)/2

b_none: ld hl,0
        ret

; EDh xsub, EEh xline: ver xsub.asm
n_xsub: FAR2 x_xsub
        ret
n_xline:
        FAR2 x_xline
        ret
; F0h promptw: E = 1, el shell va a leer la orden con el indicador en la
; pantalla (si otro proceso escribe en la consola, primero pasa de linea y
; la BDOS 6 del shell da una tecla 0); E = 2, solo pregunta; E = 0, ya no.
; L <> 0 si alguien habia escrito desde la vez anterior
n_promptw:
        push de
        call cur_tty
        pop de
        di
        ld a,(iy+TT_FLG)
        and 10h
        ld l,a
        res 4,(iy+TT_FLG)
        ld a,e
        cp 2                    ; 2: solo preguntar (el shell espera que el
        jr z,.x                 ; otro termine)
        res 5,(iy+TT_FLG)
        res 6,(iy+TT_FLG)
        or a
        jr z,.x
        set 5,(iy+TT_FLG)       ; 1: el indicador esta en la pantalla
        set 6,(iy+TT_FLG)
.x:     ei
        ld h,0
        ret
; EFh lstec: E = FF cambia el eco a la impresora de la consola (^P), otro
; valor solo pregunta -> L = 1 si esta prendido
n_lstec:
        push de
        call cur_tty
        pop de
        inc e
        jr nz,.q
        di
        ld a,(iy+TT_FLG)
        xor 8
        ld (iy+TT_FLG),a
        ei
.q:     ld a,(iy+TT_FLG)
        and 8
        rrca
        rrca
        rrca
        ld l,a
        ld h,0
        ret

; BDOS 50 (CP/M 3): llamada directa a la BIOS. DE = {funcion, A, BC, DE, HL}
; La consola, la impresora y el auxiliar; los discos de CP/M 3 no (error)
b_bios3:
        ld hl,RECBUF
        ld bc,8
        call copy_in
        ld a,(RECBUF)
        ld bc,(RECBUF+2)
        cp 2
        jp c,b_exit             ; 0 BOOT, 1 WBOOT
        jp z,.const
        cp 3
        jp z,.conin
        cp 4
        jp z,.conout
        cp 5
        jp z,.list
        cp 6
        jr z,.ao                ; AUXOUT: a los de AOVEC
        cp 7
        jp z,.aux
        cp 15
        jr z,.ff                ; LISTST
        cp 17
        jr z,.ff                ; CONOST
        cp 18
        jr z,.hi                ; AUXIST
        cp 19
        jr z,.ff                ; AUXOST
        cp 16
        jr z,.trn               ; SECTRAN
        cp 20                   ; DEVTBL: la tabla de dispositivos (DEVICE)
        jr z,.dvt
        cp 21                   ; 21-32: como por la tabla (bios3.asm)
        jr nc,.hi
        cp 8                    ; la BIOS de disco, como por la tabla de FF00
        jr c,.zero              ; (INITDIR, SET y DIR de CP/M 3 la usan asi)
        cp 15
        jr c,.disk
.zero:  ld hl,0
        ret
.hi:    ld de,(RECBUF+4)
        ld hl,(RECBUF+6)
        FAR2 x_bioshi
        ret
.dvt:   ld hl,sh_devtbl
        ret
.ao:    ld e,c
        jp b_punch
.disk:  sub 8
        jr z,.home
        dec a
        jr z,.sel
        dec a
        jr z,.trk
        dec a
        jr z,.sec
        dec a
        jr z,.dma
        dec a
        jr z,.rd
        call bd_write           ; 14
        jr .ra
.rd:    call bd_read
.ra:    ld l,a
        ld h,0
        ret
.home:  call bd_home
        jr .zero
.sel:   jp bd_seldsk            ; C = unidad -> HL = DPH (en el puente)
.trk:   ld (BD_TRK),bc
        jr .zero
.sec:   ld (BD_SEC),bc
        jr .zero
.dma:   ld (BD_DMA),bc
        jr .zero
.one:   ld hl,1
        ret
.ff:    ld hl,0FFh
        ret
.trn:   ld h,b
        ld l,c
        ret
.const: call mark_raw          ; ^C como tecla (ver b_conin)
        call c_avail
        jr z,.zero
        jr .ff
.conin: call mark_raw
        call c_in
        jp ret_a
.conout:
        ld a,c
        call c_rawout
        jr .zero
.list:  call lst_out
        jr .zero
.aux:   FAR2 x_auxin
        jp ret_a
ret_a:  ld l,a
        ld h,0
        ret

; ---------------------------------------------------------------------------
;  copias entre el nucleo y la memoria del programa (mapa en XMAP)
; copy_out: HL = origen (nucleo), DE = destino (programa), BC = bytes.
; Lo que caeria en el puente (FC06 en adelante) o daria la vuelta por FFFF no
; se escribe: un DMA o un FCB ahi destruirian los vectores de interrupcion y
; la entrada de la BDOS del proceso (lo encontro FUZZ /B). FC00-FC05 es el
; numero de serie, como en CP/M: hay programas que dejan ahi el final de un
; FCB (CC1 de BDS C 1.44 pone el de CC2.COM en FBE5-FC05).
copy_out:
        push hl
        ld hl,TPATOP+5
        or a
        sbc hl,de               ; carry: DE >= FC00
        jr c,.none
        inc hl                  ; HL = lo que cabe antes del puente
        or a
        sbc hl,bc
        jr nc,.ok               ; cabe entero
        add hl,bc
        ld b,h
        ld c,l                  ; solo lo que cabe
.ok:    pop hl
        xor a
        jr copy_x
.none:  pop hl
        ret
; copy_outk: igual, sin el limite (para las copias del nucleo en el puente: funciones 27 y 31)
copy_outk:
        xor a
        jr copy_x
; copy_in: DE = origen (programa), HL = destino (nucleo), BC = bytes
copy_in:
        ld a,1
copy_x: ld (CDIR),a
        ld a,h                  ; del lado del nucleo, en la ventana 1 o 2: la
        cp 40h                  ; pagina del programa va a la ventana 0, con
        jr nc,cpxf              ; kcopy (en KD); la ventana 2 no se toca
        ld (UADDR),de
        ld (KADDR),hl
        ld (CLEN),bc
.l:     ld hl,(CLEN)
        ld a,h
        or l
        ret z
        ld de,(UADDR)
        call umap               ; HL = direccion en la ventana 2, BC = lo que queda en la pagina
        push hl
        ld hl,(CLEN)
        or a
        sbc hl,bc
        jr nc,.rm               ; CLEN >= lo que queda: trozo = BC
        ld bc,(CLEN)
.rm:    ld hl,(CLEN)
        or a
        sbc hl,bc
        ld (CLEN),hl
        ld hl,(UADDR)
        add hl,bc
        ld (UADDR),hl
        pop de
        ld hl,(KADDR)
        ld a,(CDIR)
        or a
        jr nz,.in
        call fldir
        ld (KADDR),hl
        jr .l
.in:    ex de,hl
        call fldir
        ld (KADDR),de
        jr .l

; cpxf: lo de cpx0 cuando el lado del programa no cruza de pagina (lo comun:
; un registro, un FCB), sin pasar por las variables (1.0.4)
cpxf:   ld a,b
        or c
        ret z
        push hl
        ld a,d
        and 3Fh
        ld h,a
        ld l,e
        add hl,bc               ; donde termina, dentro de la pagina
        jr c,.split
        ld a,h
        cp 40h
        jr c,.one
        jr nz,.split
        ld a,l
        or a
        jr nz,.split
.one:   ld a,d                  ; la pagina del programa
        rlca
        rlca
        and 3
        ld hl,(XMAP)
        add a,l
        ld l,a
        jr nc,$+3
        inc h
        ld a,(hl)
        res 7,d                 ; DE = en la ventana 0
        res 6,d
        pop hl
        push af
        ld a,(CDIR)
        or a
        jr z,.out
        ex de,hl                ; del programa al nucleo
.out:   pop af
        call kcopy
        xor a                   ; (como cpx0 al terminar)
        ld h,a
        ld l,a
        ret
.split: pop hl
        ld (UADDR),de
        ld (KADDR),hl
        ld (CLEN),bc
        jr cpx0

; cpx0: copy_x por la ventana 0 (desde la 1.0.2). El lado del nucleo puede
; estar en la ventana 2 (una ranura de la cache): los registros van directo
; de la cache al programa, sin pasar por RECBUF
cpx0:   ld hl,(CLEN)
        ld a,h
        or l
        ret z
        ld de,(UADDR)
        ld a,d                  ; A = pagina de DE, DE = desplazamiento,
        rlca                    ; BC = lo que queda en la pagina
        rlca
        and 3
        ld hl,(XMAP)
        add a,l
        ld l,a
        jr nc,$+3
        inc h
        ld a,d
        and 3Fh
        ld d,a
        xor a
        sub e
        ld c,a
        ld a,40h
        sbc a,d
        ld b,a
        push hl                 ; (el mapa)
        ld hl,(CLEN)
        or a
        sbc hl,bc
        jr nc,.rm               ; CLEN >= lo que queda: trozo = BC
        ld bc,(CLEN)
        ld hl,0
.rm:    ld (CLEN),hl
        ld hl,(UADDR)
        add hl,bc
        ld (UADDR),hl
        pop hl
        ld a,(hl)               ; la pagina
        push af
        ld hl,(KADDR)
        push hl
        add hl,bc
        ld (KADDR),hl
        pop hl
        ld a,(CDIR)
        or a
        jr z,.out
        ex de,hl                ; del programa al nucleo
.out:   pop af
        call kcopy
        jr cpx0

; fldir: como LDIR (HL -> DE, BC bytes, BC > 0), con LDI de a 16: unos 16,5
; ciclos por byte en vez de 21. Las copias entre el programa y el nucleo (cada
; registro y cada FCB) eran lo que mas tiempo llevaba de la BDOS.
fldir:  ld a,c
        and 15
        jr z,.blk
.one:   ldi
        ld a,c
        and 15
        jr nz,.one
.blk:   ld a,b
        or c
        ret z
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
        ret
; ldi128: copia 128 bytes (HL -> DE)
ldi128: ld bc,128
        jr fldir.b16

; umap: DE = direccion del programa -> pagina en la ventana 2,
; HL = 8000h + desplazamiento, BC = 4000h - desplazamiento
umap:   ld a,d
        rlca
        rlca
        and 3
        ld hl,(XMAP)
        add a,l
        ld l,a
        jr nc,$+3
        inc h
        ld a,(hl)
        call map2
        ld a,d
        and 3Fh
        ld h,a
        ld l,e
        xor a
        sub l
        ld c,a
        ld a,40h
        sbc a,h
        ld b,a
        set 7,h
        ret

; ustore: A -> DE (direccion del programa). Nada en el puente (FC00 en adelante)
ustore: push hl
        push bc
        push af
        ld a,d
        cp high TPATOP
        jr nc,.x
        call umap               ; (cambia A y BC)
        pop af
        push af
        ld (hl),a
.x:     pop af
        pop bc
        pop hl
        ret

; ufetch: DE = direccion del programa -> A
ufetch: push hl
        push bc
        call umap
        ld a,(hl)
        pop bc
        pop hl
        ret

; ============================================================================
;  consola
; ============================================================================
; BDOS 0: con RSX de CP/M 3, como alli: por el arranque en caliente de la BIOS
; (JP 0000), que GET, PUT y SAVE cambian para enterarse de que termina el
; programa; bb_wboot vuelve aca con sh_inwb en 1
b_exit0:
        ld a,(sh_rsx)           ; (el puente del proceso, en la ventana 3)
        or a
        jr z,b_exit
        ld a,(sh_inwb)
        or a
        jr nz,b_exit
        ld de,(SH_USP)          ; vuelve a 0000 en vez de a quien llamo
        xor a
        call ustore
        inc de
        call ustore
        ld hl,0
        ret
b_exit: ld ix,(CURP)
        ld (ix+P_EXIT),0
        jp k_exit_cur

; c_in: espera una tecla de la consola del proceso -> A. Si lo matan, termina.
c_in:   ld ix,(CURP)
        bit 1,(ix+P_RDF)
        jp nz,rd_getc           ; entrada desde un archivo
; c_inkb: siempre del teclado (BDOS 6 y el estado de la consola)
c_inkb: ld ix,(CURP)
        bit PF_DEVI,(ix+P_FLAGS)
        jr z,c_inkb0
        FAR2 x_conin            ; DEVICE CONIN: de otros dispositivos
        ret
c_inkb0:
        call cur_tty
        call tty_getc
        ret nc
        ld ix,(CURP)
        ld (ix+P_EXIT),0FEh
        jp k_exit_cur

; c_out: A = caracter, con tabuladores y columna
c_out:  ld ix,(CURP)
        bit 0,(ix+P_RDF)
        jp nz,rd_putc           ; salida a un archivo
        push af
        call cur_tty
        bit 3,(iy+TT_FLG)       ; ^P: tambien a la impresora
        jr z,.np
        pop af
        push af
        push bc
        push de
        push hl
        push iy
        ld c,a
        ld b,8
        FAR2 x_devo
        pop iy
        pop hl
        pop de
        pop bc
.np:    pop af
        bit PF_DEV,(ix+P_FLAGS)
        jp nz,c_outv            ; DEVICE CONOUT: a otros dispositivos
        jr c_outy
c_outc: push af
        call cur_tty
        pop af
c_outy: cp 9
        jr z,.tab
        ld c,a
        cp ' '
        jr c,.ctl
        inc (iy+TT_COL)
        jp tty_putc
.ctl:   cp CR
        jr nz,.nc
        ld (iy+TT_COL),0
        jp tty_putc
.nc:    cp BS
        jp nz,tty_putc
        ld a,(iy+TT_COL)
        or a
        jr z,$+5
        dec (iy+TT_COL)
        jp tty_putc
.tab:   push ix                 ; BDOS 109 bit 2: sin expandir
        ld ix,(CURP)
        bit 2,(ix+P_CMODE)
        pop ix
        ld c,9
        jp nz,tty_putc
        ld c,' '
        push iy
        call tty_putc
        pop iy
        inc (iy+TT_COL)
        ld a,(iy+TT_COL)
        and 7
        jr nz,.tab
        ret

; ---------------------------------------------------------------------------
; c_run: el camino rapido de la consola (1.0.4), para un tramo de caracteres
; imprimibles (20h-7Eh) seguidos. Entra con HL = el texto en la ventana 2 (la
; pagina del programa, que es KW2), BC = lo que queda de esa pagina, DE =
; cuantos como mucho y A = delimitador (BDOS 9; con DE contado, uno que no
; sea imprimible). Saca los que puede y devuelve HL, BC y DE adelantados; el
; primero que no saco (control, delimitador, fin de linea de la pantalla,
; ^S, el anillo de tx ocupado...) queda para c_out. Si no se puede usar
; (salida a un archivo, ^P, DEVICE, otro programa en primer plano, una
; secuencia ESC a medias, redibujando), no saca ninguno.
; Por caracter: la pantalla virtual (VCPG en la ventana 2 con OUT directo,
; sin tocar KW2) y la SIO esperando en RR0 sin interrupcion (lo mismo que
; tardaria la interrupcion): unos 400 ciclos en vez de unos 1400.
; Usa y respeta los registros alternos (los del programa)
c_run:  ld (CRDL),a
        ld ix,(CURP)
        bit 0,(ix+P_RDF)        ; a un archivo
        ret nz
        bit PF_DEV,(ix+P_FLAGS)
        ret nz
        push hl
        call cur_tty            ; IY = la consola del proceso
        pop hl
        ld a,(iy+TT_FLG)
        and 28h                 ; ^P (bit 3) o el aviso de primer plano (bit 5)
        ret nz
        xor a
        ld (CRSC),a             ; sin pantalla
        ld a,2
        ld (CRPH),a             ; 2: al puerto de IY
        ld a,(iy+TT_VC)
        or a
        jr z,.go
        ld a,(VCPG)
        or a
        jr z,.go
        ; consola virtual: ESC a medias o redibujando -> c_out
        ld a,(VCBUSY)
        or a
        ret nz
        ld a,(iy+TT_VC)
        dec a
        ld (CRVC),a             ; el numero de la consola
        add a,a
        add a,a
        add a,a
        add a,a
        ld ixl,a
        ld ixh,0A0h
        ld a,(VCPG)
        out (PG2),a
        ld a,(ix+VS_EST)
        ld (CRSC),a
        ld a,(KW2)
        out (PG2),a
        ld a,(CRSC)
        or a
        ret nz
        ld a,(CRVC)
        push hl
        ld hl,VCVIS
        cp (hl)
        pop hl
        ld a,1
        jr z,.vis
        xor a
.vis:   ld (CRPH),a             ; 1: a TTY0 (se ve); 0: no sale
        push ix
        ld ix,(CURP)
        bit PF_BIN,(ix+P_FLAGS)
        pop ix
        jr nz,.go
        ld a,(VCPG)
        ld (CRSC),a
.go:    exx                     ; los alternos del programa
        push bc
        push de
        push hl
        exx
        push bc                 ; lo que queda de la pagina -> BC'
        push de                 ; los que quedan -> DE'
        exx
        pop de
        pop bc
        ld a,(KW2)
        ld l,a                  ; L' = la pagina del texto
        exx
        ld a,(CRSC)
        ld e,a                  ; E = VCPG o 0
        ld a,(CRPH)
        ld b,a                  ; B = 0, 1 (TTY0) o 2 (IY)
        ld a,(CRDL)
        ld d,a                  ; D = delimitador
        ; ---- por caracter
.lp:    ld a,(hl)
        cp d
        jp z,.fin
        cp 20h
        jp c,.fin
        cp 7Fh
        jp nc,.fin
        ld c,a
        ; la pantalla
        ld a,e
        or a
        jr z,.ns
        out (PG2),a
        ld a,(ix+VS_COL)
        cp 80
        jr nc,.full             ; fin de linea: c_out
        push hl
        add a,(ix+VS_LPL)
        ld l,a
        ld a,(ix+VS_LPH)
        adc a,0
        ld h,a
        ld (hl),c
        inc (ix+VS_COL)
        pop hl
        exx
        ld a,l
        exx
        out (PG2),a
.ns:    inc (iy+TT_COL)
        ld (iy+TT_NL),0
        ; la SIO
        ld a,b
        or a
        jr z,.nx
        push iy
        dec a
        jr nz,.self
        ld iy,TTY0
.self:  ld a,(iy+TT_ACT)        ; el anillo se esta vaciando: en orden, por el
        or a                    ; camino de siempre
        jr nz,.ring
        push bc
        ld b,c
        ld c,(iy+TT_CTL)
.sp:    bit 2,(iy+TT_FLG)       ; ^S
        jr nz,.ring0
        in a,(c)                ; RR0 bit 2: el transmisor libre
        bit 2,a
        jr z,.sp
        dec c
        dec c
        out (c),b
        pop bc
        pop iy
.nx:    inc hl                  ; el siguiente
        exx
        dec bc
        dec de
        ld a,b
        or c
        jr z,.fx
        ld a,d
        or e
        exx
        jr nz,.lp
        jr .fin
.fx:    exx
        jr .fin
.full:  exx                     ; la pagina del programa de nuevo
        ld a,l
        exx
        out (PG2),a
        jr .fin
.ring0: pop bc                  ; (^S o el anillo: se manda por tty_putc_phys,
.ring:                          ; que espera o lo encola, y se termina el tramo)
        push bc
        push de
        push hl
        call tty_putc_phys
        pop hl
        pop de
        pop bc
        pop iy
        inc hl
        exx
        dec bc
        dec de
        exx
.fin:   exx                     ; BC y DE de vuelta, y los alternos del programa
        push bc
        push de
        exx
        pop de
        pop bc
        exx
        pop hl
        pop de
        pop bc
        exx
        ret

; c_obk: TMPW = la direccion en el programa, MSDMA = cuantos (> 0). Los
; imprimibles seguidos van por c_run (de a tramos, 1.0.4); los demas de a
; uno, con c_rawout si A = 0 (servicio 46 de ZIOS) o con c_out si A = 1
; (BDOS 111). Si duerme (el anillo lleno), las llamadas de otros procesos
; usan TMPW y MSDMA: sleep los guarda. Devuelve A = 0
c_obk:  push af
.r:     ld de,(TMPW)
        call umap               ; HL = en la ventana 2, BC = lo que queda de la pagina
        ld de,(MSDMA)
        xor a                   ; (sin delimitador: 0 no es imprimible)
        call c_run
        ld hl,(MSDMA)
        ld (MSDMA),de
        or a
        sbc hl,de               ; cuantos saco
        ld de,(TMPW)
        add hl,de
        ld (TMPW),hl
        ld hl,(MSDMA)
        ld a,h
        or l
        jr z,.x
        ld de,(TMPW)
        call ufetch
        inc de
        ld (TMPW),de
        ld c,a
        pop af
        push af
        or a
        ld a,c
        jr nz,.ck
        call c_rawout
        jr .nx
.ck:    call c_out
.nx:    ld hl,(MSDMA)
        dec hl
        ld (MSDMA),hl
        ld a,h
        or l
        jr nz,.r
.x:     pop af
        xor a
        ret

; c_outv: A = caracter a los dispositivos de COVEC (x_devout)
c_outv: push bc
        ld c,a
        ld b,2
        FAR2 x_devo
        pop bc
        ret

; mark_raw: el programa que lee teclas o mira si hay una (BDOS 1, 6 y 11, la
; BIOS CONST y CONIN) pasa a crudo: como en CP/M, ^C le llega como una tecla
; mas y solo tres ^C seguidos lo terminan (rx_put). Antes la BDOS 1 y CONST
; no lo marcaban y un ^C mataba a KECHO, al WD de HiSoft, a los instaladores
; de dBASE y de Perfect Writer, a Perfect Writer... Deja IX = CURP.
mark_raw:
        ld ix,(CURP)
        set PF_RAW,(ix+P_FLAGS)
        ret

b_conin:
        call mark_raw
        call c_in
        ld ix,(CURP)
        bit 1,(ix+P_RDF)
        jp nz,ret_a             ; sin eco si la entrada es un archivo
        push af
        cp ' '
        jr nc,.e
        cp CR
        jr z,.e
        cp LF
        jr z,.e
        cp 9
        jr z,.e
        cp BS
        jr nz,.ne
.e:     call c_out
.ne:    pop af
        jp ret_a

b_conout:
        ld a,e
        call c_out
        ld hl,0
        ret

b_reader:
        FAR2 x_auxin            ; de los de AIVEC (la SIO B)
        jp ret_a
b_punch:                        ; a los de AOVEC (la SIO B)
        ld c,e
        ld b,6
        jr lst_v

; la impresora: la consola 1 (SIO B)
b_list: ld c,e
lst_out:
        ld b,8                  ; a los de LOVEC (la SIO B)
lst_v:  FAR2 x_devo
        ld hl,0
        ret

b_rawio:
        ld ix,(CURP)
        set PF_RAW,(ix+P_FLAGS)
        ld a,e
        cp 0FFh
        jr z,.in
        cp 0FEh
        jr z,.st
        cp 0FDh
        jr z,.wait
        ld a,e
        call c_rawout
        ld hl,0
        ret
.wait:  call c_inkb
        jp ret_a
.in:    call c_avail
        jr z,.none
        call c_inkb
        jp ret_a
.none:  call yield              ; nada: cede el resto de su turno
        xor a
        jp ret_a
.st:    call c_avail
        ld a,0
        jp z,ret_a
        dec a
        jp ret_a

; c_avail: NZ si hay una tecla para el proceso (solo el de primer plano)
c_avail:
        ld ix,(CURP)
        bit PF_DEVI,(ix+P_FLAGS)
        jr z,c_avail0
        FAR2 x_conavl
        ret
c_avail0:
        call cur_tty
        ld ix,(CURP)
        ld a,(iy+TT_FG)
        cp (ix+P_PID)
        jp z,tty_avail          ; Z si no hay
        xor a
        ret

; c_rawout: A = caracter, sin tabuladores (a la consola o al archivo)
c_rawout:
        ld ix,(CURP)
        bit 0,(ix+P_RDF)
        jp nz,rd_putc
        bit PF_DEV,(ix+P_FLAGS)
        jp nz,c_outv
        ld c,a
        call cur_tty
        jp tty_putc

b_getio:                        ; BDOS 7 de CP/M 3: AUXIST, FF si hay algo
        FAR2 x_auxist           ; en AUXIN: (la SIO B, que el programa toma)
        ret
b_setio:                        ; BDOS 8 de CP/M 3: AUXOST, siempre listo
        ld a,0FFh
        jp ret_a

b_print:
        ; de a una pagina: la del texto queda en la ventana 2 mientras se
        ; escribe (antes, umap por cada caracter); si c_out la cambio (la
        ; pantalla virtual, la salida a un archivo), se vuelve a poner
        ld a,(SCB+37h)          ; el delimitador (BDOS 110)
.pg:    push af
        push de
        call umap               ; HL = en la ventana 2, BC = lo que queda de la pagina
        pop de
        pop af
.l:     push af                 ; un tramo por el camino rapido (c_run)
        push de                 ; la direccion en el programa
        push bc
        ld de,0FFFFh
        call c_run
        ex de,hl                ; DE = el puntero
        pop hl
        or a
        sbc hl,bc               ; HL = cuantos saco
        ex de,hl
        ex (sp),hl
        add hl,de
        ex de,hl                ; DE = la direccion, adelantada
        pop hl
        pop af
        push af
        ld a,b
        or c
        jr z,.np                ; se acabo la pagina
        pop af
        cp (hl)
        jr z,.e
        push af                 ; el delimitador
        push bc
        push de
        push hl
        ld a,(KW2)
        push af                 ; la pagina del texto
        ld a,(hl)
        call c_out
        pop af
        ld hl,KW2
        cp (hl)
        call nz,map2
        pop hl
        pop de
        pop bc
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr z,.np
        pop af
        jr .l
.np:    pop af                  ; se acabo la pagina
        jr .pg
.e:     ld hl,0
        ret

b_const:
        ld ix,(CURP)
        bit 0,(ix+P_CMODE)      ; BDOS 109 bit 0: solo si hay un ^C
        jr z,.n0
        FAR2 x_ccstat
        jp ret_a
.n0:    set PF_RAW,(ix+P_FLAGS) ; ^C como tecla: el que mira si hay una la lee (ver b_conin)
        call c_avail
        jr z,.n
        ld a,0FFh
        jp ret_a
.n:     call yield
        xor a
        jp ret_a

; b_readbuf: DE = bufer (max, cuenta, caracteres). En la segunda pagina, con
; la edicion de CP/M 3 (readbuf.asm)
b_readbuf:
        FAR2 x_readbuf
        ld hl,0
        ret

b_version:
        ld hl,0031h             ; CP/M 3 (las llamadas 45-112 estan en cpm3.asm)
        ret

; ============================================================================
;  disco
; ============================================================================
b_reset:
        call cache_sync
        call unlog_all
        ld hl,DRVT+DT_FLG       ; y la BDOS 28 deja de valer (como en CP/M), salvo
        ld de,8                 ; el solo lectura fijo (H:). Antes quedaba para
        ld b,16                 ; siempre y para todos los procesos (lo vio FUZZ
.ro:    bit 2,(hl)              ; en la placa: FSTORM ya no podia escribir)
        jr nz,.ron
        res 1,(hl)
.ron:   add hl,de
        djnz .ro
        ld ix,(CURP)
        ld (ix+P_DRV),0
        ld (ix+P_DMA),80h
        ld (ix+P_DMA+1),0
        ld hl,0
        ret

unlog_all:
        ld hl,DRVT+DT_FLG
        ld de,8
        ld b,16
.l:     res 0,(hl)
        add hl,de
        djnz .l
        ld hl,ALVOWN
        ld b,NALV
.a:     ld (hl),0FFh
        inc hl
        djnz .a
        ret

b_rstdrv:                       ; DE = mapa de unidades a olvidar
        call cache_sync
        ld b,16
        ld c,0
.l:     srl d
        rr e
        jr nc,.n
        ld a,c
        push bc
        push de
        call unlog_drv          ; (deja IY en la unidad)
        bit 2,(iy+DT_FLG)
        jr nz,.fx
        res 1,(iy+DT_FLG)       ; la BDOS 28 deja de valer
.fx:    pop de
        pop bc
.n:     inc c
        djnz .l
        ld hl,0
        ret

; unlog_drv: A = unidad
unlog_drv:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,DRVT
        add hl,de
        push hl
        pop iy
        bit 0,(iy+DT_FLG)
        ret z
        res 0,(iy+DT_FLG)
        ld a,(iy+DT_ALV)
        ld (iy+DT_ALV),0FFh
        cp NALV
        ret nc
        ld e,a
        ld d,0
        ld hl,ALVOWN
        add hl,de
        ld (hl),0FFh
        ret

b_seldsk:
        ld a,e
        and 0Fh
        ld ix,(CURP)            ; queda puesta aunque no ande: si no, un
        ld (ix+P_DRV),a         ; programa que no mira el FF (PIP) seguia
        call fs_select          ; escribiendo con la unidad 0 en la de antes
        ld a,0FFh
        jp c,ret_a
        xor a
        jp ret_a

b_curdsk:
        ld ix,(CURP)
        ld a,(ix+P_DRV)
        jp ret_a

b_setdma:
        ld ix,(CURP)
        ld (ix+P_DMA),e
        ld (ix+P_DMA+1),d
        ld hl,0
        ret

b_loginv:
        ld hl,0
        ld de,DRVT+DT_FLG+15*8
        ld b,16
.l:     add hl,hl
        ld a,(de)
        and 1
        or l
        ld l,a
        ld a,e
        sub 8
        ld e,a
        jr nc,$+3
        dec d
        djnz .l
        ret

b_rov:  ld hl,0
        ld de,DRVT+DT_FLG+15*8
        ld b,16
.l:     add hl,hl
        ld a,(de)
        rrca
        and 1
        or l
        ld l,a
        ld a,e
        sub 8
        ld e,a
        jr nc,$+3
        dec d
        djnz .l
        ret

b_wprot:
        ld ix,(CURP)
        ld a,(ix+P_DRV)
        call fs_select
        ld hl,0FFFFh
        ret c
        ld iy,(FDT)
        set 1,(iy+DT_FLG)
        ld hl,0
        ret

b_alloc:
        ld ix,(CURP)
        ld a,(ix+P_DRV)
        call fs_select
        ld hl,0FFFFh
        ret c
        ld hl,(FALV)
        ld de,ALVCOPY
        ld bc,256
        call copy_outk
        ld hl,ALVCOPY
        ret

b_dpb:  ld ix,(CURP)
        ld a,(ix+P_DRV)
        call fs_select
        ld hl,0FFFFh
        ret c
        ld hl,(FDPB)
        ld de,DPBCOPY
        ld bc,15
        call copy_outk
        ld hl,DPBCOPY
        ret

b_user: ld ix,(CURP)
        ld a,e
        cp 0FFh
        jr z,.g
        and 0Fh
        ld (ix+P_USER),a
        ld hl,0
        ret
.g:     ld a,(ix+P_USER)
        jp ret_a

; --- operaciones con FCB: copian el FCB, llaman y lo devuelven
; fcbop: HL = rutina, B = bytes a devolver (33 o 36). Devuelve A en HL
fcbop:  push bc
        push hl
        ld de,(BPARAM)
        ld hl,KFCB
        ld bc,36
        call copy_in
        pop hl
        xor a
        ld (FCBH),a
        ld (ERRX),a
        call .jp
        pop bc
        push af
        ld c,b
        ld b,0
        ld hl,KFCB
        ld de,(BPARAM)
        call copy_out
        pop af
        ld l,a
        ld a,(ERRX)             ; error de CP/M 3: H = su codigo, y el modo de
        or a                    ; error dice si se muestra o se termina
        jr z,.ne
        ld (FCBH),a
        push hl
        FAR2 x_bdoserr
        pop hl
.ne:    ld a,(FCBH)
        ld h,a
        ret
.jp:    jp (hl)

b_slabel:                       ; 100 (CP/M 3): poner la etiqueta
        ld hl,f_slabel
        ld b,33
        jp fcbop
f_slabel:
        ld a,(KFCB)             ; SET la llama con la entrada del directorio
        push af                 ; (20h: la unidad actual, como en CP/M 3)
        cp 20h
        jr nz,.u
        xor a
        ld (KFCB),a
.u:     call .do
        ld b,a
        pop af
        ld (KFCB),a
        ld a,b
        ret
.do:    call fcb_sel
        ld a,0FFh
        ret c
        call ro_check
        ld a,0FFh
        ret c
        FAR2 x_slabel
        ret
b_rstamp:                       ; 102 (CP/M 3): fechas del archivo
        ld hl,f_rstamp
        ld b,33
        jp fcbop
f_rstamp:
        call fcb_sel
        ld a,0FFh
        ret c
        FAR2 x_rstamp
        ret
b_trunc:                        ; 99 (CP/M 3)
        ld hl,f_trunc
        ld b,36
        jp fcbop
f_trunc: call fcb_sel            ; (el DPB de la SD y de la flash esta en esta
        ld a,0FFh               ; pagina: la segunda no lo ve, asi que va una copia)
        ret c
        ld hl,(FDPB)
        ld de,TRDPB
        ld bc,15
        ldir
        FAR2 x_ftrunc
        ret
b_open: ld hl,f_openp
        ld b,33
        jp fcbop
f_openp:                        ; abrir, y la clave del archivo (CP/M 3)
        call f_open
        cp 0FFh
        ret z
        FAR2 x_pwopen
        ret
b_wxfcb:                        ; 103 (CP/M 3): la clave del archivo
        ld hl,f_wxfcb
        ld b,33
        jp fcbop
f_wxfcb:
        call fcb_sel
        ld a,0FFh
        ret c
        call ro_check
        ld a,0FFh
        ret c
        FAR2 x_wxfcb
        ret
b_close:
        ld hl,f_close
        ld b,33
        jp fcbop
b_make: ld hl,f_make
        ld b,33
        jp fcbop
b_delete:
        ld hl,f_delete
        ld b,33
        jp fcbop
b_rename:
        ld hl,f_rename
        ld b,33
        jp fcbop
b_attrib:
        ld hl,f_attrib
        ld b,33
        jp fcbop
b_read: ld hl,f_rdmulti
        ld b,33
        jp fcbop
b_write:
        ld hl,f_wrmulti
        ld b,33
        jp fcbop

; BDOS 44: E = registros por lectura o escritura secuencial (1-16)
b_setmsc:
        ld a,e
        dec a
        cp 128                  ; 1-128, como en CP/M 3 (MP/M II: 1-16)
        ld a,0FFh
        jp nc,ret_a
        ld ix,(CURP)
        ld (ix+P_MSC),e
        xor a
        jp ret_a

; BDOS 153 (MP/M): numero de consola
b_getcon:
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        jp ret_a

; BDOS 155 (MP/M): DE = {fecha (dias desde 1978), hora, minutos, segundos BCD}
b_gettod:
        FAR2 x_gettod
        ret

; pw_delim: A = caracter -> Z si termina una clave (fin, blanco, separador)
pw_delim:
        or a
        ret z
        cp ' '+1
        jr c,.y
        cp ','
        ret z
        cp '['
        ret z
        cp ']'
        ret z
        cp '='
        ret z
        cp CR
        ret
.y:     cp a
        ret

b_parse:                        ; BDOS 152: en la segunda pagina (parse.asm)
        FAR2 x_parse
        ret

; BDOS 141 (MP/M): DE = tics de 60 Hz
b_delay:
        ex de,hl
        add hl,hl               ; ZOS: 120 Hz
        ex de,hl
        jp nc,n_sleep
        ld de,0FFFFh            ; (mas de 9 minutos: lo maximo)
        jp n_sleep

; f_rdmulti / f_wrmulti: P_MSC registros seguidos, el DMA avanza 128 cada vez.
; Si falla a la mitad, en FCBH (las dos mitades de H) van los que se hicieron
f_rdmulti:
        ld hl,f_readseq_adv
        jr f_multi
f_wrmulti:
        ld hl,f_writeseq_adv
f_multi:
        ld (MSFN),hl
        ld ix,(CURP)
        ld a,(ix+P_MSC)
        or a
        jr nz,$+3
        inc a
        ld (MSN),a
        xor a
        ld (MSI),a
        ld l,(ix+P_DMA)
        ld h,(ix+P_DMA+1)
        ld (MSDMA),hl
.l:     ld hl,(MSFN)
        call .jp
        or a
        jr nz,.e
        ld hl,MSI
        inc (hl)
        ld a,(MSN)
        cp (hl)
        jr z,.e                 ; (A = MSN: se corrige abajo)
        ld ix,(CURP)
        ld l,(ix+P_DMA)
        ld h,(ix+P_DMA+1)
        ld de,128
        add hl,de
        ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        jr .l
.e:     ld b,a
        ld a,(MSN)
        ld hl,MSI
        cp (hl)
        jr nz,.err
        ld b,0                  ; todos bien
.err:   ld a,(MSN)              ; los que se hicieron, en H. Si se pidieron mas de
        cp 17                   ; 16 es un programa de CP/M 3 (MP/M no deja): H = n
        ld a,(MSI)              ; tal cual (el PIP de CP/M 3 pide 128 y usa todo H).
        ld c,a                  ; Con 16 o menos, en las dos mitades (MP/M II los da
        jr nc,.big              ; en la alta; SLR Z80ASM toma la baja con AND 0Fh)
        rlca
        rlca
        rlca
        rlca
        or c
.big:   ld (FCBH),a
        ld ix,(CURP)
        ld hl,(MSDMA)
        ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        ld a,b
        or a
        ret nz
        ld (FCBH),a
        ret
.jp:    jp (hl)
b_rdrand:
        ld hl,.r
        ld b,36
        jp fcbop
.r:     xor a
        call f_random
        or a
        ret nz
        ld a,(KFCB+15)
        ld b,a
        ld a,(KFCB+32)
        cp b
        ld a,1
        ret nc                  ; registro sin escribir
        jp f_rd
b_wrrand:
        ld hl,.w
        ld b,36
        jp fcbop
.w:     ld a,1
        call f_random
        or a
        ret nz
        ld hl,0
        ld (FRESH),hl
        xor a
        ld (SEQW),a
        call fcb_sel
        ld a,0FFh
        ret c
        call ro_check
        ld a,0FFh
        ret c
        jp f_wr

b_setrand:
        ld hl,.s
        ld b,36
        jp fcbop
.s:     ld a,(KFCB+12)
        and 1Fh
        ld h,a
        ld a,(KFCB+32)
        ld l,a
        srl h                   ; carry = bit 0 de ex
        ld a,0
        rra
        or l
        ld l,a
        ; H = ex >> 1; s2 << 4 en H
        ld a,(KFCB+14)
        and 0Fh
        rlca
        rlca
        rlca
        rlca
        or h
        ld h,a
        ld (KFCB+33),hl
        ld a,(KFCB+14)
        and 30h
        rrca
        rrca
        rrca
        rrca
        ld (KFCB+35),a
        xor a
        ret

; b_size: tamano en registros de 128 en r0-r2
b_size: ld hl,f_size
        ld b,36
        jp fcbop
; f_size: tamano de KFCB en registros, en KFCB+33..35
f_size: call fcb_sel
        ld a,0FFh
        ret c
        call pat_from_kfcb
        ld a,'?'
        ld (PAT+12),a
        xor a
        ld (PATMODE),a
        ld (KFCB+33),a
        ld (KFCB+34),a
        ld (KFCB+35),a
        ld hl,0
.l:     call dsearch
        jr c,.end
        push hl
        pop ix
        call .rec               ; C:D:E = registros de esta entrada
        ; compara con KFCB+33..35 y guarda el mayor
        ld a,(KFCB+35)
        cp c
        jr c,.big
        jr nz,.nx
        ld a,(KFCB+34)
        cp d
        jr c,.big
        jr nz,.nx
        ld a,(KFCB+33)
        cp e
        jr nc,.nx
.big:   ld a,e
        ld (KFCB+33),a
        ld a,d
        ld (KFCB+34),a
        ld a,c
        ld (KFCB+35),a
.nx:    ld hl,(SIDX)
        inc hl
        jr .l
.end:   xor a
        ret
; .rec: IX = entrada -> C:D:E = (s2*32+ex)*128 + rc
.rec:   ld a,(ix+14)
        and 3Fh
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; s2*32
        ld a,(ix+12)
        and 1Fh
        add a,l
        ld l,a                  ; + ex (no desborda: s2*32 tiene los 5 bits bajos en 0)
        ; *128: C:D:E = HL << 7
        xor a
        srl h
        rr l
        rra                     ; A = bit perdido << 7
        ld e,a
        ld d,l
        ld c,h
        ld a,(ix+15)
        add a,e
        ld e,a
        ret nc
        inc d
        ret nz
        inc c
        ret

; b_sfirst / b_snext
b_sfirst:
        ld de,(BPARAM)
        ld hl,KFCB
        ld bc,16
        call copy_in
        ; s2 = 0 salvo con extension '?', como la BDOS 17 de CP/M 2.2
        ; (clrmodnum): HI-TECH C busca con basura en s2 al expandir *.C
        ld a,(KFCB+12)
        cp '?'
        jr z,.sf
        xor a
        ld (KFCB+14),a
.sf:
        call fcb_sel
        ld a,0FFh
        jp c,ret_a
        call pat_from_kfcb
        ; guarda la busqueda en el proceso
        ld ix,(CURP)
        ld a,(FDRV)
        ld (ix+P_SRCHD),a
        ld a,(PATMODE)
        ld (ix+P_IOERR),a
        push ix
        pop hl
        ld de,P_SRCHP
        add hl,de
        ex de,hl
        ld hl,PAT
        ld bc,15
        ldir
        ld hl,0
        jr s_go
b_snext:
        ld ix,(CURP)
        ld a,(ix+P_SRCHD)
        call fs_select
        ld a,0FFh
        jp c,ret_a
        ld ix,(CURP)
        ld a,(ix+P_IOERR)
        ld (PATMODE),a
        push ix
        pop hl
        ld de,P_SRCHP
        add hl,de
        ld de,PAT
        ld bc,15
        ldir
        ld l,(ix+P_SRCH)
        ld h,(ix+P_SRCH+1)
s_go:   call dsearch
        ld a,0FFh
        jp c,ret_a
        ld ix,(CURP)
        ld de,(SIDX)
        inc de
        ld (ix+P_SRCH),e
        ld (ix+P_SRCH+1),d
        ; el registro de 128 que la contiene, al DMA
        ld a,(SIDX)
        and 3
        rrca
        rrca
        rrca
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ld de,RECBUF
        ld bc,128
        ldir
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,RECBUF
        ld bc,128
        call copy_out
        ld a,(SIDX)
        and 3
        jp ret_a

; ============================================================================
;  BIOS (desde la tabla de FF00)
; ============================================================================
k_bios: push af                 ; A = funcion
        push hl                 ; (HL: dato de MOVE)
        ld hl,(CURP)
        push de
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        pop de
        pop hl
        pop af
        cp 2
        jp c,.boot
        jp z,.const
        cp 3
        jp z,.conin
        cp 4
        jp z,.conout
        cp 5
        jp z,.list
        cp 7
        jp z,.rdr
        cp 15
        jp z,.lstst
        cp 8
        jp z,.home
        cp 9
        jp z,.sel
        cp 13
        jp z,.rd
        cp 14
        jp z,.wr
        cp 6
        jr z,.pun
        cp 10
        jr z,.trk
        cp 11
        jr z,.sec
        cp 12
        jr z,.dma
        cp 16
        jr z,.trn
        cp 17                   ; 17-32: las de CP/M 3 (segunda pagina)
        jr c,.ff
        FAR2 x_bioshi
        jp k_sysexit
.pun:   ld e,c
        call b_punch
        jr .ret0
.trk:   ld (BD_TRK),bc
        jr .ret0
.sec:   ld (BD_SEC),bc
        jr .ret0
.dma:   ld (BD_DMA),bc
        jr .ret0
.trn:   ld h,b
        ld l,c
        jp k_sysexit
.ff:    ld a,0FFh
        jr .ret
.boot:  ld ix,(CURP)
        ld (ix+P_EXIT),0
        jp k_exit_cur
.const: call mark_raw          ; ^C como tecla (ver b_conin)
        call c_avail
        ld a,0
        jr z,.ret
        dec a
        jr .ret
.conin: call mark_raw
        call c_in
        jr .ret
.conout:
        ld a,c
        call c_rawout
        jr .ret0
.list:  call lst_out
        jr .ret0
.rdr:   FAR2 x_auxin
        jr .ret
.home:  call bd_home
        jr .ret
.rd:    call bd_read
        jr .ret
.wr:    call bd_write
        jr .ret
.sel:   call bd_seldsk
        jp k_sysexit
.lstst: ld a,0FFh
        jr .ret
.ret0:  xor a
.ret:   ld l,a
        ld h,0
        jp k_sysexit

; ============================================================================
;  llamadas propias
; ============================================================================
; 80h spawn: DE = {banderas, linea de ordenes terminada en 0}
;   bandera bit0: segundo plano. Devuelve L = pid, o L = FF y H = error
;   (1 sin procesos, 2 sin memoria, 3 no se encontro, 4 muy grande)
n_spawn:
        ld hl,XBUF
        ld bc,255
        call copy_in
        xor a
        ld (XBUF+255),a
        ; a mayusculas
        ld hl,XBUF+1
.up:    ld a,(hl)
        or a
        jr z,.upx
        cp 'a'
        jr c,.un
        cp 'z'+1
        jr nc,.un
        sub 20h
        ld (hl),a
.un:    inc hl
        jr .up
.upx:   inc hl
        ld (NAMEP),hl           ; despues de la orden: los nombres de la redireccion
        ld hl,XBUF+1
        call skipsp
        ld de,KFCB
        call parse_fcb          ; HL queda despues del nombre
        ld (TAILP),hl
        ; extension por omision: COM (y si no esta, PRL)
        xor a
        ld (DEFEXT),a
        ld a,(KFCB+9)
        cp ' '
        jr nz,.ext
        ld a,1
        ld (DEFEXT),a
        ld hl,s_com
        ld de,KFCB+9
        ld bc,3
        ldir
.ext:   ld a,(KFCB+1)
        cp ' '
        ld h,3
        jp z,.err
        call proc_alloc
        ld h,1
        jp c,.err
        ld (NEWP),ix
        ; 4 paginas
        ld b,4
        push ix
        pop hl
        ld de,P_MAP
        add hl,de
.pg:    push hl
        push bc
        call alloc_page
        pop bc
        pop hl
        jr c,.nomem
        ld (hl),a
        inc hl
        djnz .pg
        ld (ix+P_NPG),4
        jr .find
.nomem: call spawn_free
        ld hl,0
        ld (NEWP),hl
        ld hl,02FFh
        ret
        ; busca el programa: la unidad dada, o H: y despues la actual (H: primero:
        ; los filtros de H: son los que leen de una tuberia; con la unidad actual
        ; primero, un WC viejo de A: tapaba al de ZOS)
.find:  xor a
        ld (CCP3F),a
        ld hl,KFCB+1             ; $CCP3: el programa de adentro (ver kernel.asm)
        ld de,s_ccp3
        ld b,8
.cc:    ld a,(de)
        cp (hl)
        jr nz,.find0
        inc hl
        inc de
        djnz .cc
        ld ix,(CURP)
        ld l,(ix+P_DMA)
        ld h,(ix+P_DMA+1)
        ld (SAVDMA),hl
        ld a,(ix+P_USER)
        ld (SAVUSR),a
        ld hl,(NEWP)
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        ld hl,ccp3_img
        ld de,0100h
        ld bc,ccp3_len
        call copy_out
        ld a,1
        ld (CCP3F),a
        jp .eof
.find0: ld ix,(CURP)
        ld a,(ix+P_DRV)
        ld (SPDRV),a
        ld a,(ix+P_USER)
        ld (SAVUSR),a
        ld a,(KFCB)
        ld (SPDR0),a
.try:   ld a,(SPDR0)
        or a
        jr nz,.one
        FAR2 x_chain            ; la cadena de SETDEF (la de siempre: H: y la actual)
        ld b,4
.ch:    ld a,(hl)
        inc a
        jr z,.nf                ; FF: fin
        dec a
        jr nz,.ch1
        ld a,(SPDRV)            ; 0: la actual
        inc a
.ch1:   ld (KFCB),a
        push hl
        push bc
        call spawn_open
        pop bc
        pop hl
        jr nc,.load
        inc hl
        djnz .ch
        jr .nf
.one:   ld (KFCB),a
        call spawn_open
        jr nc,.load
.nf:    ld a,(DEFEXT)           ; sin extension: ahora .PRL
        dec a
        jr nz,.nf2
        ld (DEFEXT),a
        ld hl,s_prl
        ld de,KFCB+9
        ld bc,3
        ldir
        jr .try
.nf2:   call spawn_free
        ld hl,03FFh
        ret
        ; carga en 0100 del proceso nuevo
.load:  FAR2 x_spdisp           ; SETDEF [DISPLAY]: donde lo encontro
        ld ix,(CURP)
        ld l,(ix+P_DMA)
        ld h,(ix+P_DMA+1)
        ld (SAVDMA),hl
        ld hl,(NEWP)
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        ld hl,0100h
        ld (LOADA),hl
        ld hl,0FFFFh            ; .COM: hasta el final
        ld (LOADN),hl
        ; .PRL de MP/M: 256 bytes de cabecera (+1: tamano del codigo), el codigo
        ; armado para 0100h y el mapa de reubicacion, que en 0100h no hace falta
        ld a,(KFCB+9)
        and 7Fh
        cp 'P'
        jr nz,.rd
        ld a,(KFCB+10)
        and 7Fh
        cp 'R'
        jr nz,.rd
        ld ix,(CURP)
        ld (ix+P_DMA),0
        ld (ix+P_DMA+1),1
        ld a,1
        ld (RDKEEP),a
        call f_readseq_adv      ; la cabecera (queda tambien en RECBUF)
        or a
        jr nz,.prlbad
        ld hl,(RECBUF+1)
        ld de,127
        add hl,de               ; registros del codigo = HL >> 7 (hasta 512)
        ld a,l
        rla
        ld l,h
        ld h,0
        rl l
        rl h
        ld (LOADN),hl
        call f_readseq_adv      ; la segunda mitad de la cabecera
        or a
        jr z,.rd
.prlbad:
        call spawn_restore
        call spawn_free
        ld hl,03FFh
        ret
.rd:    ld ix,(CURP)
        ld hl,(LOADN)
        ld a,h
        or l
        jr z,.eof
        dec hl
        ld (LOADN),hl
        ld hl,(LOADA)
        ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        ld a,h
        cp high TPATOP
        jr nc,.big
        call f_readseq_adv
        or a
        jr nz,.eof
        ld hl,(LOADA)
        ld de,128
        add hl,de
        ld (LOADA),hl
        jr .rd
.big:   call spawn_restore
        call spawn_free
        ld hl,04FFh
        ret
.eof:   call spawn_restore
        ; pagina cero del proceso nuevo
        ld ix,(NEWP)
        ld a,(ix+P_MAP)
        call map2
        ld a,(8100h)            ; empieza con RET: un .COM de CP/M 3 con RSX
        sub 0C9h                ; (GET, PUT, SET, SAVE...): se arman despues
        jr z,.rsx1
        ld a,0FFh
.rsx1:  inc a
        ld (RSXNEED),a
        ld hl,8000h
        ld de,8001h
        ld bc,255
        ld (hl),0
        ldir
        ld a,0C3h
        ld (8000h),a
        ld hl,BIOSTAB+3
        ld (8001h),hl
        ld ix,(CURP)
        ld a,(ix+P_USER)
        rlca
        rlca
        rlca
        rlca
        or (ix+P_DRV)
        ld (8004h),a
        ld a,0C3h
        ld (8005h),a
        ld hl,BDOSE
        ld (8006h),hl
        ld (8030h),a            ; RST 30h: servicios de ZIOS
        ld hl,zios_e
        ld (8031h),hl
        ; la cola de la orden en 0080 (empieza con el espacio)
        ld hl,(TAILP)
        ld de,8081h
        ld c,0
.tl:    ld a,(hl)
        or a
        jr z,.tle
        ld (de),a
        inc hl
        inc de
        inc c
        ld a,c
        cp 126
        jr c,.tl
.tle:   ld a,c                  ; sin los espacios del final (los que quedan
        or a                    ; de "PROG < ARCHIVO": WC y MORE miran si la
        jr z,.tlz               ; cola esta vacia, como en CP/M)
        dec de
        ld a,(de)
        inc de
        cp ' '
        jr nz,.tlz
        dec de
        dec c
        jr .tle
.tlz:   xor a
        ld (de),a
        ld a,c
        ld (8080h),a
        ; FCB 1 y 2
        ld hl,805Ch
        call blank_fcb
        ld hl,806Ch
        call blank_fcb
        ld hl,(TAILP)
        call skipsp
        ld a,(hl)
        or a
        jr z,.nofcb
        ld de,805Ch
        call parse_fcb
        call skipsp
        ld a,(hl)
        or a
        jr z,.nofcb
        ld de,806Ch
        call parse_fcb
.nofcb: ; el FCB 2 pisa d0.. del 1: se deja como en CP/M (solo 16 bytes)
        ; datos del proceso
        ld ix,(NEWP)
        ld iy,(CURP)
        ld a,(iy+P_PID)
        ld (ix+P_PPID),a
        ld a,(iy+P_TTY)
        ld (ix+P_TTY),a
        ld a,(iy+P_DRV)
        ld (ix+P_DRV),a
        ld a,(iy+P_USER)
        ld (ix+P_USER),a
        ld (ix+P_DMA),80h
        ld (ix+P_DMA+1),0
        ; nombre: el del programa en minusculas
        push ix
        pop hl
        ld de,P_NAME
        add hl,de
        ex de,hl
        ld hl,KFCB+1
        ld b,8
.nm:    ld a,(hl)
        cp 'A'
        jr c,.nl
        cp 'Z'+1
        jr nc,.nl
        add a,20h
.nl:    ld (de),a
        inc hl
        inc de
        djnz .nm
        ; pagina alta: puente y pila (0100 y despues 0000)
        ld a,(ix+P_MAP+3)
        call shim_init_new
        FAR2 x_devnew           ; los dispositivos de su consola (DEVICE)
        ld hl,0100h
        ld (TPATOP-4-4000h),hl
        ld hl,0
        ld (TPATOP-2-4000h),hl
        ld hl,TPATOP-4
        ld (SH_USP-4000h),hl
        ; RSX de CP/M 3: los del archivo y los que quedaron en la consola
        ld ix,(NEWP)
        ld a,(RSXNEED)
        FAR2 x_rsxld
        jr nc,.rsxok
        call spawn_free
        ld hl,05FFh
        ret
.rsxok:
        ; redireccion
        ld a,(XBUF)
        ld hl,(NAMEP)
        call rd_setup
        jr nc,.rdok
        call spawn_free
        ld hl,02FFh
        ret
.rdok:  ld ix,(NEWP)
        ; primer o segundo plano
        ld a,(XBUF)
        and 1
        jr z,.fg
        set PF_BG,(ix+P_FLAGS)
        jr .rdy
.fg:    ld a,(ix+P_TTY)
        call tty_ptr
        ld a,(ix+P_PID)
        ld (iy+TT_FG),a
.rdy:   di
        call proc_ready
        ei
        ld a,(ix+P_PID)
        ld l,a
        ld h,0
        ld de,0
        ld (NEWP),de
        ret
.err:   ld l,0FFh
        ret

s_com:  db "COM"
s_prl:  db "PRL"

spawn_restore:
        ld ix,(CURP)
        ld hl,(SAVDMA)
        ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        ld hl,(CURP)
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        ret

; spawn_open: abre KFCB con el usuario del proceso y si no, con el 0
spawn_open:
        xor a
        ld (KFCB+12),a
        ld (KFCB+14),a
        ld (KFCB+32),a
        call f_open
        cp 0FFh
        ccf
        ret nc
        ld a,(SAVUSR)
        or a
        scf
        ret z
        ld ix,(CURP)
        ld (ix+P_USER),0
        xor a
        ld (KFCB+12),a
        ld (KFCB+14),a
        call f_open
        ld ix,(CURP)
        ld b,a
        ld a,(SAVUSR)
        ld (ix+P_USER),a
        ld a,b
        cp 0FFh
        ccf
        ret

; spawn_free: devuelve las paginas y la entrada de NEWP
spawn_free:
        ld ix,(NEWP)
        push ix
        pop hl
        ld de,P_MAP
        add hl,de
        ld b,4
.f:     ld a,(hl)
        cp RAM0
        jr c,.n
        push hl
        push bc
        call free_page
        pop bc
        pop hl
.n:     inc hl
        djnz .f
        ld ix,(NEWP)
        ld (ix+P_STATE),ST_FREE
        ret

; skipsp: HL -> primer caracter que no es espacio
skipsp: ld a,(hl)
        cp ' '
        ret nz
        inc hl
        jr skipsp

; blank_fcb: HL = FCB de 16 bytes
blank_fcb:
        ld (hl),0
        inc hl
        ld b,11
.s:     ld (hl),' '
        inc hl
        djnz .s
        ld b,4
.z:     ld (hl),0
        inc hl
        djnz .z
        ret

; parse_fcb: HL = texto, DE = FCB. Como el CCP de CP/M: unidad, nombre y
; extension, '*' llena con '?'. Pone en cero el resto (16 bytes).
; Devuelve HL en el separador.
parse_fcb:
        push hl
        ex de,hl
        push hl
        call blank_fcb
        pop de
        pop hl
        call skipsp
        ; unidad
        inc hl
        ld a,(hl)
        dec hl
        cp ':'
        jr nz,.name
        ld a,(hl)
        sub 'A'-1
        ld (de),a
        inc hl
        inc hl
.name:  inc de
        ld b,8
        call .fld
        ld a,(hl)
        cp '.'
        jr nz,.skip
        inc hl
        ld b,3
        call .fld
.skip:  ld a,(hl)
        call isdelim
        ret z
        inc hl
        jr .skip
; .fld: B caracteres a DE desde HL
.fld:   ld a,(hl)
        call isdelim
        jr z,.pad
        cp '*'
        jr z,.star
        ld (de),a
        inc hl
        inc de
        djnz .fld
        ; lo que sobra del campo se salta
.over:  ld a,(hl)
        call isdelim
        ret z
        inc hl
        jr .over
.star:  inc hl
.st2:   ld a,'?'
        ld (de),a
        inc de
        djnz .st2
        jr .over
.pad:   inc de                  ; ya tiene espacios
        djnz .pad
        ret

; isdelim: Z si A separa nombres
isdelim:
        or a
        ret z
        cp ' '
        ret z
        cp '.'
        ret z
        cp ','
        ret z
        cp '='
        ret z
        cp ';'
        ret z
        cp '<'
        ret z
        cp '>'
        ret z
        cp '|'
        ret z
        cp '['
        ret z
        cp ']'
        ret z
        cp ':'
        ret z
        cp CR
        ret z
        cp 9
        ret

; 81h wait: E = pid (FF cualquiera) -> L = pid, H = codigo
n_wait: ld a,e
        cp 0FDh                 ; FD es solo para init (vuelve con DI)
        jr nz,.w
        inc e
.w:     call k_wait
        ret

; 82h kill: E = pid -> 0 / FF
n_kill: ld a,e
        call k_kill
        ld hl,0
        ret nc
        dec hl
        ret

; 83h pinfo: E = indice -> 64 bytes de la entrada al DMA. L = estado
n_pinfo:
        ld a,e
        cp NPROC
        ld hl,0FFFFh
        ret nc
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,PTAB
        add hl,de
        push hl
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld bc,PSIZE
        call copy_out
        pop hl
        ld l,(hl)
        ld h,0
        ret

; 84h sysinfo: al DMA
;  +0 version, +1 NPROC, +2 tics por segundo, +3 primera pagina de RAM,
;  +4 ultima, +5 libres, +6 paginas de la cache, +7 reservado,
;  +8 tics (4), +12 segundos (4), +16 tics ociosos del ultimo segundo (2)
n_sysinfo:
        ld hl,RECBUF
        ld (hl),ZOSVER
        inc hl
        ld (hl),NPROC
        inc hl
        ld (hl),TICKHZ
        inc hl
        ld (hl),RAM0
        inc hl
        ld a,(MAXPG)
        ld (hl),a
        inc hl
        ld a,(NFREE)
        ld (hl),a
        inc hl
        ld a,(CNPG)
        ld (hl),a
        inc hl
        ld (hl),0
        inc hl
        ex de,hl
        di
        ld hl,TICKS
        ld bc,4
        ldir
        ld hl,UPTIME
        ld bc,4
        ldir
        ld hl,(IDLELAST)
        ei
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,RECBUF
        ld bc,18
        jr to_dma

to_dma: ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        call copy_out
        ld hl,0
        ret

; 85h setfg: E = pid (de la misma consola) pasa a primer plano
n_setfg:
        ld a,e
        call proc_find
        ld hl,0FFFFh
        ret c
        res PF_BG,(iy+P_FLAGS)
        ld a,(iy+P_TTY)
        push iy
        call tty_ptr
        pop ix
        ld a,(ix+P_PID)
        ld (iy+TT_FG),a
        push iy
        pop hl
        ld de,TT_FG
        add hl,de
        di
        call wakeup
        ei
        ld hl,0
        ret

n_sync: call cache_sync
        ld hl,0
        ret nc
        dec hl
        ret

n_gettime:
        call rtc_read
        ld hl,0FFFFh
        ret c
        ld hl,RTCBUF
        ld bc,7
        jr to_dma

n_settime:
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,RTCBUF
        ld bc,7
        call copy_in
        call rtc_write
        ld hl,0
        ret nc
        dec hl
        ret

; 89h mount: DMA = {unidad, tipo (0 nada, 1 SD), tarjeta, disco (2 bytes)}
n_mount:                      ; en la segunda pagina (mover.asm)
        FAR2 x_mount
        ret

; 8Ah drvinfo: E = unidad -> 8 bytes de la tabla al DMA
n_drvinfo:
        ld a,e
        and 0Fh
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,DRVT
        add hl,de
        ld bc,8
        jp to_dma

; 8Bh dfree: E = unidad -> HL = KB libres (FFFF si no existe)
n_dfree:
        ld a,e
        call fs_select
        ld hl,0FFFFh
        ret c
        ld hl,(FALV)
        ld de,0                 ; bloques ocupados
        ld bc,256
.c:     ld a,(hl)
        push bc
        ld b,8
.b:     rlca
        jr nc,$+3
        inc de
        djnz .b
        pop bc
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.c
        ld hl,(FDSM)
        inc hl
        or a
        sbc hl,de               ; libres
        ld a,(FBSH)
        sub 3                   ; bloque de 2^(BSH+7) bytes -> KB: << (BSH-3)
        ret z
        ld b,a
.k:     add hl,hl
        djnz .k
        ret

; 8Ch sleep: DE = tics
n_sleep:                        ; de a trozos: la cuenta es de 15 bits
.ch:    ld a,d
        cp 40h
        jr c,sleep_t
        ld a,d
        sub 40h
        ld d,a
        push de
        ld de,4000h
        call sleep_t
        pop de
        ld ix,(CURP)
        bit PF_KILL,(ix+P_FLAGS)
        jr z,.ch
        ld hl,0
        ret
; sleep_t: DE = tics (menos de 8000h)
sleep_t:
        ld hl,(TICKS)
        add hl,de
        ld ix,(CURP)
        ld (ix+P_WAKE),l
        ld (ix+P_WAKE+1),h
.w:     ld ix,(CURP)
        bit PF_KILL,(ix+P_FLAGS)
        jr nz,.done
        di
        ld hl,(TICKS)
        ld e,(ix+P_WAKE)
        ld d,(ix+P_WAKE+1)
        or a
        sbc hl,de
        bit 7,h
        jr z,.dn
        ; el tic despierta a los que duermen por tiempo solo cuando llega el
        ; plazo mas cercano (TNEXT); antes los despertaba en cada tic (120 por
        ; segundo) y un programa que dormia a ratos (CLOCK) gastaba la CPU en
        ; cambios de proceso
        ld e,(ix+P_WAKE)
        ld d,(ix+P_WAKE+1)
        ld hl,TSLEEP
        ld a,(hl)
        inc (hl)
        or a
        jr z,.tset              ; nadie mas duerme por tiempo
        ld hl,(TNEXT)
        ex de,hl                ; HL = nuestro plazo, DE = TNEXT
        push hl
        or a
        sbc hl,de
        pop de
        bit 7,h
        jr z,.tok               ; el nuestro no es antes
.tset:  ld (TNEXT),de
.tok:   ld hl,TICKS
        call sleep
        ld hl,TSLEEP
        dec (hl)
        ei
        jr .w
.dn:    ei
.done:  ld hl,0
        ret

n_yield:
        call yield
        ld hl,0
        ret

n_getpid:
        ld ix,(CURP)
        ld l,(ix+P_PID)
        ld h,(ix+P_PPID)
        ret

; F1h sread: hasta 128 bytes de la entrada redirigida al DMA (ver x_sread)
n_sread: FAR2 x_sread
        ret

; 92h stdio: L bit0 = la salida va a un archivo, bit1 = la entrada viene de uno
n_stdio:
        ld ix,(CURP)
        ld a,(ix+P_RDF)
        and 3
        ld l,a
        ld h,0
        ret

; DFh cstat, con E = 0: aciertos y fallos de la cache (8 bytes) al DMA
; DFh cstat, con E = 1: al DMA, de a 4 bytes: aciertos y fallos de la cache, bloques
; leidos y escritos de la SD, y las vueltas esperando a la tarjeta al leer y
; al escribir (cada una es un byte por el SPI, unos 60 us). Los de la SD
; vuelven a 0 (desde la 1.0.3): MEM, una prueba y MEM dan los de la prueba
n_cstat:
        ld a,e                  ; E = 0: solo los 8 bytes de la cache, como
        or a                    ; antes de la 1.0.3 (un programa viejo con un
        ld hl,CHITS             ; buffer de 8 no se pisa ni pone los
        ld bc,8                 ; contadores de la SD en 0)
        jp z,to_dma
        call to_dma
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,8
        add hl,de
        ex de,hl
        ld hl,SDRD
        ld bc,16
        call copy_out
        ld hl,SDRD
        ld b,16
.z:     ld (hl),0
        inc hl
        djnz .z
        ld hl,0
        ret

; ============================================================================
;  servicios de ZIOS (RST 30h) para los programas hechos para la placa
;  C = servicio, B, DE, HL -> A, DE, HL
; ============================================================================
k_zios: ld (TMPW),hl
        ld (BPARAM),de
        push hl
        ld hl,(CURP)
        push de
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        pop de
        pop hl
        ld a,c
        or a
        jp z,b_exit
        cp 4
        jr z,.tx
        cp 5
        jr z,.rx
        cp 6
        jr z,.ck
        cp 28
        jr z,.dt
        cp 31
        jp z,.tk
        cp 44
        jp z,.cpu
        cp 45
        jp z,.out
        cp 46
        jr z,.ob
        ld a,0FFh
        jp .ret
.ob:    ; 46: DE caracteres desde HL, a la consola (o al archivo): c_obk
        ld a,d
        or e
        jp z,.ret               ; (A = 0: existe)
        ld (MSDMA),de           ; lo que falta
        xor a                   ; los que no son imprimibles, con c_rawout
        call c_obk
        jr .ret
.tx:    ld a,e
        call c_rawout
        xor a
        jr .ret
.rx:    call c_in
        jr .ret
.ck:    call c_avail
        ld a,0
        jr z,.ret
        dec a
        jr .ret
.dt:    call rtc_read
        ld a,0FFh
        jr c,.ret
        ld hl,RTCBUF
        ld de,RECBUF
        ldi                     ; seg
        ldi                     ; min
        ldi                     ; hora
        inc hl                  ; (dia de la semana)
        ldi                     ; dia
        ldi                     ; mes
        ldi                     ; anio
        ld hl,RECBUF
        ld a,(hl)
        and 7Fh
        ld (hl),a
        ld de,(TMPW)
        ld bc,6
        call copy_out
        xor a
        jr .ret
.tk:    di
        ld hl,(TICKS)
        ld de,(TICKS+2)
        ei
        push hl
        push de
        call k_retcheck
        pop de
        pop hl
        ld a,TICKHZ
        ret
.cpu:   ld a,(IDLELAST)
        srl a                   ; de 120 a 60
        jr .ret
.out:   ld a,d                  ; D bit 0: SIO A o B
        and 1
        jr nz,.o1
        call cur_tty            ; la SIO A de un proceso en una consola
        ld a,(iy+TT_VC)         ; virtual es su consola virtual
        or a
        jr nz,.o2
        xor a
.o1:    call tty_ptr
.o2:    ld c,e
        call tty_putc
        xor a
.ret:   push af
        call k_retcheck
        pop af
        ld hl,(TMPW)
        ld de,(BPARAM)
        ret
