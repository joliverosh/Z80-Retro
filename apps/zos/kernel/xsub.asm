; ============================================================================
;  ZOS - XSUB (segunda pagina): las lineas de un .SUB van a los programas
;
;  Como el XSUB de CP/M 2.2: despues de la orden XSUB en un .SUB, cuando un
;  programa de esa consola lee una linea con la BDOS 10, la linea sale de la
;  siguiente del archivo en vez del teclado. El shell es el que lee el .SUB,
;  asi que la cosa va de ida y vuelta:
;
;   1. el shell dice que tiene XSUB (EDh, E = 1): XSOWN de su consola = su
;      entrada de la tabla de procesos;
;   2. un programa de esa consola llama a la BDOS 10 (x_xsread): anota que
;      pide (XSST = 1, XSREQ = el), despierta al shell y duerme;
;   3. el shell, que esta en wait, vuelve con H = FCh (x_xspend), lee la
;      linea siguiente del .SUB (con los $n) y la da con EEh (x_xline): va a
;      XSBUF, XSST = 2, y despierta al programa. Si el .SUB se acabo, DE = 0:
;      XSST = 3 y el programa lee del teclado como siempre;
;   4. el programa copia la linea a su bufer, suelta XSBUF y la muestra.
;
;  XSBUF es uno solo para todas las consolas (XSBOWN dice quien lo usa); el
;  programa lo suelta antes de mostrar la linea, que puede dormir.
; ============================================================================

; xs_w: A = consola, HL = tabla de palabras -> HL = la de esa consola
xs_w:   add a,a
        ld e,a
        ld d,0
        add hl,de
        ret

; xs_st: C = consola -> HL = su XSST
xs_st:  ld b,0
        ld hl,XSST
        add hl,bc
        ret

; xs_own: C = consola -> DE = el shell con XSUB (0 si no hay)
xs_own: ld a,c
        ld hl,XSOWN
        call xs_w
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret

; x_xsread: desde la BDOS 10, con LMX y LN puestos. Z si la linea vino del
; .SUB (ya esta en el bufer del programa); NZ para leer del teclado
x_xsread:
        ld ix,(CURP)
        bit 1,(ix+P_RDF)
        jr nz,.no               ; entrada de un archivo: esa manda
        ld c,(ix+P_TTY)
        call xs_own
        ld a,d
        or e
        jr z,.no                ; nadie tiene XSUB en esta consola
        push ix
        pop hl
        or a
        sbc hl,de
        jr z,.no                ; el mismo shell
        call xs_st
        ld a,(hl)
        or a
        jr nz,.no               ; otro de la consola ya pidio
        ld (hl),1
        push hl
        push de
        ld a,c                  ; quien pide
        ld hl,XSREQ
        call xs_w
        ld a,ixl
        ld (hl),a
        inc hl
        ld a,ixh
        ld (hl),a
        pop hl                  ; despierta al shell (duerme en su entrada)
        CALL0 wakeup
        pop hl                  ; HL = XSST
        di
.sl:    ld a,(hl)
        cp 1
        jr nz,.got
        ld ix,(CURP)
        bit PF_KILL,(ix+P_FLAGS)
        jr nz,.kill
        push hl
        CALL0 sleep             ; en XSST de su consola
        pop hl
        jr .sl
.kill:  ld (hl),0               ; Ctrl-C mientras espera: sigue como siempre
        ei                      ; (la BDOS 10 lo termina)
        jr .no
.got:   ei
        cp 2
        jr z,.line
        ld (hl),0               ; 3: el .SUB no tiene mas
.no:    or 1                    ; NZ
        ret
.line:  ; la linea al bufer del programa (no duerme)
        push hl
        ld hl,XSBUF
.c:     ld a,(hl)
        or a
        jr z,.e
        inc hl
        push hl
        ld c,a
        ld a,(LMX)
        ld b,a
        ld a,(LN)
        cp b
        jr nc,.full
        ld e,a
        ld d,0
        ld hl,(BPARAM)
        inc hl
        inc hl
        add hl,de
        ex de,hl
        ld a,c
        CALL0 ustore
        ld hl,LN
        inc (hl)
.full:  pop hl
        jr .c
.e:     ld a,(LN)               ; el largo
        ld de,(BPARAM)
        inc de
        CALL0 ustore
        pop hl
        ld (hl),0               ; XSST: listo
        xor a                   ; XSBUF libre
        ld (XSBOWN),a
        ld hl,XSBOWN
        CALL0 wakeup
        ; y se muestra, como si se hubiera escrito (esto puede dormir)
        ld b,0
.ec:    ld a,(LN)
        cp b
        jr z,.ee
        push bc
        ld e,b
        ld d,0
        ld hl,(BPARAM)
        inc hl
        inc hl
        add hl,de
        ex de,hl
        CALL0 ufetch
        CALL0 c_out
        pop bc
        inc b
        jr .ec
.ee:    ld a,CR
        CALL0 c_out
        xor a                   ; Z
        ret

; x_xspend: desde wait, antes de dormir. NZ si un programa de la consola del
; que espera le pide una linea (y el que espera es el que tiene XSUB)
x_xspend:
        push hl
        push de
        push bc
        push ix
        ld ix,(CURP)
        ld c,(ix+P_TTY)
        call xs_st
        ld a,(hl)
        cp 1
        jr nz,.z
        call xs_own
        push ix
        pop hl
        or a
        sbc hl,de
        jr nz,.z
        or 1
        jr .r
.z:     xor a
.r:     pop ix
        pop bc
        pop de
        pop hl
        ret

; x_xsub (EDh): E = 1 el shell que llama tiene XSUB en su consola, 0 ya no
x_xsub: ld ix,(CURP)
        ld c,(ix+P_TTY)
        ld a,c
        ld hl,XSOWN
        push de
        call xs_w
        pop de
        ld a,e
        or a
        jr z,.off
        ld a,ixl
        ld (hl),a
        inc hl
        ld a,ixh
        ld (hl),a
        ld hl,0
        ret
.off:   ld (hl),0
        inc hl
        ld (hl),0
        call xs_st              ; alguien esperaba: que lea del teclado
        ld a,(hl)
        cp 1
        jr nz,.r
        ld (hl),3
        CALL0 wakeup
.r:     ld hl,0
        ret

; x_xline (EEh): DE = la linea (terminada en 0, hasta 127) o 0 si no hay
; mas -> HL = 0, o FFFF si nadie la pedia
x_xline:
        ld ix,(CURP)
        ld c,(ix+P_TTY)
        call xs_st
        ld a,(hl)
        cp 1
        jr nz,.bad
        ld a,d
        or e
        jr z,.none
        di
.w:     ld a,(XSBOWN)           ; XSBUF libre?
        or a
        jr z,.free
        push de
        push bc
        ld hl,XSBOWN
        CALL0 sleep
        pop bc
        pop de
        jr .w
.free:  ld a,c
        inc a
        ld (XSBOWN),a
        ei
        push bc
        ld hl,XSBUF
        ld bc,127
        CALL0 copy_in
        xor a
        ld (XSBUF+127),a
        pop bc
        call xs_st
        ld a,(hl)               ; el que pidio todavia espera?
        cp 1
        jr nz,.gone
        ld (hl),2
        jr .wk
.gone:  xor a
        ld (XSBOWN),a
        jr .bad
.none:  ld (hl),3
.wk:    CALL0 wakeup            ; HL = XSST: el que pidio
        ld hl,0
        ret
.bad:   ld hl,0FFFFh
        ret
