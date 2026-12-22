; ============================================================================
;  ZOS - partes de ext que van en la pagina 0 (caminos rapidos)
; ============================================================================
; dirty_ix: marca sucia la ranura IX (nada si IX = 0: flash o RAM)
dirty_ix:
        push hl
        push ix
        pop hl
        ld a,h
        or l
        pop hl
        ret z
        set 6,(ix+3)
        res 4,(ix+3)            ; (no es de un .$$$)
        jp mark_dirty

; ---------------------------------------------------------------------------
; 94h rawread: DE = {bufer, cuantos, espera en tics} -> HL = leidos.
; Lee del teclado de la consola del proceso, sin eco ni Ctrl-C (para XFER)
n_rawread:
        call bin_on
        ld bc,6
        push de
        ld hl,RECBUF
        call copy_in
        pop de
        ld hl,(RECBUF)
        ld (RRP),hl
        ld hl,(RECBUF+2)
        ld (RRC),hl             ; (no en RECBUF: se duerme en medio)
        ld hl,(TICKS)
        ld de,(RECBUF+4)
        add hl,de
        ld (RRDL),hl
        ld hl,0
        ld (RRN),hl
.l:     ld hl,(RRC)
        ld a,h
        or l
        jp z,.done
        ; junta lo que hay en el anillo (hasta 100 bytes)
        ld de,RECBUF+8
        ld b,0
.g:     ld a,b
        cp 100
        jr nc,.got
        push hl
        ld hl,(RRC)
        ld a,l
        sub b
        ld l,a
        ld a,h
        sbc a,0
        or l
        pop hl
        jr z,.got
        push de
        push bc
        call cur_tty
        call tty_avail
        pop bc
        pop de
        jr z,.got
        push de
        push bc
        call tty_getc
        pop bc
        pop de
        ld (de),a
        inc de
        inc b
        jr .g
.got:   ld a,b
        or a
        jr z,.wait
        ld c,b
        ld b,0
        push bc
        ld hl,RECBUF+8
        ld de,(RRP)
        call copy_out
        pop bc
        ld hl,(RRP)
        add hl,bc
        ld (RRP),hl
        ld hl,(RRN)
        add hl,bc
        ld (RRN),hl
        ld hl,(RRC)
        or a
        sbc hl,bc
        ld (RRC),hl
        jr .l
.wait:  ld hl,(TICKS)
        ld de,(RRDL)
        or a
        sbc hl,de
        bit 7,h
        jr z,.done              ; se acabo el tiempo
        ld ix,(CURP)
        bit PF_KILL,(ix+P_FLAGS)
        jr nz,.done
        di
        call cur_tty
        call tty_avail
        jr nz,.again
        ld hl,(TICKS)           ; mira la consola en cada tic: el plazo es ya
        ld (TNEXT),hl
        ld hl,TSLEEP
        inc (hl)
        ld hl,TICKS
        call sleep
        ld hl,TSLEEP
        dec (hl)
.again: ei
        jp .l
.done:  ld hl,(RRN)
        ret

; bin_on: el proceso pasa a E/S binaria (sin Ctrl-C ni teclas de consola virtual)
bin_on: ld ix,(CURP)
        set PF_BIN,(ix+P_FLAGS)
        ld a,(ix+P_PID)
        ld (VCNOF),a
        ret

; 95h rawwrite: DE = {bufer, cuantos} -> a la consola, tal cual
n_rawwrite:
        call bin_on
        ld hl,RECBUF
        ld bc,4
        call copy_in
        ld hl,(RECBUF)
        ld (RRP),hl             ; (de a uno desde el programa: tty_putc puede
        ld hl,(RECBUF+2)        ; dormir y RECBUF es de todos)
        ld (RRC),hl
.l:     ld hl,(RRC)
        ld a,h
        or l
        ret z
        dec hl
        ld (RRC),hl
        ld de,(RRP)
        call ufetch
        inc de
        ld (RRP),de
        ld c,a
        call cur_tty
        call tty_putc
        jr .l

; ctc0_set: A = constante del canal 0 (reloj de la SIO para 9600 o menos)
ctc0_set:
        push af
        ld a,07h                ; temporizador, /16, sin interrupcion
        out (CTC0),a
        pop af
        out (CTC0),a
        ret

; sio_wr4: A = WR4, C = control del canal
sio_wr4:
        ld b,a
        ld a,4
        out (c),a
        out (c),b
        ld a,3
        out (c),a
        ld a,0C1h
        out (c),a
        ld a,5
        out (c),a
        ld a,0EAh
        out (c),a
        ret

