; ============================================================================
;  ZOS - rutinas poco usadas, pasadas de la pagina 0 a la segunda (1.0.4)
;  para dejar lugar al camino rapido de la consola. Lo de la pagina 0 va
;  con CALL0; los textos que usan siguen en la pagina 0 (kputs los lee ahi)
; ============================================================================

; x_memprobe: marca la RAM de la placa (20h-3Fh) y busca RAM de expansion (40h-FFh)
x_memprobe:
        ld hl,PGOWN
        ld b,0
.f:     ld (hl),0FFh
        inc hl
        djnz .f
        ; etiqueta en el byte 0 de cada pagina candidata, de FFh a 20h: en la
        ; placa (BA21SEL en MREQ) las paginas 80h-BFh son las mismas 00h-3Fh;
        ; de arriba hacia abajo, las de la placa se escriben al final y ganan
        ld b,0FFh
.t:     ld a,b                  ; 80h-9Fh son la flash: no se escribe
        and 0E0h
        cp 80h
        jr z,.tn
        call .skip
        jr z,.tn
        ld a,b
        out (PG2),a
        ld (8000h),a
        cpl
        ld (8001h),a
.tn:    dec b
        ld a,b
        cp RAM0-1
        jr nz,.t
        ; verifica en orden: la primera que falla termina la RAM
        ld b,RAM0
.v:     call .skip
        jr z,.vok
        ld a,b
        out (PG2),a
        ld a,(8000h)
        cp b
        jr nz,.end
        ld a,(8001h)
        cpl
        cp b
        jr nz,.end
.vok:   ld e,b
        ld d,0
        ld hl,PGOWN
        add hl,de
        ld (hl),0
        inc b
        jr nz,.v
.end:   dec b
        ld a,b
        ld (MAXPG),a
        ld a,NOPAGE
        out (PG2),a
        ld (KW2),a
        ld hl,PGOWN+KDPG
        ld (hl),1
        inc hl
        ld (hl),1               ; P0TOP
        ld a,(FROMSYS)          ; las paginas de ZOS.SYS
        or a
        jr z,.cf
        ld a,(KCPG)
        ld e,a
        ld d,0
        ld hl,PGOWN
        add hl,de
        ld (hl),1
        ld a,(SHPG)
        ld e,a
        ld hl,PGOWN
        add hl,de
        ld (hl),1
        ld a,(KCPG2)
        ld e,a
        ld hl,PGOWN
        add hl,de
        ld (hl),1
.cf:    ; cuenta las libres
        CALL0 count_free
        ret
; .skip: Z si la pagina B es de ZOS.SYS (no se prueba: tiene codigo), o
; su copia en 80h-BFh (B and 7Fh)
.skip:  ld a,(FROMSYS)
        or a
        jr z,.nz
        push bc
        ld a,b
        and 7Fh
        ld b,a
        ld a,(KCPG)
        cp b
        jr z,.sk
        ld a,(KCPG2)
        cp b
        jr z,.sk
        ld a,(SHPG)
        cp b
.sk:    pop bc
        ret
.nz:    or 1
        ret

x_cardgone:
        push af
        CALL0 cache_forget
        ld hl,(FGDN)            ; quedaba algo sin escribir: avisar
        ld a,h
        or l
        jr z,.q
        ld hl,s_gone
        CALL0 cur_puts
        pop af
        push af
        add a,'0'
        CALL0 cur_putc
        ld hl,s_gone1
        CALL0 cur_puts
        ld hl,(FGDN)
        CALL0 cur_dec
        ld hl,s_gone2
        CALL0 cur_puts
.q:     pop af
        ld c,a
        ld e,a
        ld d,0
        ld hl,SDOK
        add hl,de
        ld (hl),0
        ld b,16
        ld a,0
.d:     push bc
        push af
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,DRVT
        add hl,de
        push hl
        pop iy
        ld a,(iy+DT_TYPE)
        cp 1
        jr nz,.n
        ld a,(iy+DT_DEV)
        cp c
        jr nz,.n
        pop af
        push af
        CALL0 unlog_drv
.n:     pop af
        pop bc
        inc a
        djnz .d
        ret

x_mount:
        ld ix,(CURP)
        ld e,(ix+P_DMA)
        ld d,(ix+P_DMA+1)
        ld hl,RECBUF
        ld bc,5
        CALL0 copy_in
        CALL0 cache_sync
        ld a,(RECBUF)
        and 0Fh
        push af
        CALL0 unlog_drv
        pop af
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,DRVT
        add hl,de
        push hl
        pop iy
        ld a,(RECBUF+1)
        ld (iy+DT_TYPE),a
        ld a,(RECBUF+2)
        ld (iy+DT_DEV),a
        ld (iy+DT_FLG),0
        ; base = disco << 13
        ld hl,(RECBUF+3)
        ld (iy+DT_BASE),0
        ld a,l
        rlca
        rlca
        rlca
        rlca
        rlca
        ld c,a
        and 0E0h
        ld (iy+DT_BASE+1),a
        ld a,c
        and 1Fh
        ld c,a
        ld a,h
        rlca
        rlca
        rlca
        rlca
        rlca
        and 0E0h
        or c
        ld (iy+DT_BASE+2),a
        ld hl,0
        ret
