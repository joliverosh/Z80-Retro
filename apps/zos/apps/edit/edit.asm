; edit.asm - EDIT para ZOS: editor de pantalla completa como el EDIT de MS-DOS 6
; Barra de menus (F10, Esc o Alt+letra), cuadros de dialogo, seleccion con
; Shift+flechas, portapapeles (Shift+Del, Ctrl+Ins, Shift+Ins), buscar y
; cambiar, pantalla azul (Options/Colors para quitar los colores).
; Terminal ANSI/VT100 de 80x24 en UTF-8: las letras de U+00A0 a U+00FF (tildes,
; enie) se ven como un caracter; el texto se guarda tal cual.
; En ZOS la pantalla sale por el servicio 46 de ZIOS (de a bloques) y mientras
; espera una tecla cede la CPU (BDOS DDh). En CP/M sale por la BDOS 6.
; OPIFEX - J.L. Oliveros, 2026. sjasmplus.

        OUTPUT "EDIT.COM"
        ORG 100h

BDOS    EQU 5
FCB0    EQU 5Ch
TAIL    EQU 80h
ROWS    EQU 24
COLS    EQU 80
TXTTOP  EQU 2                   ; primera fila del texto
TXTROWS EQU 21                  ; filas 2..22
STROW   EQU 23                  ; linea de estado
CLIPMAX EQU 8192
TABW    EQU 8

; teclas especiales (vuelven con carry)
K_UP    EQU 1
K_DN    EQU 2
K_LT    EQU 3
K_RT    EQU 4
K_HOME  EQU 5
K_END   EQU 6
K_PGUP  EQU 7
K_PGDN  EQU 8
K_INS   EQU 9
K_DEL   EQU 10
K_F1    EQU 11
K_F3    EQU 12
K_F10   EQU 13
K_ESC   EQU 14
K_ENTER EQU 15
K_BS    EQU 16
K_TAB   EQU 17
K_NONE  EQU 18
; modificadores (KMOD)
M_SHIFT EQU 1
M_ALT   EQU 2
M_CTRL  EQU 4

; atributos de las celdas
A_TEXT  EQU 0
A_SEL   EQU 1
A_BAR   EQU 2
A_HOT   EQU 3
A_MSEL  EQU 4
A_STAT  EQU 5
A_DLG   EQU 6
A_FLD   EQU 7
A_TITLE EQU 8
A_MHOT  EQU 9                   ; letra de atajo en el menu desplegado

start:  ld sp,(6)
        ld hl,(6)
        ld de,-256              ; pila
        add hl,de
        ld (BUFEND),hl
        ld hl,BUFBEG
        ld (GAPS),hl
        ld de,(BUFEND)
        ld (GAPE),de
        ; ZOS? firma en FFDC
        ld hl,(0FFDCh)
        ld de,'Z'+'O'*256
        or a
        sbc hl,de
        jr nz,.nz
        ld a,(0FFDEh)
        cp 'S'
        jr nz,.nz
        ld a,1
        ld (ISZOS),a
.nz:    ; nombre del archivo en la cola de la orden
        ld hl,TAIL
        ld a,(hl)
        or a
        jr z,.noarg
        ld b,a
        inc hl
.sk:    ld a,(hl)
        cp ' '
        jr nz,.nm
        inc hl
        djnz .sk
        jr .noarg
.nm:    ld de,FNAME
        ld c,0
.cp:    ld a,(hl)
        cp ' '
        jr z,.cpe
        ld (de),a
        inc de
        inc hl
        inc c
        ld a,c
        cp 40
        jr z,.cpe
        djnz .cp
.cpe:   xor a
        ld (de),a
        call scrinit
        call fileload
        jr .go
.noarg: call scrinit
.go:    call mainloop
        ; salir
        call scrdone
        jp 0

; ---------------------------------------------------------------- pantalla
scrinit:
        ld hl,s_init
        call ostr
        call invalidate
        ret
scrdone:
        ld hl,s_done
        call ostr
        jp oflush
s_init: db 1Bh,"[0m",1Bh,"[2J",1Bh,"[H",0
s_done: db 1Bh,"[0m",1Bh,"[2J",1Bh,"[H",1Bh,"[?25h",0

invalidate:                     ; el terminal no muestra lo que creemos
        ld hl,SCH
        ld de,SCH+1
        ld bc,ROWS*COLS*2-1
        ld (hl),0FFh
        ldir
        ld a,0FFh
        ld (LASTAT),a
        ld hl,s_cls
        jp ostr
s_cls:  db 1Bh,"[0m",1Bh,"[2J",0

; ---------------------------------------------------------------- bucle
mainloop:
.l:     call ensurevis
        ld hl,0
        ld (OVERLAY),hl
        call keyavail           ; con teclas pendientes (texto pegado) no se dibuja
        call z,render
        call getkey
        push af
        xor a
        ld (VERT),a
        ld hl,0
        ld (MSG),hl
        pop af
        call dispatch
        ld a,(QUIT)
        or a
        ret nz
        ld a,(VERT)
        or a
        jr nz,.l
        call curcol
        ld (WANTCOL),hl
        jr .l

; dispatch: A = tecla (carry si especial), KMOD
dispatch:
        jr c,.spec
        cp 20h
        jp nc,typech
        ; control
        cp 19h                  ; ^Y borra la linea
        jp z,delline
        cp 18h                  ; ^X corta
        jp z,cmd_cut
        cp 16h                  ; ^V pega
        jp z,cmd_paste
        cp 0Bh                  ; ^K copia
        jp z,cmd_copy
        cp 13h                  ; ^S guarda
        jp z,cmd_save
        cp 06h                  ; ^F busca
        jp z,cmd_find
        cp 0Ch                  ; ^L redibuja
        jp z,invalidate
        cp 11h                  ; ^Q sale
        jp z,cmd_exit
        ret
.spec:  cp K_NONE
        ret z
        ld b,a
        ld a,(KMOD)
        bit 1,a                 ; Alt+letra: menu (B = letra)
        jr z,.ns
        ld a,b
        cp 'A'
        ret c
        jp menu_alt
.ns:    ld a,b
        cp K_F10
        jp z,menu_bar
        cp K_ESC
        jr nz,.ne
        ld a,(SELON)
        or a
        jp z,menu_bar
        xor a
        ld (SELON),a
        ret
.ne:    cp K_F1
        jp z,cmd_help
        cp K_F3
        jp z,cmd_findnext
        cp K_ENTER
        jp z,k_enter
        cp K_BS
        jp z,k_bs
        cp K_TAB
        jp z,k_tab
        cp K_INS
        jr nz,.ni
        ld a,(KMOD)
        bit 0,a
        jp nz,cmd_paste         ; Shift+Ins
        bit 2,a
        jp nz,cmd_copy          ; Ctrl+Ins
        ld a,(INSMODE)
        xor 1
        ld (INSMODE),a
        ret
.ni:    cp K_DEL
        jr nz,.nd
        ld a,(KMOD)
        bit 0,a
        jp nz,cmd_cut           ; Shift+Del
        jp k_del
.nd:    ; movimientos: con Shift extienden la seleccion
        push bc
        ld a,(KMOD)
        bit 0,a
        jr z,.nosel
        ld a,(SELON)
        or a
        jr nz,.mv
        call curoff
        ld (SELANC),hl
        ld a,1
        ld (SELON),a
        jr .mv
.nosel: xor a
        ld (SELON),a
.mv:    pop bc
        ld a,b
        cp K_UP
        jp z,mv_up
        cp K_DN
        jp z,mv_dn
        cp K_LT
        jp z,mv_lt
        cp K_RT
        jp z,mv_rt
        cp K_HOME
        jp z,mv_home
        cp K_END
        jp z,mv_end
        cp K_PGUP
        jp z,mv_pgup
        cp K_PGDN
        jp z,mv_pgdn
        ret

; ---------------------------------------------------------------- texto (buffer con hueco)
; BUFBEG..GAPS: lo de antes del cursor; GAPE..BUFEND: lo de despues
curoff: push de                 ; HL = posicion del cursor (conserva DE)
        ld hl,(GAPS)
        ld de,BUFBEG
        or a
        sbc hl,de
        pop de
        ret
textlen:                        ; HL = largo del texto
        call curoff
        ex de,hl
        ld hl,(BUFEND)
        ld bc,(GAPE)
        or a
        sbc hl,bc
        add hl,de
        ret
off2ptr:                        ; HL = posicion -> HL = direccion
        push de
        push hl
        call curoff
        ex de,hl
        pop hl
        or a
        sbc hl,de
        jr nc,.aft
        add hl,de
        ld de,BUFBEG
        add hl,de
        pop de
        ret
.aft:   ld de,(GAPE)
        add hl,de
        pop de
        ret
charat: push hl                 ; A = caracter en la posicion HL
        call off2ptr
        ld a,(hl)
        pop hl
        ret

