; ============================================================================
;  ZOS - disco en RAM (G:), BIOS de disco, E/S cruda de la consola (XFER),
;  velocidades y NVRAM del DS1307, reinicio y arranque desde A:ZOS.SYS
; ============================================================================
_v4 = _v
        VAR RAMN, 1             ; paginas del disco en RAM
        VAR RAMPGS, 64
        VAR DPBRAM, 15
        VAR RRDL, 2
        VAR RRN, 2
        VAR RRP, 2
        VAR RRC, 2              ; rawread/rawwrite: lo que falta
        VAR NVBUF, 16
        VAR CLK2X, 1            ; CPU a 14,7456 MHz: el tic del CTC va a 240 Hz
        VAR TKODD, 1
        VAR ZSMAP, 4
        VAR ZSK, 1
        VAR ZSS, 1
        VAR ZSK2, 1
        VAR TDY, 1
        VAR TDM, 1
        VAR TDD, 1
        ASSERT _v <= 5C00h        ; 5C00-5EFF: anillos de las consolas virtuales

; ---------------------------------------------------------------------------
; 93h ramdisk: E = paginas de 16 KB para G: (0 = quitarlo, hasta 64).
; Devuelve HL = KB, o FFFF si no hubo memoria
x_ramdisk:
        push de
        CALL0 cache_sync
        ld a,6
        CALL0 unlog_drv
        ; el anterior se devuelve
        ld a,(RAMN)
        or a
        jr z,.new
        ld b,a
        ld hl,RAMPGS
.f:     ld a,(hl)
        push hl
        push bc
        CALL0 free_page
        pop bc
        pop hl
        inc hl
        djnz .f
        xor a
        ld (RAMN),a
        ; G: vuelve a ser el disco 7 de la tarjeta 0
        ld iy,DRVT+6*8
        ld (iy+DT_TYPE),0
        ld a,(SDOK)
        or a
        jr z,.new
        ld (iy+DT_TYPE),1
        ld (iy+DT_DEV),0
        ld (iy+DT_BASE),0
        ld (iy+DT_BASE+1),0E0h
        ld (iy+DT_BASE+2),0
.new:   pop de
        ld a,e
        or a
        ld hl,0
        ret z
        cp 65
        jr c,$+4
        ld a,64
        ld b,a
        ld hl,RAMPGS
        ld c,0
.a:     push hl
        push bc
        CALL0 alloc_page
        pop bc
        pop hl
        jr c,.ax
        ld (hl),a
        inc hl
        inc c
        djnz .a
.ax:    ld a,c
        ld (RAMN),a
        or a
        ld hl,0FFFFh
        ret z
        ; DPB: pistas de 16 KB (128 registros), bloques de 2 KB
        ld ix,DPBRAM
        ld (ix+0),128
        ld (ix+1),0
        ld (ix+2),4
        ld (ix+3),15
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        dec hl                  ; DSM = paginas*8 - 1
        ld (ix+5),l
        ld (ix+6),h
        ld a,h
        or a
        ld a,1
        jr z,$+3
        dec a
        ld (ix+4),a             ; EXM
        ld a,c
        cp 8
        ld hl,127
        ld b,0C0h
        jr c,.drm
        ld hl,255
        ld b,0F0h
.drm:   ld (ix+7),l
        ld (ix+8),h
        ld (ix+9),b
        ld (ix+10),0
        ld (ix+11),0
        ld (ix+12),0
        ld (ix+13),0
        ld (ix+14),0
        ; directorio vacio
        inc hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; (DRM+1) * 32
        ld b,h
        ld c,l
        dec bc
        ld a,(RAMPGS)
        CALL0 map2
        ld hl,8000h
        ld de,8001h
        ld (hl),0E5h
        ldir
        ld iy,DRVT+6*8
        ld (iy+DT_TYPE),3
        ld (iy+DT_FLG),0
        ld (iy+DT_ALV),0FFh
        ld a,(RAMN)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ret

; ---------------------------------------------------------------------------
;  BIOS de disco (desde k_bios): 8 HOME, 9 SELDSK, 13 READ, 14 WRITE
;  (SETTRK, SETSEC y SETDMA los guarda el puente)
x_bd_home:
        ld hl,0
        ld (BD_TRK),hl
        xor a
        ret
