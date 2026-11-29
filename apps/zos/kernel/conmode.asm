; ============================================================================
;  ZOS - modo de consola de CP/M 3 (BDOS 109; segunda pagina)
;
;  El modo de cada programa va en P_CMODE (y en su SCB, +33h):
;   bit 0: la BDOS 11 dice que hay tecla solo si hay un ^C esperando
;   bit 1: ^S y ^Q son teclas como las demas (si no, paran y siguen la salida)
;   bit 2: la consola sin expandir los tabuladores
;   bit 3: ^C no termina el programa (llega como una tecla mas)
; ============================================================================

; x_ccstat: BDOS 11 con el bit 0: A = FF si hay un ^C en el anillo de la
; consola del programa (y es el de primer plano), 0 si no
x_ccstat:
        CALL0 cur_tty
        ld ix,(CURP)
        ld a,(iy+TT_FG)
        cp (ix+P_PID)
        jr nz,.no
        ld l,(iy+TT_RXT)
        ld h,(iy+TT_RXB)
.l:     ld a,l
        cp (iy+TT_RXH)
        jr z,.no
        ld a,(hl)
        cp 3
        jr z,.yes
        inc l
        jr .l
.yes:   ld a,0FFh
        ret
.no:    CALL0 yield             ; nada: cede el resto de su turno
        xor a
        ret
