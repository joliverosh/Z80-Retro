; ============================================================================
;  RSX de CP/M 3, en la segunda pagina del nucleo
;
;  Un .COM de CP/M 3 con RSX (GENCOM) empieza con una pagina de cabecera:
;  +0 RET, +1 largo del programa, +15 cuantos RSX, y desde +16 un registro de
;  16 bytes por RSX: +0 donde esta en el archivo, +2 largo del codigo, +4 solo
;  sin bancos, +6 nombre. El codigo del RSX esta armado para 0100h y le sigue
;  el mapa de reubicacion (un bit por byte). El programa va despues de la
;  cabecera, y se corre en 0100h.
;
;  Cada RSX empieza con: +0 serie (6), +6 JP entrada, +9 JP siguiente (la
;  BDOS), +12 anterior, +14 sacarlo (FF), +15 sin bancos, +16 nombre (8).
;
;  x_rsxld (al crear el proceso): pone los RSX debajo de FC00, los encadena,
;  apunta (0006) al primero y corre el programa a 0100h. Antes pone los que
;  quedaron de programas anteriores de la misma consola (GET, PUT, SAVE...).
;  x_rsxsv (al terminar): guarda los RSX que no piden que los saquen.
;  En CP/M 3 los RSX quedan en memoria entre un programa y otro; en ZOS cada
;  programa tiene la suya, asi que se copian de uno al siguiente, junto con
;  la tabla de la BIOS (FF00-FF62, que GET y PUT cambian para ver cuando
;  termina el programa) y el SCB. En la pagina guardada: los RSX en el mismo
;  desplazamiento que en memoria (desde su base), la BIOS en 3F00 y el SCB en 3F70.
;  Los RSX marcados "solo sin bancos" (+4 = FF) no se cargan.
; ============================================================================
RXMAX   equ 8

; rxt_ptr: A = consola -> HL = su entrada en RXTAB {pagina, base, entrada (2)}
rxt_ptr:
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,RXTAB
        add hl,de
        ret

rx_xmap:                        ; XMAP = el mapa de IX
        push ix
        pop hl
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        ret

; ---------------------------------------------------------------------------
; x_rsxld: IX = proceso nuevo, A = 1 si el archivo trae RSX.
; Devuelve carry si no caben (el proceso no se crea).
x_rsxld:
        ld (RXHDR),a
        call rx_xmap
        ld hl,0
        ld (RXOLD),hl
        ld hl,0FC06h
        ld (RXENT),hl
        ld a,0FCh
        ld (RXTOP),a
        xor a
        ld (RXCNT),a
        ; los que quedaron en esta consola
        ld a,(ix+P_TTY)
        call rxt_ptr
        ld a,(hl)
        or a
        jp z,.nosv
        ld (RXPG),a
        inc hl
        ld a,(hl)
        ld (RXTOP),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (RXENT),de
        ld (RXOLD),de           ; la entrada de los que ya estaban (para sh_c3pre)
        ld a,1
        ld (RXCNT),a
        ld a,(RXTOP)            ; de la pagina guardada a la memoria del proceso
        ld d,a
        ld e,0
.cp:    ld a,d
        cp 0FCh
        jr nc,.bios
        push de
        ld a,(RXPG)             ; el trozo de la pagina guardada (DE - base)
        ld (KW2),a
        out (PG2),a
        ld a,(RXTOP)
        ld h,a
        ld l,0
        ex de,hl
        or a
        sbc hl,de               ; desplazamiento
        set 7,h
        ld de,RSXB
        ld bc,128
        ldir
        pop de
        push de
        ld hl,RSXB
        ld bc,128
        CALL0 copy_out
        pop de
        ld hl,128
        add hl,de
        ex de,hl
        jr .cp
.bios:  ; la tabla de la BIOS y el SCB, por RSXB
        ld hl,0BF00h
        ld bc,99
        call .sv2
        ld de,0FF00h-4000h
        ld bc,99
        call .np
        ld hl,0BF70h
        ld bc,100
        call .sv2
        ld de,SCB-4000h
        ld bc,100
        call .np
        xor a                   ; el codigo de retorno, en cero
        ld (SCB+10h-4000h),a
        ld (SCB+11h-4000h),a
        ld a,(SCB+18h-4000h)    ; y "el CCP esta corriendo", apagado ($CCP3 lo prende)
        and 0DFh
        ld (SCB+18h-4000h),a
        jr .nosv