; bd_seldsk: C = unidad -> HL = DPH (0 si no existe)
x_bd_seldsk:
        ld a,c
        and 0Fh
        ld (BD_DSK),a
        CALL0 fs_select
        ld hl,0
        ret c
        ; El DPH tiene los campos de CP/M 2.2 y los de CP/M 3 a la vez:
        ;   +8 DIRBUF y +10 DPB y +14 ALV (2.2: STAT, CHKDIR, ZHEX -D...)
        ;   +12 DPB, +14 CSV, +16 ALV, +18 DIRBCB, +20 DTABCB, +22 HASH (3: SET, INITDIR...)
        ; En CP/M 3, +2..+11 son de la BDOS y nadie los mira; el CSV de 3 apunta al
        ; ALV porque nadie lo usa fuera de la BDOS. Antes el DIRBCB quedaba en 0 y
        ; SET [CREATE=ON] leia el directorio sobre la pagina cero.
        ld hl,DPHCOPY                ; (el DPB ya esta en DPBCOPY: bd_dpb)
        ld b,24
.z:     ld (hl),0
        inc hl
        djnz .z
        ld hl,ALVCOPY
        ld (DPHCOPY+8),hl       ; 2.2: DIRBUF
        ld (DPHCOPY+14),hl      ; 2.2: ALV; 3: CSV
        ld (DPHCOPY+16),hl      ; 3: ALV
        ld hl,DPBCOPY
        ld (DPHCOPY+10),hl      ; 2.2: DPB
        ld (DPHCOPY+12),hl      ; 3: DPB
        ld hl,BCBCOPY
        ld (DPHCOPY+18),hl      ; 3: DIRBCB
        ld hl,0FFFFh
        ld (DPHCOPY+20),hl      ; 3: sin bufer de datos
        ld (DPHCOPY+22),hl      ; 3: sin hash
        ; el BCB: vacio (unidad FF), con el bufer en ALVCOPY (el mismo DIRBUF de 2.2)
        ld hl,BCBCOPY
        ld b,15
.zb:    ld (hl),0
        inc hl
        djnz .zb
        ld a,0FFh
        ld (BCBCOPY),a
        ld hl,ALVCOPY
        ld (BCBCOPY+10),hl
        ld hl,DPHCOPY
        ret

; bd_abs: registro absoluto = pista * SPT + sector -> HL. Carry si la unidad no existe
bd_abs: ld a,(BD_DSK)
        CALL0 fs_select
        ret c
        ld ix,DPBCOPY               ; (no FDPB: puede estar en la pagina 0)
        ld e,(ix+0)
        ld d,(ix+1)
        ld bc,(BD_TRK)
        ld hl,0
.m:     ld a,b
        or c
        jr z,.s
        add hl,de
        dec bc
        jr .m
.s:     ld de,(BD_SEC)
        add hl,de
        or a
        ret

; bd_read: -> A = 0 bien, 1 error
x_bd_read:
        call bd_abs
        ld a,1
        ret c
        ld b,0
        CALL0 rec_ptr
        ld a,1
        ret c
        ld de,RECBUF
        ld bc,128
        ldir
        ld hl,RECBUF
        ld de,(BD_DMA)
        ld bc,128
        ld a,d                  ; el bufer del BCB de CP/M 3 (FE00, en el
        cp high ALVCOPY         ; puente): ahi si se puede (copy_out no
        jr nz,.u                ; escribe de FC06 en adelante)
        ld a,e
        cp 81h
        jr nc,.u
        CALL0 copy_outk
        xor a
        ret
.u:     CALL0 copy_out
        xor a
        ret

; bd_write: C = tipo (1 = directorio) -> A
x_bd_write:
        push bc
        ld de,(BD_DMA)
        ld hl,RECBUF
        ld bc,128
        CALL0 copy_in
        call bd_abs
        pop bc
        ld a,1
        ret c
        ld a,(FTYPE)
        cp 2
        ld a,1
        ret z                   ; la flash no
        push bc
        ld b,0
        CALL0 rec_ptr
        pop bc
        ld a,1
        ret c
        ex de,hl
        ld hl,RECBUF
        push bc
        ld bc,128
        ldir
        CALL0 dirty_ix
        pop bc
        ld a,c
        cp 1
        jr nz,.nd
        push ix
        pop hl
        ld a,h
        or l
        jr z,1F
        CALL0 slot_flush
1:
.nd:    ld a,(FDRV)             ; el vector de asignacion se vuelve a armar
        CALL0 unlog_drv
        xor a
        ret

; ---------------------------------------------------------------------------
;  NVRAM del DS1307 (16 bytes desde el registro 8, como ZIOS: suma en el 15)
nv_read:
        ld c,8
        ld b,16
        ld hl,NVBUF
        CALL0 rtc_rdn
        ret c
        call nv_sum
        cp (hl)
        ret z
        ; no es valida: valores por omision
        ld hl,NVBUF
        ld (hl),0Fh
        inc hl
        ld b,15
.z:     ld (hl),0
        inc hl
        djnz .z
        or a
        ret
nv_sum: ld hl,NVBUF
        ld b,15
        ld c,0
