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
;
;  Desde la 1.0.5 el tramo se da por escrito solo cuando la tarjeta termina y
;  la CMD13 dice que no hubo errores: la respuesta a cada bloque solo dice que
;  llego bien, y una tarjeta que falla al grabar no avisaba. Si algo falla,
;  todos los bloques de esa CMD25 vuelven a quedar sucios y van de a uno.
;  Con RFMX (sync_due) no pasa de tantos bloques: lo demas sigue sucio.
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
        ld hl,(RFLBA)           ; donde empieza esta CMD25
        ld (RFST),hl
        ld a,(RFLBA+2)
        ld (RFST+2),a
        xor a
        ld (RFCNT),a
        ld a,(RFMX)
        ld b,a
        or a
        jr nz,.blk
        ld b,RF_MAX
.blk:   push bc
        res 6,(ix+3)
        ld hl,RFCNT
        inc (hl)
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
        call .stop              ; el maximo de bloques: otra CMD25 desde este
        jr c,.fail
        ld a,(RFMX)
        or a
        jp z,.multi
        jr .x
.end:   call .stop
        jr nc,.x
        jr .fail
.stop:  ld a,0FDh               ; fin de los datos
        call rf_tx
        call rf_rx              ; (un byte antes de la espera)
        call rf_busy
        push af
        call rf_desel
        pop af
        ret c
        ld a,(RFDEV)
        jp x_sdstat             ; (carry: hubo un error al grabar)
.berr:  pop bc
.fail:  call rf_desel           ; la tarjeta se reinicia en el proximo sd_wr
        call rf_unok
        ld hl,(RFST)            ; lo de esta CMD25, sucio otra vez
        ld (RFLBA),hl
        ld a,(RFST+2)
        ld (RFLBA+2),a
        ld a,(RFCNT)
        or a
        jr z,.rest              ; (no la acepto: IX sigue en el primero)
        ld b,a
.re:    push bc
        ld a,(RFDEV)
        or 80h                  ; valida, sucia o no
        call rf_findc
        jr c,.re1
        set 6,(ix+3)
.re1:   call rf_inc
        pop bc
        djnz .re
        ld hl,(RFST)
        ld (RFLBA),hl
        ld a,(RFST+2)
        ld (RFLBA+2),a
        call rf_find
        jr c,.x
        ; y el tramo, de a uno (sd_wr reintenta y avisa)
.rest:  call rf_one
        call rf_inc
        call rf_find
        jr nc,.rest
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
        ld a,(RFDEV)
        or 0C0h                 ; valida y sucia, de esa tarjeta
; rf_findc: lo mismo con A = estado + tarjeta (80h: valida, sucia o no)
rf_findc:
        ld c,a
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
.walk:  ld a,d
        or e
        scf
        ret z
        push de
        pop ix
        ld a,(ix+3)
        and c                   ; (los bits de C, y la misma tarjeta)
        cp c
        jr nz,.nx
        xor (ix+3)
        and 3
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

; x_sdstat: A = tarjeta que acaba de grabar -> carry si la CMD13 dice que hubo
; un error (la respuesta a los datos solo dice que llegaron bien)
x_sdstat:
        CALL0 sd_sel
        ld hl,0
        ld (SDLBA),hl
        ld (SDLBA+2),hl
        ld a,13
        CALL0 sd_cmd            ; R2: dos bytes
        ld b,a
        call rf_rx
        and 0FCh                ; (los bits 0 y 1, tarjeta bloqueada y borrado
        or b                    ; saltado, no son errores de esta escritura)
        push af
        call rf_desel
        pop af
        ret z
        scf
        ret

; x_discard: HL = entrada del directorio (ventana 2) que se va a borrar: sus
; ranuras sucias se olvidan sin escribirlas (1.0.6). Conserva HL e IX
x_discard:
        ld a,(FTYPE)
        dec a
        ret nz                  ; solo la tarjeta
        ld a,(DIRTYN)
        ld b,a
        ld a,(SYND)
        or b
        ld b,a
        ld a,(HAST)
        or b
        ret z                   ; nada sucio
        push ix
        push hl
        ld a,(FDEV)
        ld (RFDEV),a
        ld de,16
        add hl,de
        ld b,8
.b:     ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        jr z,.nb
        CALL0 blk_bad           ; (nunca uno del directorio)
        jr c,.nb
        push hl
        push bc
        ex de,hl                ; FBASE + 128 + bloque * 4
        add hl,hl
        add hl,hl
        ld de,128
        add hl,de
        ld de,(FBASE)
        add hl,de
        ld (RFLBA),hl
        ld a,(FBASE+2)
        adc a,0
        ld (RFLBA+2),a
        ld b,4
.s:     push bc
        call rf_find
        jr c,.ns
        CALL0 slot_unhash
        ld (ix+3),0
.ns:    call rf_inc
        pop bc
        djnz .s
        pop bc
        pop hl
.nb:    djnz .b
        pop hl
        pop ix
        ret
