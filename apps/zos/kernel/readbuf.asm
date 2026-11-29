; ============================================================================
;  ZOS - BDOS 10 (leer una linea) con la edicion de CP/M 3 (segunda pagina)
;
;  DE = bufer: +0 largo maximo, +1 cuantos (al volver), +2 la linea. Con
;  DE = 0 el bufer es el DMA y ya trae una linea (+1 cuantos) para editar.
;  Teclas (como CP/M 3; la pantalla se arregla con BS y reescribiendo, sin
;  secuencias de escape):
;   CR, LF   terminan              ^H, DEL  borra la de la izquierda
;   ^A / ^F  cursor a la izquierda / derecha
;   ^B       al principio de la linea (o al final, si ya esta al principio)
;   ^G       borra la del cursor    ^K  borra del cursor al final
;   ^X       borra lo de la izquierda del cursor
;   ^U       borra toda la linea (^W la recupera)
;   ^W       la linea anterior (la que quedo en el bufer), si no hay nada
;            escrito; si no, el cursor al final
;   ^R       la vuelve a escribir en una linea nueva    ^E  pasa de linea
;   ^C       al principio termina el programa (salvo BDOS 109 bit 3)
;  Las teclas de control que no son de edicion entran a la linea y se ven
;  como ^X (dos columnas). La entrada de un archivo (<) va sin eco ni edicion.
;  El estado de la edicion va en el SCB del programa (+0 cursor, +1 largo de
;  la anterior, +2 la tecla): la llamada puede dormir esperando teclas.
; ============================================================================
RB_CP   equ SCB+0
RB_OLD  equ SCB+1
RB_KEY  equ SCB+2

x_readbuf:
        ld hl,(BPARAM)
        ld a,h
        or l
        jr nz,.buf
        ld ix,(CURP)            ; DE = 0: el DMA, con una linea para editar
        ld l,(ix+P_DMA)
        ld h,(ix+P_DMA+1)
        ld (BPARAM),hl
        call rb_head
        ld a,b
        ld (LN),a
        ld (RB_CP),a
        xor a
        ld (RB_OLD),a
        ld a,(LN)
        ld e,a
        xor a
        call rb_prt             ; se muestra
        jr rb_loop
.buf:   call rb_head
        ld a,b                  ; la anterior: lo que dice +1, si cabe
        ld (RB_OLD),a
        xor a
        ld (LN),a
        ld (RB_CP),a
        call x_xsread           ; XSUB: la linea sale del .SUB que corre
        ret z
        ld ix,(CURP)
        bit 1,(ix+P_RDF)
        jp nz,rb_file
        ; sigue en rb_loop

; ---------------------------------------------------------------- teclado
rb_loop:
        CALL0 c_in
        cp CR
        jp z,rb_end
        cp LF
        jp z,rb_end
        cp 8
        jp z,rb_bsk
        cp 7Fh
        jp z,rb_bsk
        cp 1
        jp z,rb_left
        cp 6
        jp z,rb_right
        cp 2
        jp z,rb_home
        cp 5
        jp z,rb_phys
        cp 7
        jp z,rb_delc
        cp 0Bh
        jp z,rb_kend
        cp 12h
        jp z,rb_retype
        cp 15h
        jp z,rb_kall
        cp 17h
        jp z,rb_recall
        cp 18h
        jp z,rb_kleft
        cp 10h
        jr nz,.nop
        CALL0 cur_tty           ; ^P: la consola tambien a la impresora (o ya no)
        di
        ld a,(iy+TT_FLG)
        xor 8
        ld (iy+TT_FLG),a
        ei
        jp rb_loop
.nop:   cp 3
        jr nz,rb_ins
        ld ix,(CURP)            ; ^C
        bit 3,(ix+P_CMODE)
        jr nz,rb_ins            ; BDOS 109 bit 3: una tecla mas
        ld a,(LN)
        or a
        jr nz,rb_loop           ; en medio de la linea: nada
        ld a,'^'
        call rb_out
        ld a,'C'
        call rb_out
        ld (ix+P_EXIT),0
        CALL0 k_exit_cur

; insertar A en el cursor
rb_ins: ld (RB_KEY),a
        ld a,(LMX)
        ld b,a
        ld a,(LN)
        cp b
        jp nc,rb_loop           ; lleno
        ld b,a                  ; corre a la derecha lo del cursor en adelante
.sh:    ld a,(RB_CP)
        cp b
        jr z,.put
        push bc
        ld a,b
        dec a
        call rb_fetch
        ld c,a
        ld a,b
        call rb_store
        pop bc
        dec b
        jr .sh
