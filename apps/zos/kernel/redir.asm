; ============================================================================
;  ZOS - redireccion de la consola a archivos (> >> <)
;
;  Los FCB y los buferes van en una pagina compartida (RDPG), que se toma
;  cuando un proceso redirige por primera vez y se devuelve cuando ya nadie
;  redirige. Cada proceso tiene 512 bytes, segun su indice en la tabla:
;    +0 FCB de salida, +40 FCB de entrada, +80 nombre de salida (32),
;    +112 nombre de entrada (32), +256 bufer de salida, +384 bufer de entrada
;  El sistema de archivos los lee como si fueran memoria del programa: el
;  mapa RDMAP pone RDPG en la ventana 2.
; ============================================================================
_v3 = _v
        VAR RDPG, 1             ; pagina de la redireccion (0 = no hay)
        VAR RDN, 1              ; procesos que la usan
        VAR RDMAP, 4
        VAR RDSAV, 2
        VAR RDERR, 1
        ASSERT _v <= 5C00h        ; 5C00-5EFF: anillos de las consolas virtuales

RO_OFCB equ 0
RO_IFCB equ 40
RO_ONAM equ 80
RO_INAM equ 112
RO_OBUF equ 256
RO_IBUF equ 384

RF_OUT  equ 0
RF_IN   equ 1
RF_EOF  equ 2
RF_APP  equ 3
RF_POUT equ 4                   ; pendiente de abrir
RF_PIN  equ 5

; rd_need: asegura la pagina compartida. Carry si no hay memoria
rd_need:
        ld a,(RDPG)
        or a
        ret nz
        call alloc_page
        ret c
        ld (RDPG),a
        ld (RDMAP+2),a
        ld a,NOPAGE
        ld (RDMAP),a
        ld (RDMAP+1),a
        ld (RDMAP+3),a
        xor a
        ld (RDN),a
        ret

; rd_base: IX = proceso -> HL = su lugar (ventana 2 con RDPG puesta)
rd_base:
        ld a,(RDPG)
        call map2
        call proc_index
        add a,a                 ; *2 -> *512
        add a,80h
        ld h,a
        ld l,0
        ret

; rd_kfcb: KFCB <- FCB del lugar (E = RO_OFCB o RO_IFCB)
rd_kfcb:
        ld ix,(CURP)
        call rd_base
        ld d,0
        add hl,de
        ld de,KFCB
        ld bc,36
        ldir
        ret
; rd_sfcb: FCB del lugar <- KFCB
rd_sfcb:
        ld ix,(CURP)
        call rd_base
        ld d,0
        add hl,de
        ex de,hl
        ld hl,KFCB
        ld bc,36
        ldir
        ret

; rd_undma: devuelve el DMA y XMAP del proceso
rd_undma:
        ld ix,(CURP)
        ld hl,(RDSAV)
        ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        ld hl,(CURP)
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        ret

; ---------------------------------------------------------------------------
; rd_putc: A = caracter al archivo de salida del proceso que corre
rd_putc:
        push af
        ld ix,(CURP)
        call rd_base
        ld e,(ix+P_RDOC)
        ld d,0
        add hl,de
        inc h                   ; +256
        pop af
        ld (hl),a
        inc (ix+P_RDOC)
        ld a,(ix+P_RDOC)
        cp 128
        ret c
; rd_oflush: el bufer de salida al archivo (si tiene algo)
rd_oflush:
        ld ix,(CURP)
        ld a,(ix+P_RDOC)
        or a
        ret z
        ld e,RO_OFCB
        call rd_kfcb
        call rd_dma_o
        call f_writeseq_adv
        ld (RDERR),a
        call rd_undma
        ld e,RO_OFCB
        call rd_sfcb
        ld ix,(CURP)
        ld (ix+P_RDOC),0
        ret

; rd_dma_o / rd_dma_i: el DMA en el bufer de salida o de entrada
rd_dma_o:
        ld de,RO_OBUF
        jr rd_dmax
rd_dma_i:
        ld de,RO_IBUF
