; BDOS 59: carga OVL.DAT en 8000 y lo muestra; NOHAY.DAT da FF
        DEVICE NOSLOT64K
        org 100h
        ld sp,0F000h
        ld de,fcb
        ld c,59
        call 5
        call phex
        ld de,8000h
        ld c,9
        call 5
        ld de,fcb2
        ld c,59
        call 5
        call phex
        ld de,crlf
        ld c,9
        call 5
        rst 0
phex:   push af
        rrca
        rrca
        rrca
        rrca
        call .n
        pop af
.n:     and 15
        add a,'0'
        cp '9'+1
        jr c,.p
        add a,7
.p:     ld e,a
        ld c,2
        jp 5
fcb:    db 0,"OVL     DAT"
        ds 21,0
        dw 8000h
        db 0
fcb2:   db 0,"NOHAY   DAT"
        ds 21,0
        dw 8000h
        db 0
crlf:   db 13,10,'$'
        SAVEBIN "tests/OVTEST.COM",100h,$-100h
