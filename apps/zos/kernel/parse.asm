; ============================================================================
;  ZOS - BDOS 152 (parse, de MP/M y CP/M 3). En la segunda pagina desde la
;  1.0.3, para dejar lugar en la primera; lo de la primera va con CALL0
; ============================================================================
; BDOS 152 (CP/M 3, MP/M): DE = {texto, FCB}. Devuelve HL = siguiente separador,
; 0 si no queda nada, FFFF si hay error
x_parse:
        ld hl,RECBUF
        ld bc,4
        CALL0 copy_in
        ld de,(RECBUF)
        ld hl,XBUF
        ld bc,128
        CALL0 copy_in
        xor a
        ld (XBUF+127),a
        ld hl,XBUF              ; a mayusculas
.u:     ld a,(hl)
        or a
        jr z,.ux
        cp 'a'
        jr c,.un
        cp 'z'+1
        jr nc,.un
        sub 20h
        ld (hl),a
.un:    inc hl
        jr .u
.ux:    ld hl,XBUF
.sp:    ld a,(hl)               ; espacios y tabuladores
        cp ' '
        jr z,.sk
        cp 9
        jr nz,.go
.sk:    inc hl
        jr .sp
.go:    ld de,KFCB
        CALL0 parse_fcb
        ld de,KFCB+16           ; la clave y el resto en 0
        ld b,20
        xor a
.z:     ld (de),a
        inc de
        djnz .z
        ld a,(hl)               ; ;CLAVE (CP/M 3): a +16..23, el largo a +26
        cp ';'
        jr nz,.np
        inc hl
        ld de,KFCB+16
        ld c,0
.pw:    ld a,(hl)
        CALL0 pw_delim
        jr z,.pe
        ld a,c
        cp 8
        jr nc,.ps
        ld a,(hl)
        ld (de),a
        inc de
        inc c
.ps:    inc hl
        jr .pw
.pe:    ld a,c
        ld (KFCB+26),a
.pf:    ld a,c                  ; en blancos hasta 8
        cp 8
        jr nc,.np
        ld a,' '
        ld (de),a
        inc de
        inc c
        jr .pf
.np:    push hl
        ld hl,KFCB
        ld de,(RECBUF+2)
        ld bc,36
        CALL0 copy_out
        pop hl
        ld a,(hl)
        or a
        jr z,.end
        cp CR
        jr z,.end
        ld de,XBUF
        or a
        sbc hl,de
        ld de,(RECBUF)
        add hl,de
        ret
.end:   ld hl,0
        ret

