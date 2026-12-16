; ============================================================================
;  ZOS - entrada por los dispositivos de CP/M 3 (CONIN:, AUXIN:) y
;  SETDEF [DISPLAY] (segunda pagina)
;
;  CIVEC y AIVEC (de la consola del programa, en TTYVEC): bit 15 el CRT (la
;  consola del programa, solo si es el de primer plano), bit 14 la SIO B. Con
;  los dos se toma lo que llegue primero (se mira cada tic). Sin ninguno,
;  la entrada da 1Ah (fin de archivo), como un dispositivo nulo.
; ============================================================================

; dv_vec: B = 0 (CIVEC) o 4 (AIVEC) -> HL = el vector de la consola del programa
dv_vec: ld ix,(CURP)
        ld a,(ix+P_TTY)
        push bc
        call dev_vec
        pop bc
        ld e,b
        ld d,0
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; dv_sb: Z si no hay nada de la SIO B; si hay, NZ y A = el caracter
dv_sb:  di
        ld iy,TTY1
        ld a,(iy+TT_RXH)
        cp (iy+TT_RXT)
        jr z,.no
        ld l,(iy+TT_RXT)
        ld h,(iy+TT_RXB)
        ld e,(hl)
        inc l
        ld (iy+TT_RXT),l
        bit 0,(iy+TT_FLG)       ; RTS de vuelta con menos de 64
        jr z,.r
        ld a,(iy+TT_RXH)
        sub l
        cp 64
        jr nc,.r
        res 0,(iy+TT_FLG)
        ld c,(iy+TT_CTL)
        ld a,5
        out (c),a
        ld a,0EAh
        out (c),a
.r:     ei
        ld a,e
        or a                    ; (un 0 tambien es un caracter)
        scf
        ret nz
        inc a                   ; NZ con A = 0
        ld a,0
        ret
.no:    ei
        xor a
        ret

; dv_in: B = 0 o 4: espera un caracter de los dispositivos de ese vector -> A.
; Mientras espera de la SIO B, la tiene (SBCLAIM): el shell de alla no lee
dv_in:  push bc
        call dv_vec
        pop bc
        ld a,h
        and 0C0h
        ld a,1Ah
        ret z                   ; ninguno: fin de archivo
        bit 6,h
        call nz,sb_take
.l:     bit 6,h
        jr z,.crt
        push hl
        push bc
        call dv_sb
        pop bc
        pop hl
        jr nz,.got
.crt:   bit 7,h
        jr z,.w
        push hl
        push bc
        CALL0 c_avail0          ; la consola, si es el de primer plano
        pop bc
        pop hl
        jr z,.w
        push hl
        CALL0 c_inkb0
        pop hl
.got:   ret
.w:     ld ix,(CURP)            ; nada: un tic y otra vez
        bit PF_KILL,(ix+P_FLAGS)
        jr nz,.k
        push hl
        push bc
        ld de,1
        CALL0 n_sleep
        pop bc
        pop hl
        jr .l
.k:     ld ix,(CURP)
        ld (ix+P_EXIT),0FEh
        CALL0 k_exit_cur

; x_auxist: AUXIST (BDOS 7, BIOS 18): HL = FF si hay algo de la SIO B en
; AUXIN:, 0 si no. Si AUXIN: tiene la SIO B, el programa la toma (como dv_in)
; para que el shell de alla no se coma lo que llega
x_auxist:
        ld b,4
        call dv_vec
        bit 6,h
        ld hl,0
        ret z
        call sb_take
        di
        ld a,(TTY1+TT_RXH)
        ld hl,TTY1+TT_RXT
        sub (hl)
        ei
        ld hl,0
        ret z
        ld l,0FFh
        ret
; sb_take: el programa toma la SIO B (hasta que termine o deje de tenerla
; en CIVEC y AIVEC): mientras, el shell de alla no lee. Conserva todo
sb_take:
        push af
        push ix
        ld ix,(CURP)
        bit PF_SBC,(ix+P_FLAGS)
        jr nz,.r
        set PF_SBC,(ix+P_FLAGS)
        ld a,(SBCLAIM)
        inc a
        ld (SBCLAIM),a
        push hl                 ; lo que el programa mande por la SIO B sale
        ld hl,TTY1+TT_FLG       ; tal cual: sin el CR LF que separa del
        set 4,(hl)              ; indicador del shell de alla (tt_fgn: ya
        res 6,(hl)              ; avisado; al soltarla vuelve el indicador)
        pop hl
.r:     pop ix
        pop af
        ret

; x_sbrel: IX = proceso que tenia la SIO B: la suelta. Conserva todo
x_sbrel:
        bit PF_SBC,(ix+P_FLAGS)
        ret z
        push af
        push hl
        res PF_SBC,(ix+P_FLAGS)
        ld hl,SBCLAIM
        dec (hl)
        ld hl,TTY1
        CALL0 wakeup
        pop hl
        pop af
        ret

; x_conin: la entrada de la consola (BDOS 1, 6, 10; BIOS 3) con CONIN:
x_conin:
        ld b,0
        jp dv_in

; x_auxin: el auxiliar (BDOS 3, BIOS 7) por AUXIN: (lo de siempre: la SIO B)
x_auxin:
        ld b,4
        jp dv_in

; x_conavl: el estado de la consola con CONIN: NZ si hay algo
x_conavl:
        ld b,0
        call dv_vec
        bit 6,h
        jr z,.crt
        di
        ld iy,TTY1
        ld a,(iy+TT_RXH)
        cp (iy+TT_RXT)
        ei
        ret nz
.crt:   bit 7,h
        ret z
        CALL0 c_avail0
        ret

; x_spdisp: al cargar un programa, con SETDEF [DISPLAY]: d:NOMBRE.EXT
x_spdisp:
        push af
        push bc
        push de
        push hl
        push ix
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        call def_ptr
        inc hl                  ; +18h del SCB: bit 0, mostrar
        bit 0,(hl)
        jr z,.r
        ld a,(KFCB)
        add a,'A'-1
        call em_out
        ld a,':'
        call em_out
        ld hl,KFCB+1
        ld b,11
.n:     ld a,b
        cp 3
        jr nz,.n1
        ld a,'.'
        call em_out
.n1:    ld a,(hl)
        and 7Fh
        cp ' '
        call nz,em_out
        inc hl
        djnz .n
        ld a,CR
        call em_out
        ld a,LF
        call em_out
.r:     pop ix
        pop hl
        pop de
        pop bc
        pop af
        ret
