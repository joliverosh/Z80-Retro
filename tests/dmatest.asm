; DMATEST.COM - escribe y lee T.DAT con el DMA en direcciones que cruzan 16K
; Ensamblar: zmac --zmac dmatest.asm ; copiar zout/dmatest.cim como DMATEST.COM.
; Correr en CP/M (BOS 1) desde un disco de la SD: debe decir "DMATEST OK".
BDOS    equ 5
        org 100h
        ld sp,stack
        ld hl,dmas          ; para cada DMA de la lista
nextd:  ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        jr z,done
        push hl
        ld (dma),de
        call onedma
        pop hl
        jr nextd
done:   ld de,msok
        ld a,(fails)
        or a
        jr z,pr
        ld de,msbad
pr:     ld c,9
        call BDOS
        rst 0

onedma: ld de,msdma
        ld c,9
        call BDOS
        ld hl,(dma)
        call phex16
        ; borrar y crear T.DAT
        call fcbclr
        ld de,fcb
        ld c,19
        call BDOS
        call fcbclr
        ld de,fcb
        ld c,22
        call BDOS
        inc a
        jp z,fail
        ld de,(dma)
        ld c,26
        call BDOS
        xor a
        ld (rec),a
wloop:  call fill
        ld de,fcb
        ld c,21
        call BDOS
        or a
        jp nz,fail
        ld hl,rec
        inc (hl)
        ld a,(hl)
        cp NREC
        jr nz,wloop
        ld de,fcb
        ld c,16
        call BDOS
        ; leer y comparar
        call fcbclr
        ld de,fcb
        ld c,15
        call BDOS
        inc a
        jp z,fail
        ld de,(dma)
        ld c,26
        call BDOS
        xor a
        ld (rec),a
rloop:  ld hl,(dma)         ; ensuciar el buffer
        ld b,128
cl:     ld (hl),0E5h
        inc hl
        djnz cl
        ld de,fcb
        ld c,20
        call BDOS
        or a
        jp nz,fail
        call check
        jp nz,fail
        ld hl,rec
        inc (hl)
        ld a,(hl)
        cp NREC
        jr nz,rloop
        ld de,msok1
        ld c,9
        jp BDOS
fail:   ld hl,fails
        inc (hl)
        ld de,msf
        ld c,9
        call BDOS
        ld a,(rec)
        call phex8
        ret

NREC    equ 40
; patron: byte i del registro r = r*7 + i*3 + 1
fill:   ld hl,(dma)
        ld a,(rec)
        ld c,a
        add a,a
        add a,a
        add a,a
        sub c
        inc a
        ld b,128
fl:     ld (hl),a
        inc hl
        add a,3
        djnz fl
        ret
check:  ld hl,(dma)
        ld a,(rec)
        ld c,a
        add a,a
        add a,a
        add a,a
        sub c
        inc a
        ld b,128
ck:     cp (hl)
        ret nz
        inc hl
        add a,3
        djnz ck
        xor a
        ret

fcbclr: ld hl,fcb+12
        ld b,24
fc:     ld (hl),0
        inc hl
        djnz fc
        ret
phex16: ld a,h
        call phex8
        ld a,l
phex8:  push af
        rrca
        rrca
        rrca
        rrca
        call nib
        pop af
nib:    and 0Fh
        add a,90h
        daa
        adc a,40h
        daa
        push hl
        ld e,a
        ld c,2
        call BDOS
        pop hl
        ret

dmas:   dw 2000h,3FC0h,3FF0h,7FC0h,0BFC0h,3F81h,0
dma:    dw 0
rec:    db 0
fails:  db 0
fcb:    db 0,'T       DAT'
        ds 24
msdma:  db 13,10,'DMA $'
msok1:  db ' ok$'
msf:    db ' FALLA en registro $'
msok:   db 13,10,'DMATEST OK',13,10,'$'
msbad:  db 13,10,'DMATEST FALLA',13,10,'$'
        ds 64
stack:
