; ============================================================================
;  llamadas de CP/M 3 (BDOS 45-112), en la segunda pagina del nucleo
;  Entra con A = funcion, DE = parametro (BPARAM); devuelve HL (A = L).
;  El SCB es de cada programa: esta en su puente (SCB = FD9Ch, en la
;  ventana 3 mientras corre el nucleo), y los RSX lo leen directo (su
;  direccion esta en el SCB+3Ah, como en CP/M 3).
; ============================================================================
x_cpm3:
        cp 45
        jr z,c3_errmode
        cp 46
        jr z,c3_dfree
        cp 47
        jp z,c3_chain
        cp 48
        jr z,c3_flush
        cp 49
        jp z,c3_scb
        cp 60
        jr z,c3_rsx
        cp 59
        jp z,c3_ovl
        cp 101
        jp z,c3_label           ; (99, 100 y 102 van por la pagina 0: usan el FCB)
        cp 106
        jp z,x_defpw            ; la clave por defecto
        cp 104
        jp z,c3_settod
        cp 105
        jp z,c3_gettod
        cp 107
        jp z,c3_serial
        cp 108
        jp z,c3_retcode
        cp 109
        jp z,c3_conmode
        cp 110
        jp z,c3_delim
        cp 111
        jp z,c3_pblock
        cp 112
        jp z,c3_lblock
c3_ok:  ld hl,0                 ; 98, 101, 103, 106 y las que no hay
        ret
c3_err: ld hl,00FFh
        ret
c3_rsx: ld hl,00FFh             ; 60: no hay RSX
        ret

; 45: modo de error (E)
c3_errmode:
        ld a,e
        ld (SCB+4Bh),a
        jr c3_ok

; 46: espacio libre de la unidad E: 3 bytes (registros de 128) en el DMA
c3_dfree:
        CALL0 n_dfree           ; HL = KB libres
        ld a,h
        and l
        inc a
        jr z,c3_err             ; FFFF: la unidad no existe
        xor a                   ; KB * 8 = registros (24 bits)
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        ld (RECBUF),hl
        ld (RECBUF+2),a
        ld hl,RECBUF
        ld bc,3
        CALL0 to_dma
        jr c3_ok

; 48: escribir lo pendiente
c3_flush:
        CALL0 n_sync
        ret

; 47: encadenar: la linea del DMA (terminada en 0) corre cuando el programa
; termina. El shell la pide con la llamada EBh (chain).
c3_chain:
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,CHBUF
        ld bc,128
        CALL0 copy_in
        xor a
        ld (CHBUF+127),a
        ld a,(ix+P_TTY)
        inc a
        ld (CHTTY),a
        CALL0 b_exit            ; no vuelve

; 101: el byte de la etiqueta de la unidad E (0: no hay etiqueta)
c3_label:
        ld a,e
        CALL0 fs_select
        jp c,c3_ok
        ld iy,(FDT)
        ld l,(iy+DT_LBL)
        ld h,0
        ret

; 105: DE = {dias desde 1978 (2), hora, minutos (BCD)}; A = segundos (BCD)
c3_gettod:
        call tod_calc
        ld hl,0FFFFh
        ret c
        ld hl,TODBUF
        ld de,(BPARAM)
        ld bc,4
        CALL0 copy_out
        ld a,(TODBUF+4)
        ld l,a
        ld h,0
        ret

; 104: pone la fecha y la hora de DE = {dias, hora, minutos}; segundos en 0
c3_settod:
        ld hl,RECBUF+16
        ld bc,4
        CALL0 copy_in
        ld hl,(RECBUF+16)       ; dias desde el 31-dic-1977 (1 = 1-ene-1978)
        ld de,8036              ; el DS1307 va de 2000 a 2099: 8036..44560
        or a
        sbc hl,de
        jp c,c3_err
        ld hl,(RECBUF+16)
        ld de,44561
        or a
        sbc hl,de
        jp nc,c3_err
        ld a,(RECBUF+18)        ; hora y minutos en BCD que valgan
        and 3Fh
        cp 24h
        jp nc,c3_err
        call .bcdok
        jp c,c3_err
        ld a,(RECBUF+19)
        cp 60h
        jp nc,c3_err
        call .bcdok
        jp c,c3_err
        ld hl,(RECBUF+16)
        ld b,78                 ; anio (desde 1900, 78..199)
