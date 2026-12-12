; ============================================================================
;  ZOS - escritura de la cache en tramos (1.0.4). En la segunda pagina.
;
;  slot_flush (pagina 0) viene aca con una ranura sucia. Se buscan las
;  ranuras sucias de la misma tarjeta con los bloques de antes y de despues
;  (un archivo que se escribe de seguido ocupa bloques seguidos) y el tramo
;  entero va con una sola CMD25 (varios bloques: FCh + datos por bloque, FDh
;  al final). Con un solo bloque, o si la tarjeta no esta iniciada, o si la
;  CMD25 falla, cada bloque va como antes por sd_wr (CMD24, con su reintento).
;
;  La tarjeta graba los bloques de una CMD25 de corrido: en la placa la
;  espera por bloque (SDBSY en MEM) es mucho menor que con una CMD24 cada uno.
; ============================================================================
RF_MAX  equ 64                  ; bloques por tramo (32 KB)

; x_flush: IX = ranura sucia. Conserva IX
x_flush:
        push ix
        ld a,(KW2)
        ld (RFKW2),a
        ld a,(ix+3)
        and 3
        ld (RFDEV),a
        ld a,(ix+0)
        ld (RFLBA),a
        ld a,(ix+1)
        ld (RFLBA+1),a
        ld a,(ix+2)
        ld (RFLBA+2),a
        ; el principio del tramo: hacia atras mientras el bloque anterior
        ; este sucio en la cache (hay a lo sumo 512 ranuras)
.bk:    push ix
        call rf_dec
        call rf_find
        jr c,.bkx
        pop de                  ; (la anterior ya no hace falta)
        jr .bk
.bkx:   pop ix
        call rf_inc
.ini:   ; IX = el primero, RFLBA = su bloque. Si no hay siguiente: CMD24
        ld a,(RFDEV)            ; tarjeta sin iniciar: sd_wr la inicia
        ld e,a
        ld d,0
        ld hl,SDOK
        add hl,de
        ld a,(hl)
        or a
        jp z,.uno
        push ix
        call rf_inc
        call rf_find
        sbc a,a                 ; FF: no hay siguiente
        push af
        call rf_dec
        pop af
        pop ix
        or a
        jr z,.multi
.uno:   call rf_one
        jp .x

.multi: ld hl,(RFLBA)
        ld (SDLBA),hl
        ld a,(RFLBA+2)
        ld (SDLBA+2),a
        xor a
        ld (SDLBA+3),a
        ld a,(RFDEV)
        ld c,a
        CALL0 sd_addr
        ld a,(RFDEV)
        CALL0 sd_sel
        ld a,25
        CALL0 sd_cmd
        or a
        jp nz,.fail             ; no la acepta: de a uno
        call rf_rx
        ld b,RF_MAX
.blk:   push bc
        res 6,(ix+3)
        ld a,(ix+6)
        ld (KW2),a
        out (PG2),a
        ld h,(ix+7)
        ld l,0
        ld a,0FCh               ; un bloque mas
        call rf_tx
        ld b,0
.byte:  ld a,(hl)
        inc hl
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        ld a,(hl)
        inc hl
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        djnz .byte
        ld a,0FFh               ; CRC
        call rf_tx
        ld a,0FFh
        call rf_tx
        call rf_rx              ; respuesta: xxx00101
        and 1Fh
        cp 05h
        jr nz,.berr
        call rf_busy
        jr c,.berr
        ld hl,SDWR
        CALL0 inc32
        pop bc
        call rf_inc             ; el siguiente
        call rf_find
        jr c,.end
        dec b
        jp nz,.blk
        call .stop              ; RF_MAX bloques: otra CMD25 desde este
        jp nc,.multi
        jr .fail0
.end:   call .stop
        jr nc,.x
        jr .fail0               ; (los bloques ya se aceptaron: solo se reinicia)
