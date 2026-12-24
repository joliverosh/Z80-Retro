; ============================================================================
; ZOS - los bloques tomados que todavia no estan en el directorio (1.0.5)
;
; El vector de asignacion de una unidad (ALV) es de todos los procesos. Un
; archivo que se esta escribiendo tiene hasta 16 KB de bloques marcados solo
; ahi: al directorio llegan al cerrarlo o al pasar de extension. Si otro
; programa llamaba a la BDOS 13 o a la 37 (PIP lo hace al empezar), o si se
; acababan los 12 vectores, el ALV se rehacia del directorio, esos bloques
; volvian a estar libres y se daban dos veces: archivos cruzados, sin aviso.
;
; Cada proceso anota en que unidades tomo bloques (P_ALOC, P_ALOC2: un bit
; por unidad) y el ALV de una unidad no se olvida mientras otro proceso vivo
; tenga su bit. Los bits se borran al terminar el proceso; los de un shell,
; cuando va a pedir una orden. Si a un programa lo matan, la unidad se
; vuelve a leer y lo que dejo tomado sin cerrar queda libre.
; ============================================================================

; al_mask: A = unidad -> DE = P_ALOC o P_ALOC2, C = su bit
al_mask:
        ld de,P_ALOC
        cp 8
        jr c,.l
        sub 8
        ld e,P_ALOC2
.l:     ld b,a
        inc b
        ld a,80h
.r:     rlca
        djnz .r
        ld c,a
        ret

; x_alvmark: el proceso que corre tomo un bloque de FDRV. Conserva DE
x_alvmark:
        call x_ulmark           ; y ese archivo se esta escribiendo
        push de
        ld a,(FDRV)
        call al_mask
        ld hl,(CURP)
        add hl,de
        ld a,(hl)
        or c
        ld (hl),a
        pop de
        ret

; al_busy: A = unidad -> carry si OTRO proceso tiene bloques tomados ahi
; al_busya: lo mismo, contando tambien al que corre
; No conservan nada
al_busya:
        call al_mask
        push de
        ld hl,0
        jr al_b1
al_busy:
        call al_mask
        push de
        ld hl,(CURP)
        add hl,de
al_b1:  ex (sp),hl              ; (SP) = el byte del que corre (o 0)
        ld de,PTAB
        add hl,de
        pop de
        ld b,NPROC
.l:     ld a,(hl)               ; (las entradas libres estan en 0)
        and c
        jr z,.n
        ld a,l
        cp e
        jr nz,.y
        ld a,h
        cp d
        jr nz,.y
.n:     push de
        ld de,PSIZE
        add hl,de
        pop de
        djnz .l
        or a
        ret
.y:     scf
        ret

; al_unlog: A = unidad: se olvida (se vuelve a leer del directorio al usarla),
; salvo que otro proceso tenga bloques tomados en ella
al_unlog:
        push af
        call al_busy
        pop hl
        ret c
        ld a,h
        push af
        call al_mask            ; lo del que corre ya no cuenta
        ld hl,(CURP)
        add hl,de
        ld a,c
        cpl
        and (hl)
        ld (hl),a
        pop af
        CALL0 unlog_drv
        ret

; x_reset: BDOS 13
x_reset:
        CALL0 fs_sync
        ld b,16
.u:     push bc
        ld a,b
        dec a
        call al_unlog
        pop bc
        djnz .u
        ld hl,DRVT+DT_FLG       ; y la BDOS 28 deja de valer (como en CP/M), salvo
        ld de,8                 ; el solo lectura fijo (H:). Antes quedaba para
        ld b,16                 ; siempre y para todos los procesos (lo vio FUZZ
.ro:    bit 2,(hl)              ; en la placa: FSTORM ya no podia escribir)
        jr nz,.ron
        res 1,(hl)
.ron:   add hl,de
        djnz .ro
        ld ix,(CURP)
        ld (ix+P_DRV),0
        ld (ix+P_DMA),80h
        ld (ix+P_DMA+1),0
        ld hl,0
        ret

; x_rstdrv: BDOS 37, DE = mapa de unidades a olvidar
x_rstdrv:
        push de
        CALL0 cache_sync
        pop de
        ld hl,DRVT+DT_FLG
        ld bc,1000h             ; B = 16, C = unidad
.l:     srl d
        rr e
        jr nc,.n
        push bc
        push de
        push hl
        ld a,c
        call al_unlog
        pop hl
        bit 2,(hl)
        jr nz,.fx
        res 1,(hl)              ; la BDOS 28 deja de valer
.fx:    pop de
        pop bc
.n:     push de
        ld de,8
        add hl,de
        pop de
        inc c
        djnz .l
        ld hl,0
        ret

; x_alvsteal: no hay vector libre: C = el siguiente en turno cuya unidad no
; tenga bloques tomados por nadie (esa unidad queda sin registrar). Carry si
; todas los tienen (12 unidades escribiendose a la vez)
x_alvsteal:
        ld b,NALV
.l:     push bc
        ld a,(ALVRR)
        inc a
        cp NALV
        jr c,.k
        xor a
.k:     ld (ALVRR),a
        ld e,a
        ld d,0
        ld hl,ALVOWN
        add hl,de
        ld a,(hl)
        push af
        call al_busya
        pop hl
        pop bc
        jr nc,.ok
        djnz .l
        scf
        ret
.ok:    ld a,h
        CALL0 unlog_drv
        ld a,(ALVRR)
        ld c,a
        or a
        ret

; x_alexit: termina el proceso que corre
x_alexit:
        call x_ulexit
        ld ix,(CURP)
        ld a,(ix+P_ALOC)
        or (ix+P_ALOC2)
        ret z
        ld a,(ix+P_EXIT)
        cp 0FEh                 ; lo mataron: lo que tomo sin cerrar, libre
        jr nz,x_alclr
        ld b,16
.l:     push bc
        ld a,b
        dec a
        push af
        call al_mask
        ld hl,(CURP)
        add hl,de
        ld a,(hl)
        and c
        pop hl
        ld a,h
        call nz,al_unlog
        pop bc
        djnz .l
x_alclr:
        ld ix,(CURP)
        ld (ix+P_ALOC),0
        ld (ix+P_ALOC2),0
        ret

; x_promptw: ver n_promptw (bdos.asm), DE = parametro
x_promptw:
        push de
        ld a,(HAST)             ; quedaron .$$$ sin escribir: en 2 s
        or a
        jr z,.nt
        ld (SYTA),a
        xor a
        ld (HAST),a
        CALL0 mark_dirty
.nt:    call x_ulexit
        call x_alclr            ; el shell que pide una orden no tiene archivos
        CALL0 cur_tty           ; a medio escribir
        pop de
        di
        ld a,(iy+TT_FLG)
        and 10h
        ld l,a
        res 4,(iy+TT_FLG)
        ld a,e
        cp 2                    ; 2: solo preguntar (el shell espera que el
        jr z,.x                 ; otro termine)
        res 5,(iy+TT_FLG)
        res 6,(iy+TT_FLG)
        or a
        jr z,.x
        set 5,(iy+TT_FLG)       ; 1: el indicador esta en la pantalla
        set 6,(iy+TT_FLG)
.x:     ei
        ld h,0
        ret