rd_dmax:
        ld ix,(CURP)
        ld l,(ix+P_DMA)
        ld h,(ix+P_DMA+1)
        ld (RDSAV),hl
        call proc_index
        add a,a
        add a,80h
        ld h,a
        ld l,0
        add hl,de
        ld (ix+P_DMA),l
        ld (ix+P_DMA+1),h
        ld hl,RDMAP
        ld (XMAP),hl
        ret

; rd_getc: siguiente caracter del archivo de entrada -> A (1Ah al final)
rd_getc:
        ld ix,(CURP)
        bit RF_EOF,(ix+P_RDF)
        jr nz,.eof
        ld a,(ix+P_RDIC)
        cp 128
        jr c,.have
        ld e,RO_IFCB
        call rd_kfcb
        ld ix,(CURP)
        call rd_dma_i
        call f_readseq_adv
        push af
        call rd_undma
        ld e,RO_IFCB
        call rd_sfcb
        pop af
        ld ix,(CURP)
        or a
        jr nz,.end
        ld (ix+P_RDIC),0
        xor a
.have:  push af
        call rd_base
        pop af
        ld e,a
        ld d,0
        add hl,de
        ld de,RO_IBUF
        add hl,de
        ld a,(hl)
        ld ix,(CURP)
        inc (ix+P_RDIC)
        cp 1Ah
        ret nz
.end:   set RF_EOF,(ix+P_RDF)
.eof:   ld a,1Ah
        ret

; ---------------------------------------------------------------------------
; rd_open: abre lo pendiente del proceso que corre. Carry si no se pudo
; (A = 1 salida, 2 entrada)
rd_open:
        ld ix,(CURP)
        bit RF_POUT,(ix+P_RDF)
        jp z,.in
        res RF_POUT,(ix+P_RDF)
        ld e,RO_ONAM
        call rd_name            ; KFCB con el nombre
        ld ix,(CURP)
        bit RF_APP,(ix+P_RDF)
        jr z,.new
        ; >> : al final del archivo, si existe
        xor a
        ld (KFCB+12),a
        ld (KFCB+32),a
        call f_open
        cp 0FFh
        jr z,.new2
        call f_size
        ld hl,(KFCB+33)
        ld a,h
        or l
        jr z,.ok                ; vacio: desde el principio
        dec hl
        ld (KFCB+33),hl
        ld ix,(CURP)
        call rd_dma_o
        xor a
        call f_random
        or a
        jr nz,.rerr
        call f_rd               ; el ultimo registro al bufer
        push af
        call rd_undma
        pop af
        or a
        jr nz,.ferr
        ; donde esta el ^Z
        ld ix,(CURP)
        call rd_base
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
.rerr:  call rd_undma
.ferr:  ld a,1
        scf
        ret
.new:   call f_delete
        ld e,RO_ONAM
        call rd_name
.new2:  xor a
        ld (KFCB+12),a
        ld (KFCB+32),a
        call f_make
        cp 0FFh
        ld a,1
        scf
        ret z
        xor a
        ld (KFCB+32),a
        ld ix,(CURP)
        ld (ix+P_RDOC),0
.ok:    ld e,RO_OFCB
        call rd_sfcb
        ld ix,(CURP)
        set RF_OUT,(ix+P_RDF)
.in:    ld ix,(CURP)
        bit RF_PIN,(ix+P_RDF)
        jr z,.done
        res RF_PIN,(ix+P_RDF)
        ld e,RO_INAM
        call rd_name
        xor a
        ld (KFCB+12),a
        ld (KFCB+32),a
        call f_open
        cp 0FFh
        ld a,2
        scf
        ret z
        ld e,RO_IFCB
        call rd_sfcb
        ld ix,(CURP)
        ld (ix+P_RDIC),128
        res RF_EOF,(ix+P_RDF)
        set RF_IN,(ix+P_RDF)
.done:  or a
        ret

; rd_name: E = RO_ONAM / RO_INAM -> KFCB con ese nombre (en mayusculas)
rd_name:
        ld ix,(CURP)
        call rd_base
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
        call parse_fcb
        ld hl,KFCB+16
        ld b,20
.z:     ld (hl),0
        inc hl
        djnz .z
        ret

