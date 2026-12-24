        device noslot64k
; LKHOLD x: escribe LOCK.DAT (100 registros), espera 10 s sin cerrarlo, escribe otros 100, lo
; cierra y lo verifica. LKHOLD U: abre el que hay, cambia el registro 0 y espera, igual.
; LKHOLD D: lo escribe a medias, lo borra el mismo y termina.
BDOS    equ 5
        org 100h
        ld a,(5Dh)
        ld (mode),a
        cp 'U'
        jr z,upd
        ld c,19
        call f
        ld c,22
        call f
        inc a
        jp z,bad
        ld b,100
        call wr
        ld a,(mode)
        cp 'D'
        jr nz,w2
        ld c,19
        call f
        or a
        jr nz,bad
        ld de,mdel
        jr pr
w2:     call hold
        ld b,100
        call wr
        ld c,16
        call f
        inc a
        jr z,bad
        ld b,200
ver:    push bc
        xor a
        ld (fcb+12),a
        ld (fcb+14),a
        ld (fcb+32),a
        ld (n),a
        ld c,15
        call f
        pop bc
        inc a
        jr z,bad
.l:     push bc
        ld c,20
        call f
        pop bc
        or a
        jr nz,bad
        ld a,(n)
        ld hl,80h
        cp (hl)
        jr nz,bad
        inc a
        ld (n),a
        djnz .l
        ld de,mok
        jr pr
upd:    ld c,15
        call f
        inc a
        jr z,bad
        ld b,1
        call wr
        call hold
        ld b,1
        call wr
        ld c,16
        call f
        inc a
        jr z,bad
        ld b,200
        jr ver
bad:    ld de,mbad
pr:     ld c,9
        call BDOS
        rst 0
f:      ld de,fcb
        jp BDOS
wr:     push bc
        ld a,(n)
        ld hl,80h
        ld b,80h
.f:     ld (hl),a
        inc hl
        djnz .f
        inc a
        ld (n),a
        ld c,21
        call f
        pop bc
        or a
        jr nz,bad
        djnz wr
        ret
hold:   ld de,mh
        ld c,9
        call BDOS
        ld de,600               ; 10 s (BDOS 141, tics de 1/60)
        ld c,141
        jp BDOS
mode:   db 0
n:      db 0
mh:     db "LKHOLD WRITING",13,10,'$'
mok:    db 13,10,"LKHOLD OK",13,10,'$'
mdel:   db 13,10,"LKHOLD DELETED",13,10,'$'
mbad:   db 13,10,"LKHOLD BAD",13,10,'$'
fcb:    db 0,"LOCK    DAT"
        ds 24
        savebin "LKHOLD.COM",100h,$-100h
