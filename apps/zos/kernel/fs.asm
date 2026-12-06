; ============================================================================
;  ZOS - tarjetas SD, cache de bloques y sistema de archivos (formato CP/M)
; ============================================================================

; ---------------------------------------------------------------------------
;  SPI por software. MOSI = D0, 68h baja SCLK y 69h la sube; MISO en el bit 0
;  de 64h. Escribir: 26 ciclos por bit. Leer: 49.
; ---------------------------------------------------------------------------
        MACRO SPIW1
        rlca
        out (SPIL),a
        out (SPIH),a
        ENDM
        MACRO SPIR1             ; D = 1
        ld a,d
        out (SPIL),a
        out (SPIH),a
        in a,(IN64)
        rra
        rl e
        ENDM

; spi_tx: A = byte. Conserva BC, DE, HL
spi_tx: SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        SPIW1
        ret

; spi_rx: -> A (manda FF). Conserva BC, HL
spi_rx: push de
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

; sd_sel: A = tarjeta (0/1)
sd_sel: or a
        ld a,LATCH_IDLE|CS_SD0
        jr z,.s
        ld a,LATCH_IDLE|CS_SD1
.s:     out (L65),a
        ret
sd_desel:
        ld a,LATCH_IDLE
        out (L65),a
        jp spi_rx               ; 8 relojes para soltar MISO

; sd_cmd: A = orden, arg en SDLBA (4 bytes, el mas significativo al final)
; Devuelve A = R1
sd_cmd: push bc
        ld b,a
        call spi_rx             ; un byte de espera
        ld a,b
        or 40h
        call spi_tx
        ld a,(SDLBA+3)
        call spi_tx
        ld a,(SDLBA+2)
        call spi_tx
        ld a,(SDLBA+1)
        call spi_tx
        ld a,(SDLBA)
        call spi_tx
        ld a,b
        ld c,95h
        or a
        jr z,.crc
        ld c,87h
        cp 8
        jr z,.crc
        ld c,01h
.crc:   ld a,c
        call spi_tx
        ld b,16
.r:     call spi_rx
        bit 7,a
        jr z,.ok
        djnz .r
.ok:    pop bc
        ret

sd_arg0:
        ld hl,0
        ld (SDLBA),hl
        ld (SDLBA+2),hl
        ret

; sd_init: A = tarjeta. Carry si no hay o no responde
sd_init:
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
        call sd_desel
        ld b,10
.idle:  call spi_rx             ; 80 relojes sin CS
        djnz .idle
        pop bc
        ld a,c
        call sd_sel
        ld b,20
.c0:    call sd_arg0
        xor a
        call sd_cmd
        cp 1
        jr z,.c8
        djnz .c0
        jp .fail
.c8:    ld hl,01AAh
        ld (SDLBA),hl
        ld hl,0
        ld (SDLBA+2),hl
        ld a,8
        call sd_cmd
        ld e,0                  ; v1
        cp 1
        jr nz,.a41
        call spi_rx
        call spi_rx
        call spi_rx
        call spi_rx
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
        call sd_cmd
        ld a,41
        call sd_cmd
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
        call sd_arg0
        ld a,58
        call sd_cmd
        or a
        jr nz,.blk
        call spi_rx
        ld b,a                  ; OCR[31:24]
        call spi_rx
        call spi_rx
        call spi_rx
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
        call sd_cmd
.hc:    push bc
        call sd_desel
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
.fail:  call sd_desel
        scf
        ret

; sd_addr: C = tarjeta, SDLBA = bloque -> SDLBA = direccion que pide la tarjeta
sd_addr:
        ld hl,SDHC
        ld b,0
        add hl,bc
        ld a,(hl)
        or a
        ret nz
        ; x512: desplaza 9
        ld hl,(SDLBA)
        ld a,(SDLBA+2)
        ld b,a
        ; (B:HL) << 9 = (B:H:L:0) << 1
        ld a,b
        add hl,hl
        rla
        ld (SDLBA+3),a
        ld a,h
        ld (SDLBA+2),a
        ld a,l
        ld (SDLBA+1),a
        xor a
        ld (SDLBA),a
        ret

; sd_read: C = tarjeta, SDLBA = bloque (24 bits), HL = destino (512). Carry si falla
sd_read:
        push hl
        call sd_addr
        ld a,c
        call sd_sel
        ld a,17
        call sd_cmd
        pop hl
        or a
        jp nz,.err
        ld bc,0                 ; espera el FE
.tok:   call spi_rx
        cp 0FEh
        jr z,.data
        dec bc
        ld a,b
        or c
        jr nz,.tok
        jp .err
.data:  ld b,0
        ld d,1
.byte:  SPIR1                   ; 2 x 256 bytes, el byte entero en linea
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        ld (hl),e
        inc hl
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        SPIR1
        ld (hl),e
        inc hl
        dec b
        jp nz,.byte
        call spi_rx             ; CRC
        call spi_rx
        call sd_desel
        or a
        ret
.err:   call sd_desel
        scf
        ret

; sd_write: C = tarjeta, SDLBA = bloque, HL = origen (512). Carry si falla
sd_write:
        push hl
        call sd_addr
        ld a,c
        call sd_sel
        ld a,24
        call sd_cmd
        pop hl
        or a
        jp nz,.err
        call spi_rx
        ld a,0FEh
        call spi_tx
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
        call spi_tx
        ld a,0FFh
        call spi_tx
        call spi_rx             ; respuesta: xxx00101
        and 1Fh
        cp 05h
        jr nz,.err
        ld bc,0                 ; ocupada mientras graba
.busy:  call spi_rx
        or a
        jr nz,.done
        dec bc
        ld a,b
        or c
        jr nz,.busy
        jr .err
.done:  call sd_desel
        or a
        ret
.err:   call sd_desel
        scf
        ret

; ============================================================================
;  cache de bloques de 512 bytes
; ============================================================================
; sd_rd / sd_wr: como sd_read / sd_write, pero inician la tarjeta si hace
; falta y, si falla, la vuelven a iniciar y reintentan una vez.
; Si vuelve a fallar: carry y IOERR = la unidad
sd_rd:  xor a
        jr sd_rw
sd_wr:  ld a,1
sd_rw:  ld (SDOP),a
        ld (SDCARD),a           ; (se corrige abajo)
        ld a,c
        ld (SDCARD),a
        ld (SDHL),hl
        ld de,(SDLBA)
        ld (SDSAV),de
        ld de,(SDLBA+2)
        ld (SDSAV+2),de
        ld b,2                  ; intentos
.try:   push bc
        ld a,(SDCARD)
        ld e,a
        ld d,0
        ld hl,SDOK
        add hl,de
        ld a,(hl)
        or a
        jr nz,.go
        ld a,e
        call sd_init
        jr c,.fail
.go:    ld de,(SDSAV)
        ld (SDLBA),de
        ld de,(SDSAV+2)
        ld (SDLBA+2),de
        ld hl,(SDHL)
        ld a,(SDCARD)
        ld c,a
        ld a,(SDOP)
        or a
        jr nz,.w
        call sd_read
        jr .chk
.w:     call sd_write
.chk:   jr nc,.ok
.fail:  ; la tarjeta se vuelve a iniciar en el proximo intento
        ld a,(SDCARD)
        ld e,a
        ld d,0
        ld hl,SDOK
        add hl,de
        ld (hl),0
        pop bc
        djnz .try
        ld a,(FTYPE)            ; la unidad actual es de esta tarjeta: su letra
        dec a
        jr nz,.oc
        ld a,(FDEV)
        ld b,a
        ld a,(SDCARD)
        cp b
        jr nz,.oc
        ld a,(FDRV)
        add a,'A'
        jr .se