.put:   ld a,(RB_KEY)
        ld c,a
        ld a,(RB_CP)
        call rb_store
        ld hl,LN
        inc (hl)
        ld a,(LN)               ; se ve desde el cursor hasta el final
        ld e,a
        ld a,(RB_CP)
        call rb_prt
        ld a,(RB_CP)            ; y vuelve hasta despues de la nueva
        inc a
        ld (RB_CP),a
        ld hl,LN
        ld e,(hl)
        call rb_wid
        call rb_back
        jp rb_loop

; ^A: a la izquierda
rb_left:
        ld a,(RB_CP)
        or a
        jp z,rb_loop
        dec a
        ld (RB_CP),a
        call rb_fetch
        call rb_cw
        ld e,a
        ld d,0
        call rb_back
        jp rb_loop

; ^F: a la derecha
rb_right:
        ld a,(RB_CP)
        ld hl,LN
        cp (hl)
        jp nc,rb_loop
        ld e,a
        inc e
        call rb_prt
        ld hl,RB_CP
        inc (hl)
        jp rb_loop

; ^B: al principio, o al final si ya esta al principio
rb_home:
        ld a,(RB_CP)
        or a
        jr z,.end
        ld e,a
        xor a
        call rb_wid
        call rb_back
        xor a
        ld (RB_CP),a
        jp rb_loop
.end:   ld a,(LN)
        ld e,a
        xor a
        call rb_prt
        ld a,(LN)
        ld (RB_CP),a
        jp rb_loop

; ^E: sigue en la linea de abajo (la linea no termina)
rb_phys:
        ld a,CR
        call rb_out
        ld a,LF
        call rb_out
        jp rb_loop

; ^H, DEL: borra la de la izquierda
rb_bsk: ld a,(RB_CP)
        or a
        jp z,rb_loop
        dec a
        ld (RB_CP),a
        call rb_fetch
        call rb_cw
        ld e,a
        ld d,0
        call rb_back
        ; sigue como ^G

; ^G: borra la del cursor
rb_delc:
        ld a,(RB_CP)
        ld hl,LN
        cp (hl)
        jp nc,rb_loop
        call rb_fetch
        call rb_cw
        ld (RB_KEY),a           ; su ancho
        ld a,(RB_CP)            ; corre a la izquierda lo que sigue
        ld b,a
.sh:    ld a,b
        inc a
        ld hl,LN
        cp (hl)
        jr nc,.sx
        call rb_fetch
        ld c,a
        ld a,b
        push bc
        call rb_store
        pop bc
        inc b
        jr .sh
.sx:    ld hl,LN
        dec (hl)
        ; se ve: lo que sigue, blancos donde estaba y vuelta al cursor
rb_fix: ld a,(LN)
        ld e,a
        ld a,(RB_CP)
        call rb_prt
        ld a,(RB_KEY)
        ld e,a
        ld d,0
        call rb_spc
        ld a,(LN)
        ld e,a
        ld a,(RB_CP)
        call rb_wid             ; DE = ancho de lo que sigue
        ld a,(RB_KEY)
        ld l,a
        ld h,0
        add hl,de
        ex de,hl
        call rb_back
        jp rb_loop

; ^K: borra del cursor al final
rb_kend:
        ld a,(LN)
        ld e,a
        ld a,(RB_CP)
        call rb_wid
        push de
        call rb_spc
        pop de
        call rb_back
        ld a,(RB_CP)
        ld (LN),a
        jp rb_loop

; ^X: borra lo de la izquierda del cursor
rb_kleft:
        ld a,(RB_CP)
        or a
        jp z,rb_loop
        ld e,a
        xor a
        call rb_wid             ; el ancho que se va
        push de
        call rb_back
        ld a,(RB_CP)            ; corre lo que sigue al principio
        ld c,a
        ld b,0
.sh:    ld a,c
        ld hl,LN
        cp (hl)
        jr nc,.sx
        push bc
        call rb_fetch
        pop bc
        push bc
        ld c,a
        ld a,b
        call rb_store
        pop bc
        inc b
        inc c
        jr .sh
.sx:    ld a,b
        ld (LN),a
        xor a
        ld (RB_CP),a
        pop de                  ; lo que se fue: en blanco
        ld a,e                  ; (hasta 255 columnas: en RB_KEY no cabe
        ld (RB_KEY),a           ; mas, y una linea no pasa de 255 x 2)
        ld a,d
        or a
        jp z,rb_fix
        ld a,0FFh
        ld (RB_KEY),a
        jp rb_fix