.y:     ld de,365
        ld a,b
        and 3
        jr nz,.y1
        inc de
.y1:    push hl
        or a
        sbc hl,de
        jr c,.yok
        jr z,.yok
        pop af
        inc b
        jr .y
.yok:   pop hl                  ; HL = dia del anio (1..366)
        ld c,1                  ; mes
        push hl
        ld hl,mdays
        ld (RECBUF+24),hl
        pop hl
.m:     push hl
        ld hl,(RECBUF+24)
        ld e,(hl)
        inc hl
        ld (RECBUF+24),hl
        pop hl
        ld d,0
        ld a,c
        cp 2
        jr nz,.m1
        ld a,b
        and 3
        jr nz,.m1
        inc e                   ; febrero bisiesto
.m1:    push hl
        or a
        sbc hl,de
        jr c,.mok
        jr z,.mok
        pop af
        inc c
        jr .m
.mok:   pop hl                  ; L = dia del mes
        ; RTCBUF: seg, min, hora, dia de la semana, dia, mes, anio (BCD)
        ld a,l
        call .bcd
        ld (RTCBUF+4),a
        ld a,c
        call .bcd
        ld (RTCBUF+5),a
        ld a,b
        sub 100
        jr nc,.y2
        add a,100               ; 19xx: no cabe en el DS1307 (2000-2099)
.y2:    call .bcd
        ld (RTCBUF+6),a
        ld a,(RECBUF+18)
        and 3Fh                 ; 24 horas
        ld (RTCBUF+2),a
        ld a,(RECBUF+19)
        ld (RTCBUF+1),a
        xor a
        ld (RTCBUF),a
        ; dia de la semana: (dias + 6) mod 7 + 1 (el 1-ene-1978 fue domingo)
        ld hl,(RECBUF+16)
        ld de,6
        add hl,de
        ld de,7
.w:     or a
        sbc hl,de
        jr nc,.w
        add hl,de
        ld a,l
        inc a
        ld (RTCBUF+3),a
        CALL0 rtc_write
        jp nc,c3_ok
        jp c3_err
.bcdok: and 0Fh                 ; carry si la cifra baja no es 0-9
        cp 10
        ccf
        ret
.bcd:   ld e,0                  ; binario (0-99) -> BCD
.b1:    sub 10
        jr c,.b2
        inc e
        jr .b1
.b2:    add a,10
        ld d,a
        ld a,e
        rlca
        rlca
        rlca
        rlca
        or d
        ret

; 107: el numero de serie (6 bytes) en DE
c3_serial:
        push de
        ld hl,s_serial          ; (copy_out lee de la pagina 0: por RECBUF)
        ld de,RECBUF
        ld bc,6
        ldir
        pop de
        ld hl,RECBUF
        ld bc,6
        CALL0 copy_out
        jp c3_ok
s_serial: db "ZOS",ZOSVER,0,0

; 108: codigo de retorno: DE = FFFF lo da en HL; si no, lo pone
c3_retcode:
        ld hl,SCB+10h
        jr c3_word
; 109: modo de consola (igual)
c3_conmode:
        ld a,d
        and e
        inc a
        jr z,.g
        ld ix,(CURP)            ; el nucleo lo mira en P_CMODE
        ld (ix+P_CMODE),e
.g:     ld hl,SCB+33h
c3_word:
        ld a,d
        and e
        inc a
        jr z,.get
        ld (hl),e
        inc hl
        ld (hl),d
        jp c3_ok
.get:   ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret
; 110: delimitador de la funcion 9 (DE = FFFF: lo da en A)
c3_delim:
        ld hl,SCB+37h
        ld a,d
        and e
        inc a
        jr z,.get
        ld (hl),e
        jp c3_ok
.get:   ld l,(hl)
        ld h,0
        ret

; 111 / 112: DE = {direccion, largo}: a la consola o a la impresora
c3_pblock:                      ; a la consola: con c_obk (los imprimibles de a
        ld hl,RECBUF+8          ; tramos, por c_run; desde la 1.0.4)
        ld bc,4
        CALL0 copy_in
        ld hl,(RECBUF+10)
        ld a,h
        or l
        jp z,c3_ok
        ld (MSDMA),hl
        ld hl,(RECBUF+8)
        ld (TMPW),hl
        ld a,1
        CALL0 c_obk
        jp c3_ok
