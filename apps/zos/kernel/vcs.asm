; ============================================================================
;  ZOS - consolas virtuales: la pantalla de cada una (pagina 0: va por cada
;  caracter, asi que no pasa por el trampolin)
;
;  VCPG en la ventana 2: pantalla n en 8000h + n*800h (80x24, solo texto),
;  estado en A000h + n*16. Las 24 lineas son un anillo: la fila 0 de la
;  pantalla es la linea VS_TOP, y al desplazar solo se mueve VS_TOP y se
;  borra una linea (antes se movian 1840 bytes con LDIR en cada LF del final). Se entiende lo que usan los programas: CR, LF, BS,
;  TAB, ESC 7/8/c y CSI H f J K A B C D (lo demas se ignora).
; ============================================================================
VS_ROW  equ 0
VS_COL  equ 1
VS_EST  equ 2                   ; 0 normal, 1 tras ESC, 2 CSI p1, 3 CSI p2
VS_P1   equ 3
VS_P2   equ 4
VS_SR   equ 5
VS_SC   equ 6
VS_BASE equ 7                   ; byte alto de la pantalla
VS_LPL  equ 8                   ; direccion de la linea del cursor
VS_LPH  equ 9
VS_TOP  equ 10                  ; linea del anillo que es la fila 0
VS_SIZE equ 16                  ; estado en A000h + n*16

; vc_map: la pagina de las pantallas en la ventana 2 (devuelve A = la anterior)
        MACRO VCMAP
        ld a,(KW2)
        push af
        ld a,(VCPG)
        ld (KW2),a
        out (PG2),a
        ENDM
        MACRO VCUNMAP
        pop af
        ld (KW2),a
        out (PG2),a
        ENDM


; vc_scr: B = consola virtual, C = caracter. Conserva BC, DE e IY (no AF, HL
; ni IX: tty_putc, el unico que la llama, no los necesita). Pone VCPG en la
; ventana 2 siempre y al final deja KW2 (KW2 no siempre es lo que hay en
; ella al entrar al nucleo)
vc_scr: VCMAP
        ld a,b                  ; IX = su estado: A000h + consola*16
        add a,a
        add a,a
        add a,a
        add a,a
        ld ixl,a
        ld ixh,0A0h
        ; lo comun: imprimible, sin secuencia en curso, con lugar en la linea
        ld a,(ix+VS_EST)
        or a
        jr nz,.slow
        ld a,c
        cp 20h
        jr c,.slow
        cp 7Fh
        jr z,.done
        ld a,(ix+VS_COL)
        cp 80
        jr nc,.slow
        add a,(ix+VS_LPL)
        ld l,a
        ld a,(ix+VS_LPH)
        adc a,0
        ld h,a
        ld (hl),c
        inc (ix+VS_COL)
.done:  VCUNMAP
        ret
.slow:  push bc
        push de
        call vc_chr
        pop de
        pop bc
        jr .done

; vc_lp: VS_LPL/H = la linea de la fila del cursor (despues de cambiar la
; fila o VS_TOP). Conserva todo
vc_lp:  push af
        push hl
        ld a,(ix+VS_ROW)
        call vc_rowa
        ld (ix+VS_LPH),h
        ld (ix+VS_LPL),l
        pop hl
        pop af
        ret

; vc_rowa: A = fila (0-23) -> HL = su linea: base + ((VS_TOP + fila) mod 24) * 80
vc_rowa:
        add a,(ix+VS_TOP)
        cp 24
        jr c,.r
        sub 24
.r:     push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld a,h
        add a,(ix+VS_BASE)
        ld h,a
        pop de
        ret

vc_chr: ld a,(ix+VS_EST)
        or a
        jp nz,.esc
        ld a,c
        cp 20h
        jr c,.ctl
        cp 7Fh
        ret z
        ld a,(ix+VS_COL)
        cp 80
        jr c,.pc
        ld (ix+VS_COL),0        ; al final de la linea: a la siguiente
        push bc                 ; (vc_lf no conserva el caracter)
        call vc_lf
        pop bc
.pc:    call vc_addr
        ld (hl),c
        inc (ix+VS_COL)
        ret
.ctl:   cp 0Dh
        jr nz,.c1
        ld (ix+VS_COL),0
        ret
.c1:    cp 0Ah
        jp z,vc_lf
        cp 08h
        jr nz,.c2
        ld a,(ix+VS_COL)
        or a
        ret z
        cp 80
        jr c,.bs
        ld a,79
.bs:    dec a
        ld (ix+VS_COL),a
        ret
.c2:    cp 09h
        jr nz,.c3
        ld a,(ix+VS_COL)
        or 7
        inc a
        cp 80
        jr c,.tb
        ld a,79
.tb:    ld (ix+VS_COL),a
        ret
.c3:    cp 1Bh
        ret nz
        ld (ix+VS_EST),1
        ret
.esc:   dec a
        jr nz,.csi
        ld (ix+VS_EST),0        ; ESC x
        ld a,c
        cp '['
        jr nz,.e1
        ld (ix+VS_EST),2
        ld (ix+VS_P1),0
        ld (ix+VS_P2),0
        ret
.e1:    cp '7'
        jr nz,.e2
        ld a,(ix+VS_ROW)
        ld (ix+VS_SR),a
        ld a,(ix+VS_COL)
        ld (ix+VS_SC),a
        ret
.e2:    cp '8'
        jr nz,.e3
        ld a,(ix+VS_SR)
        ld (ix+VS_ROW),a
        ld a,(ix+VS_SC)
        ld (ix+VS_COL),a
        jp vc_lp
