; prueba del sistema de archivos: crear, escribir, cerrar, abrir, leer, aleatorio, tamano, borrar
        DEVICE NOSLOT64K
        org 100h
BDOS    equ 5
NREC    equ 300
start:  ld sp,0F000h
        ld de,fcb
        ld c,19
        call 5                  ; borra si existe
        call rfcb
        ld de,fcb
        ld c,22
        call 5
        call show
        db "make ",0
        ; escribe NREC registros
        ld hl,0
        ld (n),hl
.w:     ld hl,(n)
        ld a,l
        ld hl,buf
        ld b,128
.f:     ld (hl),a
        inc hl
        djnz .f
        ld de,buf
        ld c,26
        call 5
        ld de,fcb
        ld c,21
        call 5
        or a
        jr nz,.werr
        ld hl,(n)
        inc hl
        ld (n),hl
        ld de,NREC
        or a
        sbc hl,de
        jr nz,.w
        jr .wok
.werr:  call show
        db "write err ",0
        ld hl,(n)
        call phex
        jp 0
.wok:   ld de,fcb
        ld c,16
        call 5
        call show
        db "close ",0
        call rfcb
        ld de,fcb
        ld c,15
        call 5
        call show
        db "open ",0
        ld hl,0
        ld (n),hl
.r:     ld de,buf
        ld c,26
        call 5
        ld de,fcb
        ld c,20
        call 5
        or a
        jr nz,.reof
        ld a,(n)
        ld hl,buf
        ld b,128
.c:     cp (hl)
        jr nz,.bad
        inc hl
        djnz .c
        ld hl,(n)
        inc hl
        ld (n),hl
        jr .r
.bad:   call show
        db "BAD DATA rec ",0
        ld hl,(n)
        call phex
        jp 0
.reof:  call show
        db "read eof ",0
        ld hl,(n)
        call phex
        ; aleatorio: registro 200
        ld hl,200
        ld (fcb+33),hl
        xor a
        ld (fcb+35),a
        ld de,fcb
        ld c,33
        call 5
        call show
        db "rdrand ",0
        ld a,(buf)
        ld l,a
        ld h,0
        call phex
        ; tamano
        ld de,fcb
        ld c,35
        call 5
        call show
        db "size ",0
        ld hl,(fcb+33)
        call phex
        ld de,fcb
        ld c,19
        call 5
        call show
        db "delete ",0
        jp 0

rfcb:   ld hl,fcb0
        ld de,fcb
        ld bc,36
        ldir
        ret

; show: A = codigo; imprime el texto que sigue a la llamada y A en hex
show:   ex (sp),hl
        push af
.l:     ld a,(hl)
        inc hl
        or a
        jr z,.e
        push hl
        ld e,a
        ld c,2
        call 5
        pop hl
        jr .l
.e:     pop af
        ex (sp),hl
        push af
        call phexa
        ld e,13
        ld c,2
        call 5
        ld e,10
        ld c,2
        call 5
        pop af
        ret
phex:   ld a,h
        call phexa
        ld a,l
        call phexa
        ld e,13
        ld c,2
        call 5
        ld e,10
        ld c,2
        jp 5
phexa:  push hl
        push af
        rrca
        rrca
        rrca
        rrca
        call .n
        pop af
        call .n
        pop hl
        ret
.n:     and 0Fh
        add a,'0'
        cp '9'+1
        jr c,$+4
        add a,7
        push af
        ld e,a
        ld c,2
        call 5
        pop af
        ret
n:      dw 0
fcb0:   db 1,"TEST    DAT",0,0,0,0
        ds 20,0
fcb:    ds 36
buf:    ds 128
        SAVEBIN "FSTEST.COM", 100h, $-100h