c3_lblock:
        ld a,1
c3_block:
        ld (RECBUF+12),a
        ld hl,RECBUF+8
        ld bc,4
        CALL0 copy_in
.l:     ld hl,(RECBUF+10)
        ld a,h
        or l
        jp z,c3_ok
        dec hl
        ld (RECBUF+10),hl
        ld de,(RECBUF+8)
        CALL0 ufetch
        inc de
        ld (RECBUF+8),de
        ld c,a
        ld a,(RECBUF+12)
        or a
        ld a,c
        jr nz,.lst
        CALL0 c_out
        jr .l
.lst:   CALL0 lst_out
        jr .l

; ---------------------------------------------------------------------------
; 49: el SCB. DE = {desplazamiento, operacion (0 leer, FF poner byte,
; FE poner palabra), valor (2)}. Antes de leer se ponen al dia los campos
; que ZOS lleva en otro lado (DMA, unidad, usuario, columna, fecha).
c3_scb: ld hl,RECBUF+120
        ld bc,4
        CALL0 copy_in
        call scb_upd
        ld a,(RECBUF+120)
        cp 64h
        jp nc,c3_ok
        ld e,a
        ld d,0
        ld hl,SCB
        add hl,de
        ld a,(RECBUF+121)
        or a
        jr nz,.set
        ld a,(hl)               ; leer: la palabra
        inc hl
        ld h,(hl)
        ld l,a
        ret
.set:   ld de,(RECBUF+122)
        ld (hl),e
        cp 0FEh
        jr nz,.s1
        inc hl
        ld (hl),d
.s1:    ld a,(RECBUF+120)       ; los vectores de dispositivos (22h-2Bh): tambien
        sub 22h                 ; en la consola, para los programas siguientes
        cp 0Ah
        call c,dev_keep
        push de
        call def_keep           ; lo de SETDEF: tambien en la consola
        pop de
        ld a,(RECBUF+120)       ; registros por lectura: tambien en ZOS
        cp 4Ah
        jp nz,c3_ok
        ld a,e
        or a
        jp z,c3_ok
        cp 129
        jp nc,c3_ok
        ld ix,(CURP)
        ld (ix+P_MSC),a
        jp c3_ok

; scb_upd: pone en el SCB lo que ZOS lleva en el proceso
scb_upd:
        ld ix,(CURP)
        ld a,(ix+P_DMA)
        ld (SCB+3Ch),a
        ld a,(ix+P_DMA+1)
        ld (SCB+3Dh),a
        ld a,(ix+P_DRV)
        ld (SCB+3Eh),a
        ld a,(ix+P_USER)
        ld (SCB+44h),a
        ld a,(ix+P_MSC)
        or a
        jr nz,.m
        inc a
.m:     ld (SCB+4Ah),a
        push iy
        CALL0 cur_tty
        ld a,(iy+TT_COL)
        ld (SCB+1Bh),a
        pop iy
        ld a,(ix+P_TTY)         ; +22h: los vectores de su consola (DEVICE)
        call dev_vec
        ld de,SCB+22h
        ld bc,10
        ldir
        ld a,(ix+P_TTY)         ; y lo de SETDEF
        ld de,SCB
        call def_out
        ld ix,(CURP)
        call tod_calc           ; +58: dias, hora, minutos, segundos
        ret c
        ld hl,TODBUF
        ld de,SCB+58h
        ld bc,5
        ldir
        ret

; ---------------------------------------------------------------------------
;  dispositivos de CP/M 3 (DEVICE). Dos: 0 = CRT, la consola del programa
;  (con su columna y sus tabuladores), y 1 = la SIO B. Cada consola tiene sus
;  vectores (TTYVEC): CIVEC, COVEC, AIVEC, AOVEC, LOVEC; el bit 15 es el CRT y
;  el 14 la SIO B. La consola, el auxiliar (BDOS 4, BIOS 6) y la impresora
;  (BDOS 5, 112, BIOS 5) salen por los dispositivos de su vector. La entrada
;  es siempre la de la consola del programa (CIVEC y AIVEC se guardan).
DEVDEF: dw 8000h, 8000h, 4000h, 4000h, 4000h