; moveto: lleva el cursor (el hueco) a la posicion HL, llevando CURLINE
moveto: push hl
        call curoff
        ex de,hl
        pop hl
        or a
        sbc hl,de
        ret z
        jr c,.left
        ld b,h                  ; a la derecha HL bytes
        ld c,l
        push bc
        ld hl,(GAPE)
        ld de,(GAPS)
        push de
        ldir
        ld (GAPS),de
        ld (GAPE),hl
        pop hl
        pop bc
        call countlf
        ld hl,(CURLINE)
        add hl,de
        ld (CURLINE),hl
        ret
.left:  ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ld b,h
        ld c,l
        push bc
        ld hl,(GAPS)
        dec hl
        ld de,(GAPE)
        dec de
        lddr
        inc hl
        inc de
        ld (GAPS),hl
        ld (GAPE),de
        ex de,hl
        pop bc
        call countlf
        ld hl,(CURLINE)
        or a
        sbc hl,de
        ld (CURLINE),hl
        ret

countlf:                        ; DE = cuantos LF en BC bytes desde HL
        ld de,0
        ld a,b
        or c
        ret z
        ld a,10
.l:     cpir
        ret nz
        inc de
        ld a,b
        or c
        ret z
        ld a,10
        jr .l

; lstart: HL = posicion (antes del cursor o en el) -> HL = comienzo de esa linea
lstart: ld de,BUFBEG
        add hl,de
.l:     push hl
        or a
        sbc hl,de
        pop hl
        jr z,.d
        dec hl
        ld a,(hl)
        cp 10
        jr nz,.l
        inc hl
.d:     or a
        sbc hl,de
        ret
lstartc:                        ; comienzo de la linea del cursor
        call curoff
        jr lstart

; lend: HL = posicion (en el cursor o despues) -> HL = posicion del LF o del fin
lend:   call off2ptr
        ld de,(BUFEND)
.l:     push hl
        or a
        sbc hl,de
        pop hl
        jr z,.d
        ld a,(hl)
        cp 10
        jr z,.d
        inc hl
        jr .l
.d:     ld de,(GAPE)
        or a
        sbc hl,de
        ex de,hl
        call curoff
        add hl,de
        ret
lendc:  call curoff
        jr lend

iscont: and 0C0h                ; Z si A era un byte de continuacion UTF-8
        cp 80h
        ret

; ncols: BC = caracteres (no bytes) de HL a DE (HL <= DE)
ncols:  ld bc,0
.l:     push hl
        or a
        sbc hl,de
        pop hl
        ret nc
        call charat
        call iscont
        jr z,.n
        inc bc
.n:     inc hl
        jr .l

; advcols: desde HL avanza BC caracteres sin pasar DE -> HL
advcols:
.l:     push hl
        or a
        sbc hl,de
        pop hl
        ret nc
        call charat
        call iscont
        jr z,.n
        ld a,b
        or c
        ret z
        dec bc
.n:     inc hl
        jr .l

curcol: call lstartc            ; HL = columna del cursor (en caracteres)
        push hl
        call curoff
        ex de,hl
        pop hl
        call ncols
        ld h,b
        ld l,c
        ret

; ---------------------------------------------------------------- movimientos
mv_lt:  ld a,(KMOD)
        bit 2,a
        jp nz,wordleft
        call curoff
        ld a,h
        or l
        ret z
.l:     dec hl
        ld a,h
        or l
        jr z,.d
        call charat
        call iscont
        jr z,.l
.d:     jp moveto

mv_rt:  ld a,(KMOD)
        bit 2,a
        jp nz,wordright
        call nextch
        ret nc
        jp moveto
nextch:                         ; HL = posicion del caracter siguiente; NC si no hay
        call textlen
        ex de,hl
        call curoff
        push hl
        or a
        sbc hl,de
        pop hl
        ret nc                  ; (NC: en el fin)
.l:     inc hl
        push hl
        or a
        sbc hl,de
        pop hl
        jr nc,.d
        call charat
        call iscont
        jr z,.l
.d:     scf
        ret

isword: cp '0'                  ; NC y NZ si A es letra o cifra
        jr c,.no
        cp '9'+1
        jr c,.si
        cp 'A'
        jr c,.no
        cp 'Z'+1
        jr c,.si
        cp '_'
        jr z,.si
        cp 'a'
        jr c,.no
        cp 'z'+1
        jr c,.si
        cp 80h
        jr nc,.si
.no:    scf
        ret
.si:    or a
        ret

wordright:
        call textlen
        ex de,hl
        call curoff
.a:     call .end               ; salta la palabra
        jr z,.x
        call charat
        call isword
        jr c,.b
        inc hl
        jr .a
.b:     call .end               ; y lo que no es palabra
        jr z,.x
        call charat
        call isword
        jr nc,.x
        inc hl
        jr .b
.x:     jp moveto
.end:   push hl
        or a
        sbc hl,de
        pop hl
        ret

wordleft:
        call curoff
.a:     ld a,h                  ; salta lo que no es palabra
        or l
        jr z,.x
        dec hl
        call charat
        call isword
        jr c,.a
.b:     ld a,h                  ; y la palabra
        or l
        jr z,.x
        dec hl
        call charat
        call isword
        jr nc,.b
        inc hl
.x:     jp moveto

mv_home:
        ld a,(KMOD)
        bit 2,a
        jr z,.l
        ld hl,0
        jp moveto
.l:     call lstartc
        jp moveto
mv_end: ld a,(KMOD)
        bit 2,a
        jr z,.l
        call textlen
        jp moveto
.l:     call lendc
        jp moveto

mv_up:  ld a,1
        ld (VERT),a
        ld hl,(CURLINE)
        ld a,h
        or l
        ret z
        call lstartc
        dec hl                  ; el LF de la linea anterior
        push hl
        call lstart             ; comienzo de la anterior
        pop de
        ld bc,(WANTCOL)
        call advcols
        jp moveto

mv_dn:  ld a,1
        ld (VERT),a
        call lendc
        push hl
        call textlen
        pop de
        or a
        sbc hl,de
        ret z                   ; ultima linea
        ex de,hl
        inc hl                  ; comienzo de la siguiente
        push hl
        call lend
        ex de,hl
        pop hl
        ld bc,(WANTCOL)
        call advcols
        jp moveto

mv_pgup:
        ld b,TXTROWS-1
.l:     push bc
        call mv_up
        pop bc
        djnz .l
        ret
mv_pgdn:
        ld b,TXTROWS-1
.l:     push bc
        call mv_dn
        pop bc
        djnz .l
        ret

; ensurevis: la ventana sigue al cursor
ensurevis:
        ld hl,(CURLINE)
        ld de,(TOPLINE)
        or a
        sbc hl,de
        jr nc,.nb
        ld hl,(CURLINE)         ; arriba de la ventana
        ld (TOPLINE),hl
        call lstartc
        ld (TOPOFF),hl
        jr .col
.nb:    ld de,TXTROWS
        or a
        sbc hl,de
        jr c,.col
        ld hl,(CURLINE)         ; abajo: la del cursor queda ultima
        ld de,-(TXTROWS-1)
        add hl,de
        ld (TOPLINE),hl
        call lstartc
        ld b,TXTROWS-1
.up:    push bc
        dec hl
        call lstart
        pop bc
        djnz .up
        ld (TOPOFF),hl
.col:   call curcol
        ld de,(LEFTCOL)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nc,.r
        ld (LEFTCOL),hl
        ret
.r:     ld de,(LEFTCOL)
        or a
        sbc hl,de
        ld de,COLS
        or a
        sbc hl,de
        ret c
        call curcol
        ld de,-(COLS-1)
        add hl,de
        ld (LEFTCOL),hl
        ret

; ---------------------------------------------------------------- cambios
inschar:                        ; mete A en el cursor; carry si no hay lugar
        ld hl,(GAPS)
        ld de,(GAPE)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nz,.ok
        ld hl,m_full
        ld (MSG),hl
        scf
        ret
.ok:    ld (hl),a
        inc hl
        ld (GAPS),hl
        cp 10
        jr nz,.m
        ld hl,(CURLINE)
        inc hl
        ld (CURLINE),hl
.m:     ld a,1
        ld (MODIF),a
        or a
        ret

typech: push af
        call delsel
        pop af
        push af
        ld a,(INSMODE)
        or a
        jr nz,.ins
        call curoff             ; sobrescribe: borra el caracter que no es fin de linea
        ex de,hl
        call textlen
        or a
        sbc hl,de
        jr z,.ins
        ld hl,(GAPE)
        ld a,(hl)
        cp 10
        jr z,.ins
        call delfwd
.ins:   pop af
        jp inschar

k_tab:  call delsel
        call curcol
        ld a,l
        and TABW-1
        ld b,a
        ld a,TABW
        sub b
        ld b,a
.l:     push bc
        ld a,' '
        call inschar
        pop bc
        ret c
        djnz .l
        ret

k_enter:                        ; parte la linea y repite la sangria
        call delsel
        call lstartc
        call off2ptr
        ld b,0
.c:     ld a,(hl)
        cp ' '
        jr nz,.e
        push hl
        ld hl,(GAPS)
        pop de
        push de
        or a
        sbc hl,de
        pop hl
        jr z,.e                 ; (no pasar del cursor)
        inc hl
        inc b
        jr .c