.oc:    ld a,(SDCARD)           ; si no (la cache escribia otra): la tarjeta
        or 80h
.se:    ld (IOERR),a
        scf
        ret
.ok:    pop bc
        or a
        ret

; ============================================================================
;  ranura (8 bytes): +0..2 bloque, +3 estado (bit7 valido, bit6 sucio,
;  bit5 usado, bits 0-1 tarjeta), +4..5 siguiente en la cadena, +6 pagina,
;  +7 byte alto de su direccion en la ventana 2
; ============================================================================
CACHE_MIN equ 2
CACHE_MAX equ 16

; slot_addr: HL = indice -> HL = direccion
slot_addr:
        add hl,hl
        add hl,hl
        add hl,hl
        push de
        ld de,SLOTS
        add hl,de
        pop de
        ret

; cache_grow: A = pagina libre. La toma si la cache tiene menos de CMAX
cache_grow:
        ld c,a
        ld a,(CNPG)
        ld b,a
        ld a,(CMAX)
        cp b
        ret z
        ret c
        ; la pagina pasa a la cache
        push bc
        ld e,c
        ld d,0
        ld hl,PGOWN
        add hl,de
        ld (hl),2
        ld hl,NFREE
        dec (hl)
        pop bc
        ld e,b
        ld d,0
        ld hl,CPAGES
        add hl,de
        ld (hl),c
        ; sus 32 ranuras: B*32
        ld l,b
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        call slot_addr
        ld b,32
        ld e,80h
.s:     ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0               ; invalida
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),c               ; pagina
        inc hl
        ld (hl),e               ; 80h, 82h ... BEh
        inc hl
        inc e
        inc e
        djnz .s
        ld hl,CNPG
        inc (hl)
        ret

; cache_shrink: devuelve la ultima pagina de la cache a las libres.
; Carry si la cache ya esta en el minimo.
cache_shrink:
        push hl
        push de
        push bc
        push ix
        ld a,(CNPG)
        cp CACHE_MIN+1
        jr c,.no
        dec a
        ld (CNPG),a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        call slot_addr
        push hl
        pop ix
        push ix
        ld b,32                 ; primero se escribe lo sucio
.w:     push bc
        call slot_flush
        pop bc
        bit 6,(ix+3)
        jr nz,.keep             ; no se pudo: la pagina se queda
        ld de,8
        add ix,de
        djnz .w
        pop ix
        ld b,32
.s:     push bc
        bit 7,(ix+3)
        jr z,.n
        call slot_unhash
        ld (ix+3),0
.n:     ld de,8
        add ix,de
        pop bc
        djnz .s
        ld a,(CNPG)
        ld e,a
        ld d,0
        ld hl,CPAGES
        add hl,de
        ld e,(hl)
        ld hl,PGOWN
        add hl,de
        ld (hl),0
        ld hl,NFREE
        inc (hl)
        ; la manecilla del reloj dentro del nuevo tamano
        ld hl,0
        ld (CLOCKH),hl
        pop ix
        pop bc
        pop de
        pop hl
        or a
        ret
.keep:  pop ix
        ld hl,CNPG
        inc (hl)
.no:    pop ix
        pop bc
        pop de
        pop hl
        scf
        ret

; hash de CG_DEV/CG_LBA -> HL = cabeza de la cadena
cg_hash:
        ld a,(CG_LBA)
        ld hl,CG_LBA+1
        xor (hl)
        inc hl
        xor (hl)
        ld hl,CG_DEV
        xor (hl)
        ld l,a
        ld h,0
        add hl,hl
        ld de,HASH
        add hl,de
        ld (CG_HASH),hl
        ret

; cache_get: A = tarjeta, E:HL = bloque, B = 0 leer / 1 no leer (se va a
; escribir entero). Devuelve IX = ranura, HL = su direccion (ventana 2
; puesta). Carry si falla la lectura.
cache_get:
        ld (CG_DEV),a
        ld (CG_LBA),hl
        ld a,e
        ld (CG_LBA+2),a
        ld a,b
        ld (CG_MODE),a
        call cg_hash
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(CG_DEV)
        or 80h
        ld c,a
.walk:  ld a,d
        or e
        jr z,.miss
        push de
        pop ix
        ld a,(ix+3)
        and 83h
        cp c
        jr nz,.nx
        ld hl,(CG_LBA)
        ld a,(ix+0)
        cp l
        jr nz,.nx
        ld a,(ix+1)
        cp h
        jr nz,.nx
        ld a,(CG_LBA+2)
        cp (ix+2)
        jr z,.hit
.nx:    ld e,(ix+4)
        ld d,(ix+5)
        jr .walk
.hit:   set 5,(ix+3)
        ld hl,CHITS
        call inc32
        jr slot_map
.miss:  ld hl,CMISS
        call inc32
        ld b,8                  ; hasta 8 ranuras
.vic:   push bc
        call victim             ; IX
        pop bc
        bit 7,(ix+3)
        jr z,.free
        push bc
        call slot_flush
        pop bc
        bit 6,(ix+3)            ; no se pudo escribir: no se reemplaza
        jr z,.evict
        djnz .vic
        scf                     ; (IOERR ya dice la unidad)
        ret
.evict: call slot_unhash
.free:  ld hl,(CG_LBA)
        ld (ix+0),l
        ld (ix+1),h
        ld a,(CG_LBA+2)
        ld (ix+2),a
        ld a,(CG_DEV)
        or 0A0h                 ; valida y usada
        ld (ix+3),a
        ; al principio de la cadena
        ld hl,(CG_HASH)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (ix+4),e
        ld (ix+5),d
        push ix
        pop de
        ld (hl),d
        dec hl
        ld (hl),e
        ld a,(CG_MODE)
        or a
        jr nz,slot_map
        ; lee de la tarjeta
        call slot_map
        push hl
        ld a,(CG_LBA+2)
        ld (SDLBA+2),a
        ld de,(CG_LBA)
        ld (SDLBA),de
        xor a
        ld (SDLBA+3),a
        ld a,(CG_DEV)
        ld c,a
        call sd_rd
        pop hl
        ret nc
        ; error: la ranura queda vacia
        call slot_unhash
        ld (ix+3),0
        scf
        ret

; slot_map: IX = ranura -> ventana 2 puesta, HL = direccion
slot_map:
        ld a,(ix+6)
        call map2
        ld h,(ix+7)
        ld l,0
        or a
        ret

inc32:  inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret

; victim: ranura a reemplazar (reloj) -> IX
victim: ld a,(CNPG)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; ranuras = CNPG*32 (hasta 512)
        ld (VNS),hl
.l:     ld hl,(CLOCKH)
        push hl
        inc hl
        ld de,(VNS)
        or a
        sbc hl,de
        add hl,de
        jr c,.k
        ld hl,0
.k:     ld (CLOCKH),hl
        pop hl
        call slot_addr
        push hl
        pop ix
        ld a,(ix+3)
        bit 7,a
        ret z
        bit 5,a
        ret z
        res 5,(ix+3)
        jr .l

; slot_flush: IX = ranura; si esta sucia la escribe en la tarjeta
slot_flush:
        bit 6,(ix+3)
        ret z
        res 6,(ix+3)
        ld a,(KW2)
        push af
        call slot_map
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
        call sd_wr
        jr nc,.ok
        ld a,1
        ld (FERR),a
        set 6,(ix+3)            ; sigue sucio: se reintenta despues