; ^U: borra toda la linea (^W la trae de vuelta)
rb_kall:
        ld a,(RB_CP)
        ld e,a
        xor a
        call rb_wid
        call rb_back
        ld a,(LN)
        ld e,a
        xor a
        call rb_wid
        push de
        call rb_spc
        pop de
        call rb_back
        ld a,(LN)
        ld (RB_OLD),a
        xor a
        ld (LN),a
        ld (RB_CP),a
        jp rb_loop

; ^R: la vuelve a escribir en una linea nueva
rb_retype:
        ld a,'#'
        call rb_out
        ld a,CR
        call rb_out
        ld a,LF
        call rb_out
        ld a,(LN)
        ld e,a
        xor a
        call rb_prt
        ld a,(LN)
        ld e,a
        ld a,(RB_CP)
        call rb_wid
        call rb_back
        jp rb_loop

; ^W: la anterior si no hay nada; si no, el cursor al final
rb_recall:
        ld a,(LN)
        or a
        jr nz,.end
        ld a,(RB_OLD)
        or a
        jp z,rb_loop
        ld (LN),a
.end:   ld a,(LN)
        ld e,a
        ld a,(RB_CP)
        call rb_prt
        ld a,(LN)
        ld (RB_CP),a
        jp rb_loop

; fin: el largo en +1 y CR
rb_end: ld a,(LN)
        ld de,(BPARAM)
        inc de
        CALL0 ustore
        ld a,CR
        call rb_out
        xor a
        ret

; ---------------------------------------------------------------- de un archivo
; sin eco ni edicion; el LF despues del CR no cuenta; ^Z solo en una linea
rb_file:
        CALL0 c_in
        cp CR
        jr z,.end
        cp LF
        jr z,rb_file
        cp 1Ah
        jr nz,.ch
        ld a,(LN)
        or a
        jr nz,.end
        ld a,1Ah
        ld c,a
        xor a
        call rb_store
        ld a,1
        ld (LN),a
        jr .end
.ch:    ld c,a
        ld a,(LMX)
        ld b,a
        ld a,(LN)
        cp b
        jr nc,rb_file
        call rb_store
        ld hl,LN
        inc (hl)
        jr rb_file
.end:   ld a,(LN)
        ld de,(BPARAM)
        inc de
        CALL0 ustore
        xor a
        ret

; ---------------------------------------------------------------- ayudas
; rb_head: LMX = +0 del bufer; B = +1 si no pasa de LMX (si no, 0)
rb_head:
        ld de,(BPARAM)
        CALL0 ufetch
        ld (LMX),a
        inc de
        CALL0 ufetch
        ld b,a
        ld a,(LMX)
        cp b
        ret nc
        ld b,0
        ret

; rb_at: A = indice -> DE = su direccion en el bufer del programa
rb_at:  ld e,a
        ld d,0
        ld hl,(BPARAM)
        inc hl
        inc hl
        add hl,de
        ex de,hl
        ret

; rb_fetch: A = indice -> A = el caracter. Conserva BC
rb_fetch:
        push bc
        call rb_at
        CALL0 ufetch
        pop bc
        ret

; rb_store: A = indice, C = caracter. Conserva BC
rb_store:
        push bc
        call rb_at
        pop bc
        push bc
        ld a,c
        CALL0 ustore
        pop bc
        ret

; rb_cw: A = caracter -> A = columnas que ocupa (2 si es de control)
rb_cw:  cp ' '
        ld a,1
        ret nc
        inc a
        ret

; rb_wid: A = desde, E = hasta (sin incluir) -> DE = columnas
rb_wid: ld b,a
        ld c,e
        ld de,0
.l:     ld a,b
        cp c
        ret nc
        push de
        call rb_fetch
        call rb_cw
        pop de
        add a,e
        ld e,a
        jr nc,.n
        inc d
.n:     inc b
        jr .l

; rb_prt: A = desde, E = hasta (sin incluir): los muestra
rb_prt: ld b,a
        ld c,e
.l:     ld a,b
        cp c
        ret nc
        call rb_fetch
        push bc
        call rb_putc
        pop bc
        inc b
        jr .l

; rb_putc: A = caracter, como se escribio (los de control como ^X)
rb_putc:
        cp ' '
        jr nc,rb_out
        push af
        ld a,'^'
        call rb_out
        pop af
        add a,40h
; rb_out: A a la consola. Conserva BC, DE y HL
rb_out: push bc
        push de
        push hl
        CALL0 c_out
        pop hl
        pop de
        pop bc
        ret

; rb_back: DE = columnas para atras (BS)
rb_back:
        ld a,d
        or e
        ret z
        ld a,8
        call rb_out
        dec de
        jr rb_back

; rb_spc: DE = blancos
rb_spc: ld a,d
        or e
        ret z
        ld a,' '
        call rb_out
        dec de
        jr rb_spc