.s:     ld a,(hl)
        inc hl
        cpl
        add a,c
        ld c,a
        djnz .s
        ret
nv_write:
        call nv_sum
        ld (hl),a
        ld c,8
        ld b,16
        ld hl,NVBUF
        CALL0 rtc_wrn
        ret

; nv_apply: velocidades y reloj de la NVRAM (al arrancar)
x_nv_apply:
        in a,(IN64)             ; interruptores de arranque en 11: los de siempre
        and 60h
        cp 60h
        ret z
        call nv_read
        ret c
        ld a,(NVBUF+5)
        and 1
        ld (CLK2X),a
        ld a,(NVBUF+3)
        or a
        jr z,.a
        CALL0 ctc0_set
.a:     ld a,(NVBUF+1)
        or a
        ld c,SIOA_C
        jr z,1F
        CALL0 sio_wr4
1:
        ld a,(NVBUF+2)
        or a
        ld c,SIOB_C
        jr z,1F
        CALL0 sio_wr4
1:
        ret

baud_tab:                       ; WR4, constante del CTC (0 = sin CTC)
        db 84h, 0               ; 0: 230400
        db 0C4h, 0              ; 1: 115200
        db 44h, 3               ; 2: 9600
        db 44h, 6               ; 3: 4800
        db 44h, 12              ; 4: 2400
        db 44h, 24              ; 5: 1200
        db 44h, 48              ; 6: 600
        db 44h, 96              ; 7: 300

; 96h setbaud: E = canal (0 A, 1 B), D = velocidad (0-7). Se guarda en la NVRAM
x_setbaud:
        ld a,d
        cp 8
        ld hl,0FFFFh
        ret nc
        push de
        call nv_read
        pop de
        ld hl,0FFFFh
        ret c
        ld l,d
        ld h,0
        add hl,hl
        ld bc,baud_tab
        add hl,bc
        ld b,(hl)               ; WR4
        inc hl
        ld c,(hl)               ; CTC
        ld a,e
        and 1
        ld e,a
        ld d,0
        ld hl,NVBUF+1
        add hl,de
        ld (hl),b
        ld a,e
        inc a                   ; bit del canal: 1 o 2
        ld d,a
        ld a,c
        or a
        ld a,(NVBUF+6)
        jr z,.nc
        or d
        ld (NVBUF+6),a
        ld a,c
        ld (NVBUF+3),a
        push bc
        push de
        CALL0 ctc0_set
        pop de
        pop bc
        jr .w
.nc:    ld a,d
        cpl
        ld d,a
        ld a,(NVBUF+6)
        and d
        ld (NVBUF+6),a
.w:     push bc
        push de
        call nv_write
        pop de
        pop bc
        ; la SIO, despues de que salga lo pendiente
        ld a,e
        push bc
        CALL0 tty_ptr
.dr:    ld a,(iy+TT_ACT)
        or a
        jr z,.go
        CALL0 yield
        jr .dr
.go:    ld hl,2000              ; el ultimo caracter
.dl:    dec hl
        ld a,h
        or l
        jr nz,.dl
        pop bc
        ld a,b
        ld c,(iy+TT_CTL)
        di
        CALL0 sio_wr4
        ei
        ld hl,0
        ret

; 97h nvread: los 16 bytes de la NVRAM al DMA
x_nvread:
        call nv_read
        ld hl,0FFFFh
        ret c
        ld hl,NVBUF
        ld bc,16
        CALL0 to_dma
        ret

; ---------------------------------------------------------------------------
; 98h reboot: todo a la SD y arranque de nuevo desde la flash
x_reboot:
        CALL0 rd_close
        CALL0 cache_sync
        ld iy,TTY0              ; que salga lo pendiente
.w:     ld a,(iy+TT_ACT)
        or a
        jr z,.go
        CALL0 yield
        jr .w
.go:    di
        ld hl,.tramp
        ld de,TRAMP2
        ld bc,.trend-.tramp
        ldir
        jp TRAMP2
.tramp: xor a
        out (PG0),a
        jp 0
.trend:

; ---------------------------------------------------------------------------
; zsys_try: si A: tiene ZOS.SYS (usuario 0) valido, lo carga en dos paginas
; de RAM y arranca desde ahi (nucleo y shell). Corre en init, al arrancar.
; ZOS.SYS = 16 KB de nucleo + 16 KB de shell + un registro: "ZOSSYS" y la
; suma de los 32 KB (2 bytes).
x_zsys_try:
        ld a,(FROMSYS)
        or a
        ret nz
        in a,(IN64)             ; interruptores en 11: solo la flash
        and 60h
        cp 60h
        ret z
        ld hl,KFCB
        ld (hl),1
        inc hl
        ld de,s_zsys
        ex de,hl
        ld bc,11
        ldir
        ex de,hl
        ld b,24
