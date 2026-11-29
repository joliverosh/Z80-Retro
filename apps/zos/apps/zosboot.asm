; ============================================================================
;  ZOSBOOT - arranque de ZOS desde la tabla de ZLoader (BOS 5)
;  Z80 CPU Rev 2.2 / ZEPHYRUS. OLIVEROS 2026.
;
;  La imagen va en la pista de sistema del disco 149 de la SD (sector
;  absoluto 149 * 8192 = 12A000h) y ZLoader la carga entera en 0000-C3FF:
;
;      0000-3FFF  nucleo de ZOS      )
;      4000-7FFF  shell              ) los 48 KB de ZOS.SYS
;      8000-BFFF  segunda pagina     )
;      C000-C2FB  este programa
;      C2FC-C2FE  los 3 primeros bytes del nucleo (ZLoader los cambia por JP C000)
;      C300-C37F  el registro de la firma de ZOS.SYS ("ZOSSYS" y la suma)
;
;  Entrada de la tabla:  WB 5 0012A000 0000 C400 C000 00 ZOS
;
;  Como cada parte ya quedo en su ventana, no hay que copiar nada: comprueba
;  la firma y la suma, averigua que pagina de RAM hay en cada ventana (pone
;  una marca y la busca pasando las paginas 20h-3Fh por la ventana 2) y
;  arranca ZOS como lo hace ZOSLOAD: DE = 'ZO', HL = 'OS', B = pagina del
;  nucleo, C = del shell, I = de la segunda pagina, y salta a 0000.
;  Si algo falla lo dice por la SIO A y vuelve a ZLoader. Se ensambla con zmac.
; ============================================================================

PG0     equ 60h
PG2     equ 62h
SIOA_D  equ 81h
SIOA_C  equ 83h
RAMLO   equ 20h
RAMHI   equ 3Fh
OFS     equ 3F80h
TRAIL   equ 0C300h
ORIG3   equ 0C2FCh           ; los 3 primeros bytes del nucleo (los pone mkboot)

        org 0C000h
start:  di
        ld sp,stack
        ld hl,ORIG3             ; ZLoader escribio JP C000 en 0000-0002 (asi arranca
        ld de,0                 ; una imagen sin sus servicios): el nucleo como era
        ld bc,3
        ldir
        ld hl,sio_a             ; ZLoader resetea la SIO al lanzar una imagen sin
        ld c,SIOA_C             ; sus servicios: sin esto no sale nada por la consola
        ld b,sio_n
        otir
        ld hl,s_ban
        call puts
        ; firma y suma
        ld hl,TRAIL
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
        push de
        ld hl,0
        ld de,0
.s:     ld a,(hl)
        add a,e
        ld e,a
        jr nc,$+3
        inc d
        inc hl
        ld a,h
        cp 0C0h
        jr nz,.s
        pop hl
        or a
        sbc hl,de
        jp nz,bad
        ld a,(0080h)            ; el nucleo dice "ZOS " en 0080
        cp 'Z'
        jp nz,bad
        ld a,(8003h)            ; la segunda pagina dice "ZOS2" en 0000
        cp '2'
        jp nz,bad
        ; paginas de las ventanas: la 2 primero (despues se repone con ella)
        ld hl,word
.w:     ld a,(hl)
        cp 0FFh
        jr z,.wf
        push hl
        ld c,a
        rrca
        rrca
        and 0C0h
        or high OFS
        ld h,a
        ld l,low OFS
        push bc
        call probe
        pop bc
        ld e,c
        ld d,0
        ld hl,pgs
        add hl,de
        ld (hl),a
        ld a,(pgs+2)
        cp 0FFh
        jp z,nomap
        out (PG2),a
        pop hl
        inc hl
        jr .w
.wf:    ; las tres de ZOS: RAM, distintas y que no sean 20h ni 21h (ZOS las usa)
        ld hl,pgs
        ld b,3
.ck:    ld a,(hl)
        cp RAMLO+2
        jp c,nomap
        cp RAMHI+1
        jp nc,nomap
        inc hl
        djnz .ck
        ld hl,s_pg              ; las paginas, para ver que paso si algo falla
        call puts
        ld hl,pgs
        ld b,4
.hx:    ld a,(hl)
        call hex
        inc hl
        djnz .hx
        ld hl,s_go
        call puts
        ld b,0                  ; que salga el texto
.dl:    ex (sp),hl
        ex (sp),hl
        djnz .dl
        ld a,(pgs+2)
        ld i,a
        ld a,(pgs)
        ld b,a
        ld a,(pgs+1)
        ld c,a
        ld de,'Z'*256+'O'
        ld hl,'O'*256+'S'
        jp 0                    ; la ventana 0 ya tiene el nucleo

; probe: HL = direccion en la ventana C. A = pagina de RAM que la tiene, o FF.
; Deja en la ventana 2 la pagina encontrada (la ultima probada si no).
probe:  push hl
        ld de,save
        ld bc,8
        ldir
        pop hl
        push hl
        ld a,r
        ld (mark+3),a
        ld a,c
        ld (mark+2),a
        ex de,hl
        ld hl,mark
        ld bc,8
        ldir
        pop hl
        ld a,h
        and 3Fh
        or 80h
        ld d,a
        ld e,l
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
.hit:   push bc
        ld a,c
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

; puts: texto terminado en 0 por la SIO A (por encuesta)
puts:   ld a,(hl)
        or a
        ret z
        ld c,a
.t:     in a,(SIOA_C)
        bit 2,a
        jr z,.t
        ld a,c
        out (SIOA_D),a
        inc hl
        jr puts

; hex: A en hexadecimal con un espacio delante
hex:    push hl
        push bc
        push af
        ld a,' '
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
        ret
hex1:   and 0Fh
        add a,90h
        daa
        adc a,40h
        daa
cout:   ld c,a
.t2:    in a,(SIOA_C)
        bit 2,a
        jr z,.t2
        ld a,c
        out (SIOA_D),a
        ret

bad:    ld hl,s_bad
        jr fail
nomap:  ld hl,s_map
fail:   call puts
        ld b,0
.d:     ex (sp),hl
        ex (sp),hl
        djnz .d
        xor a                   ; de vuelta a ZLoader (pagina 0 de la flash)
        out (PG0),a
        jp 0

sio_a:  db 18h, 04h,0C4h, 03h,0C1h, 05h,0EAh, 01h,00h   ; 115200, 8N1, sin interrupciones
sio_n   equ $-sio_a
s_ban:  db 13,10,'ZOSBOOT 0.1',13,10,0
s_pg:   db 'Pages:',0
s_go:   db 13,10,'Starting ZOS...',13,10,0
s_bad:  db 'ZOS image not valid: back to ZLoader',13,10,0
s_map:  db 'RAM pages not usable: back to ZLoader',13,10,0
s_mag:  db 'ZOSSYS'
mark:   db 'ZB',0,0,'O','B','O','L'
save:   ds 8
pgs:    db 0FFh,0FFh,0FFh,0FFh
word:   db 2,0,1,3,0FFh
        ds 48
stack:
        if $ > ORIG3
        error "ZOSBOOT no cabe antes del registro de la firma"
        endif
        end start
