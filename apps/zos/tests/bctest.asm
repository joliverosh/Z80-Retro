; BCTEST: el conteo de bytes del ultimo registro (CP/M 3): crea BC.DAT con un
; registro, pone 57 con la BDOS 30 (f6' y cr), lo busca y muestra s1 de la
; entrada (debe dar 39h) y si f6' quedo en el nombre (debe dar 00)
        DEVICE NOSLOT64K
        org 100h
        ld sp,0F000h
        ld de,fcb
        ld c,19
        call 5
        ld de,fcb
        ld c,22
        call 5
        ld de,fcb
        ld c,21
        call 5
        ld de,fcb
        ld c,16
        call 5
        ld a,(fcb+6)
        or 80h
        ld (fcb+6),a
        ld a,57
        ld (fcb+32),a
        ld de,fcb
        ld c,30
        call 5
        ld a,(fcb+6)
        and 7Fh
        ld (fcb+6),a
        ld de,fcb
        ld c,17
        call 5
        rlca                    ; A*32: la entrada en el DMA
        rlca
        rlca
        rlca
        rlca
        ld l,a
        ld h,0
        ld de,80h
        add hl,de
        push hl
        ld de,13
        add hl,de
        ld a,(hl)
        call hex
        pop hl
        ld de,6
        add hl,de
        ld a,(hl)
        and 80h
        call hex
        rst 0
hex:    push af
        rrca
        rrca
        rrca
        rrca
        call .d
        pop af
.d:     and 0Fh
        add a,'0'
        cp '9'+1
        jr c,.p
        add a,7
.p:     ld e,a
        ld c,2
        call 5
        ret
fcb:    db 0,"BC      DAT",0,0,0,0
        ds 20,0
        SAVEBIN "BCTEST.COM",100h,$-100h