.e:     push bc
        ld a,10
        call inschar
        pop bc
        ret c
        ld a,b
        or a
        ret z
.s:     push bc
        ld a,' '
        call inschar
        pop bc
        ret c
        djnz .s
        ret

delfwd:                         ; borra el caracter siguiente (con sus continuaciones)
        call nextch
        ret nc
        ex de,hl
        call curoff
        ex de,hl
        or a
        sbc hl,de               ; cuantos bytes
        ex de,hl
        ld hl,(GAPE)
        add hl,de
        ld (GAPE),hl
        ld a,1
        ld (MODIF),a
        ret

k_del:  ld a,(SELON)
        or a
        jp nz,delsel
        jp delfwd

k_bs:   ld a,(SELON)
        or a
        jp nz,delsel
        call curoff
        ld a,h
        or l
        ret z
        ld hl,(GAPS)
.l:     dec hl
        ld a,(hl)
        ld (GAPS),hl
        cp 10
        jr nz,.n
        ld de,(CURLINE)
        dec de
        ld (CURLINE),de
.n:     call iscont
        jr nz,.d
        ld de,BUFBEG
        push hl
        or a
        sbc hl,de
        pop hl
        jr nz,.l
.d:     ld a,1
        ld (MODIF),a
        ret

delline:                        ; ^Y: borra la linea del cursor
        xor a
        ld (SELON),a
        call lstartc
        call moveto
        call lendc
        push hl
        call textlen
        pop de
        push de
        or a
        sbc hl,de
        pop hl
        jr z,.x
        inc hl                  ; con su LF
.x:     ex de,hl
        call curoff
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        ld hl,(GAPE)
        add hl,de
        ld (GAPE),hl
        ld a,1
        ld (MODIF),a
        ret

; selrange: HL = desde, DE = hasta; Z si no hay seleccion o esta vacia
selrange:
        ld a,(SELON)
        or a
        ret z
        call curoff
        ld de,(SELANC)
        push hl
        or a
        sbc hl,de
        pop hl
        ret z
        jr c,.ok                ; cursor < ancla: HL=cursor DE=ancla
        ex de,hl
.ok:    or 1
        ret

delsel: call selrange
        ret z
        push de
        call moveto
        pop de                  ; DE = hasta
        call curoff             ; HL = desde
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        ld hl,(GAPE)
        add hl,de
        ld (GAPE),hl
        xor a
        ld (SELON),a
        inc a
        ld (MODIF),a
        ret

cmd_copy:
        call selrange
        ret z
        ex de,hl                ; HL = hasta, DE = desde
        push hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        ld hl,CLIPMAX
        or a
        sbc hl,bc
        jr nc,.ok
        ld hl,m_clip
        ld (MSG),hl
        ret
.ok:    ld (CLIPLEN),bc
        ex de,hl
        ld de,CLIP
.l:     ld a,b
        or c
        ret z
        call charat
        ld (de),a
        inc de
        inc hl
        dec bc
        jr .l

cmd_cut:
        call selrange
        ret z
        call cmd_copy
        ld hl,(MSG)
        ld a,h
        or l
        ret nz
        jp delsel

cmd_paste:
        call delsel
        ld bc,(CLIPLEN)
        ld hl,(GAPE)
        ld de,(GAPS)
        or a
        sbc hl,de
        or a
        sbc hl,bc
        jr nc,.ok
        ld hl,m_full
        ld (MSG),hl
        ret
.ok:    ld hl,CLIP
.l:     ld a,b
        or c
        ret z
        ld a,(hl)
        push hl
        push bc
        call inschar
        pop bc
        pop hl
        inc hl
        dec bc
        jr .l

cmd_clear:
        jp delsel

; ---------------------------------------------------------------- buscar y cambiar
; findfrom: busca FINDS desde HL (sin distinguir mayusculas), dando la vuelta.
; Si lo encuentra: NC, HL = donde. Si no: carry
findfrom:
        ld a,(FINDS)
        or a
        scf
        ret z
        ld (FSTART),hl
        call textlen
        ld (FLEN),hl
        ld hl,(FSTART)
.l:     push hl
        call match
        pop hl
        ret nc
        inc hl
        ex de,hl
        ld hl,(FLEN)
        or a
        sbc hl,de
        ex de,hl
        jr nz,.nw
        ld hl,0                 ; vuelta al comienzo
.nw:    ld de,(FSTART)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nz,.l
        scf
        ret
match:                          ; NC si FINDS esta en HL
        ld de,FINDS
.l:     ld a,(de)
        or a
        ret z                   ; (NC)
        push de
        ex de,hl
        ld hl,(FLEN)
        or a
        sbc hl,de
        ex de,hl
        pop de
        scf
        ret z                   ; se acabo el texto
        call charat
        call upcase
        ld c,a
        ld a,(de)
        call upcase
        cp c
        scf
        ret nz
        inc hl
        inc de
        jr .l
upcase: cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret
strlen: ld bc,0                 ; BC = largo de la cadena en HL
.l:     ld a,(hl)
        or a
        ret z
        inc hl
        inc bc
        jr .l

; foundat: selecciona lo encontrado en HL
foundat:
        push hl
        ld (SELANC),hl
        ld hl,FINDS
        call strlen
        pop hl
        add hl,bc
        call moveto
        ld a,1
        ld (SELON),a
        ret

cmd_find:
        ld hl,t_find
        ld de,p_find
        ld bc,FINDS
        call dlg_input
        ret c
cmd_findnext:
        ld a,(FINDS)
        or a
        jr z,cmd_find
        call curoff
        call selrange
        jr z,.n
        ex de,hl                ; despues de lo seleccionado
.n:     call findfrom
        jr c,.no
        jp foundat
.no:    ld hl,m_nofind
        ld (MSG),hl
        ret

cmd_change:
        ld hl,t_change
        ld de,p_find
        ld bc,FINDS
        call dlg_input
        ret c
        ld hl,t_change
        ld de,p_chg
        ld bc,CHGS
        call dlg_input
        ret c
        ld hl,0
        ld (NCHG),hl
        xor a
        ld (CHGALL),a
        ld hl,0                 ; desde el comienzo, sin vuelta
        ld (CHGPOS),hl
.l:     ld hl,(CHGPOS)
        call findfrom
        jr c,.fin
        ex de,hl
        ld hl,(CHGPOS)
        ex de,hl
        push hl
        or a
        sbc hl,de
        pop hl
        jr c,.fin               ; dio la vuelta
        call foundat
        ld a,(CHGALL)
        or a
        jr nz,.do
        call ensurevis
        ld hl,m_chgq
        call dlg_confirm        ; Y, N, A o Esc
        cp 'A'
        jr nz,.na
        ld (CHGALL),a
        jr .do
.na:    cp 'Y'
        jr z,.do
        cp 'N'
        jr nz,.fin
        call curoff             ; salta este
        ld (CHGPOS),hl
        xor a
        ld (SELON),a
        jr .l
.do:    call delsel
        ld hl,CHGS
.i:     ld a,(hl)
        or a
        jr z,.id
        push hl
        call inschar
        pop hl
        jr c,.fin
        inc hl
        jr .i
.id:    ld hl,(NCHG)
        inc hl
        ld (NCHG),hl
        call curoff
        ld (CHGPOS),hl
        jr .l
.fin:   xor a
        ld (SELON),a
        ld hl,(NCHG)
        ld de,NUMBUF
        call utoa
        ld hl,m_nchg
        ld (MSG),hl
        ret

; ---------------------------------------------------------------- archivos
; parsefcb: nombre en HL ("d:NOMBRE.EXT") -> FCB en DE. Carry si no sirve
parsefcb:
        push de
        ld b,36
        xor a
.z:     ld (de),a
        inc de
        djnz .z
        pop de
        push de
        inc de
        ld b,11
        ld a,' '
.s:     ld (de),a
        inc de
        djnz .s
        pop de
        ld a,(hl)
        or a
        scf
        ret z
        inc hl
        ld a,(hl)
        dec hl
        cp ':'
        jr nz,.nod
        ld a,(hl)
        call upcase
        sub 'A'-1
        ld (de),a
        inc hl
        inc hl
.nod:   inc de
        ld b,8
.n:     ld a,(hl)
        or a
        jr z,.ok
        cp '.'
        jr z,.ext
        call fchar
        ret c
        ld (de),a
        inc de
        inc hl
        djnz .n
.n2:    ld a,(hl)               ; nombre largo: no
        or a
        jr z,.ok
        cp '.'
        scf
        ret nz
.ext:   inc hl
        ld a,b
        or a
        jr z,.e0
.sk:    inc de
        djnz .sk
.e0:    ld b,3
.e:     ld a,(hl)
        or a
        jr z,.ok
        call fchar
        ret c
        ld (de),a
        inc de
        inc hl
        djnz .e
        ld a,(hl)
        or a
        scf
        ret nz
.ok:    or a
        ret
