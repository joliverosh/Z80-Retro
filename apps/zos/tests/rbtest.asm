; RBTEST: la BDOS 10 de CP/M 3. Primero edita "HOLA" con DE = 0 (en el DMA);
; despues lee lineas en BUF (40 como mucho) y muestra [linea] y su largo,
; hasta una linea Q
        DEVICE NOSLOT64K
        org 100h
        ld sp,0F000h
        ld hl,init              ; DE = 0: la linea ya esta en el DMA (0080)
        ld de,80h
        ld bc,6
        ldir
        ld de,0
        ld c,10
        call 5
        ld hl,81h
        call show
loop:   ld de,buf
        ld c,10
        call 5
        ld hl,buf+1
        call show
        ld a,(buf+1)
        cp 1
        jr nz,loop
        ld a,(buf+2)
        cp 'Q'
        jr nz,loop
        rst 0
; show: HL = cuantos, despues la linea
show:   push hl
        ld e,10
        ld c,2
        call 5
        ld e,'['
        ld c,2
        call 5
        pop hl
        ld b,(hl)
        push bc
.l:     ld a,b
        or a
        jr z,.e
        inc hl
        ld e,(hl)
        push hl
        push bc
        ld c,2
        call 5
        pop bc
        pop hl
        dec b
        jr .l
.e:     ld e,']'
        ld c,2
        call 5
        pop bc
        ld a,b
        add a,'0'
        ld e,a
        ld c,2
        call 5
        ld e,13
        ld c,2
        call 5
        ld e,10
        ld c,2
        jp 5
init:   db 40,4,"HOLA"
buf:    db 40
        ds 42,0
        SAVEBIN "RBTEST.COM",100h,$-100h
