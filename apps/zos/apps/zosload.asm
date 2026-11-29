; ============================================================================
;  ZOSLOAD - arranca ZOS desde la SD, sin grabar la flash
;  Z80 CPU Rev 2.2 / ZEPHYRUS. OLIVEROS 2026.
;
;  Corre en CP/M 2.2 (BOS 1) con ZLoader en la flash:
;      ZOSLOAD              usa ZOS.SYS de la unidad actual
;      ZOSLOAD C:ZOS.SYS    o el que se le diga
;
;  ZOS.SYS = 16 KB de nucleo + 16 KB de shell + 16 KB de la segunda pagina
;  del nucleo + un registro con "ZOSSYS" y la suma de los 48 KB.
;
;  1. Lee el archivo entero y comprueba la firma y la suma (si algo falla,
;     vuelve a CP/M sin haber tocado nada).
;  2. Averigua que paginas de RAM tiene la TPA (escribe una marca en cada
;     ventana y la busca pasando las paginas 20h-3Fh por la ventana 2).
;  3. Lo vuelve a leer y copia cada parte de 16 KB a una pagina de RAM libre
;     (de 3Fh hacia abajo, sin 20h y 21h, que ZOS usa para si).
;  4. Arranca ZOS como lo hace el ZOS de la flash con A:ZOS.SYS: pagina del
;     nucleo en la ventana 0, DE = 'ZO', HL = 'OS', B = nucleo, C = shell,
;     I = segunda pagina, y salta a 0000.
;
;  ZOS queda en RAM; la flash sigue con ZLoader. REBOOT en ZOS vuelve a
;  ZLoader (salta a la pagina 0 de la flash). Se ensambla con zmac.
; ============================================================================

BDOS    equ 5
FCB     equ 5Ch
PG0     equ 60h
PG2     equ 62h
BUF     equ 4000h               ; 16 KB de paso: 4000-7FFF (ventana 1)
TRAMP   equ 7F00h               ; el salto final (ventana 1)
RAMLO   equ 20h                 ; RAM de la placa: paginas 20h-3Fh
RAMHI   equ 3Fh
OFS     equ 3F80h               ; donde se pone la marca dentro de cada ventana

        org 100h
start:  ld sp,stack
        ld de,s_ban
        call puts
        ld c,12                 ; solo en CP/M 2.2: en CP/M 3 y MP/M los bancos
        call BDOS               ; pueden estar en las paginas que se usan aqui
        ld a,h
        or a
        jr nz,.nov
        ld a,l
        cp 22h
        jr z,.vok
.nov:   ld de,s_ver
        jp fail
.vok:   ld a,(7)                ; la TPA tiene que llegar por lo menos a 8000
        cp 81h
        ld de,s_tpa
        jp c,fail
        ld a,(FCB+1)            ; sin nombre: ZOS.SYS
        cp ' '
        jr nz,.nom
        ld hl,s_def
        ld de,FCB+1
        ld bc,11
        ldir
.nom:
; ------------------------------------------------------------ 1. comprobar
        call fopen
        ld hl,0
        ld (sum),hl
        ld b,0                  ; parte 0, 1, 2
.p1:    push bc
        call rd16
        pop bc
        jp nz,ferr
        ld a,b
        or a
        jr nz,.p1b
        ld a,(BUF+80h)          ; el nucleo dice "ZOS " en 0080
        cp 'Z'
        jp nz,bad
.p1b:   ld a,b
        cp 2
        jr nz,.p1c
        ld a,(BUF+3)            ; la segunda pagina dice "ZOS2" en 0000
        cp '2'
        jp nz,bad
.p1c:   call addsum
        inc b
        ld a,b
        cp 3
        jr c,.p1
        ld de,BUF               ; el registro de la firma
        ld c,26
        call BDOS
        ld de,FCB
        ld c,20
        call BDOS
        or a
        jp nz,bad
        ld hl,BUF
        ld de,s_mag
        ld b,6
