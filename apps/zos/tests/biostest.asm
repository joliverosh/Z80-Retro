; BIOS de disco: SELDSK A:, lee el sector 0 de la primera pista despues de
; las reservadas (OFF del DPB: el directorio) y la escribe igual
        DEVICE NOSLOT64K
        org 100h
        ld sp,0F000h
        ld hl,(1)
        ld de,24                ; SELDSK = base+27 = (0001)+24
        add hl,de
        ld (sel),hl
        ld de,3
        add hl,de
        ld (strk),hl
        add hl,de
        ld (ssec),hl
        add hl,de
        ld (sdma),hl
        add hl,de
        ld (rd),hl
        add hl,de
        ld (wr),hl
        ld c,0
        ld hl,(sel)
        call jphl
        ld a,h
        or l
        jr z,bad
        ld de,10                ; DPH+10: el DPB (CP/M 2.2)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,13                ; DPB+13: OFF
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld hl,(strk)
        call jphl
        ld bc,0
        ld hl,(ssec)
        call jphl
        ld bc,buf
        ld hl,(sdma)
        call jphl
        ld hl,(rd)
        call jphl
        or a
        jr nz,bad
        ld a,(buf+1)            ; primera letra del primer archivo
        ld e,a
        ld c,2
        call 5
        ld c,1
        ld hl,(wr)
        call jphl
        or a
        jr nz,bad
        ld de,ok
        ld c,9
        call 5
        jp 0
bad:    ld de,err
        ld c,9
        call 5
        jp 0
jphl:   jp (hl)
ok:     db " BIOS OK",13,10,"$"
err:    db "BIOS ERROR",13,10,"$"
sel:    dw 0
strk:   dw 0
ssec:   dw 0
sdma:   dw 0
rd:     dw 0
wr:     dw 0
buf:    ds 128
        SAVEBIN "BIOSTEST.COM", 100h, $-100h