; x_devinit: al arrancar, todas las consolas con los de siempre
x_devinit:
        ld de,TTYVEC
        ld b,5
.l:     push bc
        ld hl,DEVDEF
        ld bc,10
        ldir
        pop bc
        djnz .l
        ld de,TTYDEF
        ld b,5
.l2:    push bc
        ld hl,KEEPDF
        ld bc,NKEEP
        ldir
        pop bc
        djnz .l2
        ret

; ---------------------------------------------------------------------------
;  lo que SETDEF (y DATE, SET) deja en el SCB y vale para los programas que
;  siguen: cada consola lo guarda (TTYDEF), como los vectores de DEVICE. El
;  formato de la fecha (+0C), el orden COM/SUB y mostrar el nombre (+18, bits
;  0, 3 y 4), el modo de pagina (+2C, +2D), la cadena de unidades donde se
;  buscan los programas (+4C..+4F: 0 la actual, 1..16 A:..P:, FF fin; la de
;  siempre es H: y la actual) y la unidad de los temporales (+50)
NKEEP   equ 9
KEEPOF: db 0Ch, 18h, 2Ch, 2Dh, 4Ch, 4Dh, 4Eh, 4Fh, 50h
KEEPMK: db 0FFh, 19h, 0FFh, 0FFh, 0FFh, 0FFh, 0FFh, 0FFh, 0FFh
KEEPDF: db 2, 08h, 0FFh, 0FFh, 8, 0, 0FFh, 0FFh, 0

; def_ptr: A = consola -> HL = sus campos (TTYDEF + 9*A)
def_ptr:
        ld l,a
        add a,a
        add a,a
        add a,a
        add a,l
        ld l,a
        ld h,0
        ld de,TTYDEF
        add hl,de
        ret

; def_out: A = consola, DE = SCB (en la ventana que sea) -> sus campos al SCB
; (en +18 solo los bits de KEEPMK; los demas quedan)
def_out:
        push de
        call def_ptr            ; HL = lo guardado
        pop de                  ; DE = el SCB
        ld ix,KEEPOF
        ld b,NKEEP
.l:     push de
        ld a,(ix+0)
        add a,e
        ld e,a
        jr nc,$+3
        inc d                   ; DE = el campo
        ld c,(ix+NKEEP)         ; su mascara (KEEPMK)
        ld a,c
        cpl
        ex de,hl
        and (hl)                ; lo que se queda del SCB
        ex de,hl
        push af
        ld a,(hl)
        and c
        ld c,a
        pop af
        or c
        ld (de),a
        inc hl
        inc ix
        pop de
        djnz .l
        ret

; def_keep: los campos del SCB del programa a su consola
def_keep:
        ld ix,(CURP)
        ld a,(SCB+33h)          ; el modo de consola, por si lo puso la BDOS 49
        ld (ix+P_CMODE),a
        ld a,(ix+P_TTY)
        call def_ptr
        ex de,hl
        ld hl,KEEPOF
        ld b,NKEEP
.l:     push hl
        ld l,(hl)
        ld h,high SCB
        ld a,l
        add a,low SCB
        ld l,a
        jr nc,$+3
        inc h
        ld a,(hl)
        ld (de),a
        inc de
        pop hl
        inc hl
        djnz .l
        ret

; x_chain: HL = la cadena de unidades de la consola del programa (4 bytes)
x_chain:
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        call def_ptr
        ld de,4
        add hl,de
        ret

; dev_vec: A = consola -> HL = sus vectores
dev_vec:
        ld l,a
        add a,a
        add a,a
        add a,l                 ; *5
        add a,a                 ; *10
        ld l,a
        ld h,0
        ld de,TTYVEC
        add hl,de
        ret

; x_devnew: IX = proceso nuevo, su pagina alta en la ventana 2: los vectores
; de su consola a su SCB, y PF_DEV si la consola sale por otro lado
x_devnew:
        push af
        push bc
        push de
        push hl
        ld a,(ix+P_TTY)
        call dev_vec
        push hl
        ld de,SCB+22h-4000h
        ld bc,10
        ldir
        pop hl
        call dev_flag
        ld a,(ix+P_TTY)         ; y lo de SETDEF
        ld de,SCB-4000h
        push ix
        call def_out
        pop ix
        pop hl
        pop de
        pop bc
        pop af
        ret