fchar:  call upcase
        cp '*'
        jr z,.no
        cp '?'
        jr z,.no
        cp ' '+1
        ret nc
.no:    scf
        ret

bdos:   push hl
        push de
        push bc
        call BDOS
        pop bc
        pop de
        pop hl
        ret

; fileload: carga FNAME. Sin archivo es nuevo
fileload:
        ld hl,FNAME
        ld de,FCB
        call parsefcb
        jr nc,.ok
        ld hl,m_badnm
        ld (MSG),hl
        ret
.ok:    call newtext
        ld de,80h
        ld c,26
        call bdosx
        ld de,FCB
        ld c,15
        call bdosx
        inc a
        jr nz,.op
        ld hl,m_new
        ld (MSG),hl
        ret
.op:    ld hl,BUFBEG
        ld b,0                  ; columna (para los tabuladores)
.rec:   push hl
        push bc
        ld de,FCB
        ld c,20
        call bdosx
        pop bc
        pop hl
        or a
        jr nz,.eof
        ld de,80h
        ld c,128
.byte:  ld a,(de)
        inc de
        cp 1Ah
        jr z,.eof
        cp 13
        jr z,.nx
        cp 9
        jr z,.tab
        call .put
        jr c,.big
        cp 10
        jr nz,.col
        ld b,0
        jr .nx
.col:   call iscont
        jr z,.nx
        inc b
        jr .nx
.tab:   ld a,' '
        call .put
        jr c,.big
        inc b
        ld a,b
        and TABW-1
        jr nz,.tab
.nx:    dec c
        jr nz,.byte
        jr .rec
.big:   ld hl,m_big
        ld (MSG),hl
        call newtext
        ret
.put:   push de
        ld de,(BUFEND)
        push hl
        or a
        sbc hl,de
        pop hl
        pop de
        scf
        ret z
        ld (hl),a
        inc hl
        or a
        ret
.eof:   ld (GAPS),hl            ; todo antes del cursor, y el cursor al comienzo
        ld de,BUFBEG
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        call countlf
        ld (CURLINE),de
        ld hl,0
        call moveto
        xor a
        ld (MODIF),a
        ret

newtext:
        ld hl,BUFBEG
        ld (GAPS),hl
        ld hl,(BUFEND)
        ld (GAPE),hl
        ld hl,0
        ld (CURLINE),hl
        ld (TOPLINE),hl
        ld (TOPOFF),hl
        ld (LEFTCOL),hl
        ld (WANTCOL),hl
        xor a
        ld (SELON),a
        ld (MODIF),a
        ret

; filesave: guarda en NOMBRE.$$$ y le cambia el nombre. Carry si fallo
filesave:
        ld hl,FNAME
        ld de,FCB
        call parsefcb
        jr nc,.ok
        ld hl,m_badnm
        ld (MSG),hl
        ret
.ok:    ld hl,FCB
        ld de,FCBT
        ld bc,36
        ldir
        ld hl,s_tmp
        ld de,FCBT+9
        ld bc,3
        ldir
        ld de,80h
        ld c,26
        call bdosx
        ld de,FCBT
        ld c,19
        call bdosx
        ld de,FCBT
        ld c,22
        call bdosx
        inc a
        jr z,.err
        ld hl,0                 ; recorre el texto
        ld (SPOS),hl
        ld ix,80h
.l:     call textlen
        ld de,(SPOS)
        or a
        sbc hl,de
        jr z,.end
        ex de,hl
        call charat
        inc hl
        ld (SPOS),hl
        cp 10
        jr nz,.p
        ld a,13
        call .put
        jr c,.err
        ld a,10
.p:     call .put
        jr c,.err
        jr .l
.end:   ld a,ixl                ; completa el registro con ^Z
        cp 80h
        jr z,.cl
        ld a,1Ah
        call .put
        jr c,.err
        jr .end
.cl:    ld de,FCBT
        ld c,16
        call bdosx
        inc a
        jr z,.err
        ld de,FCB
        ld c,19
        call bdosx
        ld hl,FCB               ; FCBT -> FCB (nombre nuevo en +16)
        ld de,FCBT+16
        ld bc,16
        ldir
        ld de,FCBT
        ld c,23
        call bdosx
        xor a
        ld (MODIF),a
        ld hl,m_saved
        ld (MSG),hl
        or a
        ret
.err:   ld hl,m_wrerr
        ld (MSG),hl
        scf
        ret
.put:   ld (ix),a               ; NC si bien
        inc ix
        ld a,ixl
        or a
        ret nz                  ; (NC)
        ld de,FCBT              ; registro lleno (IX = 100h)
        ld c,21
        call bdosx
        ld ix,80h
        or a
        ret z
        scf
        ret
s_tmp:  db "$$$"

; ---------------------------------------------------------------- ordenes de los menus
cmd_new:
        call asksave
        ret c
        call newtext
        xor a
        ld (FNAME),a
        ret
cmd_open:
        call asksave
        ret c
        ld hl,DLGBUF
        ld (hl),0
        ld hl,t_open
        ld de,p_fname
        ld bc,DLGBUF
        call dlg_input
        ret c
        ld hl,DLGBUF
        ld de,FCB
        call parsefcb
        jr nc,.ok
        ld hl,m_badnm
        ld (MSG),hl
        ret
.ok:    ld hl,DLGBUF
        ld de,FNAME
        ld bc,41
        ldir
        jp fileload
cmd_save:
        ld a,(FNAME)
        or a
        jr z,cmd_saveas
        jp filesave
cmd_saveas:
        ld hl,FNAME
        ld de,DLGBUF
        ld bc,41
        ldir
        ld hl,t_saveas
        ld de,p_fname
        ld bc,DLGBUF
        call dlg_input
        ret c
        ld hl,DLGBUF            ; nombre malo: se queda el anterior
        ld de,FCB
        call parsefcb
        jr nc,.ok
        ld hl,m_badnm
        ld (MSG),hl
        ret
.ok:    ld hl,DLGBUF
        ld de,FNAME
        ld bc,41
        ldir
        jp filesave
cmd_exit:
        call asksave
        ret c
        ld a,1
        ld (QUIT),a
        ret
; asksave: si hay cambios pregunta. Carry si se cancela
asksave:
        ld a,(MODIF)
        or a
        ret z
        ld hl,m_askq
        call dlg_confirm
        cp 'N'
        ret z
        cp 'Y'
        scf
        ret nz
        call cmd_save
        ld a,(MODIF)            ; si no se guardo, no sigue
        or a
        ret z
        scf
        ret
cmd_colors:
        ld a,(NOCOL)
        xor 1
        ld (NOCOL),a
        jp invalidate
cmd_ins:
        ld a,(INSMODE)
        xor 1
        ld (INSMODE),a
        ret
cmd_about:
        ld hl,m_about
        jp dlg_confirm

; ---------------------------------------------------------------- dibujo
; El cuadro se arma en FCH/FAT y solo salen las filas que cambiaron
render: call build
        ld hl,(OVERLAY)
        ld a,h
        or l
        call nz,callhl
        jp flush
callhl: jp (hl)

; rc2idx: B = fila, C = columna -> HL = indice en el cuadro
rc2idx: push de
        ld l,b
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; *16
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl               ; *64
        add hl,de               ; *80
        ld e,c
        ld d,0
        add hl,de
        pop de
        ret
; fput: A = caracter, E = atributo en B,C; avanza C
fput:   push hl
        push de
        push af
        call rc2idx
        ld de,FCH
        add hl,de
        pop af
        ld (hl),a
        ld de,FAT-FCH
        add hl,de
        pop de
        ld (hl),e
        pop hl
        inc c
        ret
; fstr: la cadena en HL (0 al final) con atributo E en B,C
fstr:   ld a,(hl)
        or a
        ret z
        call fput
        inc hl
        jr fstr
; ffill: D veces A con atributo E en B,C
ffill:  push af
        call fput
        pop af
        dec d
        jr nz,ffill
        ret

build:  ; barra de menus
        ld bc,0
        ld d,COLS
        ld a,' '
        ld e,A_BAR
        call ffill
        ld hl,menus
        ld b,0
        ld c,2
        ld a,0
.mb:    push af
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ex de,hl                ; HL = el menu
        ld e,(hl)               ; su titulo
        inc hl
        ld d,(hl)
        ex de,hl
        pop de
        pop af
        push af
        push de
        push hl
        ld e,a                  ; columna de este titulo (para el desplegable)
        ld d,0
        ld hl,MCOLS
        add hl,de
        ld (hl),c
        ld hl,MBARON
        cp (hl)
        pop hl
        ld e,A_BAR
        ld d,A_HOT
        jr nz,.nh
        ld e,A_MSEL
        ld d,A_MSEL
.nh:    ld a,' '
        call fput
        ld a,(hl)               ; primera letra resaltada
        push de
        ld e,d
        call fput
        pop de
        inc hl
        call fstr
        ld a,' '
        call fput
        inc c
        pop hl
        pop af
        inc a
        cp NMENUS
        jr nz,.mb
        ; titulo
        ld bc,1*256+0
        ld d,COLS
        ld a,' '
        ld e,A_TITLE
        call ffill
        ld hl,FNAME
        ld a,(hl)
        or a
        jr nz,.tn
        ld hl,s_untitled