.ok:    pop af
        jp map2

; slot_unhash: IX = ranura -> la quita de su cadena
slot_unhash:
        ld a,(ix+0)
        xor (ix+1)
        xor (ix+2)
        ld b,a
        ld a,(ix+3)
        and 3
        xor b
        ld l,a
        ld h,0
        add hl,hl
        ld de,HASH
        add hl,de               ; cabeza
        push ix
        pop bc                  ; BC = la ranura
.l:     ld e,(hl)
        inc hl
        ld d,(hl)
        dec hl
        ld a,d
        or e
        ret z
        ld a,e
        cp c
        jr nz,.n
        ld a,d
        cp b
        jr z,.found
.n:     ex de,hl
        ld de,4
        add hl,de               ; campo "siguiente" de esa ranura
        jr .l
.found: ld a,(ix+4)
        ld (hl),a
        inc hl
        ld a,(ix+5)
        ld (hl),a
        ret

; mark_dirty: anota cuando se ensucio la primera ranura
mark_dirty:
        ld a,(DIRTYN)
        or a
        ret nz
        inc a
        ld (DIRTYN),a
        ld hl,(TICKS)
        ld (DIRTYT),hl
        ret

; sync_due: si hay algo sucio desde hace mas de 2 s, a la tarjeta
sync_due:
        ld a,(DIRTYN)
        or a
        ret z
        ld hl,(TICKS)
        ld de,(DIRTYT)
        or a
        sbc hl,de
        ld de,2*TICKHZ
        or a
        sbc hl,de
        ret c
        ; (sigue en cache_sync)

; cache_sync: escribe todas las ranuras sucias. Carry si alguna fallo
cache_sync:
        xor a
        ld (FERR),a
        ld (DIRTYN),a
        ld a,(CNPG)
        or a
        ret z
        ld b,a
        ld ix,SLOTS
.p:     push bc
        ld b,32
.s:     push bc
        call slot_flush
        ld de,8
        add ix,de
        pop bc
        djnz .s
        pop bc
        djnz .p
        ld a,(FERR)
        rra
        ret nc
        ld a,1                  ; quedo algo sin escribir
        ld (DIRTYN),a
        ld hl,(TICKS)
        ld (DIRTYT),hl
        scf
        ret

; cache_forget: A = tarjeta. Olvida (sin escribir) lo que la cache tiene de ella
cache_forget:
        ld c,a
        ld hl,0
        ld (FGDN),hl            ; ranuras sucias que se pierden
        ld a,(CNPG)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld ix,SLOTS
.l:     ld a,h
        or l
        ret z
        push hl
        ld a,(ix+3)
        bit 7,a
        jr z,.n
        and 3
        cp c
        jr nz,.n
        bit 6,(ix+3)
        jr z,.f
        ld de,(FGDN)
        inc de
        ld (FGDN),de
.f:     push bc
        call slot_unhash
        pop bc
        ld (ix+3),0
.n:     ld de,8
        add ix,de
        pop hl
        dec hl
        jr .l

; ============================================================================
;  unidades
; ============================================================================
; DRVT: +0 tipo (0 nada, 1 SD, 2 flash), +1 tarjeta, +2..4 base (bloque),
;       +5 vector de asignacion (FF ninguno), +6 bit0 registrada, bit1 R/O,
;       bit2 R/O fijo (H:; el bit1 de la BDOS 28 lo quitan la 13 y la 37),
;       +7 el byte de la etiqueta del directorio (0: no hay; se lee al registrar)
DT_TYPE equ 0
DT_DEV  equ 1
DT_BASE equ 2
DT_ALV  equ 5
DT_FLG  equ 6
DT_LBL  equ 7

; Pistas de 128 registros y 4 reservadas: lo mismo en el disco que las 512 y 1
; de ZIOS (el directorio en el registro 512), pero con SPT < 256: el SET y el
; INITDIR de CP/M 3 dividen por el byte bajo de SPT (con 512 se colgaban)
dpb_sd: dw 128                  ; SPT (registros de 128 por pista)
        db 4, 15, 0             ; BSH, BLM, EXM (bloques de 2K)
        dw 2015                 ; DSM
        dw 511                  ; DRM
        db 0FFh, 0              ; AL0, AL1
        dw 0                    ; CKS
        dw 4                    ; OFF
dpb_rom:
        dw 128
        db 4, 15, 1
        dw FLASH_NROM*8-1       ; 223
        dw 127
        db 0C0h, 0
        dw 0
        dw 0

; fs_init: tarjetas, mapa de unidades y cache
fs_init:
        ld a,0FFh
        ld hl,ALVOWN
        ld b,NALV
.a:     ld (hl),a
        inc hl
        djnz .a
        ld a,CACHE_MAX
        ld (CMAX),a
        ; cache: la mitad de las paginas libres, hasta 16 (luego crece y se achica sola)
        ld a,(NFREE)
        srl a
        cp CACHE_MAX
        jr c,$+4
        ld a,CACHE_MAX
        cp CACHE_MIN
        jr nc,$+4
        ld a,CACHE_MIN
        ld b,a
.cg:    push bc
        call alloc_page
        jr c,.cgx
        ld e,a
        ld hl,PGOWN
        ld d,0
        add hl,de
        ld (hl),0
        ld hl,NFREE
        inc (hl)
        ld a,e
        call cache_grow
.cgx:   pop bc
        djnz .cg
        ; las tarjetas
        xor a
        call sd_init
        ld hl,s_sd0
        call sd_report
        ld a,1
        call sd_init
        ld hl,s_sd1
        call sd_report
        ; mapa: A-F y I-P -> discos 1-16 de la tarjeta 0, H: la flash
        ld ix,DRVT
        ld b,16
        ld c,1                  ; disco virtual
.m:     ld (ix+DT_TYPE),1
        ld (ix+DT_DEV),0
        ; base = disco * 8192 bloques = disco << 13
        ld l,0
        ld a,c
        rlca
        rlca
        rlca
        rlca
        rlca
        ld h,a
        and 0E0h
        ld (ix+DT_BASE+1),a
        ld a,h
        and 1Fh
        ld (ix+DT_BASE+2),a
        ld (ix+DT_BASE),0
        ld (ix+DT_ALV),0FFh
        ld (ix+DT_FLG),0
        ld de,8
        add ix,de
        inc c
        djnz .m
        ld ix,DRVT+7*8          ; H: = flash
        ld (ix+DT_TYPE),2
        ld (ix+DT_FLG),6        ; solo lectura, para siempre (bit 2: la BDOS 13 y la 37 no lo quitan)
        ; arrancado desde la RAM (ZOSLOAD, BOS 5 o A:ZOS.SYS): la flash puede ser
        ; la de ZLoader, asi que H: es el disco ZOSH_DISK de la SD (los
        ; programas de ZOS), tambien de solo lectura
        ld a,(FROMSYS)
        or a
        jr z,.hfl
        ld (ix+DT_TYPE),1
        ld (ix+DT_DEV),0
        ld (ix+DT_BASE),0
        ld (ix+DT_BASE+1),low (ZOSH_DISK << 5)
        ld (ix+DT_BASE+2),ZOSH_DISK >> 3
.hfl:
        ; sin tarjeta: las unidades de la SD no existen
        ld a,(SDOK)
        or a
        jr nz,.sdok
        ld ix,DRVT
        ld b,16