.z:     ld (hl),0
        inc hl
        djnz .z
        CALL0 f_open
        cp 0FFh
        ret z
        CALL0 alloc_page
        ret c
        ld (ZSK),a
        ld (ZSMAP),a
        CALL0 alloc_page
        jp c,.f1
        ld (ZSS),a
        ld (ZSMAP+1),a
        CALL0 alloc_page
        jp c,.f2
        ld (ZSK2),a
        ld (ZSMAP+2),a
        ld a,NOPAGE
        ld (ZSMAP+3),a
        ld hl,s_zload
        CALL0 kputs
        ; 385 registros: 0000-BFFF (nucleo, shell, segunda pagina) y el de la firma
        ld ix,(CURP)
        ld hl,ZSMAP
        ld (XMAP),hl
        ld hl,0
.rd:    ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        push hl
        CALL0 f_readseq_adv
        pop hl
        or a
        jp nz,.bad
        ld ix,(CURP)
        ld de,128
        add hl,de
        ld a,h
        cp 0C0h
        jr c,.rd
        ; el registro de la firma (DMA en C000: NOPAGE; queda en RECBUF)
        ld (ix+P_DMA),0
        ld (ix+P_DMA+1),0C0h
        ld a,1
        ld (RDKEEP),a
        CALL0 f_readseq_adv
        or a
        jp nz,.bad
        ld hl,RECBUF
        ld de,s_zmag
        ld b,6
.m:     ld a,(de)
        cp (hl)
        jp nz,.bad
        inc hl
        inc de
        djnz .m
        ld e,(hl)
        inc hl
        ld d,(hl)
        push de
        ld de,0                 ; suma de los 48 KB
        ld a,(ZSK)
        call .sum
        ld a,(ZSS)
        call .sum
        ld a,(ZSK2)
        call .sum
        pop hl
        or a
        sbc hl,de
        jp nz,.bad
        ld a,(ZSK)              ; el nucleo dice ZOS en 0080, la segunda pagina ZOS2 en 0
        CALL0 map2
        ld a,(8080h)
        cp 'Z'
        jp nz,.bad
        ld a,(ZSK2)
        CALL0 map2
        ld a,(8003h)
        cp '2'
        jp nz,.bad
        ; arranca: lo pendiente a la SD, la consola vacia
        CALL0 cache_sync
        ld iy,TTY0
.w:     ld a,(iy+TT_ACT)
        or a
        jr z,.go
        CALL0 yield
        jr .w
.go:    di
        ld hl,.tramp
        ld de,TRAMP2
        ld bc,.trend-.tramp
        ldir
        ld a,(ZSK2)
        ld i,a
        ld a,(ZSK)
        ld b,a
        ld a,(ZSS)
        ld c,a
        jp TRAMP2
.tramp: ld a,b
        out (PG0),a
        ld de,'Z'*256+'O'
        ld hl,'O'*256+'S'
        jp 0
.trend:
.bad:   ld hl,(CURP)
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        ld hl,s_zbad
        CALL0 kputs
        ld a,(ZSK2)
        CALL0 free_page
.f2:    ld a,(ZSS)
        CALL0 free_page
.f1:    ld a,(ZSK)
        CALL0 free_page
        ret
; .sum: A = pagina -> DE += suma de sus 16 KB
.sum:   CALL0 map2
        ld hl,8000h
.s:     ld a,(hl)
        add a,e
        ld e,a
        jr nc,$+3
        inc d
        inc hl
        bit 6,h
        jr z,.s
        ret

s_zsys: db "ZOS     SYS"
s_zmag: db "ZOSSYS"
; (los textos que imprime kputs estan en la pagina 0: kernel.asm)

; ---------------------------------------------------------------------------
; BDOS 155 (MP/M): la fecha del DS1307 en el formato de MP/M en (BPARAM):
; dias desde el 31/12/1977 (1 = 1/1/1978), hora, minutos y segundos en BCD
x_gettod:
        call tod_calc
        ld hl,0FFFFh
        ret c
        ld hl,TODBUF
        ld de,(BPARAM)
        ld bc,5
        CALL0 copy_out
        ld hl,0
        ret
; tod_calc: TODBUF = {dias desde 1978 (2), hora, minutos, segundos BCD}; carry si no hay reloj
tod_calc:
        CALL0 rtc_read
        ret c
        ; anio (2000 + AA), mes, dia en binario
        ld a,(RTCBUF+6)
        call .bin
        ld (TDY),a
        ld a,(RTCBUF+5)
        call .bin
        ld (TDM),a
        ld a,(RTCBUF+4)
        call .bin
        ld (TDD),a
        ; una fecha que no puede ser (el reloj puesto con basura): como sin reloj
        ld a,(TDY)
        cp 100
        ccf
        ret c
        ld a,(TDM)
        dec a
        cp 12
        ccf
        ret c
        ld a,(TDD)
        dec a
        cp 31
        ccf
        ret c
        ; dias de los anios completos desde 1978
        ld hl,0
        ld b,78                 ; 1978..1999: 22 anios
        ld c,0                  ; (siglo: 0 = 19xx)
