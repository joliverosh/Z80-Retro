; CMTEST: el modo de consola de CP/M 3 (BDOS 109)
;  CMTEST    : modo 8 (^C no termina): lee teclas con la BDOS 1 y muestra su
;              codigo en hexadecimal hasta una Q
;  CMTEST S  : modo 9 (y la BDOS 11 solo con ^C): espera con la 11, lee y
;              muestra, hasta una Q
;  CMTEST P  : modo 0: muestra 256 lineas y END (para probar ^S y ^Q)
;  CMTEST R  : modo 2 (^S y ^Q son teclas): como CMTEST
        DEVICE NOSLOT64K
        org 100h
        ld sp,0F000h
        ld a,(5Dh)
        cp 'P'
        jr z,lines
        ld e,8
        cp 'S'
        jr nz,.m
        ld e,9
.m:     cp 'R'
        jr nz,.m2
        ld e,0Ah
.m2:    ld a,e
        ld (mode),a
        ld d,0
        ld c,109
        call 5
        ld de,s_go
        ld c,9
        call 5
loop:   ld a,(mode)
        bit 0,a
        jr z,.rd
.st:    ld c,11
        call 5
        or a
        jr z,.st
        ld de,s_cc
        ld c,9
        call 5
.rd:    ld c,1
        call 5
        push af
        call hex
        pop af
        cp 'Q'
        jr nz,loop
        ld de,s_end
        ld c,9
        call 5
        rst 0
hex:    push af
        ld e,' '
        ld c,2
        call 5
        pop af
        push af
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
        jp 5
lines:  ld b,0
.l:     push bc
        ld de,s_line
        ld c,9
        call 5
        pop bc
        djnz .l
        ld de,s_end
        ld c,9
        call 5
        rst 0
mode:   db 0
s_go:   db "GO",13,10,"$"
s_cc:   db " CC$"
s_end:  db 13,10,"END",13,10,"$"
s_line: db "0123456789012345678901234567890123456789012345678901234567890123456789",13,10,"$"
        SAVEBIN "CMTEST.COM",100h,$-100h