; rd_close: cierra la redireccion del proceso que corre
rd_close:
        ld ix,(CURP)
        ld a,(ix+P_RDF)
        and 33h                 ; abierta o pendiente
        ret z
        bit RF_OUT,(ix+P_RDF)
        jr z,.ni
        ; lo que queda del bufer, completado con ^Z
        ld a,(ix+P_RDOC)
        or a
        jr z,.cl
        call rd_base
        inc h
        ld e,(ix+P_RDOC)
        ld d,0
        add hl,de
        ld a,128
        sub e
        ld b,a
.pad:   ld (hl),1Ah
        inc hl
        djnz .pad
        ld (ix+P_RDOC),128
        call rd_oflush
.cl:    ld e,RO_OFCB
        call rd_kfcb
        call f_close
.ni:    ld ix,(CURP)
        ld (ix+P_RDF),0
        ; nadie mas: se devuelve la pagina
        ld hl,RDN
        dec (hl)
        ret nz
        ld a,(RDPG)
        or a
        ret z
        push af
        xor a
        ld (RDPG),a
        pop af
        jp free_page

; rd_setup: IX = proceso, HL = nombres en XBUF segun las banderas A
; (bit1 salida, bit2 entrada, bit3 >>). Copia los nombres a su lugar y deja
; la apertura pendiente. Carry si no hay memoria
rd_setup:
        ld c,a
        and 6
        ret z
        push hl
        push bc
        call rd_need
        pop bc
        pop hl
        ret c
        push hl
        ld hl,RDN
        inc (hl)
        pop hl
        bit 1,c
        jr z,.i
        set RF_POUT,(ix+P_RDF)
        bit 3,c
        jr z,$+6
        set RF_APP,(ix+P_RDF)
        ld e,RO_ONAM
        call .cp
.i:     bit 2,c
        ret z
        set RF_PIN,(ix+P_RDF)
        ld e,RO_INAM
.cp:    ; nombre (HL, termina en 0) al lugar E del proceso IX; HL despues del 0
        push bc
        push hl
        call rd_base
        ld d,0
        add hl,de
        ex de,hl
        pop hl
        ld b,31
.l:     ld a,(hl)
        inc hl
        ld (de),a
        inc de
        or a
        jr z,.e
        djnz .l
        xor a
        ld (de),a
.sk:    ld a,(hl)               ; salta lo que sobre del nombre
        inc hl
        or a
        jr nz,.sk
.e:     pop bc
        or a
        ret

; k_childinit: lo primero que corre un proceso nuevo (con DI, desde swtch):
; abre su redireccion y pasa al programa
k_childinit:
        ei
        ld ix,(CURP)
        ld a,(ix+P_RDF)
        and 30h
        jr z,.go
        call rd_open
        jr nc,.go
        ; no se pudo: avisa y termina
        push af
        ld hl,s_rdout
        dec a
        jr z,.p
        ld hl,s_rdin
.p:     call cur_puts
        pop af
        ld ix,(CURP)
        ld (ix+P_EXIT),0FDh
        jp k_exit_cur
.go:    di
        jp sh_start

s_rdout: db "ZOS: cannot create the output file",CR,LF,0
s_rdin:  db "ZOS: input file not found",CR,LF,0

; 90h redir: el proceso que llama se redirige.
;   DE = {banderas (bit1 salida, bit2 entrada, bit3 >>), nombre de salida 0, nombre de entrada 0}
;   -> 0, o FF y H = 1 (salida) / 2 (entrada) / 3 (memoria)
n_redir:
        ld hl,XBUF
        ld bc,128
        call copy_in
        call rd_close           ; si ya habia una
        ld ix,(CURP)
        ld a,(XBUF)
        ld hl,XBUF+1
        call rd_setup
        ld hl,03FFh
        ret c
        call rd_open
        jr c,.err
        ld hl,0
        ret
.err:   push af
        call rd_close           ; cierra lo que se abrio y devuelve la pagina
        pop af
        ld h,a
        ld l,0FFh
        ret

; 91h unredir: cierra la redireccion del que llama
n_unredir:
        call rd_close
        ld hl,0
        ret
