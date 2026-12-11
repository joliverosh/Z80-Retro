; ============================================================================
;  ZOS - consolas virtuales: iniciar y redibujar las pantallas (pagina 2)
; ============================================================================
x_vcinit:
        push af
        push bc
        push de
        push hl
        VCMAP
        ld hl,8000h
        ld bc,2000h-1
        ld (hl),' '
        ld d,h
        ld e,l
        inc de
        ldir
        ld hl,0A000h
        ld b,4*VS_SIZE
.z:     ld (hl),0
        inc hl
        djnz .z
        ld hl,0A000h+VS_BASE    ; base y linea del cursor (fila 0)
        ld a,80h
        ld b,4
.bs:    ld (hl),a
        inc hl
        inc hl
        ld (hl),a               ; VS_LPH (VS_LPL = 0)
        ld de,VS_SIZE-2
        add hl,de
        add a,8
        djnz .bs
        VCUNMAP
        pop hl
        pop de
        pop bc
        pop af
        ret

; ---------------------------------------------------------------------------
; x_vcdraw: A = consola virtual. La pinta entera en el puerto (lo usa init)
x_vcdraw:
        push af
        push bc
        push de
        push hl
        push ix
        ld b,a
        VCMAP
        ld a,b
        add a,a
        add a,a
        add a,a
        add a,a
        ld ixl,a
        ld ixh,0A0h
        ld hl,s_vcclr
        call vd_str
        ld c,0
.r:     push bc
        call vd_row             ; HL = principio de la linea C
        push hl
        ld de,79
        add hl,de
        ld b,80
.t:     ld a,(hl)
        cp ' '
        jr nz,.nb
        dec hl
        djnz .t
        pop hl                  ; vacia
        jr .nx
.nb:    pop hl                  ; B = largo
        ld d,c
        inc d
        ld e,1
        call vd_goto
.o:     ld c,(hl)
        CALL0 vc_phys
        inc hl
        djnz .o
.nx:    pop bc
        inc c
        ld a,c
        cp 24
        jr c,.r
        ld d,(ix+VS_ROW)        ; el cursor
        inc d
        ld a,(ix+VS_COL)
        cp 80
        jr c,.cc
        ld a,79
.cc:    inc a
        ld e,a
        call vd_goto
        VCUNMAP
        pop ix
        pop hl
        pop de
        pop bc
        pop af
        ret

; vd_row: C = fila -> HL (la pantalla es un anillo: ver VS_TOP en vcs.asm)
vd_row: ld a,c
        add a,(ix+VS_TOP)
        cp 24
        jr c,.r
        sub 24
.r:     ld l,a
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
        ld d,(ix+VS_BASE)
        ld e,0
        add hl,de
        ret

; vd_goto: D = fila, E = columna (desde 1)
vd_goto:
        push bc
        ld c,1Bh
        CALL0 vc_phys
        ld c,'['
        CALL0 vc_phys
        ld a,d
        call vd_num
        ld c,';'
        CALL0 vc_phys
        ld a,e
        call vd_num
        ld c,'H'
        CALL0 vc_phys
        pop bc
        ret
vd_num: ld c,'0'-1
.l:     inc c
        sub 10
        jr nc,.l
        add a,10+'0'
        push af
        ld a,c
        cp '0'
        jr z,.u
        CALL0 vc_phys
.u:     pop af
        ld c,a
        CALL0 vc_phys
        ret
vd_str: ld a,(hl)
        or a
        ret z
        ld c,a
        CALL0 vc_phys
        inc hl
        jr vd_str
s_vcclr: db 1Bh,"[0m",1Bh,"[H",1Bh,"[2J",0