.m:     ld a,(de)
        cp (hl)
        jp nz,bad
        inc hl
        inc de
        djnz .m
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(sum)
        or a
        sbc hl,de
        jp nz,bad
        ld de,s_ok
        call puts
; ------------------------------------------------------------ 2. paginas de la TPA
        di
        ld hl,word              ; la ventana 2 primero: mientras se buscan las
.w:     ld a,(hl)               ; otras se repone con su pagina
        cp 0FFh
        jr z,.wf
        push hl
        ld c,a
        rrca
        rrca
        and 0C0h
        or high OFS
        ld h,a
        ld l,low OFS            ; HL = la marca en la ventana C
        push bc
        call probe              ; A = pagina de la ventana C (FF: no la encontro)
        pop bc
        ld e,c
        ld d,0
        ld hl,tpa
        add hl,de
        ld (hl),a
        ld a,(tpa+2)            ; la ventana 2 como estaba
        cp 0FFh
        jp z,nomap
        out (PG2),a
        pop hl
        inc hl
        jr .w
.wf:
        ei
        ; tres paginas libres, de arriba hacia abajo
        ld ix,dest
        ld b,RAMHI
        ld c,3
.d:     ld a,b
        cp RAMLO+2              ; 20h y 21h no: ZOS las usa al arrancar
        jp c,nomap
        ld hl,tpa
        ld e,4
.d1:    cp (hl)
        jr z,.dn
        inc hl
        dec e
        jr nz,.d1
        ld (ix+0),b
        inc ix
        dec c
        jr z,.dok
.dn:    dec b
        jr .d
.dok:   ld de,s_tpap            ; informa las paginas
        call puts
        ld hl,tpa
        ld b,4
        call hexes
        ld de,s_dest
        call puts
        ld hl,dest
        ld b,3
        call hexes
        ld de,s_crlf
        call puts
; ------------------------------------------------------------ 3. copiar
        call fopen
        ld ix,dest
        ld b,3
.p2:    push bc
        push ix
        call rd16
        pop ix
        pop bc
        jp nz,ferr
        di
        ld a,(ix+0)
        out (PG2),a
        push bc
        ld hl,BUF
        ld de,8000h
        ld bc,4000h
        ldir
        pop bc
        ld a,(tpa+2)
        out (PG2),a
        ei
        inc ix
        djnz .p2
; ------------------------------------------------------------ 4. arrancar
        ld de,s_go
        call puts
        ld bc,0                 ; que termine de salir el texto (medio segundo)
.dl:    ex (sp),hl
        ex (sp),hl
        dec bc
        ld a,b
        or c
        jr nz,.dl
        di
        ld hl,trcode
        ld de,TRAMP
        ld bc,tr_end-trcode
        ldir
        ld a,(dest+2)
        ld i,a
        ld a,(dest)
        ld b,a
        ld a,(dest+1)
        ld c,a
        jp TRAMP
trcode: ld a,b                  ; (corre en 7F00: la ventana 0 cambia)
        out (PG0),a
        ld de,'Z'*256+'O'
        ld hl,'O'*256+'S'
        jp 0
tr_end:

; ---------------------------------------------------------------------------
; probe: HL = direccion en la ventana C. Pone una marca ahi y busca que pagina
; de RAM la tiene, pasandolas por la ventana 2. A = pagina, o FF. Con DI.
; Al volver la ventana 2 puede tener otra pagina: el que llama la repone.
probe:  push hl
        ld de,save              ; guarda lo que habia
        ld bc,8
        ldir
        pop hl
        push hl
        ld a,r                  ; marca: "ZL" + ventana + 5 bytes que cambian
        ld (mark+3),a
        ld a,c
        ld (mark+2),a
        ex de,hl
        ld hl,mark
        ld bc,8
        ldir
        pop hl                  ; HL = la marca en su ventana
        ld a,h
        and 3Fh
        or 80h
        ld d,a
        ld e,l                  ; DE = la misma direccion en la ventana 2
        ld b,RAMLO