; dev_flag: HL = vectores de la consola, IX = proceso -> PF_DEV
dev_flag:
        res PF_DEV,(ix+P_FLAGS)
        res PF_DEVI,(ix+P_FLAGS)
        ld a,(hl)               ; CIVEC: si no es solo el CRT, PF_DEVI
        inc hl
        or a
        jr nz,.si
        ld a,(hl)
        cp 80h
        jr z,.co
.si:    set PF_DEVI,(ix+P_FLAGS)
.co:    inc hl
        ld a,(hl)               ; COVEC
        inc hl
        or a
        jr nz,.s
        ld a,(hl)
        cp 80h
        ret z                   ; solo el CRT: lo de siempre
.s:     set PF_DEV,(ix+P_FLAGS)
        ret

; dev_sbchk: HL = vectores de la consola, IX = proceso: si tenia la SIO B y
; ya no esta en CIVEC, la suelta
dev_sbchk:
        bit PF_SBC,(ix+P_FLAGS)
        ret z
        inc hl
        bit 6,(hl)              ; CIVEC alto (la de AUXIN: dura hasta que
        ret nz                  ; termina el programa)
        jp x_sbrel

; dev_keep: la BDOS 49 puso un vector (en el SCB del programa): a su consola
dev_keep:
        push iy
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        call dev_vec
        push hl
        ex de,hl
        ld hl,SCB+22h
        ld bc,10
        ldir
        pop hl                  ; HL = los vectores de la consola
        push hl
        ld iy,PTAB              ; PF_DEV en todos los procesos de esa consola
        ld b,NPROC              ; (el shell que espera, sus otros programas;
.p:     push bc                 ; init no)
        ld a,(iy+P_STATE)
        or a
        jr z,.n
        ld a,(iy+P_PID)
        or a
        jr z,.n
        ld a,(iy+P_TTY)
        cp (ix+P_TTY)
        jr nz,.n
        push hl
        push ix
        push iy
        pop ix
        push hl
        call dev_flag
        pop hl
        call dev_sbchk
        pop ix
        pop hl
.n:     ld bc,PSIZE
        add iy,bc
        pop bc
        djnz .p
        pop hl
        pop iy
        ret

; x_devo: C = caracter, B = 2 (COVEC), 6 (AOVEC) u 8 (LOVEC) de la consola
; del programa -> a esos dispositivos
x_devo: push ix
        push de
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        call dev_vec
        ld e,b
        ld d,0
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop de
        pop ix

; x_devout: C = caracter, HL = vector -> a cada dispositivo del vector
x_devout:
        bit 7,h
        jr z,.d1
        push hl
        push bc
        ld a,c
        CALL0 c_outc            ; el CRT: la consola del programa
        pop bc
        pop hl
.d1:    bit 6,h
        ret z
        push iy
        ld iy,TTY1
        CALL0 tty_putc
        pop iy
        ret

; 59: cargar un overlay. DE = FCB (abierto o no; tipo puesto por el que
; llama), la direccion de carga en r0-r1 (FCB+33). Lee el archivo entero
; ahi, de a 128 -> 0 si cargo, FF si no esta, FE si no cabe (hasta FC00).
; DE = 0: la llamada del CCP antes de cada programa (los RSX): nada.
; Un .PRL (por el tipo) se reubica: la direccion tiene que ser de comienzo
; de pagina (si no, FE); la cabecera (256) se saca y a cada byte marcado en
; el mapa se le suma (pagina - 1), como hace CP/M 3.
c3_ovl: ld a,d
        or e
        jp z,c3_ok
        call c3_ovl0
        ld a,l
        or a
        ret nz                  ; (FF, FE)
        ld a,(RXHDR)            ; (1: era un PRL)
        or a
        ret z
        jp ovl_prl
