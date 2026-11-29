; ============================================================================
;  ZOS - claves de CP/M 3 (XFCB; segunda pagina)
;
;  Solo valen en un disco cuya etiqueta tiene el bit 7 (SET [PASSWORD=ON]).
;  La clave de un archivo va en su XFCB: una entrada del directorio con el
;  usuario 16 + el del archivo y su nombre; +12 el modo (bit 7 leer, 6
;  escribir, 5 borrar: cada uno pide la clave para eso y lo que sigue), +13
;  la suma de la clave, +16..+23 la clave al reves y con XOR de la suma (como
;  CP/M 3). La etiqueta (20h) guarda la suya igual, para cambiarla.
;  La clave se toma de los 8 primeros bytes del DMA o de la clave por
;  defecto de la consola (BDOS 106). Si no coincide: error 7 de CP/M 3.
;   abrir (15): con el modo de leer, no abre; con el de escribir, abre de
;     solo lectura (t1')
;   borrar (19), renombrar (23), atributos (30): con cualquier modo
; ============================================================================
PWM_RD  equ 80h
PWM_WR  equ 0C0h
PWM_DEL equ 0E0h

; pw_on: NZ si la unidad elegida tiene claves (bit 7 de su etiqueta)
pw_on:  ld iy,(FDT)
        bit 7,(iy+DT_LBL)
        ret

; pw_xpat: HL = nombre (11) -> PAT del XFCB de ese nombre (usuario + 16)
pw_xpat:
        ld de,PAT+1
        ld b,11
.c:     ld a,(hl)
        and 7Fh
        ld (de),a
        inc hl
        inc de
        djnz .c
        ld ix,(CURP)
        ld a,(ix+P_USER)
        add a,10h
        ld (PAT),a
        ld a,'?'
        ld (PAT+12),a
        xor a
        ld (PAT+13),a
        ld (PAT+14),a
        ld (PATMODE),a
        ret

; pw_dec: HL = entrada (XFCB o etiqueta) -> PWTMP = su clave
pw_dec: push hl
        ld de,13
        add hl,de
        ld c,(hl)               ; la suma
        ld de,23-13
        add hl,de               ; +23: la primera letra
        ld de,PWTMP
        ld b,8
.l:     ld a,(hl)
        xor c
        ld (de),a
        dec hl
        inc de
        djnz .l
        pop hl
        ret

; pw_enc: HL = entrada, PWNEW = la clave -> la guarda cifrada en +13, +16..23
pw_enc: push hl
        ld de,PWNEW             ; la suma
        ld b,8
        xor a
.s:     ex de,hl
        add a,(hl)
        ex de,hl
        inc de
        djnz .s
        ld c,a
        ld de,13
        add hl,de
        ld (hl),c
        ld de,23-13
        add hl,de
        ld de,PWNEW
        ld b,8
.l:     ld a,(de)
        xor c
        ld (hl),a
        dec hl
        inc de
        djnz .l
        pop hl
        ret

; pw_blank: Z si PWTMP no tiene clave (todo blancos o ceros)
pw_blank:
        ld hl,PWTMP
        ld b,8
.l:     ld a,(hl)
        or a
        jr z,.n
        cp ' '
        ret nz
.n:     inc hl
        djnz .l
        xor a
        ret

; pw_cand: NC si PWTMP es la del DMA (0-7) o la por defecto de la consola
pw_cand:
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,PWOLD
        ld bc,8
        CALL0 copy_in
        ld hl,PWOLD
        call pw_cmp
        ret z
        ld ix,(CURP)            ; la por defecto: DEFPW + 8 * consola
        ld a,(ix+P_TTY)
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,DEFPW
        add hl,de
        call pw_cmp
        ret z
        scf
        ret
; pw_cmp: HL = 8 letras -> Z si son PWTMP (sin mirar mayusculas)
pw_cmp: ld de,PWTMP
        ld b,8
.l:     ld a,(hl)
        call pw_up
        ld c,a
        ld a,(de)
        call pw_up
        cp c
        ret nz
        inc hl
        inc de
        djnz .l
        ret
pw_up:  cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret

; pw_save / pw_rest: PAT, PATMODE y SIDX de quien llamo
pw_save:
        ld hl,PAT
        ld de,PWSAV
        ld bc,15
        ldir
        ld a,(PATMODE)
        ld (de),a
        inc de
        ld hl,(SIDX)
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        ret
pw_rest:
        push af
        ld hl,PWSAV
        ld de,PAT
        ld bc,15
        ldir
        ld a,(hl)
        ld (PATMODE),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (SIDX),de
        pop af
        ret

; x_pwchk: A = el modo que pide la clave (PWM_...), HL = nombre (11) ->
; carry (y ERRX = 7) si el archivo la pide y no coincide. Conserva PAT y SIDX
x_pwchk:
        ld (PWMASK),a
        ld de,PWNAME
        ld bc,11
        ldir
        call pw_on
        jr nz,.go
        or a                    ; sin claves en el disco: NC
        ret
.go:    call pw_save
        ld hl,PWNAME
        call pw_xpat
        ld hl,0
        CALL0 dsearch
        jr c,.ok                ; sin XFCB
        push hl
        ld de,12
        add hl,de
        ld a,(PWMASK)
        and (hl)
        pop hl
        jr z,.ok
        call pw_dec
        call pw_cand
        jr nc,.ok
        ld a,7
        ld (ERRX),a
        call pw_rest
        scf
        ret
.ok:    call pw_rest
        or a
        ret

; x_pwopen: despues de abrir (A = codigo): con el modo de leer y sin la
; clave, no abre (A = FF); con el de escribir, de solo lectura (t1')
x_pwopen:
        push af
        ld a,PWM_RD
        ld hl,KFCB+1
        call x_pwchk
        jr nc,.w
        pop af
        ld a,0FFh
        ret
.w:     ld a,PWM_WR
        ld hl,KFCB+1
        call x_pwchk
        jr nc,.r
        xor a                   ; no es un error: abre para leer
        ld (ERRX),a
        ld hl,KFCB+9
        set 7,(hl)
.r:     pop af
        ret

; x_pwent: HL = una entrada del directorio (que se va a borrar o renombrar)
; -> carry si su archivo pide la clave y no coincide
x_pwent:
        inc hl
        ld a,PWM_DEL
        jr x_pwchk

; x_pwdel: despues de borrar: los XFCB de lo que coincidia con PAT
x_pwdel:
        ld a,(PATMODE)
        or a
        ret nz                  ; ('?': ya entraron)
        ld a,(PAT)
        add a,10h
        ld (PAT),a
        ld a,'?'
        ld (PAT+12),a
        ld hl,0
.l:     CALL0 dsearch
        ret c
        ld (hl),0E5h
        CALL0 dir_write
        ld hl,(SIDX)
        inc hl
        jr .l

; x_pwren: despues de renombrar: el XFCB tambien (KFCB+17.. el nombre nuevo)
x_pwren:
        ld a,(PATMODE)
        or a
        ret nz
        ld a,(PAT)
        add a,10h
        ld (PAT),a
        ld a,'?'
        ld (PAT+12),a
        ld hl,0
.l:     CALL0 dsearch
        ret c
        push hl
        inc hl
        ex de,hl
        ld hl,KFCB+17
        ld bc,11
        ldir
        pop hl
        CALL0 dir_write
        ld hl,(SIDX)
        inc hl
        jr .l

; x_wxfcb: BDOS 103. KFCB = el archivo, +12 el modo (bit 0: poner la clave
; nueva); DMA 0-7 la clave de ahora, 8-15 la nueva. A = 0, o FF (no esta,
; directorio lleno, o la clave no coincide: H = 7)
x_wxfcb:
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,PWOLD
        ld bc,16
        CALL0 copy_in
        ld a,(KFCB+12)
        ld (PWMASK),a
        CALL0 pat_from_kfcb     ; el archivo tiene que estar
        xor a
        ld (PAT+12),a
        ld (PAT+14),a
        ld (PATMODE),a
        ld hl,0
        CALL0 dsearch
        ld a,0FFh
        ret c
        ld hl,(SIDX)
        ld (PWFIDX),hl
        ld hl,KFCB+1
        call pw_xpat
        ld hl,0
        CALL0 dsearch
        jr c,.new
        push hl                 ; ya tiene: la clave de ahora, si protege
        ld de,12
        add hl,de
        ld a,(hl)
        pop hl
        and PWM_DEL
        jr z,.upd
        push hl
        push ix                 ; (IX: la ranura, para dir_write)
        call pw_dec
        call pw_cand2
        pop ix
        pop hl
        jr nc,.upd
        ld a,7
        ld (ERRX),a
        ld a,0FFh
        ret
.new:   ld a,(PWMASK)
        and PWM_DEL
        ret z                   ; nada que proteger
        ld a,2                  ; una entrada libre
        ld (PATMODE),a
        ld hl,0
        CALL0 dsearch
        ld a,0FFh
        ret c
        push hl
        ld (hl),0
        inc hl
        ld b,31
.z:     ld (hl),0
        inc hl
        djnz .z
        pop hl
        push hl
        push ix
        ld ix,(CURP)
        ld a,(ix+P_USER)
        pop ix
        add a,10h
        ld (hl),a
        inc hl
        ex de,hl
        ld hl,KFCB+1
        ld b,11
.nm:    ld a,(hl)
        and 7Fh
        ld (de),a
        inc hl
        inc de
        djnz .nm
        pop hl
        call pw_hwm
        ld a,(PWMASK)           ; la primera vez la clave va siempre
        or 1
        ld (PWMASK),a
.upd:   push hl
        ld de,12
        add hl,de
        ld a,(PWMASK)
        and PWM_DEL
        ld (hl),a
        pop hl
        ld a,(PWMASK)
        rra
        call c,pw_enc
        CALL0 dir_write
        ld a,0FFh
        ret c
        ld hl,(PWFIDX)          ; y el modo en la SFCB del archivo (DIR [FULL])
        call sf_field
        jr c,.ok
        ld de,8
        add hl,de
        ld a,(PWMASK)
        and PWM_DEL
        ld (hl),a
        CALL0 dir_write
.ok:    xor a
        ret

; pw_cand2: como pw_cand, pero con PWOLD ya copiado (BDOS 103)
pw_cand2:
        ld hl,PWOLD
        call pw_cmp
        ret z
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,DEFPW
        add hl,de
        call pw_cmp
        ret z
        scf
        ret

; pw_hwm: HL = entrada nueva (SIDX): el limite del directorio, si va mas alla
pw_hwm: push hl
        ld hl,(FHWP)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld bc,(SIDX)
        ld a,c
        or 3
        ld c,a
        inc bc
        ex de,hl
        or a
        sbc hl,bc
        jr nc,.hw
        ex de,hl
        ld (hl),b
        dec hl
        ld (hl),c
.hw:    pop hl
        ret

; x_defpw: BDOS 106. DE = la clave por defecto (8) para la consola
x_defpw:
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld bc,DEFPW
        add hl,bc
        ld bc,8
        CALL0 copy_in
        ld hl,0
        ret

; x_lblpw: BDOS 100, HL = la etiqueta que ya habia: si tiene clave, la del
; DMA (o la por defecto) tiene que coincidir. Carry (H = 7) si no
x_lblpw:
        push hl
        call pw_dec
        call pw_blank
        pop hl
        ret z
        push hl
        push ix
        call pw_cand
        pop ix
        pop hl
        ret nc
        ld a,7
        ld (ERRX),a
        scf
        ret
