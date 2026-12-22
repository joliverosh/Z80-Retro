; ============================================================================
; ZOS - mas rutinas pasadas de la pagina 0 a la segunda (1.0.5), para dejar
; lugar a los caminos rapidos: el arranque de la consola y del CTC, el
; tamano de un archivo, abrir la redireccion y los informes. Lo de la pagina
; 0 va con CALL0.
; ============================================================================
x_ttyinit:
        ld a,1
        ld (RUNMX),a
        ld a,0D3h
        ld (SKM),a
        ld hl,SLOTS
        ld (CLAST),hl
        ld iy,TTY0
        ld (iy+TT_DATA),SIOA_D
        ld (iy+TT_CTL),SIOA_C
        ld (iy+TT_RXB),high T0RX
        ld (iy+TT_TXB),high T0TX
        ld (iy+TT_NUM),0
        ld iy,TTY1
        ld (iy+TT_DATA),SIOB_D
        ld (iy+TT_CTL),SIOB_C
        ld (iy+TT_RXB),high T1RX
        ld (iy+TT_TXB),high T1TX
        ld (iy+TT_NUM),1
        call x_vcttyinit
        ld hl,sio_tab_a
        ld c,SIOA_C
        call sio_prog
        ld hl,sio_tab_b
        ld c,SIOB_C
        call sio_prog
        ret
sio_prog:
        ld b,(hl)
        inc hl
        otir
        ret
sio_tab_a:
        db .e-$-1
        db 18h                  ; reset del canal
        db 04h, 0C4h            ; WR4: x64, 1 bit de parada (115200 con 7,3728 MHz)
        db 03h, 0C1h            ; WR3: rx 8 bits
        db 05h, 0EAh            ; WR5: tx 8 bits, DTR, RTS
        db 01h, 18h             ; WR1: int rx (todos); la de tx se prende cuando hace falta (tx_int)
        db 30h                  ; error reset
.e:
sio_tab_b:
        db .e-$-1
        db 18h
        db 04h, 0C4h
        db 03h, 0C1h
        db 05h, 0EAh
        db 02h, 0E0h            ; WR2: vector base E0
        db 01h, 1Ch             ; WR1: int rx, estado en el vector (la de tx: tx_int)
        db 30h
.e:

; vc_ttyinit: las consolas virtuales (desde tty_init)
x_vcttyinit:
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
x_ctcinit:
        ld a,0F0h               ; vector base F0 (canal 0)
        out (CTC0),a
        ld a,3                  ; canal 0: reloj de la SIO para 9600 (por si un puente lo usa)
        CALL0 ctc0_set
        ld a,03h                ; canales 2 y 3 detenidos
        out (CTC2),a
        out (CTC3),a
        ld a,0B7h               ; int, temporizador, /256, constante a continuacion
        out (CTC1),a
        ld a,240                ; 7372800/256/240 = 120 Hz
        out (CTC1),a
        ret

x_sysinfo:
        ld hl,RECBUF
        ld (hl),ZOSVER
        inc hl
        ld (hl),NPROC
        inc hl
        ld (hl),TICKHZ
        inc hl
        ld (hl),RAM0
        inc hl
        ld a,(MAXPG)
        ld (hl),a
        inc hl
        ld a,(NFREE)
        ld (hl),a
        inc hl
        ld a,(CNPG)
        ld (hl),a
        inc hl
        ld (hl),0
        inc hl
        ex de,hl
        di
        ld hl,TICKS
        ld bc,4
        ldir
        ld hl,UPTIME
        ld bc,4
        ldir
        ld hl,(IDLELAST)
        ei
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,RECBUF
        ld bc,18
        CALL0 to_dma
        ret

x_dfree:
        ld a,e
        CALL0 fs_select
        ld hl,0FFFFh
        ret c
        ld hl,(FALV)
        ld de,0                 ; bloques ocupados
        ld bc,256
.c:     ld a,(hl)
        push bc
        ld b,8
.b:     rlca
        jr nc,$+3
        inc de
        djnz .b
        pop bc
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.c
        ld hl,(FDSM)
        inc hl
        or a
        sbc hl,de               ; libres
        ld a,(FBSH)
        sub 3                   ; bloque de 2^(BSH+7) bytes -> KB: << (BSH-3)
        ret z
        ld b,a
.k:     add hl,hl
        djnz .k
        ret

x_fsize: CALL0 fcb_sel
        ld a,0FFh
        ret c
        CALL0 pat_from_kfcb
        ld a,'?'
        ld (PAT+12),a
        xor a
        ld (PATMODE),a
        ld (KFCB+33),a
        ld (KFCB+34),a
        ld (KFCB+35),a
        ld hl,0