.y:     ld a,b
        cp 100
        jr nz,.y1
        ld b,0
        inc c
.y1:    ld a,c
        or a
        jr z,.y2
        ld a,(TDY)
        cp b
        jr z,.ydone
.y2:    ld de,365
        ld a,b
        and 3
        jr nz,.y3
        inc de                  ; bisiesto (2000 tambien lo es)
.y3:    add hl,de
        inc b
        jr .y
.ydone: ; meses completos
        ld a,(TDM)
        ld b,a
        ld de,mdays
.m:     dec b
        jr z,.mdone
        ld a,(de)
        inc de
        add a,l
        ld l,a
        jr nc,.m
        inc h
        jr .m
.mdone: ld a,(TDM)              ; febrero bisiesto
        cp 3
        jr c,.d
        ld a,(TDY)
        and 3
        jr nz,.d
        inc hl
.d:     ld a,(TDD)
        add a,l
        ld l,a
        jr nc,$+3
        inc h
        ld (TODBUF),hl
        ld a,(RTCBUF+2)
        and 3Fh
        ld (TODBUF+2),a
        ld a,(RTCBUF+1)
        ld (TODBUF+3),a
        ld a,(RTCBUF)
        and 7Fh
        ld (TODBUF+4),a
        or a
        ret
.bin:   ld c,a                  ; BCD -> binario
        and 0Fh
        ld b,a
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and 0Fh
        ld c,a
        add a,a
        add a,a
        add a,c
        add a,a                 ; *10
        add a,b
        ret
mdays:  db 31,28,31,30,31,30,31,31,30,31,30,31

; ---------------------------------------------------------------------------
; E9h format: E = unidad (0-15). Deja el directorio vacio (E5).
; HL = 0 bien, FFFF si la unidad no existe, es de la flash o hay error de E/S
x_format:
        ld a,e
        push af
        CALL0 cache_sync
        pop af
        push af
        CALL0 unlog_drv         ; que se vuelva a leer despues
        pop af
        CALL0 fs_select
        jr c,.bad
        ld a,(FTYPE)
        cp 2
        jr z,.bad               ; la flash no
        xor a
        ld (IOERR),a
        ld hl,0
.l:     push hl
        CALL0 dir_ptr           ; HL = registro de las entradas HL..HL+3, IX = ranura
        jr c,.bad1
        ld d,h
        ld e,l
        inc de
        ld (hl),0E5h
        ld bc,127
        ldir
        CALL0 dirty_ix
        pop hl
        ld de,4
        add hl,de
        ex de,hl
        ld hl,(FDRM)
        or a
        sbc hl,de
        ex de,hl
        jr nc,.l                ; HL <= DRM
        ld hl,(FHWP)            ; nada usado
        ld (hl),0
        inc hl
        ld (hl),0
        CALL0 cache_sync
        ld a,(FDRV)
        CALL0 unlog_drv
        ld a,(IOERR)
        or a
        jr nz,.bad
        ld hl,0
        ret
.bad1:  pop hl
.bad:   ld hl,0FFFFh
        ret

; ---------------------------------------------------------------------------
; BDOS 99: truncar. KFCB = el FCB, r0-r2 (KFCB+33..35) = el registro que
; queda ultimo. A = 0 bien, FF si no hay archivo, el disco es de solo
; lectura o el registro esta despues del final. Las entradas que quedan
; despues se borran; en la que lo tiene, la extension, RC y los bloques que
; sobran se liberan. (IX queda como lo deja dsearch: dir_write la usa.)
x_ftrunc:                       ; (la unidad ya esta elegida y su DPB en TRDPB)
        CALL0 ro_check
        jp c,.bad
        call x_uluse
        jp c,.bad
        ld a,(KFCB+33)          ; TRRC = (r0 & 7F) + 1
        ld c,a
        and 7Fh
        inc a
        ld (TRRC),a
        ld a,(KFCB+35)          ; TRE = registro >> 7 (hasta 2047)
        and 3
        ld h,a
        ld a,(KFCB+34)
        ld l,a
        add hl,hl
        ld a,c
        rlca
        and 1
        or l
        ld l,a
        ld (TRE),hl
        ; pasada 1: alguna entrada cubre TRE y el registro existe
        xor a
        ld (TRF),a
        call .pat
        ld hl,0
