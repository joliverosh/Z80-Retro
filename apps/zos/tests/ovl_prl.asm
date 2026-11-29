; El overlay de tests/ovtest.sh. OVL.PRL se arma ensamblandolo en 100h y en
; 200h (cambiando el org): los bytes que difieren son el mapa de reubicacion;
; cabecera de 256 con el largo en +1, el codigo de 100h y el mapa.
        DEVICE NOSLOT64K
        org 100h
s:      ld de,msg
        ld c,9
        call 5
        ld hl,(ptr)
        ld a,(hl)
        cp 'P'
        ld de,ok
        jr z,.p
        ld de,mal
.p:     ld c,9
        jp 5
ptr:    dw msg+9
msg:    db "desde el PRL: $"
ok:     db "reubicado",13,10,'$'
mal:    db "MAL",13,10,'$'
        SAVEBIN "p100.bin",s,$-s