.sv2:   ld a,(RXPG)             ; de la pagina guardada (HL) a RSXB
        ld (KW2),a
        out (PG2),a
        ld de,RSXB
        ldir
        ret
.np:    ld a,(ix+P_MAP+3)       ; de RSXB al puente del proceso nuevo (DE)
        ld (KW2),a
        out (PG2),a
        ld hl,RSXB
        ldir
        ret
.nosv:  ld a,(RXHDR)
        or a
        jp z,.fin
        ; la cabecera
        ld hl,RSXH
        ld de,0100h
        ld bc,128
        CALL0 copy_in
        ld a,(RSXH+15)
        cp RXMAX
        jr c,.n1
        ld a,RXMAX-1
.n1:    ld (RXN),a
        ld hl,RSXH+16
        ld (RXR),hl
.rsx:   ld a,(RXN)
        or a
        jp z,.prog
        dec a
        ld (RXN),a
        ld hl,(RXR)
        push hl                 ; +4 = FF: solo para CP/M 3 sin bancos (el
        ld de,4                 ; DIRLBL de SET, que pone la etiqueta por la
        add hl,de               ; BIOS y sin claves): ZOS hace la BDOS 100
        ld a,(hl)               ; entera, como el de bancos, y no lo carga
        pop hl
        inc a
        jr nz,.rld
        ld de,16
        add hl,de
        ld (RXR),hl
        jr .rsx
.rld:
        ld e,(hl)               ; donde esta en el archivo
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)               ; largo
        inc hl
        ld b,(hl)
        ld hl,0100h
        add hl,de
        ld (RXSRC),hl           ; el codigo, en la memoria del proceso
        ld (RXLEN),bc
        ld hl,(RXR)
        ld de,16
        add hl,de
        ld (RXR),hl
        ; paginas: (largo + 255) / 256, debajo de RXTOP
        ld hl,255
        add hl,bc
        ld a,(RXTOP)
        sub h
        jp c,.full
        ld (RXDST),a
        ; no puede pisar el archivo: el final del mapa < destino
        ld hl,(RXSRC)
        ld bc,(RXLEN)
        add hl,bc
        ld (RXMAP),hl           ; el mapa de reubicacion
        ld hl,7                 ; su largo: (largo + 7) / 8
        add hl,bc
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld (RXMLEN),hl
        ld bc,(RXMAP)
        add hl,bc               ; el final del mapa
        ld a,(RXDST)
        cp h
        jp c,.full
        jp z,.full
        ; copia el codigo al destino (de a 128)
        ld hl,(RXSRC)
        ld (RXP1),hl
        ld a,(RXDST)
        ld h,a
        ld l,0
        ld (RXP2),hl
        ld hl,(RXLEN)
        ld (RXK),hl
.cc:    ld hl,(RXK)
        ld a,h
        or l
        jr z,.rel
        ld bc,128
        or a
        sbc hl,bc
        jr nc,.cc1
        ld bc,(RXK)
        ld hl,0
.cc1:   ld (RXK),hl
        push bc
        ld de,(RXP1)
        ld hl,RSXB
        CALL0 copy_in
        pop bc
        push bc
        ld de,(RXP2)
        ld hl,RSXB
        CALL0 copy_out
        pop bc
        ld hl,(RXP1)
        add hl,bc
        ld (RXP1),hl
        ld hl,(RXP2)
        add hl,bc
        ld (RXP2),hl
        jr .cc
.rel:   ; reubica: a cada byte marcado se le suma (pagina destino - 1)
        ld a,(RXDST)
        ld h,a
        ld l,0
        ld (RXP2),hl            ; el byte del RSX
        ld hl,(RXMAP)
        ld (RXP1),hl            ; el byte del mapa
        ld hl,(RXLEN)
        ld (RXK),hl
.r0:    ld hl,(RXK)
        ld a,h
        or l
        jr z,.link
        ld de,(RXP1)
        CALL0 ufetch
        inc de
        ld (RXP1),de
        ld (RXBITS),a
        ld b,8