.nz:    ld a,(ix+DT_TYPE)
        cp 1
        jr nz,.nz2
        ld (ix+DT_TYPE),0
.nz2:   ld de,8
        add ix,de
        djnz .nz
.sdok:  ; cache
        ld a,(CNPG)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        call kdec0
        ld hl,s_cache
        call kputs
        ret

sd_report:
        push af
        call kputs
        pop af
        ld hl,s_none
        jr c,.p
        ld hl,s_sdsc
        ld a,(SDHC)
        or a
        jr z,.p
        ld hl,s_sdhc
.p:     call kputs
        jp kcrlf

s_sd0:  db "SD0: ",0
s_sd1:  db "SD1: ",0
s_none: db "-",0
s_sdsc: db "SD",0
s_sdhc: db "SDHC",0
s_cache:
        db " KB disk cache",CR,LF,0

; fs_select: A = unidad (0-15). Prepara FDT, FDPB... y la registra.
; Carry si no existe o no se puede leer.
fs_select:
        cp 16
        ccf
        ret c
        ; la misma unidad que la ultima vez, todavia registrada y del mismo tipo:
        ; lo calculado sigue valiendo (MOUNT, el cambio de tarjeta y quitarle el
        ; vector de asignacion la dejan sin registrar). IY = la unidad, IX = DPB
        ld hl,FDRV
        cp (hl)
        jr nz,.full
        ld iy,(FDT)
        bit 0,(iy+DT_FLG)
        jr z,.full
        ld b,a
        ld a,(iy+DT_TYPE)
        ld hl,FTYPE
        cp (hl)
        ld a,b
        jr nz,.full
        ld ix,(FDPB)
        ld a,(iy+DT_ALV)
        call alv_addr
        or a
        ret
.full:  ld (FDRV),a
        ld l,a
        ld h,0
        add hl,hl
        push hl
        ld de,DRVHW
        add hl,de
        ld (FHWP),hl
        pop hl
        add hl,hl
        add hl,hl
        ld de,DRVT
        add hl,de
        ld (FDT),hl
        push hl
        pop iy
        ld a,(iy+DT_TYPE)
        or a
        scf
        ret z
        ld (FTYPE),a
        ld hl,dpb_sd
        cp 1
        jr z,.d
        ld hl,dpb_rom
        cp 2
        jr z,.d
        ld hl,DPBRAM
.d:     ld (FDPB),hl
        push hl
        pop ix
        ld a,(ix+2)
        ld (FBSH),a
        ld a,(ix+3)
        ld (FBLM),a
        ld a,(ix+4)
        ld (FEXM),a
        ld l,(ix+5)
        ld h,(ix+6)
        ld (FDSM),hl
        ld a,h
        or a
        ld a,0
        jr z,$+3
        inc a
        ld (FBIG),a
        ld l,(ix+7)
        ld h,(ix+8)
        ld (FDRM),hl
        ; FOFF = OFF * SPT (en registros)
        ld e,(ix+0)
        ld d,(ix+1)
        ld a,(ix+13)
        ld hl,0
        or a
        jr z,.o
.om:    add hl,de
        dec a
        jr nz,.om
.o:     ld (FOFF),hl
        ld a,(iy+DT_DEV)
        ld (FDEV),a
        ld a,(iy+DT_BASE)
        ld (FBASE),a
        ld a,(iy+DT_BASE+1)
        ld (FBASE+1),a
        ld a,(iy+DT_BASE+2)
        ld (FBASE+2),a
        bit 0,(iy+DT_FLG)
        jr z,login
        ld a,(iy+DT_ALV)
        call alv_addr
        or a
        ret

; alv_addr: A = indice -> FALV
alv_addr:
        add a,high ALVS
        ld h,a
        ld l,0
        ld (FALV),hl
        ret

; login: arma el vector de asignacion de la unidad FDRV
login:  ; un vector libre, o el siguiente en turno
        ld hl,ALVOWN
        ld b,NALV
        ld c,0
.f:     ld a,(hl)
        cp 0FFh
        jr z,.got
        inc hl
        inc c
        djnz .f
        ld a,(ALVRR)
        inc a
        cp NALV
        jr c,$+3
        xor a
        ld (ALVRR),a
        ld c,a
        ld e,a
        ld d,0
        ld hl,ALVOWN
        add hl,de
        ; la unidad que lo tenia queda sin registrar
        ld a,(hl)
        push hl
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,DRVT+DT_FLG
        add hl,de
        res 0,(hl)
        pop hl
.got:   ld a,(FDRV)
        ld (hl),a
        ld iy,(FDT)
        ld (iy+DT_ALV),c
        ld (iy+DT_LBL),0
        ld a,c
        call alv_addr
        ; en cero
        ld hl,(FALV)
        ld d,h
        ld e,1
        ld (hl),0
        ld bc,255
        ldir
        ; los bloques del directorio (AL0, AL1)
        ld ix,(FDPB)
        ld hl,(FALV)
        ld a,(ix+9)
        ld (hl),a
        inc hl
        ld a,(ix+10)
        ld (hl),a
        ; recorre el directorio
        ld hl,(FHWP)
        xor a
        ld (hl),a
        inc hl
        ld (hl),a
        ld hl,0
.dir:   push hl
        call dir_ptr            ; HL = entrada
        jr c,.err
        ld a,(hl)
        cp 0E5h
        jr z,.nohw
        cp 21h                  ; las de fechas (INITDIR) no cuentan para el limite
        jr z,.nohw
        ex (sp),hl              ; indice: el limite llega al final de su registro
        push hl                 ; (asi la busqueda con '?' devuelve tambien la
        ld a,l                  ; entrada de fechas del registro: DIR y SET de
        or 3                    ; CP/M 3 la buscan ahi)
        ld e,a
        ld d,h
        inc de
        ld hl,(FHWP)
        ld (hl),e
        inc hl
        ld (hl),d
        pop hl
        ex (sp),hl
.nohw:  ld a,(hl)
        cp 20h
        jr c,.file
        jr nz,.next             ; E5, fechas
        push hl                 ; la etiqueta: su byte
        ld de,12
        add hl,de
        ld a,(hl)
        ld iy,(FDT)
        ld (iy+DT_LBL),a
        pop hl
        jr .next
.file:
        ld de,16
        add hl,de
        ld a,(FBIG)
        or a
        jr nz,.w16
        ld b,16
.b8:    ld e,(hl)
        ld d,0
        push hl
        push bc
        call alv_set
        pop bc
        pop hl
        inc hl
        djnz .b8
        jr .next
.w16:   ld b,8
.b16:   ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push bc
        call alv_set
        pop bc
        pop hl
        djnz .b16
.next:  pop hl
        inc hl
        ld de,(FDRM)
        inc de
        or a
        sbc hl,de
        add hl,de
        jr c,.dir
        ld iy,(FDT)
        set 0,(iy+DT_FLG)
        or a
        ret
.err:   pop hl
        ld iy,(FDT)
        ld a,(iy+DT_ALV)
        ld e,a
        ld d,0
        ld hl,ALVOWN
        add hl,de
        ld (hl),0FFh
        ld (iy+DT_ALV),0FFh
        scf
        ret

; alv_bit: DE = bloque -> HL = byte, A = mascara. Carry si fuera de DSM
alv_bit:
        ld hl,(FDSM)
        or a
        sbc hl,de
        ret c
        ld a,e
        and 7
        ld b,a
        srl d
        rr e
        srl d
        rr e
        srl d
        rr e
        ld hl,(FALV)
        add hl,de
        ld a,80h
        inc b