.p1:    CALL0 dsearch
        jr c,.e1
        call .rng
        jr c,.n1
        jr nz,.n1
        ld hl,(TRX)             ; si TRE es la ultima de la entrada, RC alcanza
        ld de,(TRE)
        or a
        sbc hl,de
        jr nz,.cv
        ld hl,(SIDXP)
        ld de,15
        add hl,de
        ld a,(TRRC)
        dec a
        cp (hl)
        jr nc,.n1               ; despues del final
.cv:    ld a,1
        ld (TRF),a
.n1:    ld hl,(SIDX)
        inc hl
        jr .p1
.e1:    ld a,(TRF)
        or a
        jr z,.bad
        ; pasada 2: cambiar
        call .pat
        ld hl,0
.p2:    CALL0 dsearch
        jr c,.ok
        call .rng
        jr c,.del
        jr nz,.n2
        call .cut
        CALL0 dir_write
        jr .n2
.del:   ld (hl),0E5h            ; despues: se borra
        push hl
        CALL0 dir_write
        pop hl
        ld de,16
        add hl,de
        CALL0 free_map
.n2:    ld hl,(SIDX)
        inc hl
        jr .p2
.ok:    xor a
        ret
.bad:   ld a,0FFh
        ret

.pat:   CALL0 pat_from_kfcb     ; todas las extensiones del archivo
        ld a,'?'
        ld (PAT+12),a
        xor a
        ld (PATMODE),a
        ret

; .rng: HL = entrada -> TRX = su ultima extension logica. Carry si su primera
; (TRX sin los bits de EXM) va despues de TRE; Z si la cubre; si no, va antes.
; Conserva HL (y lo deja en SIDXP)
.rng:   ld (SIDXP),hl
        push hl
        ld de,12
        add hl,de
        ld a,(hl)               ; ex
        and 1Fh
        ld e,a
        inc hl
        inc hl
        ld a,(hl)               ; s2
        and 3Fh
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,0
        add hl,de
        ld (TRX),hl
        push hl
        ld a,(TRDPB+4)          ; la primera: TRX & ~EXM
        cpl
        pop hl
        and l
        ld l,a
        ld de,(TRE)
        ex de,hl
        or a
        sbc hl,de               ; TRE - primera
        jr c,.ra                ; la primera va despues: carry
        ld hl,(TRX)
        ld de,(TRE)
        or a
        sbc hl,de               ; TRX - TRE
        jr c,.rb                ; antes
        xor a                   ; Z: la cubre
        pop hl
        ret
.rb:    or 1                    ; NZ, NC
        pop hl
        ret
.ra:    pop hl
        scf
        ret

; .cut: HL = la entrada que cubre TRE: extension, RC y los bloques
.cut:   push hl
        ld a,(TRE)              ; ex = TRE & 1F, s2 = TRE >> 5
        and 1Fh
        ld de,12
        add hl,de
        ld (hl),a
        inc hl
        inc hl
        push hl
        ld hl,(TRE)
        add hl,hl
        add hl,hl
        add hl,hl               ; H = TRE >> 5
        ld a,h
        pop hl
        ld (hl),a
        inc hl
        ld a,(TRRC)
        ld (hl),a               ; RC
        ; registros en la entrada = (TRE - primera) * 128 + TRRC
        ld a,(TRDPB+4)          ; EXM
        ld hl,TRE
        and (hl)                ; (TRE - primera) = TRE & EXM
        ld h,a
        ld l,0
        srl h
        rr l                    ; * 128
        ld a,(TRRC)
        ld e,a
        ld d,0
        add hl,de
        ; bloques = (registros + BLM) >> BSH
        ld a,(TRDPB+2)          ; BSH
        ld b,a
        ld a,(TRDPB+3)          ; BLM
        ld e,a
        ld d,0
        add hl,de
.sh:    srl h
        rr l
        djnz .sh
        ld c,l                  ; C = bloques que quedan
        pop hl
        push hl
        ld de,16
        add hl,de               ; HL = mapa
        ld a,(FBIG)
        or a
        ld b,16
        jr z,.m8
        ld b,8
.m8:    ld a,b                  ; libera desde el indice C
        sub c
        jr c,.cd
        jr z,.cd
        ld b,a                  ; cuantos
        ld a,(FBIG)
        or a
        ld e,c
        ld d,0
        jr z,.o8
        sla e                   ; de a 2 bytes
.o8:    add hl,de
.fr:    push bc
        ld a,(FBIG)
        or a
        ld e,(hl)
        ld d,0
        ld (hl),0
        jr z,.f8
        inc hl
        ld d,(hl)
        ld (hl),0
.f8:    push hl
        CALL0 alv_clr
        pop hl
        inc hl
        pop bc
        djnz .fr
