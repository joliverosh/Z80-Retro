; BIOS de CP/M 3: entradas 17-32 directas y por la BDOS 50, y el destino
; del JP de CONOUT llamado directo (como MBASIC)
        DEVICE NOSLOT64K
        org 100h
        ld sp,0F000h
        ; 1) CONOUT por el destino del JP (FF0C+1)
        ld hl,(1)
        ld l,0Ch+1
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (cout),de
        ld c,'D'
        call ccall
        ld c,13
        call ccall
        ld c,10
        call ccall
        ; 2) MOVE directo (25 = FF4B): de src a dst, 5 bytes
        ld hl,(1)
        ld l,4Bh
        ld (pv),hl
        ld de,src
        ld hl,dst
        ld bc,7
        call pvcall
        ld de,dst
        ld c,9
        call 5
        ; 3) MOVE por la BDOS 50
        ld a,25
        ld (pb),a
        ld hl,src2
        ld (pb+4),hl            ; DE
        ld hl,dst
        ld (pb+6),hl            ; HL
        ld hl,8
        ld (pb+2),hl            ; BC
        ld de,pb
        ld c,50
        call 5
        ld de,dst
        ld c,9
        call 5
        ; 4) DEVTBL (20): el primer nombre
        ld hl,(1)
        ld l,3Ch
        ld (pv),hl
        call pvcall
        ld de,dbuf
        ld bc,6
        ldir
        ld de,dbuf
        ld c,9
        call 5
        ; 5) DRVTBL (22), CONOST (17), AUXIST (18): en hexa
        ld hl,(1)
        ld l,42h
        ld (pv),hl
        call pvcall
        call phex16
        ld hl,(1)
        ld l,33h
        ld (pv),hl
        call pvcall
        call phex8
        ld hl,(1)
        ld l,36h
        ld (pv),hl
        call pvcall
        call phex8
        ; 6) TIME (26, C=0): el SCB +58 cambia
        ld a,49
        ld (sp49),a
        ld c,0
        ld hl,(1)
        ld l,4Eh
        ld (pv),hl
        call pvcall
        ld de,ok
        ld c,9
        call 5
        rst 0
ccall:  ld hl,(cout)
        jp (hl)
pvcall: ld hl,(pv)
        push hl
        ld hl,dst               ; (para MOVE: HL lo pone antes)
        ret
phex16: push hl
        ld a,h
        call phex8a
        pop hl
        ld a,l
        call phex8a
        ld e,' '
        ld c,2
        jp 5
phex8:  call phex8a
        ld e,' '
        ld c,2
        jp 5
phex8a: push af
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
cout:   dw 0
pv:     dw 0
sp49:   db 0
src:    db "MOVE",13,10,'$'
src2:   db "BDOS50",13,10,'$'
dst:    ds 16,'$'
dbuf:   db "123456",13,10,'$'
pb:     ds 9,0
ok:     db 13,10,"B3 OK",13,10,'$'
        SAVEBIN "tests/B3TEST.COM",100h,$-100h