.e3:    cp 'c'
        ret nz
        ld (ix+VS_ROW),0
        ld (ix+VS_COL),0
        call vc_lp
        jp vc_clsall
.csi:   ld a,c
        sub '0'
        cp 10
        jr nc,.nd
        ld e,a
        ld a,(ix+VS_EST)
        cp 2
        jr nz,.d2
        ld a,(ix+VS_P1)
        call .x10
        ld (ix+VS_P1),a
        ret
.d2:    ld a,(ix+VS_P2)
        call .x10
        ld (ix+VS_P2),a
        ret
.x10:   cp 25
        jr c,.x1
        ld a,24
.x1:    ld d,a
        add a,a
        add a,a
        add a,d
        add a,a
        add a,e
        ret
.nd:    ld a,c
        cp ';'
        jr nz,.nd1
        ld (ix+VS_EST),3
        ret
.nd1:   cp 40h                  ; ? y los intermedios: sigue la secuencia
        ret c
        ld (ix+VS_EST),0
        cp 'H'
        jr z,.cup
        cp 'f'
        jr z,.cup
        cp 'J'
        jp z,.ed
        cp 'K'
        jp z,.el
        cp 'A'
        jr z,.cuu
        cp 'B'
        jr z,.cud
        cp 'C'
        jr z,.cuf
        cp 'D'
        jr z,.cub
        ret
.cup:   ld a,(ix+VS_P1)
        call .m1
        cp 24
        jr c,.cu1
        ld a,23
.cu1:   ld (ix+VS_ROW),a
        call vc_lp
        ld a,(ix+VS_P2)
        call .m1
        cp 80
        jr c,.cu2
        ld a,79
.cu2:   ld (ix+VS_COL),a
        ret
.m1:    or a
        ret z
        dec a
        ret
.cnt:   ld a,(ix+VS_P1)
        or a
        ret nz
        inc a
        ret
.cuu:   call .cnt
        ld b,a
        ld a,(ix+VS_ROW)
        sub b
        jr nc,.u1
        xor a
.u1:    ld (ix+VS_ROW),a
        jp vc_lp
.cud:   call .cnt
        add a,(ix+VS_ROW)
        jr c,.d9
        cp 24
        jr c,.dd
.d9:    ld a,23
.dd:    ld (ix+VS_ROW),a
        jp vc_lp
.cuf:   call .cnt
        add a,(ix+VS_COL)
        jr c,.f9
        cp 80
        jr c,.ff
.f9:    ld a,79
.ff:    ld (ix+VS_COL),a
        ret
.cub:   call .cnt
        ld b,a
        ld a,(ix+VS_COL)
        cp 80
        jr c,.b0
        ld a,79
.b0:    sub b
        jr nc,.b1
        xor a
.b1:    ld (ix+VS_COL),a
        ret
.ed:    ld a,(ix+VS_P1)
        cp 2
        jp nc,vc_clsall
        or a
        jr nz,.ed1
        call vc_el0             ; del cursor al final: su linea y las de abajo
        ld a,(ix+VS_ROW)
.z0:    inc a
        cp 24
        ret nc
        push af
        call vc_rowfill
        pop af
        jr .z0
.ed1:   xor a                   ; del principio al cursor
.z1:    cp (ix+VS_ROW)
        jr z,vc_el1
        push af
        call vc_rowfill
        pop af
        inc a
        jr .z1
.el:    ld a,(ix+VS_P1)
        cp 2
        jr nc,vc_elall
        or a
        jr z,vc_el0
vc_el1: ld a,(ix+VS_COL)        ; del principio de la linea al cursor
        cp 80
        jr c,.a
        ld a,79
.a:     inc a
        ld c,a
        ld b,0
        jr vc_ell
vc_elall:
        ld bc,80
vc_ell: ld l,(ix+VS_LPL)        ; BC desde el principio de la linea
        ld h,(ix+VS_LPH)
        jr vc_fill
vc_el0: ld a,(ix+VS_COL)        ; del cursor al final de la linea
        cp 80
        ret nc
        ld e,a
        ld a,80
        sub e
        ld c,a
        ld b,0
        ld d,b
        ld l,(ix+VS_LPL)
        ld h,(ix+VS_LPH)
        add hl,de
        jr vc_fill
; vc_rowfill: A = fila: a blancos
vc_rowfill:
        call vc_rowa
        ld bc,80
        jr vc_fill

; vc_addr: HL = posicion del cursor (conserva A)
vc_addr:
        push af
        ld a,(ix+VS_COL)
        add a,(ix+VS_LPL)
        ld l,a
        ld a,(ix+VS_LPH)
        adc a,0
        ld h,a
        pop af
        ret

; vc_fill: HL = desde, BC = cuantos (0 vale): a blancos
vc_fill:
        ld a,b
        or c
        ret z
        ld (hl),' '
        dec bc
        ld a,b
        or c
        ret z
        ld d,h
        ld e,l
        inc de
        ldir
        ret
vc_clsall:
        ld h,(ix+VS_BASE)
        ld l,0
        ld bc,1920
        jr vc_fill

; vc_lf: baja una linea. En la ultima, la de arriba pasa a ser la de abajo
; (VS_TOP + 1) y se borra
vc_lf:  ld a,(ix+VS_ROW)
        inc a
        cp 24
        jr nc,.sc
        ld (ix+VS_ROW),a
        jp vc_lp
.sc:    ld a,(ix+VS_TOP)
        inc a
        cp 24
        jr c,.t
        xor a
.t:     ld (ix+VS_TOP),a
        call vc_lp
        jr vc_elall

