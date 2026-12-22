; ============================================================================
;  I2C por el latch de 64h/65h y reloj DS1307 (68h)
;  Escribir en 64h baja SCL, en 65h la sube; bit1 = SDA, bit0 = paginacion.
; ============================================================================
        MACRO IDLY
        ex (sp),hl
        ex (sp),hl
        ENDM

i2c_start:                      ; desde reposo (SCL=1, SDA=1)
        ld a,03h
        out (L65),a
        IDLY
        ld a,01h
        out (L65),a             ; SDA baja con SCL alto
        IDLY
        out (L64),a             ; SCL baja
        IDLY
        ret

i2c_stop:
        ld a,01h
        out (L64),a
        IDLY
        out (L65),a
        IDLY
        ld a,03h
        out (L65),a
        IDLY
        ret

; i2c_wbyte: A = byte. Devuelve Z si hubo ACK
i2c_wbyte:
        ld c,a
        ld b,8
.l:     ld a,c
        rlca
        ld c,a
        and 01h
        add a,a
        or 01h                  ; bit1 = dato
        out (L64),a
        IDLY
        out (L65),a
        IDLY
        out (L64),a
        djnz .l
        ld a,03h                ; suelta SDA para el ACK
        out (L64),a
        IDLY
        out (L65),a
        IDLY
        in a,(IN64)
        ld b,a
        ld a,03h
        out (L64),a
        IDLY
        ld a,b
        and 02h
        ret

; i2c_rbyte: A = bytes que quedan despues de este (0 = NACK). Devuelve A
i2c_rbyte:
        push af
        ld b,8
        ld c,0
.l:     ld a,03h
        out (L64),a
        IDLY
        out (L65),a
        IDLY
        in a,(IN64)
        and 02h
        add a,0FFh              ; carry = bit
        rl c
        djnz .l
        ld a,03h
        out (L64),a
        pop af
        or a
        ld a,03h                ; NACK
        jr z,.ack
        ld a,01h                ; ACK: SDA bajo
.ack:   out (L64),a
        IDLY
        out (L65),a
        IDLY
        out (L64),a
        IDLY
        ld a,03h
        out (L64),a
        ld a,c
        ret

; rtc_read: los 7 registros del reloj en RTCBUF. Carry si no responde
rtc_read:
        ld c,0
        ld b,7
        ld hl,RTCBUF
; rtc_rdn: C = registro, B = cuantos, HL = destino
rtc_rdn:                        ; (con las interrupciones andando: solo el nucleo toca
                                ; el latch y el I2C aguanta cualquier espera; con DI
                                ; eran 2 ms y la SIO perdia caracteres; 1.0.5)
        push hl
        push bc
        call i2c_start
        ld a,0D0h
        call i2c_wbyte
        pop bc
        push bc
        jr nz,.err
        ld a,c
        call i2c_wbyte
        jr nz,.err
        call i2c_start          ; repetido
        ld a,0D1h
        call i2c_wbyte
        jr nz,.err
        pop bc
        pop hl
        ld e,b
.r:     dec e
        ld a,e
        push hl
        push de
        call i2c_rbyte
        pop de
        pop hl
        ld (hl),a
        inc hl
        inc e
        dec e
        jr nz,.r
        call i2c_stop
        or a
        ret
.err:   pop bc
        pop hl
        call i2c_stop
        scf
        ret

; rtc_write: los 7 registros del reloj desde RTCBUF
rtc_write:
        ld c,0
        ld b,7
        ld hl,RTCBUF
; rtc_wrn: C = registro, B = cuantos, HL = origen
rtc_wrn:
        push hl
        push bc
        call i2c_start
        ld a,0D0h
        call i2c_wbyte
        pop bc
        pop hl
        jr nz,.err
        push hl
        push bc
        ld a,c
        call i2c_wbyte
        pop bc
        pop hl
        ld e,b
.w:     ld a,(hl)
        push hl
        push de
        call i2c_wbyte
        pop de
        pop hl
        inc hl
        dec e
        jr nz,.w
        call i2c_stop
        or a
        ret
.err:   call i2c_stop
        scf
        ret

; show_date: "2026-11-10 18:53:00"
show_date:
        call rtc_read
        ret c
        ld hl,s_date
        call kputs
        call date_str           ; en XBUF
        ld hl,XBUF
        call kputs
        jp kcrlf

; date_str: RTCBUF -> XBUF "AAAA-MM-DD HH:MM:SS" con 0 al final
date_str:
        ld de,XBUF
        ld a,'2'
        ld (de),a
        inc de
        ld a,'0'
        ld (de),a
        inc de
        ld a,(RTCBUF+6)
        call .bcd
        ld a,'-'
        ld (de),a
        inc de
        ld a,(RTCBUF+5)
        call .bcd
        ld a,'-'
        ld (de),a
        inc de
        ld a,(RTCBUF+4)
        call .bcd
        ld a,' '
        ld (de),a
        inc de
        ld a,(RTCBUF+2)
        and 3Fh
        call .bcd
        ld a,':'
        ld (de),a
        inc de
        ld a,(RTCBUF+1)
        call .bcd
        ld a,':'
        ld (de),a
        inc de
        ld a,(RTCBUF)
        and 7Fh
        call .bcd
        xor a
        ld (de),a
        ret
.bcd:   push af
        rrca
        rrca
        rrca
        rrca
        and 0Fh
        add a,'0'
        ld (de),a
        inc de
        pop af
        and 0Fh
        add a,'0'
        ld (de),a
        inc de
        ret

s_date: db "Time: ",0