.tn:    push hl
        call strlen
        pop hl
        ld a,COLS
        sub c
        rra
        and 7Fh
        ld c,a
        ld b,1
        ld e,A_TITLE
        call fstr
        ld a,(MODIF)
        or a
        jr z,.tx
        ld a,'*'
        call fput
.tx:    ; texto
        call selrange
        jr nz,.ss
        ld hl,0FFFFh
        ld d,h
        ld e,l
.ss:    ld (SELA),hl
        ld (SELB),de
        ld hl,(TOPOFF)
        ld (RO),hl
        call off2ptr
        ld (RP),hl
        ld b,TXTTOP
.row:   ld c,0
        ld hl,(LEFTCOL)
        ld (SKIP),hl
.ch:    call rget               ; A = byte, carry al fin del texto
        jr c,.fillr
        cp 10
        jr z,.eol
        call cellof             ; A = celda, D = atributo
        jr c,.ch                ; (continuacion)
        push af
        ld hl,(SKIP)
        ld a,h
        or l
        jr z,.vis
        dec hl
        ld (SKIP),hl
        pop af
        jr .ch
.vis:   pop af
        ld e,d
        ld d,a
        ld a,c
        cp COLS
        jr nc,.ch               ; fuera por la derecha
        ld a,d
        call fput
        jr .ch
.eol:   ; resto de la fila; si el LF esta seleccionado se marca un espacio
        ld a,c
        cp COLS
        jr nc,.nr
        ld hl,(SKIP)
        ld a,h
        or l
        jr nz,.eol2
        call selat
        ld e,a
        ld a,' '
        call fput
.eol2:  ld a,c
        cp COLS
        jr nc,.nr
        ld d,a
        ld a,COLS
        sub d
        ld d,a
        ld a,' '
        ld e,A_TEXT
        call ffill
.nr:    inc b
        ld a,b
        cp TXTTOP+TXTROWS
        jr nz,.row
        jr .stat
.fillr: ld a,c                  ; fin del texto: filas vacias
        cp COLS
        jr nc,.f2
        ld d,a
        ld a,COLS
        sub d
        ld d,a
        ld a,' '
        ld e,A_TEXT
        call ffill
.f2:    inc b
        ld c,0
        ld a,b
        cp TXTTOP+TXTROWS
        jr nz,.fillr
.stat:  ; linea de estado
        ld bc,STROW*256
        ld d,COLS
        ld a,' '
        ld e,A_STAT
        call ffill
        ld bc,STROW*256+1
        ld hl,(MSG)
        ld a,h
        or l
        jr nz,.sm
        ld hl,s_stat
.sm:    call fstr
        ld c,56
        ld hl,s_ovr
        ld a,(INSMODE)
        or a
        jr z,.so
        ld hl,s_ins
.so:    call fstr
        ld c,61
        ld hl,s_line
        call fstr
        push bc
        ld hl,(CURLINE)
        inc hl
        ld de,NUMBUF
        call utoa
        pop bc
        ld hl,NUMBUF
        ld e,A_STAT
        call fstr
        ld c,72
        ld hl,s_col
        call fstr
        push bc
        call curcol
        inc hl
        ld de,NUMBUF
        call utoa
        pop bc
        ld hl,NUMBUF
        ld e,A_STAT
        call fstr
        ; cursor
        ld hl,(CURLINE)
        ld de,(TOPLINE)
        or a
        sbc hl,de
        ld a,l
        add a,TXTTOP
        ld (CROW),a
        call curcol
        ld de,(LEFTCOL)
        or a
        sbc hl,de
        ld a,l
        ld (CCOL),a
        ld a,1
        ld (CVIS),a
        ret

; rget: A = byte en RO (el siguiente), avanza. Carry al fin. Deja en ROLD la posicion
rget:   push hl
        push de
        ld hl,(RO)
        ld (ROLD),hl
        ld hl,(RP)
        ld de,(GAPS)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nz,.a
        ld hl,(GAPE)
.a:     ld de,(BUFEND)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nz,.b
        pop de
        pop hl
        scf
        ret
.b:     ld a,(hl)
        inc hl
        ld (RP),hl
        ld hl,(RO)
        inc hl
        ld (RO),hl
        pop de
        pop hl
        or a
        ret
rpeek:  push hl                 ; A = el byte siguiente sin avanzar; carry al fin
        push de
        ld hl,(RP)
        ld de,(GAPS)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nz,.a
        ld hl,(GAPE)
.a:     ld de,(BUFEND)
        push hl
        or a
        sbc hl,de
        pop hl
        scf
        jr z,.x
        ld a,(hl)
        or a
.x:     pop de
        pop hl
        ret

; cellof: A = byte (primero de un caracter) -> A = celda, D = atributo.
; Carry si era una continuacion suelta que no ocupa celda (se saltea)
cellof: push af
        call selat
        ld d,a
        pop af
        cp 80h
        jr nc,.hi
        cp 20h
        ret nc
        ld a,'?'                ; control
        or a
        ret
.hi:    ld e,a
        and 0C0h
        cp 80h
        jr nz,.lead
        ld a,'?'                ; continuacion suelta
        or a
        ret
.lead:  ld a,e
        cp 0C2h
        jr z,.l2
        cp 0C3h
        jr z,.l2
        ; otro caracter UTF-8: '?' y se saltan sus continuaciones
.sk:    call rpeek
        jr c,.q
        and 0C0h
        cp 80h
        jr nz,.q
        call rget
        jr .sk
.q:     ld a,'?'
        or a
        ret
.l2:    call rpeek
        jr c,.q
        ld h,a
        and 0C0h
        cp 80h
        jr nz,.q
        call rget               ; la continuacion (DE se conserva)
        ld h,a
        ld a,e
        cp 0C2h
        ld a,h
        ret z                   ; C2 xx -> xx (NC)
        add a,40h               ; C3 xx -> xx+40h
        ret

; selat: A = atributo del byte en ROLD (seleccionado o no). No toca otros registros
selat:  push hl
        push de
        ld hl,(ROLD)
        ld de,(SELA)
        or a
        sbc hl,de
        jr c,.n
        ld hl,(ROLD)
        ld de,(SELB)
        or a
        sbc hl,de
        jr nc,.n
        ld a,A_SEL
        jr .x
.n:     ld a,A_TEXT
.x:     pop de
        pop hl
        ret

; flush: saca las filas que cambiaron y pone el cursor
flush:  ld hl,s_hide
        call ostr
        xor a
        ld (FROW),a
.r:     ld a,(FROW)
        ld b,a
        ld c,0
        call rc2idx
        ld (FIDX),hl
        ld de,FCH
        add hl,de
        ex de,hl
        ld hl,(FIDX)
        ld bc,SCH
        add hl,bc
        ld b,COLS
        call .cmp
        jr nz,.out
        ld hl,(FIDX)
        ld de,FAT
        add hl,de
        ex de,hl
        ld hl,(FIDX)
        ld bc,SAT
        add hl,bc
        ld b,COLS
        call .cmp
        jr z,.next
.out:   ld a,1Bh
        call oput
        ld a,'['
        call oput
        ld a,(FROW)
        inc a
        call onum
        ld hl,s_col1
        call ostr
        ld hl,(FIDX)
        ld b,COLS
.cell:  push bc
        push hl
        ld de,FAT
        add hl,de
        ld a,(hl)
        ld hl,LASTAT
        cp (hl)
        call nz,sgr
        pop hl
        push hl
        ld de,FCH
        add hl,de
        ld a,(hl)
        call outcell
        pop hl
        inc hl
        pop bc
        djnz .cell
        ld hl,(FIDX)            ; la fila pasa a lo que se ve
        ld de,FCH
        add hl,de
        push hl
        ld hl,(FIDX)
        ld de,SCH
        add hl,de
        ex de,hl
        pop hl
        ld bc,COLS
        ldir
        ld hl,(FIDX)
        ld de,FAT
        add hl,de
        push hl
        ld hl,(FIDX)
        ld de,SAT
        add hl,de
        ex de,hl
        pop hl
        ld bc,COLS
        ldir
.next:  ld a,(FROW)
        inc a
        ld (FROW),a
        cp ROWS
        jp nz,.r
        ld a,(CVIS)
        or a
        jr z,.nc
        ld a,1Bh
        call oput
        ld a,'['
        call oput
        ld a,(CROW)
        inc a
        call onum
        ld a,';'
        call oput
        ld a,(CCOL)
        inc a
        call onum
        ld a,'H'
        call oput
        ld hl,s_show
        call ostr
.nc:    jp oflush
.cmp:   ld a,(de)               ; Z si B bytes iguales
        cp (hl)
        ret nz
        inc de
        inc hl
        djnz .cmp
        ret

