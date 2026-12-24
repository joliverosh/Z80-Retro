; ============================================================================
;  ZOS - errores de CP/M 3 (segunda pagina)
;
;  Las llamadas con FCB anotan en ERRX el error de CP/M 3 (2 disco R/O,
;  3 archivo R/O, 4 unidad que no hay, 5 lo escribe otro, 7 clave); vuelven con A = FF y H = el codigo.
;  Segun el modo de error del programa (BDOS 45, SCB+4Bh):
;    FF   solo vuelve
;    FE   lo muestra y vuelve
;    otro (el de siempre) lo muestra y termina el programa, como CP/M (los
;         shells no terminan: lo muestran y siguen)
;      CP/M Error On B: Read/Only Disk
;      BDOS Function = 21 File = PRUEBA  .TXT
; ============================================================================
x_bdoserr:
        ld a,(SCB+4Bh)
        inc a
        ret z                   ; FF: solo vuelve
        ld hl,s_cpmerr
        call em_puts
        ld a,(KFCB)             ; la unidad
        or a
        jr z,.cur
        cp '?'
        jr nz,.d
.cur:   ld ix,(CURP)
        ld a,(ix+P_DRV)
        inc a
.d:     add a,'A'-1
        call em_out
        ld hl,s_cpmerr2
        call em_puts
        ld a,(ERRX)
        ld hl,s_e2
        cp 2
        jr z,.m
        ld hl,s_e3
        cp 3
        jr z,.m
        ld hl,s_e4
        cp 4
        jr z,.m
        ld hl,s_e5
        cp 5
        jr z,.m
        ld hl,s_e7
        cp 7
        jr z,.m
        ld hl,s_e1
.m:     call em_puts
        ld hl,s_cpmfn
        call em_puts
        ld a,(BFN)
        call em_dec
        ld hl,s_cpmfile
        call em_puts
        ld hl,KFCB+1            ; el nombre (sin los atributos)
        ld b,11
.n:     ld a,b
        cp 3
        jr nz,.n1
        ld a,'.'
        call em_out
.n1:    ld a,(hl)
        and 7Fh
        call em_out
        inc hl
        djnz .n
        ld a,CR
        call em_out
        ld a,LF
        call em_out
        ld a,(SCB+4Bh)
        cp 0FEh
        ret z                   ; FE: vuelve
        ld ix,(CURP)
        bit PF_ROM,(ix+P_FLAGS)
        ret nz                  ; un shell no se termina
        ld hl,0FFFDh            ; el codigo de retorno de CP/M 3 para esto
        ld (SCB+10h),hl
        ld (ix+P_EXIT),0FFh
        CALL0 k_exit_cur

em_puts:
        ld a,(hl)
        or a
        ret z
        call em_out
        inc hl
        jr em_puts
em_out: push bc
        push de
        push hl
        CALL0 c_out
        pop hl
        pop de
        pop bc
        ret
; em_dec: A en decimal, sin ceros delante
em_dec: ld c,0
        ld b,100
        call .dig
        ld b,10
        call .dig
        add a,'0'
        jr em_out
.dig:   ld e,'0'-1
.l:     inc e
        sub b
        jr nc,.l
        add a,b
        push af
        ld a,e
        cp '0'
        jr nz,.p
        bit 0,c
        jr z,.s                 ; cero delante: no
.p:     ld c,1
        call em_out
.s:     pop af
        ret

s_cpmerr:  db CR,LF,"CP/M Error On ",0
s_cpmerr2: db ": ",0
s_e1:   db "Disk I/O",0
s_e2:   db "Read/Only Disk",0
s_e3:   db "Read/Only File",0
s_e4:   db "Invalid Drive",0
s_e5:   db "File Currently Open",0
s_e7:   db "Password Error",0
s_cpmfn:   db CR,LF,"BDOS Function = ",0
s_cpmfile: db " File = ",0
