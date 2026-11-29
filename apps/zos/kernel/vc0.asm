; ============================================================================
;  ZOS - consolas virtuales (parte de la pagina 0)
;
;  El SIO A lleva cuatro consolas: TTY0 (vc 0) y TTY2-TTY4 (vc 1-3). Cada una
;  tiene su anillo de entrada y una pantalla de 80x24 en la pagina VCPG; solo
;  la que se ve sale por el puerto. Se cambia con Ctrl-F1..F4 (xterm: ESC [1;5P..S)
;  o con Ctrl-\ y 1..4 (Ctrl-\ dos veces manda un Ctrl-\).
; ============================================================================
VCKTICK equ 10                  ; tics que se espera al resto de una secuencia

VCPAT:  db 1Bh,"[1;5"

; vc_init0: al arrancar (antes de la primera salida)
vc_init0:
        FAR2 x_devinit          ; los dispositivos de cada consola (DEVICE)
        xor a
        ld (VCPG),a
        ld (VCVIS),a
        ld (VCBUSY),a
        ld (VCREQ),a
        ld (VCKST),a
        ld a,0FFh
        ld (VCNOF),a
        ld hl,TTY0
        ld (VCTTY),hl
        call alloc_page
        ret c                   ; sin memoria: sin consolas virtuales
        ld (VCPG),a
        FAR2 x_vcinit
        ret

; vc_ttyinit: las consolas virtuales (desde tty_init)
vc_ttyinit:
        ld iy,TTY0
        ld (iy+TT_VC),1
        ld iy,TTY2
        ld b,3
        ld c,high VC1RX
        ld e,2
.l:     push bc
        push iy
        pop hl
        ld b,16
.z:     ld (hl),0
        inc hl
        djnz .z
        pop bc
        ld (iy+TT_DATA),SIOA_D
        ld (iy+TT_CTL),SIOA_C
        ld (iy+TT_RXB),c
        ld (iy+TT_TXB),high T0TX
        ld (iy+TT_NUM),e
        ld (iy+TT_VC),e
        inc c
        inc e
        ld a,16
        add a,iyl
        ld iyl,a
        djnz .l
        ret
VC1RX   equ 5C00h

; tty_putc: IY = consola, C = caracter (en modo nucleo). Conserva BC e IY
tty_putc:
        bit 5,(iy+TT_FLG)       ; el shell espera la orden: otro que escribe
        call nz,tt_fgn          ; se lo avisa (F0h)
        ld a,c                  ; TT_NL: si es LF, 1; si no, 0
        sub LF
        jr z,.nl
        ld a,0FFh
.nl:    inc a
        ld (iy+TT_NL),a
        ld a,(iy+TT_VC)
        or a
        jp z,tty_putc_phys
        ld a,(VCPG)
        or a
        jp z,tty_putc_phys
        push bc
        ld b,(iy+TT_VC)
        dec b
.w:     di
        ld a,(VCBUSY)           ; redibujando: se espera (salvo init)
        or a
        jr z,.go
        ld ix,(CURP)
        ld a,(ix+P_PID)
        or a
        jr z,.go
        ld hl,VCBUSY
        push iy
        push bc
        call sleep
        pop bc
        pop iy
        jr .w
.go:    ld a,(VCVIS)            ; (lo que sale antes de volver va antes que el
        ei                      ; redibujado: init no corre hasta entonces)
        cp b
        push af                 ; Z: se ve
        ld ix,(CURP)
        bit PF_BIN,(ix+P_FLAGS) ; lo binario no va a la pantalla
        call z,vc_scr
        pop af
        pop bc
        ret nz                  ; no se ve
        push iy
        ld iy,TTY0
        call tty_putc_phys
        pop iy
        ret

; vc_phys: C = caracter al puerto (para el redibujado). Conserva todo
vc_phys:
        push af
        push bc
        push de
        push hl
        push ix
        push iy
        ld iy,TTY0
        call tty_putc_phys
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        pop af
        ret

; vc_key: E = caracter del SIO A, C = puerto de control (desde la IRQ)
vc_key: ld iy,(VCTTY)
        ld a,(VCPG)
        or a
        jp z,rx_put
        ld a,(VCNOF)            ; E/S binaria (XFER): tal cual
        cp (iy+TT_FG)
        jp z,rx_put
.st:    ld a,(VCKST)
        cp 0FFh
        jr z,.pfx
        cp 5
        jr z,.fin
        ld hl,VCPAT
        push de
        ld e,a
        ld d,0
        add hl,de
        pop de
        ld a,(hl)
        cp e
        jr nz,.mis
        ld hl,VCKST
        inc (hl)
        ld a,VCKTICK
        ld (VCKTMO),a
        ret
.mis:   ld a,(VCKST)
        or a
        jr nz,.fl
        ld a,e
        cp 1Ch
        jp nz,rx_put
        ld a,0FFh               ; Ctrl-\: espera el numero
        ld (VCKST),a
        ret
.fl:    call vc_flush           ; lo retenido, y se vuelve a mirar este
        jr .st
.fin:   ld a,e
        sub 'P'
        cp 4
        jr nc,.fl
        push af
        xor a
        ld (VCKST),a
        pop af
        jr vc_switch
.pfx:   xor a
        ld (VCKST),a
        ld a,e
        cp 1Ch
        jp z,rx_put             ; Ctrl-\ Ctrl-\: pasa uno
        sub '1'
        cp 4
        jr c,vc_switch
        push de
        ld e,1Ch
        call rx_put
        pop de
        jp rx_put

; vc_flush: pasa a la consola IY los bytes retenidos del patron
vc_flush:
        ld a,(VCKST)
        ld b,a
        xor a
        ld (VCKST),a
        or b
        ret z
        cp 6
        ret nc
        ld hl,VCPAT
.l:     push de
        push hl
        push bc
        ld e,(hl)
        call rx_put
        pop bc
        pop hl
        pop de
        inc hl
        djnz .l
        ret

; vc_switch: A = consola virtual que se quiere ver (desde la IRQ)
vc_switch:
        ld hl,VCVIS
        cp (hl)
        ret z
        ld (hl),a
        call vc_tty
        ld (VCTTY),iy
        ld a,1
        ld (VCBUSY),a
        ld (VCREQ),a
        ld hl,PTAB              ; despierta a init
        jp wakeup

; vc_tty: A = consola virtual -> IY, A = numero de consola
vc_tty: or a
        jp z,tty_ptr
        inc a
        jp tty_ptr

; vc_service: init cambia de pantalla
vc_service:
        xor a
        ld (VCREQ),a
        ld a,(VCVIS)
        ld e,a
        call vc_tty             ; A = consola
        ld d,a
        ld hl,SHELLS
        ld c,a
        ld b,0
        add hl,bc
        ld a,(hl)
        inc a
        jr nz,.has
        push hl                 ; la primera vez: su shell
        push de
        ld a,d
        call spawn_shell
        pop de
        pop hl
        ld (hl),a
.has:   di                      ; RTS arriba (el anillo de la otra pudo llenarse)
        ld hl,TTY0+TT_FLG
        res 0,(hl)
        ld hl,TTY2+TT_FLG
        res 0,(hl)
        ld hl,TTY3+TT_FLG
        res 0,(hl)
        ld hl,TTY4+TT_FLG
        res 0,(hl)
        ld a,5
        out (SIOA_C),a
        ld a,0EAh
        out (SIOA_C),a
        ei
        ld a,e
        FAR2 x_vcdraw
        di
        ld a,(VCREQ)            ; ¿otro cambio mientras tanto?
        or a
        jr z,.done
        ei
        jr vc_service
.done:  ld (VCBUSY),a
        ld hl,VCBUSY
        call wakeup
        ei
        ret

; tt_fgn: escribe en IY alguien que no es el de primer plano (el shell que
; espera la orden): bit 4 y se despierta al que espera teclas
tt_fgn: push ix
        push hl
        ld ix,(CURP)
        ld a,(ix+P_PID)
        cp (iy+TT_FG)
        jr z,.x
        bit 4,(iy+TT_FLG)
        jr nz,.x
        set 4,(iy+TT_FLG)
        bit 6,(iy+TT_FLG)       ; la linea es la del indicador (A> y lo
        jr z,.w                 ; escrito): lo del programa empieza en otra
        res 6,(iy+TT_FLG)
        ld a,(iy+TT_COL)
        or a
        jr z,.w
        ld (iy+TT_COL),0
        push bc
        ld c,CR
        call tty_putc
        ld c,LF
        call tty_putc
        pop bc
.w:     push iy
        pop hl
        push iy
        call wakeup
        pop iy
.x:     pop hl
        pop ix
        ret