.stop:  ld a,0FDh               ; fin de los datos
        call rf_tx
        call rf_rx              ; (un byte antes de la espera)
        call rf_busy
        push af
        call rf_desel
        pop af
        ret
.berr:  pop bc
        set 6,(ix+3)            ; este sigue sucio
.fail:  call rf_desel           ; la tarjeta se reinicia en el proximo sd_wr
        call rf_unok
        ; y lo que queda del tramo, de a uno (sd_wr reintenta y avisa)
.rest:  call rf_one
        call rf_inc
        call rf_find
        jr nc,.rest
        jr .x
.fail0: call rf_unok
.x:     ld a,(RFKW2)
        ld (KW2),a
        out (PG2),a
        pop ix
        ret

; rf_one: IX = ranura -> por sd_wr (CMD24), como slot_flush antes de la 1.0.4
rf_one: bit 6,(ix+3)
        ret z
        res 6,(ix+3)
        ld a,(ix+6)
        ld (KW2),a
        out (PG2),a
        ld h,(ix+7)
        ld l,0
        ld a,(ix+0)
        ld (SDLBA),a
        ld a,(ix+1)
        ld (SDLBA+1),a
        ld a,(ix+2)
        ld (SDLBA+2),a
        xor a
        ld (SDLBA+3),a
        ld a,(ix+3)
        and 3
        ld c,a
        CALL0 sd_wr
        ret nc
        ld a,1
        ld (FERR),a
        set 6,(ix+3)            ; sigue sucio: se reintenta despues
        ret

; rf_find: RFDEV/RFLBA -> IX = su ranura, si esta valida y sucia. Carry si no
rf_find:
        ld a,(RFLBA)
        ld hl,RFLBA+1
        xor (hl)
        inc hl
        xor (hl)
        ld hl,RFDEV
        xor (hl)
        ld l,a
        ld h,0
        add hl,hl
        ld de,HASH
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(RFDEV)
        or 0C0h                 ; valida y sucia, de esa tarjeta
        ld c,a
.walk:  ld a,d
        or e
        scf
        ret z
        push de
        pop ix
        ld a,(ix+3)
        and 0C3h
        cp c
        jr nz,.nx
        ld hl,(RFLBA)
        ld a,(ix+0)
        cp l
        jr nz,.nx
        ld a,(ix+1)
        cp h
        jr nz,.nx
        ld a,(RFLBA+2)
        cp (ix+2)
        ret z                   ; (NC)
.nx:    ld e,(ix+4)
        ld d,(ix+5)
        jr .walk

rf_inc: ld hl,(RFLBA)
        inc hl
        ld (RFLBA),hl
        ld a,h
        or l
        ret nz
        ld hl,RFLBA+2
        inc (hl)
        ret
rf_dec: ld hl,(RFLBA)
        ld a,h
        or l
        dec hl
        ld (RFLBA),hl
        ret nz
        ld hl,RFLBA+2
        dec (hl)
        ret

; rf_busy: espera que la tarjeta termine de grabar (las vueltas a SDBSY).
; Carry si no termina
rf_busy:
        ld bc,0
.l:     call rf_rx
        or a
        jr nz,.ok
        dec bc
        ld a,b
        or c
        jr nz,.l
        scf
        ret
.ok:    ld hl,0
        or a
        sbc hl,bc
        ld de,SDBSY
        CALL0 addst
        or a
        ret

; rf_unok: la tarjeta de RFDEV, a iniciar de nuevo
rf_unok:
        ld a,(RFDEV)
        ld e,a
        ld d,0
        ld hl,SDOK
        add hl,de
        ld (hl),0
        ret

rf_desel:
        ld a,LATCH_IDLE
        out (L65),a
        ; (sigue en rf_rx: 8 relojes para soltar MISO)
; rf_rx: -> A. Conserva BC, HL (copias de spi_rx / spi_tx en esta pagina)
rf_rx:  push de
        ld d,1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        ld a,e
        pop de
        ret
rf_tx:  SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        ret
