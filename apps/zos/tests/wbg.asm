        device noslot64k
; WBG n: escribe WBGn.DAT de 512 registros (cada uno lleno con su numero), lo cierra y verifica
        org 100h
        ld a,(5Dh)
        ld (fcb+4),a
        ld de,fcb
        ld c,19
        call 5
        ld de,fcb
        ld c,22
        call 5
        ld hl,0
wl:     ld (n),hl
        call fill
        ld de,buf
        ld c,26
        call 5
        ld de,fcb
        ld c,21
        call 5
        or a
        jr nz,bad
        ld hl,(n)
        inc hl
        ld a,h
        cp 2
        jr nz,wl
        ld de,fcb
        ld c,16
        call 5
        xor a
        ld (fcb+12),a
        ld (fcb+14),a
        ld (fcb+32),a
        ld de,fcb
        ld c,15
        call 5
        ld hl,0
rl:     ld (n),hl
        ld de,buf
        ld c,26
        call 5
        ld de,fcb
        ld c,20
        call 5
        or a
        jr nz,bad
        ld hl,(n)
        ld de,(buf)
        or a
        sbc hl,de
        jr nz,bad
        ld hl,(n)
        inc hl
        ld a,h
        cp 2
        jr nz,rl
        ld de,mok
        jr pr
bad:    ld de,mbad
pr:     ld c,9
        call 5
        rst 0
fill:   ex de,hl
        ld hl,buf
        ld b,64
.f:     ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        djnz .f
        ret
mok:    db 13,10,"WBG OK",13,10,'$'
mbad:   db 13,10,"WBG BAD DATA",13,10,'$'
n:      dw 0
fcb:    db 0,"WBGx    DAT"
        ds 24
buf:    ds 128
        savebin "WBG.COM",100h,$-100h