.c:     ld a,b
        out (PG2),a
        push hl
        push de
        push bc
        ld hl,mark
        ld b,8
.c1:    ld a,(de)
        cp (hl)
        jr nz,.c2
        inc hl
        inc de
        djnz .c1
.c2:    pop bc
        pop de
        pop hl
        jr z,.hit
        inc b
        ld a,b
        cp RAMHI+1
        jr c,.c
        ld b,0FFh
.hit:   push bc                 ; repone lo que habia (si la ventana es la 2,
        ld a,c                  ; hay que volver a su pagina para escribir)
        cp 2
        jr nz,.rp
        ld a,b
        cp 0FFh
        jr z,.rp
        out (PG2),a
.rp:    ex de,hl
        ld hl,save
        ld bc,8
        ldir
        pop bc
        ld a,b
        ret

; ---------------------------------------------------------------------------
fopen:  xor a                   ; el FCB desde el principio
        ld (FCB+12),a
        ld (FCB+14),a
        ld (FCB+15),a
        ld (FCB+32),a
        ld de,FCB
        ld c,15
        call BDOS
        inc a
        ret nz
        ld de,s_nof
        jp fail

; rd16: 128 registros (16 KB) a BUF. NZ si falla o se acaba el archivo.
rd16:   ld hl,BUF
        ld b,128
.rr:    push bc
        push hl
        ex de,hl
        ld c,26
        call BDOS
        ld de,FCB
        ld c,20
        call BDOS
        pop hl
        pop bc
        or a
        ret nz
        ld de,128
        add hl,de
        djnz .rr
        xor a
        ret

; addsum: sum += bytes de BUF (16 KB)
addsum: push bc
        ld hl,BUF
        ld de,(sum)
.s:     ld a,(hl)
        add a,e
        ld e,a
        jr nc,$+3
        inc d
        inc hl
        ld a,h
        cp high (BUF+4000h)
        jr nz,.s
        ld (sum),de
        pop bc
        ret

; hexes: B bytes desde HL, en hexadecimal con un espacio delante
hexes:  ld a,(hl)
        push hl
        push bc
        push af
        ld e,' '
        call cout
        pop af
        push af
        rrca
        rrca
        rrca
        rrca
        call hex1
        pop af
        call hex1
        pop bc
        pop hl
        inc hl
        djnz hexes
        ret
hex1:   and 0Fh
        add a,90h
        daa
        adc a,40h
        daa
        ld e,a
cout:   ld c,2
        jp BDOS

puts:   ld c,9
        jp BDOS

ferr:   ld de,s_rd
        jr fail
bad:    ld de,s_bad
        jr fail
nomap:  ld a,(tpa+2)
        cp 0FFh
        jr z,.n
        out (PG2),a
.n:     ei
        ld de,s_map
fail:   call puts
        jp 0

; ---------------------------------------------------------------------------
s_ban:  db 'ZOSLOAD 0.1 - start ZOS from the SD card',13,10,'$'
s_ok:   db 'ZOS.SYS OK',13,10,'$'
s_tpa:  db 'TPA too small',13,10,'$'
s_ver:  db 'Run it under CP/M 2.2 (BOS 1)',13,10,'$'
s_nof:  db 'File not found',13,10,'$'
s_rd:   db 'Read error (file too short?)',13,10,'$'
s_bad:  db 'Not a valid ZOS.SYS',13,10,'$'
s_map:  db 'Cannot find free RAM pages',13,10,'$'
s_tpap: db 'TPA pages:$'
s_dest: db ', ZOS pages:$'
s_crlf: db 13,10,'$'
s_go:   db 'Starting ZOS...',13,10,'$'
s_def:  db 'ZOS     SYS'
s_mag:  db 'ZOSSYS'
mark:   db 'ZL',0,0,'O','B','O','L'
save:   ds 8
sum:    dw 0
tpa:    db 0FFh,0FFh,0FFh,0FFh
word:   db 2,0,1,3,0FFh
dest:   db 0,0,0
        ds 64
stack:
        end start
