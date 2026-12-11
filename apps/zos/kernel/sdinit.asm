; ============================================================================
;  ZOS - iniciar una tarjeta SD (segunda pagina). Se paso aqui desde fs.asm
;  para dejar lugar en la pagina 0; trae sus propias copias de las rutinas
;  del SPI (las de la pagina 0 no se ven desde aqui sin el trampolin).
; ============================================================================
; x_sdinit: A = tarjeta. Carry si no hay o no responde
x_sdinit:
        ld c,a
        ld b,0
        ld hl,SDOK
        add hl,bc
        ld (hl),0
        ; esta puesta?
        in a,(IN64)
        bit 0,c
        jr nz,.c1
        and 08h
        jr .cp
.c1:    and 10h
.cp:    scf
        ret z
        push bc
        call xsd_desel
        ld b,10
.idle:  call xspi_rx             ; 80 relojes sin CS
        djnz .idle
        pop bc
        ld a,c
        call xsd_sel
        ld b,20
.c0:    call xsd_arg0
        xor a
        call xsd_cmd
        cp 1
        jr z,.c8
        djnz .c0
        jp .fail
.c8:    ld hl,01AAh
        ld (SDLBA),hl
        ld hl,0
        ld (SDLBA+2),hl
        ld a,8
        call xsd_cmd
        ld e,0                  ; v1
        cp 1
        jr nz,.a41
        call xspi_rx
        call xspi_rx
        call xspi_rx
        call xspi_rx
        cp 0AAh
        jr nz,.a41
        ld e,40h                ; v2: pide HCS
.a41:   ld hl,0
        ld (SDLBA),hl
        ld h,e
        ld (SDLBA+2),hl         ; bit 30
        ld hl,3000              ; reintentos (~1 s)
.alp:   push hl
        ld a,55
        call xsd_cmd
        ld a,41
        call xsd_cmd
        pop hl
        or a
        jr z,.rdy
        dec hl
        ld a,h
        or l
        jr nz,.alp
        jr .fail
.rdy:   ld b,0
        ld a,e
        or a
        jr z,.blk
        call xsd_arg0
        ld a,58
        call xsd_cmd
        or a
        jr nz,.blk
        call xspi_rx
        ld b,a                  ; OCR[31:24]
        call xspi_rx
        call xspi_rx
        call xspi_rx
        ld a,b
        and 40h                 ; CCS
        ld b,a
.blk:   ld a,b
        or a
        jr nz,.hc
        ld hl,512
        ld (SDLBA),hl
        ld hl,0
        ld (SDLBA+2),hl
        ld a,16
        call xsd_cmd
.hc:    push bc
        call xsd_desel
        pop bc
        ld a,c
        ld hl,SDHC
        ld e,c
        ld d,0
        add hl,de
        ld (hl),b
        ld hl,SDOK
        add hl,de
        ld (hl),1
        or a
        ret
.fail:  call xsd_desel
        scf
        ret


; copias de spi_tx, spi_rx, sd_sel, sd_desel, sd_cmd y sd_arg0 (fs.asm)
xspi_tx:
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        ret
xspi_rx:
        push de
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
xsd_sel:
        or a
        ld a,LATCH_IDLE|CS_SD0
        jr z,.s
        ld a,LATCH_IDLE|CS_SD1
.s:     out (L65),a
        ret
xsd_desel:
        ld a,LATCH_IDLE
        out (L65),a
        jp xspi_rx
xsd_arg0:
        ld hl,0
        ld (SDLBA),hl
        ld (SDLBA+2),hl
        ret
xsd_cmd:
        push bc
        ld b,a
        call xspi_rx
        ld a,b
        or 40h
        call xspi_tx
        ld a,(SDLBA+3)
        call xspi_tx
        ld a,(SDLBA+2)
        call xspi_tx
        ld a,(SDLBA+1)
        call xspi_tx
        ld a,(SDLBA)
        call xspi_tx
        ld a,b
        ld c,95h
        or a
        jr z,.crc
        ld c,87h
        cp 8
        jr z,.crc
        ld c,01h
.crc:   ld a,c
        call xspi_tx
        ld b,16
.r:     call xspi_rx
        bit 7,a
        jr z,.ok
        djnz .r
.ok:    pop bc
        ret
