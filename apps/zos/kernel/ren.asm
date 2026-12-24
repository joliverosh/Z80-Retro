; ============================================================================
;  ZOS - borrar, renombrar y atributos (BDOS 19, 23 y 30). En la segunda pagina (1.0.6)
; ============================================================================
; x_ren: A = 0 renombrar, 1 atributos. Devuelve A = 0 o FF
x_ren:  ld (SEQW),a
        CALL0 fcb_sel
        ld a,0FFh
        ret c
        CALL0 ro_check
        ld a,0FFh
        ret c
        CALL0 pat_from_kfcb
        ld a,'?'
        ld (PAT+12),a
        xor a
        ld (PATMODE),a
        ld (SDTMP),a
        ld a,(SEQW)             ; renombrar: ninguna de solo lectura; y las
        xor 1                   ; claves (tambien para los atributos)
        ld (ROFLAG),a
        CALL0 rof_scan
        ld a,0FFh
        ret c
        xor a
        ld (SDTMP),a
        ld a,0C3h
        ld (SKM),a
        ld hl,0
        ; (de un .$$$ a su nombre: sus datos, antes que el directorio)
.l:     CALL0 dsearch
        jr c,.end
        push hl
        ld a,(SEQW)             ; con su nombre nuevo no se anota
        or a
        call z,ul_rel
        inc hl
        ld a,(SEQW)
        or a
        jr nz,.at
        ld de,KFCB+17
        ex de,hl
        ld bc,11
        ldir
        jr .wr
.at:    ld de,KFCB+1            ; f1'-f4', t1'-t3' (f5'-f8' son de la llamada,
        ld b,11                 ; no del archivo: quedan como estaban)
.ab:    ld a,b
        sub 4
        cp 4
        jr c,.an                ; B = 7..4: f5'..f8'
        ld a,(de)
        and 80h
        ld c,a
        ld a,(hl)
        and 7Fh
        or c
        ld (hl),a
.an:    inc hl
        inc de
        djnz .ab
        ld a,(KFCB+6)           ; f6': el conteo de bytes del ultimo registro
        rla                     ; (CP/M 3): cr del FCB a s1 de la entrada
        jr nc,.wr
        ld de,13-12
        add hl,de               ; HL estaba en +12
        ld a,(KFCB+32)
        ld (hl),a
.wr:    pop hl
        CALL0 dir_write
        jr c,.err               ; no se pudo grabar: FF (1.0.6)
        ld a,1
        ld (SDTMP),a
        ld hl,(SIDX)
        inc hl
        jr .l
.end:   ld a,0D3h
        ld (SKM),a
        ld a,(SDTMP)
        or a
        ld a,0FFh
        ret z
        ld a,(SEQW)             ; renombrar: el XFCB tambien
        or a
        jr nz,.e0
        call x_pwren
.e0:    xor a
        ret
.err:   ld a,0D3h
        ld (SKM),a
        ld a,0FFh
        ret

; x_del: borrar los archivos que dice KFCB (BDOS 19). A = 0 o FF
x_del:
        CALL0 fcb_sel
        ld a,0FFh
        ret c
        CALL0 ro_check
        ld a,0FFh
        ret c
        CALL0 pat_from_kfcb
        ld a,'?'
        ld (PAT+12),a           ; todas las extensiones
        xor a
        ld (PATMODE),a
        ld (SDTMP),a
        ld a,1
        ld (ROFLAG),a
        CALL0 rof_scan           ; ninguna de solo lectura ni con clave
        ld a,0FFh
        ret c
        ld hl,0
.l:     CALL0 dsearch
        jr c,.end
        call ul_rel
        call x_discard          ; lo suyo que no se escribio ya no hace falta
        ld (hl),0E5h
        push hl
        CALL0 dir_write          ; (el borrado va en el acto, tambien el de un
        pop hl                  ; .$$$: sus bloques los puede tomar otro)
        ; libera los bloques
        ld de,16
        add hl,de
        CALL0 free_map
        ld a,1
        ld (SDTMP),a
        ld hl,(SIDX)
        inc hl
        jr .l
.end:   ld a,(SDTMP)
        or a
        ld a,0FFh
        ret z
        call x_pwdel            ; y sus XFCB
        xor a
        ret
