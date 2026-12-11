; XTEST: escribe X.DAT (200 registros) con el DMA en 3FC0 (cruza 4000h) y lo
; lee con el DMA en 7FC0 (cruza 8000h), comparando. Dice OK o BAD n
        DEVICE NOSLOT64K
        org 100h
start:  ld sp,0F000h
        ld de,fcb
        ld c,19
        call 5
        call rfcb
        ld de,fcb
        ld c,22
        call 5
        ld de,3FC0h
        ld c,26
        call 5
        ld hl,0
        ld (n),hl
.w:     ld a,(n)
        ld hl,3FC0h
        ld b,128
.f:     ld (hl),a
        inc a
        inc hl
        djnz .f
        ld de,fcb
        ld c,21
        call 5
        or a
        jr nz,.bad
        ld hl,(n)
        inc hl
        ld (n),hl
        ld de,200
        or a
        sbc hl,de
        jr nz,.w
        ld de,fcb
        ld c,16
        call 5
        call rfcb
        ld de,fcb
        ld c,15
        call 5
        ld de,7FC0h
        ld c,26
        call 5
        ld hl,0
        ld (n),hl
.r:     ld de,fcb
        ld c,20
        call 5
        or a
        jr nz,.bad
        ld a,(n)
        ld hl,7FC0h
        ld b,128
.c:     cp (hl)
        jr nz,.bad
        inc a
        inc hl
        djnz .c
        ld hl,(n)
        inc hl
        ld (n),hl
        ld de,200
        or a
        sbc hl,de
        jr nz,.r
        ld de,ok
        ld c,9
        call 5
        rst 0
.bad:   ld de,bad
        ld c,9
        call 5
        rst 0
rfcb:   xor a
        ld (fcb+12),a
        ld (fcb+32),a
        ret
n:      dw 0
ok:     db "XTEST OK",13,10,"$"
bad:    db "XTEST BAD",13,10,"$"
fcb:    db 0,"X       DAT"
        ds 24
        SAVEBIN "XTEST.COM",100h,$-100h