c3_ovl0:
        xor a
        ld (RXHDR),a
        push de                 ; el tipo: PRL?
        ld hl,9
        add hl,de
        ex de,hl
        ld hl,PWTMP
        ld bc,3
        CALL0 copy_in
        pop de
        ld hl,PWTMP
        ld a,(hl)
        and 7Fh
        cp 'P'
        jr nz,.np
        inc hl
        ld a,(hl)
        and 7Fh
        cp 'R'
        jr nz,.np
        inc hl
        ld a,(hl)
        and 7Fh
        cp 'L'
        jr nz,.np
        ld a,1
        ld (RXHDR),a
.np:
        push de
        ld hl,33
        add hl,de
        ex de,hl                ; DE = FCB+33
        ld hl,PWTMP             ; (2 bytes de paso)
        ld bc,2
        CALL0 copy_in
        pop de
        ld a,(RXHDR)
        or a
        jr z,.al
        ld a,(PWTMP)            ; un PRL: en comienzo de pagina
        or a
        ld hl,00FEh
        ret nz
        ld hl,(PWTMP)
        ld (RXP2),hl            ; (para ovl_prl)
.al:    ld ix,(CURP)
        ld l,(ix+P_DMA)
        ld h,(ix+P_DMA+1)
        push hl                 ; el DMA del programa
        CALL0 b_open
        ld a,l
        inc a
        ld hl,00FFh
        jr z,.fin
        ld hl,(PWTMP)
.rd:    ld a,h                  ; un registro mas: cabe?
        cp 0FCh
        jr c,.ok
        ld hl,00FEh
        jr .fin
.ok:    ld ix,(CURP)
        ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        push hl
        ld a,1                  ; de a un registro (SCB+4A)
        ld hl,SCB+4Ah
        ld c,(hl)
        ld (hl),a
        push bc
        ld de,(BPARAM)
        CALL0 b_read
        pop bc
        ld a,c
        ld (SCB+4Ah),a
        ld a,l
        pop hl
        or a
        jr nz,.eof
        ld de,128
        add hl,de
        jr .rd
.eof:   ld hl,0
.fin:   ex (sp),hl
        ld ix,(CURP)
        ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        pop hl
        ret

; ovl_prl: el PRL quedo entero en RXP2 (cabecera, codigo, mapa): el codigo
; baja 256 y se reubica -> HL = 0, o FE si el archivo no traia todo
ovl_prl:
        ld de,(RXP2)            ; el largo del codigo: cabecera +1
        inc de
        CALL0 ufetch
        ld l,a
        inc de
        CALL0 ufetch
        ld h,a
        ld (RXLEN),hl
        ld (RXK),hl
        ld hl,(RXP2)            ; el codigo, 256 bytes abajo
        inc h
        ld (RXP1),hl
        ld hl,(RXP2)
        ld (RXSRC),hl
.mv:    ld hl,(RXK)
        ld a,h
        or l
        jr z,.rel
        ld bc,128
        or a
        sbc hl,bc
        jr nc,.m1
        ld bc,(RXK)
        ld hl,0
.m1:    ld (RXK),hl
        push bc
        ld de,(RXP1)
        ld hl,RSXB
        CALL0 copy_in
        pop bc
        push bc
        ld de,(RXSRC)
        ld hl,RSXB
        CALL0 copy_out
        pop bc
        ld hl,(RXP1)
        add hl,bc
        ld (RXP1),hl            ; al final: el mapa (despues del codigo)
        ld hl,(RXSRC)
        add hl,bc
        ld (RXSRC),hl
        jr .mv
.rel:   ld hl,(RXLEN)
        ld (RXK),hl
        ld a,(RXP2+1)
        dec a
        ld (RXDST),a            ; lo que se suma
.r0:    ld hl,(RXK)
        ld a,h
        or l
        jr z,.fin
        ld de,(RXP1)
        CALL0 ufetch
        inc de
        ld (RXP1),de
        ld (RXBITS),a
        ld b,8
.r1:    ld hl,(RXK)
        ld a,h
        or l
        jr z,.fin
        dec hl
        ld (RXK),hl
        ld a,(RXBITS)
        rlca
        ld (RXBITS),a
        jr nc,.r2
        ld de,(RXP2)
        CALL0 ufetch
        ld c,a
        ld a,(RXDST)
        add a,c
        CALL0 ustore
.r2:    ld hl,(RXP2)
        inc hl
        ld (RXP2),hl
        djnz .r1
        jr .r0
.fin:   ld hl,0
        ret