.l:     CALL0 dsearch
        jr c,.end
        push hl
        pop ix
        call .rec               ; C:D:E = registros de esta entrada
        ; compara con KFCB+33..35 y guarda el mayor
        ld a,(KFCB+35)
        cp c
        jr c,.big
        jr nz,.nx
        ld a,(KFCB+34)
        cp d
        jr c,.big
        jr nz,.nx
        ld a,(KFCB+33)
        cp e
        jr nc,.nx
.big:   ld a,e
        ld (KFCB+33),a
        ld a,d
        ld (KFCB+34),a
        ld a,c
        ld (KFCB+35),a
.nx:    ld hl,(SIDX)
        inc hl
        jr .l
.end:   xor a
        ret
; .rec: IX = entrada -> C:D:E = (s2*32+ex)*128 + rc
.rec:   ld a,(ix+14)
        and 3Fh
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; s2*32
        ld a,(ix+12)
        and 1Fh
        add a,l
        ld l,a                  ; + ex (no desborda: s2*32 tiene los 5 bits bajos en 0)
        ; *128: C:D:E = HL << 7
        xor a
        srl h
        rr l
        rra                     ; A = bit perdido << 7
        ld e,a
        ld d,l
        ld c,h
        ld a,(ix+15)
        add a,e
        ld e,a
        ret nc
        inc d
        ret nz
        inc c
        ret

x_rdopen:
        ld ix,(CURP)
        bit RF_POUT,(ix+P_RDF)
        jp z,.in
        res RF_POUT,(ix+P_RDF)
        ld e,RO_ONAM
        call x_rdname            ; KFCB con el nombre
        ld ix,(CURP)
        bit RF_APP,(ix+P_RDF)
        jr z,.new
        ; >> : al final del archivo, si existe
        xor a
        ld (KFCB+12),a
        ld (KFCB+32),a
        CALL0 f_open
        cp 0FFh
        jr z,.new2
        call x_fsize
        ld hl,(KFCB+33)
        ld a,h
        or l
        jr z,.ok                ; vacio: desde el principio
        dec hl
        ld (KFCB+33),hl
        ld ix,(CURP)
        CALL0 rd_dma_o
        xor a
        CALL0 f_random
        or a
        jr nz,.rerr
        CALL0 f_rd               ; el ultimo registro al bufer
        push af
        CALL0 rd_undma
        pop af
        or a
        jr nz,.ferr
        ; donde esta el ^Z
        ld ix,(CURP)
        CALL0 rd_base
        inc h
        ld b,0
.z:     ld a,(hl)
        cp 1Ah
        jr z,.zf
        inc hl
        inc b
        ld a,b
        cp 128
        jr c,.z
        ; sin ^Z: el registro estaba lleno, se sigue en el siguiente
        ld hl,KFCB+32
        inc (hl)
        ld b,0
.zf:    ld ix,(CURP)
        ld (ix+P_RDOC),b
        jr .ok
.rerr:  CALL0 rd_undma
.ferr:  ld a,1
        scf
        ret
.new:   CALL0 f_delete
        ld e,RO_ONAM
        call x_rdname
.new2:  xor a
        ld (KFCB+12),a
        ld (KFCB+32),a
        CALL0 f_make
        cp 0FFh
        ld a,1
        scf
        ret z
        xor a
        ld (KFCB+32),a
        ld ix,(CURP)
        ld (ix+P_RDOC),0
.ok:    ld e,RO_OFCB
        CALL0 rd_sfcb
        ld ix,(CURP)
        set RF_OUT,(ix+P_RDF)
.in:    ld ix,(CURP)
        bit RF_PIN,(ix+P_RDF)
        jr z,.done
        res RF_PIN,(ix+P_RDF)
        ld e,RO_INAM
        call x_rdname
        xor a
        ld (KFCB+12),a
        ld (KFCB+32),a
        CALL0 f_open
        cp 0FFh
        ld a,2
        scf
        ret z
        ld e,RO_IFCB
        CALL0 rd_sfcb
        ld ix,(CURP)
        ld (ix+P_RDIC),128
        res RF_EOF,(ix+P_RDF)
        set RF_IN,(ix+P_RDF)
.done:  or a
        ret

; rd_name: E = RO_ONAM / RO_INAM -> KFCB con ese nombre (en mayusculas)
x_rdname:
        ld ix,(CURP)
        CALL0 rd_base
        ld d,0
        add hl,de
        ld de,XBUF
        ld b,32
.c:     ld a,(hl)
        cp 'a'
        jr c,.u
        cp 'z'+1
        jr nc,.u
        sub 20h
.u:     ld (de),a
        inc hl
        inc de
        djnz .c
        ld hl,XBUF
        ld de,KFCB
        CALL0 parse_fcb
        ld hl,KFCB+16
        ld b,20
.z:     ld (hl),0
        inc hl
        djnz .z
        ret

