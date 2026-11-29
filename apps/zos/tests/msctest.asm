; BDOS 44: escribe 40 registros de a 8 (registro i lleno con i), lee de a 16 y compara
        DEVICE NOSLOT64K
        org 100h
        ld sp,0F000h
        ld de,fcb
        ld c,19
        call 5
        ld de,fcb
        ld c,22
        call 5
        ; llena buf: 40 registros
        ld hl,buf
        ld c,0
.f:     ld b,128
.f1:    ld (hl),c
        inc hl
        djnz .f1
        inc c
        ld a,c
        cp 40
        jr nz,.f
        ld e,8
        ld c,44
        call 5
        ld hl,buf
        ld b,5
.w:     push bc
        push hl
        ex de,hl
        ld c,26
        call 5
        ld de,fcb
        ld c,21
        call 5
        ld (last),hl
        pop hl
        pop bc
        or a
        jp nz,bad
        ld de,1024
        add hl,de
        djnz .w
        ld de,fcb
        ld c,16
        call 5
        ; lee de a 16
        xor a
        ld (fcb+12),a
        ld (fcb+32),a
        ld de,fcb
        ld c,15
        call 5
        ld e,16
        ld c,44
        call 5
        ld hl,rbuf
        ld b,3
.r:     push bc
        push hl
        ex de,hl
        ld c,26
        call 5
        ld de,fcb
        ld c,20
        call 5
        ld (last),hl
        pop hl
        pop bc
        or a
        jr nz,.eof
        ld de,2048
        add hl,de
        djnz .r
.eof:   ; last H = registros leidos en la ultima: 8 en las dos mitades (88h, desde
        ; la 0.3: MP/M los da en la alta, CP/M 3 en la baja), con 16 o menos pedidos
        ld a,(last+1)
        cp 88h
        jp nz,bad
        ld hl,buf
        ld de,rbuf
        ld bc,40*128
.c:     ld a,(de)
        cp (hl)
        jp nz,bad
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.c
        ld de,ok
        jr pr
bad:    push af
        ld a,(last+1)
        call hx
        ld a,(last)
        call hx
        pop af
        call hx
        ld de,err
pr:     ld c,9
        call 5
        ld e,1
        ld c,44
        call 5
        jp 0
hx:     push af
        rrca
        rrca
        rrca
        rrca
        call .n
        pop af
.n:     and 0Fh
        add a,'0'
        cp '9'+1
        jr c,$+4
        add a,7
        ld e,a
        ld c,2
        jp 5
ok:     db "MSC OK",13,10,"$"
err:    db "MSC ERROR",13,10,"$"
last:   dw 0
fcb:    db 1,"MSC     DAT",0,0,0,0
        ds 20,0
buf:    ds 40*128
rbuf:   ds 48*128
        SAVEBIN "MSCTEST.COM", 100h, buf-100h