.cd:    ld hl,0
        ld (FRESH),hl
        pop hl
        ret

; ---------------------------------------------------------------------------
;  fechas de CP/M 3. INITDIR deja una entrada de fechas (SFCB, 21h) en cada
;  cuarta entrada del directorio: para cada una de las 3 de antes, 10 bytes
;  desde +1: fecha 1 (creacion o acceso, 4: dias desde 1978, hora y minutos
;  BCD), fecha 2 (cambio, 4), modo de clave (1) y uno libre. La etiqueta (20h)
;  dice cuales se llevan: bit 4 creacion, 5 cambio, 6 acceso (bit 0: existe).
;  Las fechas van con la entrada de la extension 0 del archivo.

; sf_field: HL = indice de una entrada -> HL = sus 10 bytes en la SFCB, IX =
; ranura. Carry si no hay SFCB (el disco no paso por INITDIR) o error
sf_field:
        ld a,l
        and 3
        push af
        ld a,l
        or 3
        ld l,a
        CALL0 dir_ptr
        pop de
        ret c
        ld a,(hl)
        cp 21h
        scf
        ret nz
        ld a,d                  ; 1 + n*10
        add a,a
        ld e,a
        add a,a
        add a,a
        add a,e
        inc a
        ld e,a
        ld d,0
        add hl,de
        or a
        ret

; x_stamp: A = 1 se creo (KFCB recien hecho, SIDX), 2 se escribio (busca la
; extension 0), 3 se abrio (SIDX). Solo con fechas en la etiqueta (stamp).
; Conserva SIDX
x_stamp:
        ld (STOP),a
        ld hl,(SIDX)
        ld (STSIDX),hl
        cp 2
        jr z,.w
        ld a,(KFCB+14)          ; crear y abrir: solo la extension 0
        and 3Fh
        jr nz,.r
        ld a,(STOP)
        cp 1
        ld a,(KFCB+12)
        jr z,.e0
        ld a,(SDTMP)            ; abrir: la extension pedida
.e0:    and 1Fh
        jr nz,.r
        jr .go
.w:     CALL0 pat_from_kfcb     ; se escribio: la entrada de la extension 0
        xor a
        ld (PAT+12),a
        ld (PAT+14),a
        ld (PATMODE),a
        ld hl,0
        CALL0 dsearch
        jr c,.r
.go:    call tod_calc
        jr c,.r                 ; sin reloj: sin fechas
        ld hl,(SIDX)
        call sf_field
        jr c,.r
        ld iy,(FDT)
        ld a,(STOP)
        cp 2
        jr z,.upd
        cp 3
        jr z,.acc
        ; se creo: fecha 1 (creacion o acceso, si se llevan), lo demas en 0
        push hl
        ld b,10
.z:     ld (hl),0
        inc hl
        djnz .z
        pop hl
        ld a,(iy+DT_LBL)
        and 50h
        jr z,.wr
        jr .put
.acc:   ld a,(iy+DT_LBL)
        and 40h
        jr z,.r
        jr .put
.upd:   ld a,(iy+DT_LBL)
        and 20h
        jr z,.r
        inc hl
        inc hl
        inc hl
        inc hl
.put:   ex de,hl
        ld hl,TODBUF
        ld bc,4
        ldir
.wr:    CALL0 dir_write
.r:     ld hl,(STSIDX)
        ld (SIDX),hl
        ret

; x_rstamp: BDOS 102. KFCB = el archivo -> KFCB+24..31 sus dos fechas,
; KFCB+12 el modo de clave (en 0 si no hay fechas). A = 0, o FF si no esta
x_rstamp:
        ld a,(KFCB+12)          ; (la extension pedida no importa)
        push af
        CALL0 pat_from_kfcb
        xor a
        ld (PAT+12),a
        ld (PAT+14),a
        ld (PATMODE),a
        ld hl,KFCB+24
        ld b,8
.z:     ld (hl),a
        inc hl
        djnz .z
        pop af
        ld (KFCB+12),a
        ld hl,0
        CALL0 dsearch
        ld a,0FFh
        ret c
        ld hl,(SIDX)
        call sf_field
        ld a,0
        ld (KFCB+12),a
        ret c                   ; sin SFCB: en 0
        ld de,KFCB+24
        ld bc,8
        ldir
        ld a,(hl)
        ld (KFCB+12),a
        xor a
        ret