.r1:    ld hl,(RXK)
        ld a,h
        or l
        jr z,.link
        dec hl
        ld (RXK),hl
        ld a,(RXBITS)
        rlca
        ld (RXBITS),a
        jr nc,.r2
        ld de,(RXP2)
        CALL0 ufetch
        ld c,a
        ld a,(RXDST)
        dec a
        add a,c
        CALL0 ustore
.r2:    ld hl,(RXP2)
        inc hl
        ld (RXP2),hl
        djnz .r1
        jr .r0
.link:  ; +9: JP a lo que estaba en (0006)
        ld a,(RXDST)
        ld d,a
        ld e,9
        ld a,0C3h
        CALL0 ustore
        inc de
        ld a,(RXENT)
        CALL0 ustore
        inc de
        ld a,(RXENT+1)
        CALL0 ustore
        ld a,(RXDST)
        ld (RXTOP),a
        ld h,a
        ld l,6
        ld (RXENT),hl
        ld hl,RXCNT
        inc (hl)
        jp .rsx
.prog:  ; el programa: de 0200h a 0100h
        ld hl,(RSXH+1)
        ld (RXK),hl
        ld hl,0200h
        ld (RXP1),hl
        ld hl,0100h
        ld (RXP2),hl
.mv:    ld hl,(RXK)
        ld a,h
        or l
        jr z,.fin
        ld bc,128
        or a
        sbc hl,bc
        jr nc,.mv1
        ld bc,(RXK)
        ld hl,0
.mv1:   ld (RXK),hl
        push bc
        ld de,(RXP1)
        ld hl,RSXB
        CALL0 copy_in
        pop bc
        push bc
        ld de,(RXP2)
        ld hl,RSXB
        CALL0 copy_out
        pop bc
        ld hl,(RXP1)
        add hl,bc
        ld (RXP1),hl
        ld hl,(RXP2)
        add hl,bc
        ld (RXP2),hl
        jr .mv
.fin:   ld a,(RXCNT)
        or a
        jr z,.out
        ; (0006) al primero
        ld de,6
        ld a,(RXENT)
        CALL0 ustore
        inc de
        ld a,(RXENT+1)
        CALL0 ustore
        ; la pila del programa, debajo de los RSX: {0100, 0000}
        ld a,(RXTOP)
        ld h,a
        ld l,0
        ld de,-6
        add hl,de
        ld (RXP1),hl
        ld hl,sh_c3pre          ; {sh_c3pre, 0100, 0000}; $CCP3, o sin RSX de antes:
        ld a,(CCP3F)            ; {0100, 0100, 0000}
        or a
        jr nz,.st0
        ld de,(RXOLD)
        ld a,d
        or e
        jr nz,.st
.st0:   ld hl,0100h
.st:    ld (RSXB),hl
        ld hl,0100h
        ld (RSXB+2),hl
        ld hl,0
        ld (RSXB+4),hl
        ld de,(RXP1)
        ld hl,RSXB
        ld bc,6
        CALL0 copy_out
        ; en el puente: la pila y la marca de RSX
        ld a,(ix+P_MAP+3)
        ld (KW2),a
        out (PG2),a
        ld hl,(RXP1)
        ld (SH_USP-4000h),hl
        ld a,1
        ld (sh_rsx-4000h),a
        ld hl,(RXOLD)
        ld (sh_c3ent-4000h),hl
.out:   ld hl,(CURP)            ; XMAP vuelve al que llama
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        or a
        ret
.full:  ld hl,(CURP)
        ld de,P_MAP
        add hl,de
        ld (XMAP),hl
        scf
        ret

; ---------------------------------------------------------------------------
; x_rsxsv: el proceso que termina (CURP). Guarda los RSX que siguen.
; A = 1 si lo mataron (Ctrl-C): entonces se sacan todos.
x_rsxsv:
        ld ix,(CURP)
        ld (RXHDR),a
        ld a,(ix+P_MAP+3)       ; tiene RSX?
        ld (KW2),a
        out (PG2),a
        ld a,(sh_rsx-4000h)
        or a
        ret z
        call rx_xmap
        ld a,(RXHDR)
        or a
        jp nz,.drop
        ; recorre la cadena desde (0006)
        ld de,6
        CALL0 ufetch
        ld l,a
        inc de
        CALL0 ufetch
        ld h,a
        xor a
        ld (RXN),a              ; cuantos en RXL
        ld de,RXL
        ld (RXR),de