sgr:    cp 10                   ; ESC [ ... m para el atributo A
        jr c,.ok
        xor a
.ok:    ld (LASTAT),a
        ld l,a
        ld h,0
        add hl,hl
        ld de,sgrcol
        ld a,(NOCOL)
        or a
        jr z,.c
        ld de,sgrmono
.c:     add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,1Bh
        call oput
        ld a,'['
        call oput
        ex de,hl
        call ostr
        ld a,'m'
        jp oput

outcell:                        ; la celda A (>= 80h: Latin-1 -> UTF-8)
        cp 80h
        jp c,oput
        cp 0C0h
        jr nc,.c3
        push af
        ld a,0C2h
        call oput
        pop af
        jp oput
.c3:    push af
        ld a,0C3h
        call oput
        pop af
        sub 40h
        jp oput

; ---------------------------------------------------------------- salida
oput:   push hl
        push de
        push af
        ld a,(OBN)
        ld e,a
        ld d,0
        ld hl,OBUF
        add hl,de
        pop af
        ld (hl),a
        ld a,e
        inc a
        ld (OBN),a
        cp 240
        call nc,oflush
        pop de
        pop hl
        ret
ostr:   ld a,(hl)
        or a
        ret z
        call oput
        inc hl
        jr ostr
onum:   ld c,'0'-1              ; A (0..99) en decimal
.d:     inc c
        sub 10
        jr nc,.d
        add a,'0'+10
        ld b,a
        ld a,c
        cp '0'
        call nz,oput
        ld a,b
        jp oput
oflush: push af
        push bc
        push de
        push hl
        ld a,(OBN)
        or a
        jr z,.x
        ld e,a
        ld d,0
        ld a,(ISZOS)
        or a
        jr z,.bd
        ld hl,OBUF              ; servicio 46 de ZIOS: un bloque a la consola
        ld c,46
        ld b,0
        push ix
        push iy
        rst 30h
        pop iy
        pop ix
        jr .z
.bd:    ld hl,OBUF
        ld b,e
.l:     ld e,(hl)
        push hl
        push bc
        ld c,6
        call BDOS
        pop bc
        pop hl
        inc hl
        djnz .l
.z:     xor a
        ld (OBN),a
.x:     pop hl
        pop de
        pop bc
        pop af
        ret

; utoa: HL en decimal en DE (con 0 al final)
utoa:   ld (UTP),de
        ld b,0
        ld de,10000
        call .dg
        ld de,1000
        call .dg
        ld de,100
        call .dg
        ld de,10
        call .dg
        ld a,l
        add a,'0'
        call .st
        xor a
        ld de,(UTP)
        ld (de),a
        ret
.dg:    ld a,'0'-1
.s:     inc a
        or a
        sbc hl,de
        jr nc,.s
        add hl,de
        cp '0'
        jr nz,.p
        bit 0,b
        ret z
.p:     ld b,1
.st:    push de
        ld de,(UTP)
        ld (de),a
        inc de
        ld (UTP),de
        pop de
        ret

; ---------------------------------------------------------------- teclado
bdosx:  push bc
        push de
        push hl
        push ix
        push iy
        call BDOS
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        ret
rawin:  ld c,6                  ; espera una tecla cediendo la CPU
        ld e,0FFh
        call bdosx
        or a
        ret nz
        ld c,0DDh
        call bdosx
        jr rawin
rawto:  ld b,150                ; una tecla si llega enseguida; carry si no
.l:     push bc
        ld c,6
        ld e,0FFh
        call bdosx
        pop bc
        or a
        ret nz
        push bc
        ld c,0DDh
        call bdosx
        pop bc
        djnz .l
        scf
        ret
keyavail:                       ; NZ si hay una tecla esperando
        ld a,(ISZOS)            ; en CP/M 2.2 la BDOS 11 se guarda la tecla
        or a                    ; y la BDOS 6 no la ve: se va al CONST del BIOS
        jr nz,.z
        push bc
        push de
        push hl
        push ix
        push iy
        ld hl,(1)
        ld de,3
        add hl,de
        call callhl
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        or a
        ret
.z:     ld c,11
        call bdosx
        or a
        ret

; getkey: A = tecla; carry si es especial (K_...), con KMOD
getkey: xor a
        ld (KMOD),a
        call rawin
        cp 1Bh
        jr z,.esc
        cp 0Dh
        jr z,.ent
        cp 7Fh
        jr z,.bs
        cp 08h
        jr z,.bs
        cp 09h
        jr z,.tab
        cp 0Ah
        jr z,getkey
        or a
        ret
.ent:   ld a,K_ENTER
        scf
        ret
.bs:    ld a,K_BS
        scf
        ret
.tab:   ld a,K_TAB
        scf
        ret
.lone:  ld a,K_ESC
        scf
        ret
.esc:   call rawto
        jr c,.lone
        cp '['
        jr z,.csi
        cp 'O'
        jr z,.ss3
        cp 1Bh
        jr z,.lone
        call upcase             ; Alt+tecla
        ld b,a
        ld a,M_ALT
        ld (KMOD),a
        ld a,b
        scf
        ret
.ss3:   call rawto
        jr c,.lone
        jr .fin
.csi:   ld hl,0
        ld (P1),hl
        ld hl,P1
.cl:    call rawto
        jr c,.lone
        cp '0'
        jr c,.nd
        cp '9'+1
        jr nc,.nd
        sub '0'
        ld b,a
        ld a,(hl)
        add a,a
        ld c,a
        add a,a
        add a,a
        add a,c
        add a,b
        ld (hl),a
        jr .cl
.nd:    cp ';'
        jr nz,.f0
        ld hl,P2
        jr .cl
.f0:    ld b,a
        ld a,(P2)
        or a
        jr z,.nm
        dec a
        ld (KMOD),a
.nm:    ld a,b
        cp '~'
        jr z,.til
.fin:   ld hl,kfin
.ft:    ld b,a
        ld a,(hl)
        or a
        jr z,.none
        cp b
        inc hl
        ld a,(hl)
        inc hl
        jr z,.got
        ld a,b
        jr .ft
.got:   scf
        ret
.none:  ld a,K_NONE
        scf
        ret
.til:   ld a,(P1)
        ld hl,ktil
        jr .ft
kfin:   db 'A',K_UP,'B',K_DN,'C',K_RT,'D',K_LT,'H',K_HOME,'F',K_END
        db 'P',K_F1,'R',K_F3,'Z',K_TAB,0
ktil:   db 1,K_HOME,7,K_HOME,2,K_INS,3,K_DEL,4,K_END,8,K_END,5,K_PGUP,6,K_PGDN
        db 11,K_F1,13,K_F3,21,K_F10,0

; ---------------------------------------------------------------- menus
MW      EQU 30                  ; ancho de los desplegables
menu_bar:
        xor a
        ld (MBARON),a
        ld (MOPEN),a
        jr menu_loop
menu_alt:                       ; B = letra (Alt+letra)
        ld a,b
        call menufind
        ret c
        ld (MBARON),a
        ld a,1
        ld (MOPEN),a
        call firstitem
menu_loop:
.l:     ld hl,ov_menu
        ld (OVERLAY),hl
        call render
        call getkey
        jp nc,.chr
        ld b,a
        ld a,(KMOD)
        bit 1,a
        jr z,.ns
        ld a,b
        call menufind
        jr c,.l
        ld (MBARON),a
        ld a,1
        ld (MOPEN),a
        call firstitem
        jr .l
.ns:    ld a,b
        cp K_ESC
        jr nz,.ne
        ld a,(MOPEN)
        or a
        jp z,menu_close
        xor a
        ld (MOPEN),a
        jr .l
.ne:    cp K_F10
        jp z,menu_close
        cp K_LT
        jr nz,.nl
        ld a,(MBARON)
        or a
        jr nz,.l1
        ld a,NMENUS
.l1:    dec a
        ld (MBARON),a
        call firstitem
        jr .l
.nl:    cp K_RT
        jr nz,.nr
        ld a,(MBARON)
        inc a
        cp NMENUS
        jr c,.r1
        xor a
.r1:    ld (MBARON),a
        call firstitem
        jr .l
.nr:    cp K_DN
        jr nz,.nd
        ld a,(MOPEN)
        or a
        jr nz,.dn
        inc a
        ld (MOPEN),a
        call firstitem
        jr .l
.dn:    call nextitem
        jp .l
.nd:    cp K_UP
        jr nz,.nu
        ld a,(MOPEN)
        or a
        call nz,previtem
        jp .l
.nu:    cp K_ENTER
        jp nz,.l
        ld a,(MOPEN)
        or a
        jr nz,.exec
        inc a
        ld (MOPEN),a
        call firstitem
        jp .l
.chr:   call upcase
        ld b,a
        ld a,(MOPEN)
        or a
        jr nz,.it
        ld a,b
        call menufind
        jp c,.l
        ld (MBARON),a
        ld a,1
        ld (MOPEN),a
        call firstitem
        jp .l
.it:    ld a,b
        call itemfind
        jp c,.l
        ld (MITEM),a
.exec:  call itemptr
        inc hl
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        push de
        call menu_close
        pop hl
        jp (hl)
menu_close:
        ld a,0FFh
        ld (MBARON),a
        xor a
        ld (MOPEN),a
        ld hl,0
        ld (OVERLAY),hl
        ret

menuptr:                        ; A = indice -> HL = el menu
        ld l,a
        ld h,0
        add hl,hl
        ld de,menus
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ret
curmenu:
        ld a,(MBARON)
        jr menuptr
nitems: call curmenu
        inc hl
        inc hl
        ld a,(hl)
        ret
itemptr:                        ; HL = el item MITEM del menu abierto
        call curmenu
        inc hl
        inc hl
        inc hl
        ld a,(MITEM)
        or a
        ret z
        ld b,a
        ld de,5
.l:     add hl,de
        djnz .l
        ret
issep:  push bc                 ; Z si el item MITEM es una raya
        call itemptr
        ld a,(hl)
        inc hl
        or (hl)
        pop bc
        ret
firstitem:
        xor a
        ld (MITEM),a
        ret
nextitem:
        call nitems
        ld b,a
.l:     ld a,(MITEM)
        inc a
        cp b
        jr c,.s
        xor a
.s:     ld (MITEM),a
        call issep
        jr z,.l
        ret
previtem:
        call nitems
        ld b,a
.l:     ld a,(MITEM)
        or a
        jr nz,.d
        ld a,b
.d:     dec a
        ld (MITEM),a
        call issep
        jr z,.l
        ret
menufind:                       ; A = letra -> A = menu; carry si no hay
        ld c,a
        ld b,0
.l:     ld a,b
        push bc
        call menuptr
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(de)
        pop bc
        cp c
        ld a,b
        ret z
        inc b
        ld a,b
        cp NMENUS
        jr c,.l
        scf
        ret
itemfind:                       ; A = letra -> A = item; carry si no hay
        ld c,a
        call nitems
        ld b,a
        push bc
        call curmenu
        pop bc
        inc hl
        inc hl
        inc hl
        ld e,0
.l:     push hl
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        cp c
        ld a,e
        ret z
        push de
        ld de,5
        add hl,de
        pop de
        inc e
        djnz .l
        scf
        ret

ov_menu:
        xor a
        ld (CVIS),a
        ld a,(MOPEN)
        or a
        ret z
        ld a,(MBARON)
        ld e,a
        ld d,0
        ld hl,MCOLS
        add hl,de
        ld a,(hl)
        cp COLS-MW+1
        jr c,.c
        ld a,COLS-MW
.c:     ld (MX),a
        call nitems
        ld (MN),a
        ld b,1
        ld a,(MX)
        ld c,a
        call hline
        xor a
        ld (MI),a
.i:     ld a,(MI)
        ld hl,MN
        cp (hl)
        jr z,.bot
        add a,2
        ld b,a
        ld a,(MX)
        ld c,a
        ld e,A_DLG
        ld a,'|'
        call fput
        ld a,(MI)
        ld hl,MITEM
        cp (hl)
        ld e,A_DLG
        jr nz,.ns
        ld e,A_MSEL
.ns:    push bc
        ld d,MW-2
        ld a,' '
        call ffill
        pop bc
        ld a,(MITEM)            ; item MI
        push af
        ld a,(MI)
        ld (MITEM),a
        push bc
        push de
        call itemptr
        pop de
        pop bc
        pop af
        ld (MITEM),a
        ld a,(hl)
        inc hl
        or (hl)
        jr nz,.lab
        dec c                   ; raya
        ld e,A_DLG
        ld a,'+'
        call fput
        ld d,MW-2
        ld a,'-'
        call ffill
        ld a,'+'
        call fput
        jr .nx
.lab:   ld d,(hl)
        dec hl
        ld a,(hl)
        inc hl
        inc hl
        push af
        ld a,(hl)               ; la letra de atajo
        ld (MHK),a
        pop af
        ld l,a
        ld h,d
        inc c
        call drawlab
        ld a,(MX)
        add a,MW-1
        ld c,a
        ld e,A_DLG
        ld a,'|'
        call fput
.nx:    ld hl,MI
        inc (hl)
        jp .i
.bot:   add a,2
        ld b,a
        ld a,(MX)
        ld c,a
        jp hline

hline:  ld e,A_DLG              ; +----+ de MW en B,C
        ld a,'+'
        call fput
        ld d,MW-2
        ld a,'-'
        call ffill
        ld a,'+'
        jp fput

; drawlab: el rotulo en HL desde B,C con atributo E; la letra MHK resaltada;
; lo que sigue a un TAB va alineado a la derecha del desplegable
drawlab:
.l:     ld a,(hl)
        or a
        ret z
        cp 9
        jr z,.tab
        push de
        ld d,a
        call upcase
        push hl
        ld hl,MHK
        cp (hl)
        pop hl
        jr nz,.n
        xor a
        ld (MHK),a
        ld a,e
        cp A_DLG
        jr nz,.n
        ld e,A_MHOT
.n:     ld a,d
        call fput
        pop de
        inc hl
        jr .l
.tab:   inc hl
        push hl
        push bc
        call strlen
        ld a,c
        pop bc
        pop hl
        ld d,a
        ld a,(MX)
        add a,MW-2
        sub d
        ld c,a
        jp fstr

; ---------------------------------------------------------------- dialogos
; dlg_input: HL = titulo, DE = rotulo, BC = texto (hasta 40). Carry si Esc
dlg_input:
        ld (DTITLE),hl
        ld (DPROMPT),de
        ld (DBUF),bc
        ld a,1                  ; lo que ya trae se reemplaza al escribir
        ld (DFRESH),a
.l:     ld hl,ov_input
        ld (OVERLAY),hl
        call render
        call getkey
        ld hl,DFRESH
        ld b,(hl)
        ld (hl),0
        jr nc,.chr
        cp K_ENTER
        jr z,.ok
        cp K_ESC
        jr z,.can
        cp K_BS
        jr nz,.l
        ld hl,(DBUF)
        call strlen
        ld a,b
        or c
        jr z,.l
        dec hl
        ld (hl),0
        jr .l
.chr:   cp 20h
        jr c,.l
        dec b
        jr nz,.nf
        ld hl,(DBUF)
        ld (hl),0
.nf:    ld b,a
        ld hl,(DBUF)
        push bc
        call strlen
        ld a,c
        pop bc
        cp 40
        jr nc,.l
        ld (hl),b
        inc hl
        ld (hl),0
        jr .l
.ok:    ld hl,0
        ld (OVERLAY),hl
        or a
        ret
.can:   ld hl,0
        ld (OVERLAY),hl
        scf
        ret
ov_input:
        ld b,8
        ld a,7
        call dlgbox
        ld bc,10*256+13
        ld hl,(DPROMPT)
        ld e,A_DLG
        call fstr
        ld bc,11*256+13
        ld d,54
        ld a,' '
        ld e,A_FLD
        call ffill
        ld bc,11*256+13
        ld hl,(DBUF)
        ld a,(DFRESH)
        or a
        jr z,.nf
        ld e,A_SEL
.nf:    call fstr
        ld a,c
        ld (CCOL),a
        ld a,11
        ld (CROW),a
        ld a,1
        ld (CVIS),a
        ld bc,13*256+13
        ld hl,s_hint
        ld e,A_DLG
        jp fstr

; dlgbox: caja en las columnas 10..69 desde la fila B, de A filas, con DTITLE arriba
dlgbox: ld (DLGH),a
        push bc
        ld c,10
        call .edge
        pop bc
        push bc
        ld a,(DLGH)
        sub 2
        ld d,a
.m:     inc b
        push de
        ld c,10
        ld e,A_DLG
        ld a,'|'
        call fput
        ld d,58
        ld a,' '
        call ffill
        ld a,'|'
        call fput
        pop de
        dec d
        jr nz,.m
        inc b
        ld c,10
        call .edge
        pop bc
        ld hl,(DTITLE)
        ld a,h
        or l
        ret z
        push bc
        call strlen
        ld a,c
        pop bc
        srl a
        ld d,a
        ld a,39
        sub d
        ld c,a
        ld e,A_DLG
        ld a,' '
        call fput
        ld hl,(DTITLE)
        call fstr
        ld a,' '
        jp fput
.edge:  ld e,A_DLG
        ld a,'+'
        call fput
        ld d,58
        ld a,'-'
        call ffill
        ld a,'+'
        jp fput

; dlg_confirm: muestra HL y espera una tecla: A = letra en mayuscula, 'Y' con
; Enter, 1Bh con Esc
dlg_confirm:
        ld (DMSG),hl
        ld hl,0
        ld (DTITLE),hl
        ld hl,ov_conf
        ld (OVERLAY),hl
        call render
        call getkey
        push af
        ld hl,0
        ld (OVERLAY),hl
        pop af
        jr nc,.c
        cp K_ENTER
        ld a,'Y'
        ret z
        ld a,1Bh
        ret
.c:     jp upcase
ov_conf:
        xor a
        ld (CVIS),a
        ld b,9
        ld a,5
        call dlgbox
        ld hl,(DMSG)
        call strlen
        ld a,c
        srl a
        ld d,a
        ld a,40
        sub d
        ld c,a
        ld b,11
        ld e,A_DLG
        ld hl,(DMSG)
        jp fstr

cmd_help:
        ld hl,ov_help
        ld (OVERLAY),hl
        call render
        call getkey
        ld hl,0
        ld (OVERLAY),hl
        ret
ov_help:
        xor a
        ld (CVIS),a
        ld bc,1*256+2
        ld e,A_DLG
        ld a,'+'
        call fput
        ld d,74
        ld a,'-'
        call ffill
        ld a,'+'
        call fput
        ld b,2
        ld hl,helptxt
.r:     ld c,2
        ld a,'|'
        call fput
        push hl
        ld d,74
        ld a,' '
        call ffill
        pop hl
        ld a,'|'
        call fput
        ld c,5
        call fstr
        inc hl
        inc b
        ld a,b
        cp 22
        jr nz,.r
        ld c,2
        ld a,'+'
        call fput
        ld d,74
        ld a,'-'
        call ffill
        ld a,'+'
        jp fput

; ---------------------------------------------------------------- datos
NMENUS  EQU 5
menus:  dw mn_file,mn_edit,mn_search,mn_opt,mn_help
mn_file:
        dw t_mfile
        db 6
        dw i_new
        db 'N'
        dw cmd_new
        dw i_open
        db 'O'
        dw cmd_open
        dw i_save
        db 'S'
        dw cmd_save
        dw i_saveas
        db 'A'
        dw cmd_saveas
        dw 0
        db 0
        dw 0
        dw i_exit
        db 'X'
        dw cmd_exit
mn_edit:
        dw t_medit
        db 6
        dw i_cut
        db 'T'
        dw cmd_cut
        dw i_copy
        db 'C'
        dw cmd_copy
        dw i_paste
        db 'P'
        dw cmd_paste
        dw i_clear
        db 'E'
        dw cmd_clear
        dw 0
        db 0
        dw 0
        dw i_delln
        db 'D'
        dw delline
mn_search:
        dw t_msearch
        db 3
        dw i_find
        db 'F'
        dw cmd_find
        dw i_rep
        db 'R'
        dw cmd_findnext
        dw i_chg
        db 'C'
        dw cmd_change
mn_opt: dw t_mopt
        db 2
        dw i_colors
        db 'C'
        dw cmd_colors
        dw i_ins
        db 'I'
        dw cmd_ins
mn_help:
        dw t_mhelp
        db 2
        dw i_keys
        db 'K'
        dw cmd_help
        dw i_about
        db 'A'
        dw cmd_about

t_mfile:  db "File",0
t_medit:  db "Edit",0
t_msearch: db "Search",0
t_mopt:   db "Options",0
t_mhelp:  db "Help",0
i_new:    db "New",0
i_open:   db "Open...",0
i_save:   db "Save",9,"^S",0
i_saveas: db "Save As...",0
i_exit:   db "Exit",9,"^Q",0
i_cut:    db "Cut",9,"Shift+Del",0
i_copy:   db "Copy",9,"Ctrl+Ins",0
i_paste:  db "Paste",9,"Shift+Ins",0
i_clear:  db "Clear",9,"Del",0
i_delln:  db "Delete Line",9,"^Y",0
i_find:   db "Find...",9,"^F",0
i_rep:    db "Repeat Last Find",9,"F3",0
i_chg:    db "Change...",0
i_colors: db "Colors On/Off",0
i_ins:    db "Insert/Overwrite",9,"Ins",0
i_keys:   db "Keyboard",9,"F1",0
i_about:  db "About...",0

t_find:   db "Find",0
t_change: db "Change",0
t_open:   db "Open",0
t_saveas: db "Save As",0
p_find:   db "Find What:",0
p_chg:    db "Change To:",0
p_fname:  db "File Name:",0
s_hint:   db "Enter=OK   Esc=Cancel",0
s_untitled: db "Untitled",0
s_stat:   db "ZOS Editor   F1=Help   F10=Menu",0
s_ins:    db "INS",0
s_ovr:    db "OVR",0
s_line:   db "Line:",0
s_col:    db "Col:",0
s_hide:   db 1Bh,"[?25l",0
s_show:   db 1Bh,"[?25h",0
s_col1:   db ";1H",0
m_full:   db "Out of memory",0
m_clip:   db "Selection too big for the clipboard (8 KB)",0
m_nofind: db "Match not found",0
m_badnm:  db "Bad file name",0
m_new:    db "New file",0
m_big:    db "File too big",0
m_wrerr:  db "Error writing the file (disk full?)",0
m_saved:  db "Saved",0
m_askq:   db "Save changes?   (Y)es  (N)o  (Esc) Cancel",0
m_chgq:   db "Change this one?   (Y)es  (N)o  (A)ll  (Esc) Stop",0
m_about:  db "ZOS Editor 1.0 - OLIVEROS 2026",0
m_nchg:   db "Changes made: "
CHGNUM:   db "0",0,0,0,0,0,0

helptxt:
        db "ZOS Editor - keys",0
        db 0
        db "Arrows Home End PgUp PgDn  move     Ctrl+Left/Right  word",0
        db "Ctrl+Home / Ctrl+End       start / end of the file",0
        db "Shift + any movement       select text",0
        db "Shift+Del or ^X   cut      Ctrl+Ins or ^K   copy",0
        db "Shift+Ins or ^V   paste    Del              delete / clear",0
        db "Ins   insert / overwrite   ^Y               delete the line",0
        db "^F    find                 F3               find again",0
        db "^S    save                 ^Q               exit",0
        db "F10, Esc or Alt+letter     menus (arrows, Enter, Esc)",0
        db "^L    redraw the screen",0
        db 0
        db "Options/Colors turns the colors off: the virtual consoles of",0
        db "ZOS keep the text but not the colors when they redraw.",0
        db 0
        db "Text is UTF-8: accented letters (U+00A0..U+00FF) are shown;",0
        db "other characters show as ?, and are kept when saving.",0
        db "Tabs become spaces when a file is loaded.",0
        db "Press any key",0

sgrcol: dw g0,g1,g2,g3,g4,g5,g6,g7,g8,g9
sgrmono: dw h0,h1,h2,h3,h4,h5,h6,h7,h8,h9
g0:     db "0;37;44",0
g1:     db "0;30;47",0
g2:     db "0;30;47",0
g3:     db "0;1;37;47",0
g4:     db "0;37;40",0
g5:     db "0;30;46",0
g6:     db "0;30;47",0
g7:     db "0;37;40",0
g8:     db "0;30;47",0
g9:     db "0;1;37;47",0
h0:     db "0",0
h1:     db "0;7",0
h2:     db "0;7",0
h3:     db "0;1;7",0
h4:     db "0",0
h5:     db "0;7",0
h6:     db "0;7",0
h7:     db "0;4",0
h8:     db "0;7",0
h9:     db "0;1;7",0

; variables
GAPS:   dw 0
GAPE:   dw 0
BUFEND: dw 0
CURLINE: dw 0
TOPLINE: dw 0
TOPOFF: dw 0
LEFTCOL: dw 0
WANTCOL: dw 0
SELANC: dw 0
SELA:   dw 0
SELB:   dw 0
CLIPLEN: dw 0
MSG:    dw 0
OVERLAY: dw 0
RO:     dw 0
RP:     dw 0
ROLD:   dw 0
SKIP:   dw 0
FIDX:   dw 0
UTP:    dw 0
SPOS:   dw 0
FSTART: dw 0
FLEN:   dw 0
NCHG:   dw 0
CHGPOS: dw 0
DTITLE: dw 0
DPROMPT: dw 0
DBUF:   dw 0
DFRESH: db 0
DMSG:   dw 0
SELON:  db 0
MODIF:  db 0
INSMODE: db 1
NOCOL:  db 0
ISZOS:  db 0
QUIT:   db 0
VERT:   db 0
KMOD:   db 0
P1:     db 0
P2:     db 0
MBARON: db 0FFh
MOPEN:  db 0
MITEM:  db 0
MCOLS:  db 0,0,0,0,0
MX:     db 0
MN:     db 0
MI:     db 0
MHK:    db 0
CROW:   db 0
CCOL:   db 0
CVIS:   db 0
LASTAT: db 0FFh
OBN:    db 0
FROW:   db 0
DLGH:     db 0
CHGALL: db 0
NUMBUF: ds 8
FINDS:  ds 42
CHGS:   ds 42
DLGBUF: ds 42
FNAME:  ds 42
FCB:    ds 36
FCBT:   ds 36
ENDBIN:
        DISPLAY "EDIT.COM: ",/D,ENDBIN-100h," bytes"
; sin guardar en el .COM
OBUF    EQU ENDBIN
FCH     EQU OBUF+256
FAT     EQU FCH+ROWS*COLS
SCH     EQU FAT+ROWS*COLS
SAT     EQU SCH+ROWS*COLS
CLIP    EQU SAT+ROWS*COLS
BUFBEG  EQU CLIP+CLIPMAX
        DISPLAY "texto desde ",/H,BUFBEG