.s:     dec b
        ret z
        rrca
        jr .s

; alv_set: DE = bloque (0 se ignora)
alv_set:
        ld a,d
        or e
        ret z
        call alv_bit
        ret c
        or (hl)
        ld (hl),a
        ret

; alv_clr: DE = bloque
alv_clr:
        ld a,d
        or e
        ret z
        call alv_bit
        ret c
        cpl
        and (hl)
        ld (hl),a
        ret

; alv_alloc: -> DE = bloque libre (marcado). Carry si el disco esta lleno
alv_alloc:
        ld hl,(FALV)
        ld de,0
.l:     ld a,(hl)
        cp 0FFh
        jr nz,.byte
        ld a,e
        add a,8
        ld e,a
        jr nc,$+3
        inc d
        inc hl
        push hl
        ld hl,(FDSM)
        or a
        sbc hl,de
        pop hl
        jr nc,.l
        scf
        ret
.byte:  ld c,80h
.b:     ld b,a
        and c
        jr z,.free
        ld a,b
        inc de
        srl c
        jr .b
.free:  push hl
        ld hl,(FDSM)
        or a
        sbc hl,de
        pop hl
        ret c
        ld a,b
        or c
        ld (hl),a
        or a
        ret

; ---------------------------------------------------------------------------
; rec_ptr: HL = registro absoluto de la unidad, B = 0 leer / 1 no leer.
; Devuelve HL = registro (ventana 2), IX = ranura (0 en la flash). Carry si falla.
rec_ptr:
        ld a,(FTYPE)
        cp 2
        jr nc,.rom
        ; tarjeta: bloque = FBASE + reg/4, desplazamiento (reg & 3) * 128
        ld a,l
        and 3
        push af
        srl h
        rr l
        srl h
        rr l
        ld de,(FBASE)
        add hl,de
        ld a,(FBASE+2)
        adc a,0
        ld e,a
        ld a,(FDEV)
        call cache_get
        pop de                  ; D = reg & 3
        ret c
        ld a,d
        rrca                    ; *128 -> en el byte bajo/alto
        ld e,0
        rr e
        srl d                   ; D*128 = (D>>1):(D&1)<<7
        ld a,h
        add a,d
        ld h,a
        ld l,e
        or a
        ret
.rom:   ; flash: pagina = FLASH_ROMD + reg/128; RAM: RAMPGS[reg/128].
        ; desplazamiento (reg & 127) * 128
        ld c,a
        ld a,l
        and 7Fh
        ld e,a                  ; registro dentro de la pagina
        add hl,hl               ; H = reg / 128
        ld a,c
        cp 3
        ld a,h
        jr z,.ram
        add a,FLASH_ROMD
        jr .map
.ram:   push de
        ld e,a
        ld d,0
        ld hl,RAMPGS
        add hl,de
        ld a,(hl)
        pop de
.map:   call map2
        ld h,0
        ld l,e
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; *128
        ld de,8000h
        add hl,de
        ld ix,0
        or a
        ret

; dir_ptr: HL = numero de entrada -> HL = entrada (ventana 2), IX = ranura
dir_ptr:
        ld a,l
        and 3
        push af
        srl h
        rr l
        srl h
        rr l
        ld de,(FOFF)
        add hl,de
        ld b,0
        call rec_ptr
        pop de
        ret c
        ld a,d
        rrca
        rrca
        rrca                    ; *32
        ld e,a
        ld d,0
        add hl,de
        ret

; dir_write: IX = ranura de la entrada cambiada -> a la tarjeta en el acto
dir_write:
        push ix
        pop hl
        ld a,h
        or l
        jr nz,.sd
        ld a,(FTYPE)            ; RAM: ya esta; flash: no se puede
        cp 3
        ret z
        scf
        ret
.sd:
        res 6,(ix+3)            ; primero los datos de esa tarjeta, despues el
        xor a                   ; directorio: si la tarjeta sale en el medio, un
        ld (FERR),a             ; archivo del directorio no queda sin sus datos
        ld a,(ix+3)
        and 3
        push ix
        call card_sync
        pop ix
        set 6,(ix+3)
        ld a,(FERR)             ; los datos no se pudieron escribir: el
        rra                     ; directorio queda pendiente
        ret c
        call slot_flush         ; (FERR solo cuenta lo de esta tarjeta)
        ld a,(FERR)
        rra
        ret

; card_sync: A = tarjeta. Escribe sus ranuras sucias (FERR = 1 si alguna fallo)
card_sync:
        or 0C0h                 ; valida, sucia, de esa tarjeta
        ld c,a
        ld a,(CNPG)
        or a
        ret z
        ld b,a
        ld ix,SLOTS
.p:     push bc
        ld b,32
.s:     push bc
        ld a,(ix+3)
        and 0C3h
        cp c
        call z,slot_flush
        ld de,8
        add ix,de
        pop bc
        djnz .s
        pop bc
        djnz .p
        ret

; ---------------------------------------------------------------------------
;  busqueda en el directorio
;  PAT: +0 usuario (o '?'), +1..11 nombre, +12 extension (o '?'), +14 s2
;  PATMODE: 0 normal, 1 todas las entradas, 2 entradas libres
; dsearch: HL = primera entrada -> HL = entrada encontrada (indice en SIDX),
; IX = ranura. Carry si no hay mas (o error).
dsearch:
        ; limite: la ultima entrada usada (o DRM si se busca una libre)
        push hl
        ld de,(FDRM)
        ld a,(PATMODE)
        cp 2
        jr z,.lim
        ld hl,(FHWP)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,d
        or e
        pop hl
        scf
        ret z                   ; directorio vacio
        dec de
        push hl
.lim:   ld (SLIM),de
        pop hl
.l:     ld (SIDX),hl
        ld de,(SLIM)
        or a
        sbc hl,de
        add hl,de
        jr z,.in
        ccf
        ret c                   ; HL > DRM: fin (carry)
.in:    call dir_ptr
        ret c
        ld a,(PATMODE)
        cp 1
        ret z                   ; todas
        ld a,(hl)
        cp 0E5h
        jr nz,.used
        ld a,(PATMODE)
        cp 2
        ret z
        jr .next
.used:  ld a,(PATMODE)
        cp 2
        jr z,.next
        ld a,(PAT)
        cp '?'
        jr z,.nm
        cp (hl)
        jr nz,.next
.nm:    push hl
        inc hl
        ld de,PAT+1
        ld b,11
.c:     ld a,(de)
        cp '?'
        jr z,.cn
        xor (hl)
        and 7Fh
        jr nz,.no
.cn:    inc hl
        inc de
        djnz .c
        ; extension: (pat ^ ent) & ~EXM & 1F
        ld a,(de)
        cp '?'
        jr z,.yes
        xor (hl)
        ld c,a
        ld a,(FEXM)
        cpl
        and c
        and 1Fh
        jr nz,.no
        inc hl
        inc hl                  ; s2
        ld a,(PAT+14)
        xor (hl)
        and 3Fh
        jr nz,.no
.yes:   pop hl
        or a
        ret
.no:    pop hl
.next:  ld hl,(SIDX)
        inc hl
        jr .l

; pat_from_kfcb: PAT <- KFCB (usuario del proceso)
pat_from_kfcb:
        ld hl,KFCB
        ld de,PAT
        ld bc,15
        ldir
        ld ix,(CURP)
        ld a,(KFCB)
        cp '?'
        ld a,1
        jr z,.all
        ld a,(ix+P_USER)
        ld (PAT),a
        xor a