; x_slabel: BDOS 100. KFCB = {unidad, nombre de la etiqueta, byte (+12)}.
; Crea la etiqueta o la cambia. Las fechas solo si el disco tiene SFCB.
; A = 0, o FF si no hay lugar o hay error
x_slabel:
        ld ix,(CURP)            ; DMA: 0-7 la clave de ahora, 8-15 la nueva
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,PWOLD
        ld bc,16
        CALL0 copy_in
        ld a,(KFCB+12)
        or 1                    ; existe (en el FCB, el bit 0 pide poner la
        and 0F1h                ; clave nueva; el 7: pedir claves en el disco)
        ld (LBLN),a
        and 70h
        jr z,.s1
        ld hl,0                 ; fechas: ¿paso por INITDIR?
        call sf_field
        jr nc,.s1
        ld a,(LBLN)
        and 8Fh
        ld (LBLN),a
.s1:    call tod_calc
        jr nc,.s2
        ld hl,TODBUF            ; sin reloj: fecha en 0
        ld b,5
.zt:    ld (hl),0
        inc hl
        djnz .zt
.s2:    ld a,20h                ; ¿ya hay etiqueta?
        ld (PAT),a
        ld hl,PAT+1
        ld b,12
.q:     ld (hl),'?'
        inc hl
        djnz .q
        xor a
        ld (PATMODE),a
        ld hl,0
        CALL0 dsearch
        jr nc,.have
        ld a,2                  ; no: una entrada libre
        ld (PATMODE),a
        ld hl,0
        CALL0 dsearch
        jr c,.bad
        push hl
        ld (hl),20h
        inc hl
        ld b,31
.zl:    ld (hl),0
        inc hl
        djnz .zl
        pop hl
        push hl
        ld de,24                ; fecha de creacion de la etiqueta
        add hl,de
        ex de,hl
        ld hl,TODBUF
        ld bc,4
        ldir
        pop hl
        ; el limite del directorio, si la entrada va mas alla (como f_make2)
        push hl
        ld hl,(FHWP)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld bc,(SIDX)
        ld a,c
        or 3
        ld c,a
        inc bc
        ex de,hl
        or a
        sbc hl,bc
        jr nc,.hw
        ex de,hl
        ld (hl),b
        dec hl
        ld (hl),c
.hw:    pop hl
.have:  call x_lblpw            ; si la etiqueta tiene clave, la del DMA
        jr c,.bad
        push hl                 ; nombre y byte
        inc hl
        ex de,hl
        ld hl,KFCB+1
        ld bc,11
        ldir
        ld a,(LBLN)
        ld (de),a
        pop hl
        ld a,(KFCB+12)          ; bit 0: la clave nueva (DMA 8-15)
        rra
        call c,pw_enc
        push hl
        ld de,28                ; fecha de cambio
        add hl,de
        ex de,hl
        ld hl,TODBUF
        ld bc,4
        ldir
        pop hl
        CALL0 dir_write
        jr c,.bad
        ld iy,(FDT)
        ld a,(LBLN)
        ld (iy+DT_LBL),a
        xor a
        ret
.bad:   ld a,0FFh
        ret

; ---------------------------------------------------------------------------
; F1h sread: lo que queda del registro de la entrada redirigida (prog < archivo,
; a | b), hasta 128 bytes, al DMA, de una sola llamada (la BDOS 1 da uno por
; llamada: WC < archivo tardaba 4 veces lo que WC archivo). HL = cuantos; 0 al
; final (el 1Ah no se pasa); FFFFh si la entrada no esta redirigida.
x_sread:
        ld ix,(CURP)
        bit RF_IN,(ix+P_RDF)
        ld hl,0FFFFh
        ret z
        bit RF_EOF,(ix+P_RDF)
        ld hl,0
        ret nz
        ld a,(ix+P_RDIC)
        cp 128
        jr c,.have
        CALL0 rd_getc           ; lee el registro siguiente (y da su primer byte)
        cp 1Ah
        ld hl,0
        ret z
        ld ix,(CURP)
        dec (ix+P_RDIC)         ; ese byte va con los demas
.have:  ld e,(ix+P_RDIC)
        ld d,0
        push de
        CALL0 rd_base           ; el registro esta en la ventana 2
        pop de
        add hl,de
        ld de,RO_IBUF
        add hl,de
        ld ix,(CURP)
        ld a,128
        sub (ix+P_RDIC)
        ld c,a
        ld b,0
        ld de,RECBUF            ; a la ventana 1 (el DMA tambien usa la 2)
        ldir
        ld (ix+P_RDIC),128      ; el registro queda leido
        ld hl,RECBUF            ; hasta el 1Ah, si lo hay
        ld b,a
        ld c,0
.s:     ld a,(hl)
        cp 1Ah
        jr z,.eof
        inc hl
        inc c
        djnz .s
        jr .out
.eof:   set RF_EOF,(ix+P_RDF)
.out:   ld b,0
        ld a,c
        or a
        ld hl,0
        ret z
        push bc
        ld hl,RECBUF
        CALL0 to_dma
        pop hl
        ret
