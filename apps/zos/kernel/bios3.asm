; ============================================================================
;  ZOS - la BIOS de CP/M 3, entradas 17-32 (segunda pagina; las llama k_bios)
;  -> HL (A = L)
;   17 CONOST, 19 AUXOST  listo (FF)
;   18 AUXIST             FF si hay algo de la SIO B
;   20 DEVTBL             la tabla de dispositivos (CRT, SIOB)
;   21 DEVINI, 23 MULTIO, 27 SELMEM, 28 SETBNK, 29 XMOVE, 30 USERF  nada
;   22 DRVTBL             FFFF: no hay tabla de unidades
;   24 FLUSH              escribe lo pendiente en la SD
;   25 MOVE               BC bytes de DE a HL (en la memoria del programa)
;   26 TIME               C = 0: la fecha y la hora al SCB (+58)
; ============================================================================
x_bioshi:
        cp 17
        jr z,.ff
        cp 19
        jr z,.ff
        cp 18
        jr z,.aist
        cp 20
        jr z,.dtbl
        cp 22
        jr z,.drv
        cp 24
        jr z,.flush
        cp 25
        jr z,.move
        cp 26
        jr z,.time
        ld hl,0
        ret
.ff:    ld hl,0FFh
        ret
.aist:  ld hl,TTY1+TT_RXT
        di
        ld a,(TTY1+TT_RXH)
        sub (hl)                ; cabeza - cola
        ei
        ld hl,0
        ret z
        ld l,0FFh
        ret
.dtbl:  ld hl,sh_devtbl
        ret
.drv:   ld hl,0FFFFh
        ret
.flush: CALL0 cache_sync
        ld hl,0
        ret
.time:  ld a,c
        or a
        jr nz,.t0
        call tod_calc
        jr c,.t0
        ld hl,TODBUF
        ld de,SCB+58h
        ld bc,5
        ldir
.t0:    ld hl,0
        ret
; MOVE: de a 128 por RECBUF (DE origen, HL destino, BC cuantos)
.move:  ld a,b
        or c
        jr z,.t0
        ld (TMPW),bc            ; (lo que falta)
.ml:    ld bc,(TMPW)
        ld a,b
        or a
        jr nz,.m128
        ld a,c
        cp 128
        jr c,.mn
.m128:  ld bc,128
.mn:    push bc
        push hl
        push de
        ld hl,RECBUF
        CALL0 copy_in           ; DE (programa) -> RECBUF
        pop de
        pop hl
        pop bc
        push bc
        push hl
        push de
        ex de,hl                ; DE = destino
        ld hl,RECBUF
        CALL0 copy_out
        pop de
        pop hl
        pop bc
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        push hl
        ld hl,(TMPW)
        or a
        sbc hl,bc
        ld (TMPW),hl
        ld a,h
        or l
        pop hl
        jr nz,.ml
        ld hl,0
        ret
