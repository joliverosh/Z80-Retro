; ============================================================================
;  ZOS - consolas virtuales: la pantalla de cada una (pagina 0: va por cada
;  caracter, asi que no pasa por el trampolin)
;
;  VCPG en la ventana 2: pantalla n en 8000h + n*800h (80x24, solo texto),
;  estado en A000h + n*16. Se entiende lo que usan los programas: CR, LF, BS,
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

; vc_ix: B = consola virtual -> IX = su estado
vc_ix:  ld a,b
        add a,a
        add a,a
        add a,a
        add a,a
        ld ixl,a
        ld ixh,0A0h
        ret

; vc_scr: B = consola virtual, C = caracter. Conserva todo (tambien la
; ventana 2: KW2 no siempre es lo que hay en ella al entrar al nucleo, asi que
; se pone VCPG siempre y al final se deja KW2)
vc_scr: push af
        push hl
        push ix
        VCMAP
        call vc_ix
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
        pop ix
        pop hl
        pop af
        ret
.slow:  push bc
        push de
        call vc_chr
        pop de
        pop bc
        jr .done

; vc_lp: VS_LPL/H = base + fila*80 (despues de cambiar la fila). Conserva todo
vc_lp:  push af
        push hl
        push de
        ld l,(ix+VS_ROW)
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
        ld (ix+VS_LPH),a
        ld (ix+VS_LPL),l
        pop de
        pop hl
        pop af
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
        call vc_lf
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
        call vc_addr            ; HL = cursor
        or a
        jr nz,.ed1
        ex de,hl                ; hasta el final
        ld h,(ix+VS_BASE)
        ld l,0
        ld bc,1920
        add hl,bc
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        jp vc_fill
.ed1:   ld d,(ix+VS_BASE)       ; desde el principio
        ld e,0
        or a
        sbc hl,de
        inc hl
        ld b,h
        ld c,l
        ex de,hl
        jp vc_fill
.el:    ld a,(ix+VS_COL)
        push af
        ld (ix+VS_COL),0
        call vc_addr            ; HL = principio de la linea
        pop af
        ld (ix+VS_COL),a
        ld e,a
        ld a,(ix+VS_P1)
        ld bc,80
        cp 2
        jp nc,vc_fill
        or a
        jr nz,.el1
        ld a,e                  ; del cursor al final
        cp 80
        ret nc
        ld d,0
        add hl,de
        ld a,80
        sub e
        ld c,a
        jp vc_fill
.el1:   ld a,e                  ; del principio al cursor
        cp 80
        jr c,.el2
        ld a,79
.el2:   inc a
        ld c,a
        jp vc_fill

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

; vc_lf: baja una linea (con desplazamiento)
vc_lf:  ld a,(ix+VS_ROW)
        inc a
        cp 24
        jr nc,.sc
        ld (ix+VS_ROW),a
        jp vc_lp
.sc:    ld d,(ix+VS_BASE)
        ld e,0
        ld hl,80
        add hl,de
        ld bc,23*80
        ldir
        ex de,hl
        ld bc,80
        jr vc_fill