.w:     ld de,0FC06h
        or a
        sbc hl,de
        jr z,.walked
        add hl,de
        ld a,h                  ; tiene que estar entre 0100 y FC00
        or a
        jp z,.drop
        cp 0FCh
        jp nc,.drop
        ld a,(RXN)
        cp RXMAX
        jp nc,.drop
        ld de,-6
        add hl,de               ; base
        ex de,hl
        ld hl,(RXR)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        push hl
        ld hl,14                ; sacarlo?
        add hl,de
        ex de,hl
        CALL0 ufetch
        pop hl
        ld (hl),a
        inc hl
        ld (RXR),hl
        ld hl,RXN
        inc (hl)
        ld hl,-4                ; +10: a donde sigue
        add hl,de
        ex de,hl
        CALL0 ufetch
        ld l,a
        inc de
        CALL0 ufetch
        ld h,a
        jr .w
.walked:
        ; los que quedan, encadenados: de atras para adelante
        ld hl,0FC06h
        ld (RXENT),hl
        ld a,0FCh
        ld (RXTOP),a
        xor a
        ld (RXCNT),a
        ld a,(RXN)
        or a
        jp z,.drop
        ld b,a                  ; RXL + 3*(n-1): el ultimo (el de mas arriba)
        ld hl,RXL-3
.e:     inc hl
        inc hl
        inc hl
        djnz .e
        ld a,(RXN)
        ld b,a
.k:     push bc
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        or a
        jr nz,.kn               ; pide que lo saquen
        ld hl,10                ; +10 = la entrada anterior
        add hl,de
        push de
        ex de,hl
        ld a,(RXENT)
        CALL0 ustore
        inc de
        ld a,(RXENT+1)
        CALL0 ustore
        pop de
        ld hl,6
        add hl,de
        ld (RXENT),hl
        ld a,d
        ld (RXTOP),a            ; el de mas abajo hasta ahora
        ld hl,RXCNT
        inc (hl)
.kn:    pop hl
        dec hl
        dec hl
        dec hl
        pop bc
        djnz .k
        ld a,(RXCNT)
        or a
        jp z,.drop
        ; la pagina donde se guardan
        ld a,(ix+P_TTY)
        call rxt_ptr
        ld (RXR),hl
        ld a,(hl)
        or a
        jr nz,.hp
        CALL0 alloc_page
        jr c,.drop
        ld hl,(RXR)
        ld (hl),a
.hp:    ld (RXPG),a
        ld hl,(RXR)
        inc hl
        ld a,(RXTOP)
        ld (hl),a
        inc hl
        ld de,(RXENT)
        ld (hl),e
        inc hl
        ld (hl),d
        ; copia de la memoria del proceso a la pagina guardada
        ld a,(RXTOP)
        ld d,a
        ld e,0
.cs:    ld a,d
        cp 0FCh
        jr c,.cs1
        ld a,(RXPG)             ; la BIOS y el SCB (el puente esta en la ventana 3)
        ld (KW2),a
        out (PG2),a
        ld hl,0FF00h
        ld de,0BF00h
        ld bc,99                ; (las 33 entradas)
        ldir
        ld hl,SCB
        ld de,0BF70h
        ld bc,100
        ldir
        ret
.cs1:
        push de
        ld hl,RSXB
        ld bc,128
        CALL0 copy_in
        ld a,(RXPG)
        ld (KW2),a
        out (PG2),a
        pop hl
        push hl
        ld a,(RXTOP)
        ld d,a
        ld e,0
        or a
        sbc hl,de
        set 7,h
        ex de,hl
        ld hl,RSXB
        ld bc,128
        ldir
        pop hl
        ld de,128
        add hl,de
        ex de,hl
        jr .cs
.drop:  ; ninguno: se suelta la pagina guardada
        ld ix,(CURP)
        ld a,(ix+P_TTY)
        call rxt_ptr
        ld a,(hl)
        ld (hl),0
        or a
        ret z
        CALL0 free_page
        ret

