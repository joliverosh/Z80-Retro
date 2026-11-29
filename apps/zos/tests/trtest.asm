; TRTEST: BDOS 99 (truncar). Crea T.DAT de 300 registros, lo deja en 100, lo lee,
; y prueba truncar despues del final (FF), en el 127 (FF: ya no existe) y en el 0.
; Sale: 00300 00 00100 00100 63 FF FF 00 00001
        org 100h
        ld c,19
        ld de,fcb
        call 5
        ld c,22
        ld de,fcb
        call 5
        ld hl,0
w:      push hl
        ld a,l
        ld hl,buf
        ld b,128
f:      ld (hl),a
        inc hl
        djnz f
        ld c,26
        ld de,buf
        call 5
        ld c,21
        ld de,fcb
        call 5
        pop hl
        inc hl
        ld a,h
        cp high 300
        jr nz,w
        ld a,l
        cp low 300
        jr nz,w
        ld c,16
        ld de,fcb
        call 5
        call size               ; 300
        ld hl,99                ; trunca: queda 0..99
        ld (fcb+33),hl
        xor a
        ld (fcb+35),a
        ld c,99
        ld de,fcb
        call 5
        call phex
        call size               ; 100
        ; lee todo y cuenta, y mira el ultimo
        xor a
        ld (fcb+12),a
        ld (fcb+13),a
        ld (fcb+14),a
        ld (fcb+15),a
        ld c,15
        ld de,fcb
        call 5
        xor a
        ld (fcb+32),a
        ld hl,0
r:      push hl
        ld c,26
        ld de,buf
        call 5
        ld c,20
        ld de,fcb
        call 5
        pop hl
        or a
        jr nz,re
        inc hl
        jr r
re:     call pdec
        ld a,(buf)              ; 99 = 63h
        call phex
        ld hl,500               ; fuera del final: FF
        ld (fcb+33),hl
        ld c,99
        ld de,fcb
        call 5
        call phex
        ld hl,127               ; 127: justo el final de la extension 0
        ld (fcb+33),hl
        ld c,99
        ld de,fcb
        call 5
        call phex
        ld hl,0                 ; 0: un registro
        ld (fcb+33),hl
        ld c,99
        ld de,fcb
        call 5
        call phex
        call size
        rst 0
size:   ld c,35
        ld de,fcb
        call 5
        ld hl,(fcb+33)
pdec:   ld de,10000
        call dg
        ld de,1000
        call dg
        ld de,100
        call dg
        ld de,10
        call dg
        ld a,l
        add a,'0'
        call pc
        ld a,' '
        jp pc
dg:     ld a,'0'-1
dl:     inc a
        or a
        sbc hl,de
        jr nc,dl
        add hl,de
        jp pc
phex:   push af
        rrca
        rrca
        rrca
        rrca
        call nib
        pop af
        call nib
        ld a,' '
        jp pc
nib:    and 0Fh
        add a,'0'
        cp '9'+1
        jr c,pc
        add a,7
pc:     push hl
        ld e,a
        ld c,2
        call 5
        pop hl
        ret
fcb:    db 0,"T       DAT"
        ds 24
buf:    ds 128