.all:   ld (PATMODE),a
        ret

; fcb_sel: elige la unidad del FCB (KFCB+0). Carry si no existe
fcb_sel:
        ld a,(KFCB)
        cp '?'
        jr z,.cur
        or a
        jr z,.cur
        dec a
        jr .sel
.cur:   ld ix,(CURP)
        ld a,(ix+P_DRV)
.sel:   call fs_select
        ret nc
        ld a,4                  ; CP/M 3: unidad que no hay
        ld (ERRX),a
        scf
        ret

; card_check: si se saco o se puso una tarjeta, olvida lo que habia de ella
card_check:
        di
        ld a,(CARDCHG)
        ld b,a
        xor a
        ld (CARDCHG),a
        ei
        ld a,b
        or a
        ret z
        bit 3,b
        push bc
        ld a,0
        call nz,card_gone
        pop bc
        bit 4,b
        ret z
        ld a,1
card_gone:
        push af
        call cache_forget
        ld hl,(FGDN)            ; quedaba algo sin escribir: avisar
        ld a,h
        or l
        jr z,.q
        ld hl,s_gone
        call cur_puts
        pop af
        push af
        add a,'0'
        call cur_putc
        ld hl,s_gone1
        call cur_puts
        ld hl,(FGDN)
        call cur_dec
        ld hl,s_gone2
        call cur_puts
.q:     pop af
        ld c,a
        ld e,a
        ld d,0
        ld hl,SDOK
        add hl,de
        ld (hl),0
        ld b,16
        ld a,0
.d:     push bc
        push af
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,DRVT
        add hl,de
        push hl
        pop iy
        ld a,(iy+DT_TYPE)
        cp 1
        jr nz,.n
        ld a,(iy+DT_DEV)
        cp c
        jr nz,.n
        pop af
        push af
        call unlog_drv
.n:     pop af
        pop bc
        inc a
        djnz .d
        ret

; cur_dec: HL (hasta 999) en decimal, en la consola del proceso
cur_dec:
        xor a
        ld (FGDZ),a
        ld de,100
        call .d
        ld de,10
        call .d
        ld a,l
        add a,'0'
        jp cur_putc
.d:     ld a,'0'-1
.l:     inc a
        or a
        sbc hl,de
        jr nc,.l
        add hl,de
        cp '0'
        jr nz,.p
        ld a,(FGDZ)
        or a
        ret z
        ld a,'0'
.p:     ld (FGDZ),a
        push hl
        call cur_putc
        pop hl
        ret
s_gone:  db CR,LF,"ZOS: SD",0
s_gone1: db " removed, ",0
s_gone2: db " block(s) not written",CR,LF,0

; fs_sync: todo lo pendiente a la tarjeta
fs_sync:
        jp cache_sync

; ============================================================================
;  operaciones sobre KFCB (copia del FCB del programa). Devuelven A.
; ============================================================================
; f_open: A = 0-3 o FF
f_open: xor a
        ld (KFCB+14),a          ; s2 = 0, como la BDOS 15 de CP/M 2.2 (clrmodnum)
        call fcb_sel
        ld a,0FFh
        ret c
        call pat_from_kfcb
        xor a
        ld (PATMODE),a
f_open2:
        ld a,(KFCB+12)
        ld (SDTMP),a            ; extension pedida
        ld hl,0
        call dsearch
        ld a,0FFh
        ret c
        ; copia la entrada (menos la unidad)
        inc hl
        ld de,KFCB+1
        ld bc,31
        ldir
        ld a,(KFCB+12)          ; extension de la entrada
        ld c,a
        ld a,(SDTMP)
        ld (KFCB+12),a
        and 1Fh
        ld b,a
        ld a,c
        and 1Fh
        cp b                    ; entrada - pedida
        jr z,.eq
        ld a,80h                ; pedida < entrada: lleno
        jr nc,.rc
        xor a                   ; pedida > entrada
.rc:    ld (KFCB+15),a
.eq:    ld a,(KFCB+14)
        and 3Fh
        or 80h                  ; sin escribir
        ld (KFCB+14),a
        ld a,3                  ; fecha de acceso
        call stamp
        ld a,(SIDX)
        and 3
        ret

; f_close: A = 0-3 o FF
f_close:
        call fcb_sel
        ld a,0FFh
        ret c
        ld a,(KFCB+14)
        bit 7,a
        ld a,0
        ret nz                  ; no se escribio
f_close2:
        call pat_from_kfcb
        xor a
        ld (PATMODE),a
        ld hl,0
        call dsearch
        ld a,0FFh
        ret c
        push hl
        ; mezcla el mapa de bloques
        ld de,16
        add hl,de
        ld de,KFCB+16
        ld b,16
.mm:    ld a,(hl)
        or a
        jr nz,.mk
        ld a,(de)
        ld (hl),a
.mk:    inc hl
        inc de
        djnz .mm
        pop hl
        ; extension y RC
        push hl
        ld de,12
        add hl,de
        ld a,(KFCB+12)
        and 1Fh
        ld c,a
        ld a,(hl)
        and 1Fh
        cp c
        jr z,.same
        jr nc,.done             ; la entrada ya va mas alla
        ld (hl),c
        inc hl
        inc hl
        inc hl
        ld a,(KFCB+15)
        ld (hl),a
        jr .done
.same:  inc hl
        inc hl
        inc hl
        ld a,(KFCB+15)
        cp (hl)
        jr c,.done
        ld (hl),a
.done:  pop hl
        call dir_write
        ld a,0FFh
        ret c
        ld a,2                  ; fecha de cambio
        call stamp
        ld a,(KFCB+14)
        or 80h
        ld (KFCB+14),a
        ld a,(SIDX)
        and 3
        ret

; f_make: A = 0-3 o FF
f_make: xor a
        ld (KFCB+14),a          ; s2 = 0, como la BDOS 22 de CP/M 2.2
        call fcb_sel
        ld a,0FFh
        ret c
        call ro_check
        ld a,0FFh
        ret c
f_make2:
        ld a,2
        ld (PATMODE),a
        ld hl,0
        call dsearch
        ld a,0FFh
        ret c
        push hl
        ld iy,(CURP)
        ld a,(iy+P_USER)
        ld (hl),a
        inc hl
        ex de,hl
        ld hl,KFCB+1
        ld bc,11
        ldir
        ex de,hl
        ld a,(KFCB+12)
        and 1Fh
        ld (hl),a
        inc hl
        ld (hl),0
        inc hl
        ld a,(KFCB+14)
        and 3Fh
        ld (hl),a
        inc hl
        ld b,17                 ; RC y el mapa
.z:     ld (hl),0
        inc hl
        djnz .z
        pop hl
        ; la entrada esta en el directorio: IX es su ranura (de dsearch)
        call dir_write
        push af
        ld hl,(FHWP)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld bc,(SIDX)
        ld a,c                  ; hasta el final del registro (como en login)
        or 3
        ld c,a
        inc bc
        ex de,hl
        or a
        sbc hl,bc               ; hw - (idx+1)
        jr nc,.hwok
        ex de,hl
        ld (hl),b
        dec hl
        ld (hl),c
.hwok:  pop af
        ld a,0FFh
        ret c
        ld a,1                  ; fecha de creacion
        call stamp
        ld hl,KFCB+15
        ld b,17
.zf:    ld (hl),0
        inc hl
        djnz .zf
        ld a,(KFCB+14)
        and 3Fh
        or 80h
        ld (KFCB+14),a
        ld a,(SIDX)
        and 3
        ret

