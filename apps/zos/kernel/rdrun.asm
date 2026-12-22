; ============================================================================
; ZOS - la redireccion de a tramos y el fin de linea de la entrada (1.0.5)
; ============================================================================
RF_CR   equ 6                   ; P_RDF: lo ultimo que se leyo fue un CR
RF_ERR  equ 7                   ; P_RDF: un registro de la salida no se pudo escribir

; x_rdrun: c_run con la salida en un archivo. HL = texto en la ventana 2 (KW2
; es su pagina), BC = lo que queda de la pagina, DE = cuantos como mucho, CRDL
; = delimitador. Pasa al bufer de salida los que caben hasta el delimitador y
; devuelve HL, BC y DE adelantados (como c_run; nada si el primero lo es)
x_rdrun:
        ld ix,(CURP)
        push hl
        push bc
        push de
        ld a,b                  ; A = min(BC, DE, 128 - RDOC)
        or a
        ld a,c
        jr z,.b
        ld a,0FFh
.b:     ld c,a
        ld a,d
        or a
        jr nz,.d
        ld a,e
        cp c
        jr nc,.d
        ld c,a
.d:     ld a,128
        sub (ix+P_RDOC)
        cp c
        jr nc,.m
        ld c,a
.m:     ld b,0
        ld a,b
        or c
        jr z,.z
        ld a,(CRDL)             ; hasta el delimitador
        ld e,c
        cpir
        ld a,e
        jr nz,.n                ; no esta: todos
        sub c
        dec a                   ; los de antes
        jr z,.z
.n:     ld c,a                  ; C = cuantos (1 a 128), B = 0
        ld a,(KW2)
        ld e,a                  ; la pagina del texto
        push bc
        push de
        ld e,(ix+P_RDOC)
        ld d,0
        push de
        CALL0 rd_base           ; RDPG en la ventana 2
        pop de
        add hl,de
        inc h                   ; +256
        ex de,hl                ; DE = lugar en el bufer
        pop hl
        ld a,l                  ; A = la pagina del texto
        pop bc
        pop hl                  ; (DE de quien llama)
        ex (sp),hl
        ex de,hl                ; ... HL = lugar, DE = BC de quien llama
        ld (RDSAV),de
        ex de,hl
        pop hl
        ld (TMPW2),hl
        pop hl                  ; el texto
        push af
        push hl
        push bc
        res 7,h                 ; en la ventana 0
        CALL0 kcopy
        pop bc
        pop hl
        add hl,bc
        push hl
        ld hl,(RDSAV)
        or a
        sbc hl,bc
        push hl
        ld hl,(TMPW2)
        sbc hl,bc               ; (sin carry: BC <= los dos)
        push hl
        ld ix,(CURP)
        ld a,(ix+P_RDOC)
        add a,c
        ld (ix+P_RDOC),a
        cp 128
        jr c,.nf
        CALL0 rd_oflush
.nf:    pop de
        pop bc
        pop hl
        pop af
        CALL0 map2
        ret
.z:     pop de
        pop bc
        pop hl
        ret

; x_inrd: caracter de la entrada redirigida, como si fuera el teclado: el LF
; que sigue a un CR no se da (un programa que lee lineas lo tomaba como otra
; linea o como un caracter mas); un LF solo (archivos de Unix) si
x_inrd:
        CALL0 rd_getc
        ld ix,(CURP)
        cp LF
        jr nz,.n
        bit RF_CR,(ix+P_RDF)
        res RF_CR,(ix+P_RDF)
        jr nz,x_inrd
        ret
.n:     res RF_CR,(ix+P_RDF)
        cp CR
        ret nz
        set RF_CR,(ix+P_RDF)
        ret