; stamp: A = 1 se creo, 2 se escribio, 3 se abrio. Si la etiqueta de la unidad
; tiene fechas, las pone en la entrada de fechas (SFCB) del archivo (x_stamp)
stamp:  ld iy,(FDT)
        ld e,a
        ld a,(iy+DT_LBL)
        and 70h
        ret z
        ld a,e
        FAR2 x_stamp
        ret

; ro_check: carry si la unidad elegida es de solo lectura
ro_check:
        ld iy,(FDT)
        bit 1,(iy+DT_FLG)
        ret z
        ld a,2                  ; CP/M 3: disco de solo lectura
        ld (ERRX),a
        scf
        ret

; rof_scan: con el patron puesto, carry (y el error 3 de CP/M 3) si alguna
; entrada que coincide es de solo lectura (t1')
rof_scan:
        ld hl,0
.l:     call dsearch
        ccf
        ret nc
        ld a,(ROFLAG)           ; (ROFLAG = 0: solo las claves)
        or a
        jr z,.p
        push hl
        ld de,9
        add hl,de
        bit 7,(hl)
        pop hl
        jr nz,rof_err
.p:     FAR2 x_pwent            ; y la clave, si el disco las tiene
        ret c
        ld hl,(SIDX)
        inc hl
        jr .l
; rof_fcb: carry si el FCB abierto es de solo lectura (t1' de la entrada)
rof_fcb:
        ld a,(KFCB+9)
        rla
        ret nc
rof_err:
        ld a,3
        ld (ERRX),a
        scf
        ret

; f_delete: A = 0 o FF
f_delete:
        call fcb_sel
        ld a,0FFh
        ret c
        call ro_check
        ld a,0FFh
        ret c
        call pat_from_kfcb
        ld a,'?'
        ld (PAT+12),a           ; todas las extensiones
        xor a
        ld (PATMODE),a
        ld (SDTMP),a
        ld a,1
        ld (ROFLAG),a
        call rof_scan           ; ninguna de solo lectura ni con clave
        ld a,0FFh
        ret c
        ld hl,0
.l:     call dsearch
        jr c,.end
        ld (hl),0E5h
        push hl
        call dir_write
        pop hl
        ; libera los bloques
        ld de,16
        add hl,de
        call free_map
        ld a,1
        ld (SDTMP),a
        ld hl,(SIDX)
        inc hl
        jr .l
.end:   ld a,(SDTMP)
        or a
        ld a,0FFh
        ret z
        FAR2 x_pwdel            ; y sus XFCB
        xor a
        ret

; free_map: HL = mapa de 16 bytes (ventana 2) -> libera sus bloques
free_map:
        push hl
        ld hl,0
        ld (FRESH),hl
        pop hl
        ld a,(FBIG)
        or a
        jr nz,.w
        ld b,16
.b:     ld e,(hl)
        ld d,0
        push hl
        push bc
        call alv_clr
        pop bc
        pop hl
        inc hl
        djnz .b
        ret
.w:     ld b,8
.ww:    ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push bc
        call alv_clr
        pop bc
        pop hl
        djnz .ww
        ret

; f_rename: KFCB+0..11 nombre viejo, +16..27 nuevo. A = 0 o FF
; f_attrib: lo mismo, pero copia solo los atributos (bit 7) de KFCB+1..11
f_rename:
        xor a
        jr f_ren
f_attrib:
        ld a,1
f_ren:  ld (SEQW),a
        call fcb_sel
        ld a,0FFh
        ret c
        call ro_check
        ld a,0FFh
        ret c
        call pat_from_kfcb
        ld a,'?'
        ld (PAT+12),a
        xor a
        ld (PATMODE),a
        ld (SDTMP),a
        ld a,(SEQW)             ; renombrar: ninguna de solo lectura; y las
        xor 1                   ; claves (tambien para los atributos)
        ld (ROFLAG),a
        call rof_scan
        ld a,0FFh
        ret c
        xor a
        ld (SDTMP),a
        ld hl,0
.l:     call dsearch
        jr c,.end
        push hl
        inc hl
        ld a,(SEQW)
        or a
        jr nz,.at
        ld de,KFCB+17
        ex de,hl
        ld bc,11
        ldir
        jr .wr
.at:    ld de,KFCB+1            ; f1'-f4', t1'-t3' (f5'-f8' son de la llamada,
        ld b,11                 ; no del archivo: quedan como estaban)
.ab:    ld a,b
        sub 4
        cp 4
        jr c,.an                ; B = 7..4: f5'..f8'
        ld a,(de)
        and 80h
        ld c,a
        ld a,(hl)
        and 7Fh
        or c
        ld (hl),a
.an:    inc hl
        inc de
        djnz .ab
        ld a,(KFCB+6)           ; f6': el conteo de bytes del ultimo registro
        rla                     ; (CP/M 3): cr del FCB a s1 de la entrada
        jr nc,.wr
        ld de,13-12
        add hl,de               ; HL estaba en +12
        ld a,(KFCB+32)
        ld (hl),a
.wr:    pop hl
        call dir_write
        ld a,1
        ld (SDTMP),a
        ld hl,(SIDX)
        inc hl
        jr .l
.end:   ld a,(SDTMP)
        or a
        ld a,0FFh
        ret z
        ld a,(SEQW)             ; renombrar: el XFCB tambien
        or a
        jr nz,.e0
        FAR2 x_pwren
.e0:    xor a
        ret

; ---------------------------------------------------------------------------
; lrec: registro logico dentro de la entrada = (ex & EXM)*128 + cr -> HL
lrec_calc:
        ld a,(FEXM)
        ld b,a
        ld a,(KFCB+12)
        and b
        ld h,a
        ld l,0
        srl h
        rr l                    ; *128
        ld a,(KFCB+32)
        add a,l
        ld l,a
        ld (LREC),hl
        ret

; getblk: LREC -> DE = bloque del mapa (0 = sin asignar), HL = su lugar en KFCB
getblk: ld hl,(LREC)
        ld a,(FBSH)
        ld b,a
.s:     srl h
        rr l
        djnz .s
        ld a,(FBIG)
        or a
        jr nz,.w
        ld de,KFCB+16
        add hl,de
        ld e,(hl)
        ld d,0
        ret
.w:     add hl,hl
        ld de,KFCB+16
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        dec hl
        ret

; blk_bad: DE = bloque que trae el FCB -> Carry si no es un bloque de datos de
; la unidad: mas alla de DSM (seria otro disco virtual de la SD) o uno de los
; del directorio (AL0/AL1). Lo encontro FUZZ: un FCB con basura leia, y habria
; escrito, en cualquier lugar de la tarjeta. Conserva BC, DE y HL.
blk_bad:
        push hl
        ld hl,(FDSM)
        or a
        sbc hl,de
        jr c,.x                 ; DE > DSM
        ld a,d
        or a
        jr nz,.ok
        ld a,e
        cp 16
        jr nc,.ok
        push bc
        ld hl,(FDPB)
        ld bc,9
        add hl,bc
        ld a,(hl)               ; AL0: bit 7 = bloque 0
        inc hl
        ld c,(hl)               ; AL1: bit 7 = bloque 8
        ld b,e
        inc b
.r:     dec b
        jr z,.t
        sla c
        rla
        jr .r
.t:     pop bc
        rla                     ; el bit del bloque al carry
        jr c,.x
.ok:    pop hl
        or a
        ret
.x:     pop hl
        scf
        ret

; absrec: DE = bloque -> HL = registro absoluto (FOFF + bloque<<BSH + (LREC & BLM))
absrec: ex de,hl
        ld a,(FBSH)
        ld b,a
.s:     add hl,hl
        djnz .s
        ld a,(FBLM)
        ld c,a
        ld a,(LREC)
        and c
        ld e,a
        ld d,0
        add hl,de
        ld de,(FOFF)
        add hl,de
        ret

; next_ext: pasa a la extension siguiente. A = 0 escribir (crea), 1 leer.
; Carry si no hay (o no se pudo crear).
next_ext:
        ld (NXM),a
        call f_close            ; si se escribio, al directorio
        cp 0FFh
        scf
        ret z
        ld a,(KFCB+12)
        and 1Fh
        inc a
        cp 32
        jr c,.e
        xor a
        ld hl,KFCB+14
        ld c,a
        ld a,(hl)
        and 3Fh
        inc a
        cp 64
        ccf
        ret c
        ld (hl),a
        ld a,c
.e:     ld (KFCB+12),a
        xor a
        ld (KFCB+32),a
        call pat_from_kfcb
        xor a
        ld (PATMODE),a
        call f_open2
        cp 0FFh
        jr nz,.ok
        ld a,(NXM)
        or a
        scf
        ret nz
        call f_make2
        cp 0FFh
        scf
        ret z
.ok:    xor a
        ld (KFCB+32),a
        or a
        ret

; f_read: lectura secuencial (SEQW = 1 avanza; 0 no: aleatoria).
; Copia el registro al DMA del programa. A = 0 bien, 1 fin de archivo
f_readseq:
        call fcb_sel
        ld a,9
        ret c
        ld a,(KFCB+15)
        ld b,a
        ld a,(KFCB+32)
        cp b
        jr c,f_rd
        ld a,b
        cp 80h
        ld a,1
        ret c                   ; RC < 128: fin
        ld a,1
        call next_ext
        ld a,1
        ret c
        ld a,(KFCB+15)
        or a
        ld a,1
        ret z
f_rd:   call lrec_calc
        call getblk
        ld a,d
        or e
        ld a,1
        ret z
        call blk_bad            ; un FCB con basura: ni otro disco ni el directorio
        ld a,1
        ret c
        call absrec
        ld b,0
        call rec_ptr
        ld a,0FFh
        ret c
        ld de,RECBUF
        call ldi128             ; (LDI desenrollado: 16 ciclos por byte, no 21)
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,RECBUF
        ld bc,128
        call copy_out
        xor a
        ret

f_readseq_adv:
        call f_readseq
        or a
        ret nz
        ld hl,KFCB+32
        inc (hl)
        xor a
        ret

; f_write: escribe el registro KFCB+32 desde el DMA. A = 0, 1 (sin directorio), 2 (lleno), FF
f_writeseq:
        call fcb_sel
        ld a,0FFh
        ret c
        call ro_check
        ld a,0FFh
        ret c
        call rof_fcb
        ld a,0FFh
        ret c
        ld a,(KFCB+32)
        cp 80h
        jr c,f_wr
        xor a
        call next_ext
        ld a,1
        ret c
f_wr:   call lrec_calc
        call getblk             ; DE = bloque, HL = lugar en KFCB
        ld a,d
        or e
        jr nz,.have
        push hl
        call alv_alloc
        pop hl
        ld a,2
        ret c
        ld (hl),e
        ld a,(FBIG)
        or a
        jr z,.b8
        inc hl
        ld (hl),d
.b8:    ld (FRESH),de
        ld a,(FDRV)
        ld (FRESHD),a
.have:  call blk_bad            ; un bloque del FCB que no es de datos de la unidad
        ld a,0FFh
        ret c
        push de
        ; del DMA al registro de paso
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,RECBUF
        ld bc,128
        call copy_in
        pop de
        ; si el bloque es nuevo y es el primer registro de un bloque de 512,
        ; no hace falta leerlo de la tarjeta (solo escritura secuencial)
        ld b,0
        ld a,(FRESHD)
        ld hl,FDRV
        cp (hl)
        jr nz,.rd
        ld hl,(FRESH)
        or a
        sbc hl,de
        jr nz,.rd
        ld a,(SEQW)
        or a
        jr z,.rd
        ld a,(LREC)
        and 3
        jr nz,.rd
        ld a,(KFCB+32)          ; y solo mas alla de lo escrito en la extension
        ld hl,KFCB+15           ; (si se volvio atras, lo que hay vale)
        cp (hl)
        jr c,.rd
        inc b
.rd:    push bc
        call absrec
        pop bc
        call rec_ptr
        ld a,0FFh
        ret c
        ex de,hl
        ld hl,RECBUF
        call ldi128             ; (LDI desenrollado: 16 ciclos por byte, no 21)
        call dirty_ix           ; sucio
        ; RC
        ld a,(KFCB+32)
        inc a
        ld hl,KFCB+15
        cp (hl)
        jr c,.nrc
        ld (hl),a
.nrc:   ld hl,KFCB+14
        res 7,(hl)              ; escrito
        xor a
        ret

f_writeseq_adv:
        ld a,1
        ld (SEQW),a
        call f_writeseq
        or a
        ret nz
        ld hl,KFCB+32
        inc (hl)
        xor a
        ret

; f_random: posiciona KFCB segun r0-r2. A = 0 leer, 1 escribir.
; Devuelve A = 0 bien o el codigo de error de CP/M
f_random:
        ld (SDTMP+1),a
        call fcb_sel
        ld a,9
        ret c
        ld a,(SDTMP+1)          ; escribir: ni el disco ni el archivo R/O
        or a
        jr z,.rd
        call ro_check
        ld a,0FFh
        ret c
        call rof_fcb
        ld a,0FFh
        ret c
.rd:
        ld a,(KFCB+35)
        or a
        ld a,6
        ret nz                  ; mas alla del final
        ld hl,(KFCB+33)
        ld a,l
        and 7Fh
        ld c,a                  ; cr
        add hl,hl               ; H = registro / 128
        ld a,h
        and 1Fh
        ld b,a                  ; extension
        ld a,(KFCB+34)
        rrca
        rrca
        rrca
        rrca
        and 0Fh                 ; s2 = registro >> 12
        ld e,a
        ld a,c
        ld (KFCB+32),a
        ld a,(KFCB+12)
        and 1Fh
        cp b
        jr nz,.chg
        ld a,(KFCB+14)
        and 7Fh                 ; (todo menos fwf: C0h de una mala, distinto)
        cp e
        jr z,.same
.chg:   push bc
        push de
        call f_close
        pop de
        pop bc
        cp 0FFh
        ld a,3
        jr z,.bad
        ld a,b
        ld (KFCB+12),a
        ld a,e
        ld (KFCB+14),a
        call pat_from_kfcb
        xor a
        ld (PATMODE),a
        call f_open2
        cp 0FFh
        jr nz,.op
        ld a,(SDTMP+1)
        or a
        ld a,4
        jr z,.bad               ; leer: extension sin escribir
        call f_make2
        cp 0FFh
        ld a,5
        jr z,.bad
.op:    ld a,(KFCB+32)          ; f_open2 no toca cr
.same:  xor a
        ret
; el FCB ya no vale: s2 = C0h, como en CP/M 2.2 (badseek): parece pasado del
; final y no escrito, asi que el f_close que sigue no busca la extension (LINK
; de HI-TECH C lee registros que no hay y despues escribe en otra extension)
.bad:   push af
        ld a,0C0h
        ld (KFCB+14),a
        pop af
        ret

