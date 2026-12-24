; ============================================================================
;  ZOS - shell. Programa propio que corre desde la flash (pagina 1, ventana 0);
;  sus datos van en su pagina alta (C000-FBFF). OLIVEROS 2026.
; ============================================================================
        DEVICE NOSLOT64K
        include "../kernel/defs.inc"
        include "../kernel/version.inc"

BDOS    equ 0005h
HISTN   equ 8
LINEMAX equ 120

; llamadas propias del nucleo
Z_SPAWN equ 0D0h
Z_WAIT  equ 0D1h
Z_KILL  equ 0D2h
Z_PINFO equ 0D3h
Z_SYS   equ 0D4h
Z_SETFG equ 0D5h
Z_SYNC  equ 0D6h
Z_GETT  equ 0D7h
Z_SETT  equ 0D8h
Z_MOUNT equ 0D9h
Z_DINFO equ 0DAh
Z_DFREE equ 0DBh
Z_SLEEP equ 0DCh
Z_PID   equ 0DEh
Z_CSTAT equ 0DFh
Z_REDIR equ 0E0h
Z_UNRED equ 0E1h
Z_STDIO equ 0E2h
Z_CONLF equ 0EAh
Z_PROMPTW equ 0F0h
Z_CHAIN equ 0EBh
Z_RSXQ  equ 0ECh
Z_XSUB  equ 0EDh
Z_XLINE equ 0EEh
Z_RAMD  equ 0E3h
Z_BAUD  equ 0E6h
Z_NVRD  equ 0E7h
Z_BOOT  equ 0E8h
Z_FMT   equ 0E9h

; ---------------------------------------------------------------- datos
        org 0C000h
LINE    ds 128
WORK    ds 260                  ; bloque para spawn
CMD     ds 128
OUTN    ds 32
INN     ds 32
RFL     ds 1
CMDP    ds 2
PSEG    ds 2
PNEXT   ds 2
PSTG    ds 1
TMPN0   ds 14
TMPN1   ds 14
SCTX                            ; el archivo de ordenes que corre (se guarda al anidar)
RCFCB   ds 36
RCPOS   ds 1
SUBUSR  ds 1
RCBUF   ds 128
SUBARG  ds 128
SUBCTX  equ $-SCTX
SUBMAX  equ 3
SUBSAV  ds SUBCTX*(SUBMAX-1)
SUBD    ds 1                    ; cuantos .SUB hay corriendo
SUBAB   ds 1                    ; 1: un programa termino con Ctrl-C
SUBEOF  ds 1
SUBU0   ds 1
SUBD0   ds 1
SUBUT   ds 1
SUBHL   ds 2
RCP     ds 2
SFCB    ds 36
TFCB    ds 36                   ; TAB
TDMA    ds 128
TLIST   ds 12*TABMAX
TCNT    ds 1
TCMD    ds 1
TPOS    ds 1
TWORD   ds 2
TTYP    ds 2
TPTR    ds 2
LASTRC  ds 1
SCBPB   ds 4                    ; BDOS 49 (scbget)
SUBF    ds 1                    ; try_subf: el .SUB antes que el .COM
XSON    ds 1                    ; 1: se dio XSUB en el .SUB que corre
PGON    ds 1                    ; SETDEF [PAGE]: TYPE, DIR y HELP paran cada pantalla
PCCB    ds 4                    ; BDOS 111 de putn: direccion y largo
PGCNT   ds 1
PGLEN   ds 1
PGABT   ds 1                    ; ^C en la pausa: lo que queda no sale
CHL     ds LINEMAX
SLINE   ds LINEMAX+1
HIST    ds HISTN*128
HISTP   ds 1                    ; siguiente lugar
HISTV   ds 1                    ; el que se ve (al subir)
DMA     ds 128
FCB     ds 36
FCB2    ds 36
LEN     ds 1
COL     ds 1
NUMBUF  ds 12
NUMP    ds 2
NUMZ    ds 1
ARGP    ds 2
BG      ds 1
CNT     ds 2
TMP     ds 4
T0      ds 4
TLINE   ds 200              ; TIME: la orden con sus redirecciones (no en LINE:
                            ; en una tuberia LINE tiene las etapas que siguen)
ESCST   ds 1
DRV     ds 1
CP_P    ds 2
CP_N    ds 1
CP_EOF  ds 1
CP_C    ds 1
CFS     ds 36
CFD     ds 36
CK_D    ds 1
CK_OLD  ds 1
CK_DPB  ds 15
CK_USED ds 2
CK_FIL  ds 2
CK_BLK  ds 2
CK_BAD  ds 2
CK_X    ds 2
CK_TOT  ds 2
DATAEND equ $
        ASSERT DATAEND < 0D000h
CBUF    equ 0D000h              ; COPY: 6 KB de datos
CBREC   equ 48
CLIST   equ 0E800h              ; COPY: nombres; CHKDSK: mapa de bloques
CMAX    equ 200
STK     equ 0FB00h

; ---------------------------------------------------------------- codigo
        org 0000h
        jp BIOSTAB+3
        db 0, 0
        jp BDOSE
        org 0100h
start:  ld sp,STK
        ld hl,LINE
        ld de,LINE+1
        ld bc,DATAEND-LINE-1
        ld (hl),0
        ldir
        ld hl,s_tmpn
        ld de,TMPN0
        ld bc,14
        ldir
        ld hl,s_tmpn
        ld de,TMPN1
        ld bc,14
        ldir
        ld a,'1'
        ld (TMPN1+7),a
        ld hl,s_hello
        call puts
        ld c,Z_PID
        call BDOS
        ld a,l
        ld (TMP),a
        ld hl,s_pid
        call puts
        ld a,(TMP)
        ld l,a
        ld h,0
        call pdec
        call crlf
        call rc_run

main:   ld sp,STK
        xor a
        ld (PGON),a
        ld (PGABT),a
        call reap               ; trabajos terminados en segundo plano
        ld c,Z_CONLF            ; como el CCP: el indicador va en una linea nueva
        call BDOS               ; (si el programa no termino la suya, o la dejo
        ld a,l                  ; con CR solo, como CC2 y CLINK de BDS C)
        or a
        call z,crlf
        call prompt
        ld c,Z_RSXQ             ; hay RSX de CP/M 3 (GET, PUT...)? la orden la
        call BDOS               ; lee $CCP3, que pasa por ellos como el CCP
        ld a,l
        or a
        jr z,.gl
        ld hl,s_ccp3
        ld de,LINE
        ld bc,6
        ldir
        call runch
        jr main
.gl:    call getline
        ld e,0
        ld c,Z_PROMPTW
        call BDOS
        call crlf
        ld hl,LINE
        call skipsp
        ld a,(hl)
        or a
        jr z,main
        call hist_add
        call runch
        jr main

; runch: corre LINE y despues lo que el programa encadeno (BDOS 47 de CP/M 3).
; Como el CCP de CP/M 3, '!' separa ordenes: lo que sigue se guarda en la pila
; (un .SUB que corre adentro puede usar LINE y sus propios '!') y se corre
; despues, salvo que la orden haya terminado con Ctrl-C
runch:  ld hl,LINE
.b:     ld a,(hl)
        or a
        jr z,runc1
        cp '!'
        jr z,.cut
        inc hl
        jr .b
.cut:   ld (hl),0
        inc hl
        ex de,hl                ; DE = lo que sigue
        ld hl,-LINEMAX
        add hl,sp
        ld sp,hl
        ex de,hl
        push de
        call strcpy             ; a la pila
        call runc1
        pop hl
        ld a,(LASTRC)
        cp 0FEh
        jr z,.drop              ; Ctrl-C: lo demas no
        ld de,LINE
        call strcpy
        ld hl,LINEMAX
        add hl,sp
        ld sp,hl
        jr runch
.drop:  ld hl,LINEMAX
        add hl,sp
        ld sp,hl
        ret
runc1:  call run
.c:     ld c,Z_CHAIN
        ld de,CHL
        call BDOS
        ld a,l
        or a
        ret z
        ld hl,CHL
        ld de,LINE
        ld bc,LINEMAX
        ldir
        xor a
        ld (LINE+LINEMAX-1),a
        call run
        jr runc1.c


; ---------------------------------------------------------------- TAB
; tabc: completa la ultima palabra de LINE con los nombres de archivo que
; empiezan asi. En la primera palabra, los .COM y .SUB (sin la extension) de
; la unidad actual y de H:. Si hay uno, lo completa y agrega un espacio; si
; hay varios, agrega lo que tienen en comun, y si no hay nada que agregar
; los muestra.
TABMAX  equ 32
tabc:   ld a,(LEN)              ; el comienzo de la palabra
        ld e,a
        ld d,0
        ld hl,LINE
        add hl,de
        ld b,a
.ws:    ld a,b
        or a
        jr z,.wsd
        dec hl
        ld a,(hl)
        cp ' '
        jr z,.ws1
        dec b
        jr .ws
.ws1:   inc hl
.wsd:   ld (TWORD),hl
        ld a,b                  ; B = largo antes de la palabra
        ld (TPOS),a
        ld hl,LINE              ; primera palabra: solo espacios antes
        ld a,1
        ld (TCMD),a
        ld a,b
        or a
        jr z,.fcb
.c1:    ld a,(hl)
        cp ' '
        jr z,.c2
        xor a
        ld (TCMD),a
        jr .fcb
.c2:    inc hl
        djnz .c1
.fcb:   ; el FCB del patron
        ld hl,TFCB
        ld b,12
.f0:    ld (hl),' '
        inc hl
        djnz .f0
        xor a
        ld (TFCB),a
        ld (TCNT),a
        ld hl,(TWORD)
        ld a,(hl)
        or a
        jr z,.nm
        inc hl
        ld a,(hl)
        dec hl
        cp ':'
        jr nz,.nm
        ld a,(hl)
        call upper
        sub '@'
        ld (TFCB),a
        inc hl
        inc hl
.nm:    ld (TTYP),hl            ; lo escrito del nombre
        ld de,TFCB+1
        ld b,8
.n1:    ld a,(hl)
        or a
        jr z,.nq
        cp '.'
        jr z,.dot
        call upper
        ld (de),a
        inc hl
        inc de
        djnz .n1
.n2:    ld a,(hl)               ; mas de 8: hasta el punto
        or a
        jr z,.eq
        cp '.'
        jr z,.dot
        inc hl
        jr .n2
.nq:    ld a,'?'                ; el resto del nombre y la extension: ?
.n3:    ld (de),a
        inc de
        djnz .n3
.eq:    ld hl,TFCB+9
        ld b,3
.e1:    ld (hl),'?'
        inc hl
        djnz .e1
        jr .srch
.dot:   inc hl
        ld de,TFCB+9
        ld b,3
.d1:    ld a,(hl)
        or a
        jr z,.dq
        call upper
        ld (de),a
        inc hl
        inc de
        djnz .d1
        jr .srch
.dq:    ld a,'?'
.d2:    ld (de),a
        inc de
        djnz .d2
.srch:  ld de,TDMA
        ld c,26
        call BDOS
        ld a,(TFCB)
        or a
        jr nz,.one
        ld c,25
        call BDOS
        inc a
        ld (TFCB),a
        push af
        call .scan
        pop af
        cp 8
        jr z,.done
        ld a,(TCMD)
        or a
        jr z,.done
        ld a,8                  ; la primera palabra: tambien H:
        ld (TFCB),a
.one:   call .scan
.done:  ld a,(TCNT)
        or a
        jr nz,.some
        ld a,7                  ; nada: campana
        jp putc
.some:  ; lo comun: el largo L del prefijo de todos
        ld hl,TLIST
        call strlen0            ; B = largo del primero
        ld c,b
        ld a,(TCNT)
        dec a
        jr z,.lcpd
        ld b,a
        ld de,TLIST+12
.l1:    push bc
        ld hl,TLIST
        ld b,0
.l2:    ld a,b
        cp c
        jr z,.l3
        ld a,(de)
        cp (hl)
        jr nz,.l3
        or a
        jr z,.l3
        inc hl
        inc de
        inc b
        jr .l2
.l3:    ld a,b
        pop bc
        ld c,a                  ; C = comun hasta ahora
        push bc
        ld hl,TLIST             ; DE al siguiente
        ld a,(TCNT)
        sub b
        inc a
        ld b,a
        ld de,12
.l4:    add hl,de
        djnz .l4
        ex de,hl
        pop bc
        djnz .l1
.lcpd:  ; lo escrito: T caracteres (desde TTYP)
        ld hl,(TTYP)
        call strlen0
        ld a,c
        sub b
        jr c,.list
        jr z,.zero
        ; agrega desde TLIST+T, C-T caracteres
        ld e,b
        ld d,0
        ld hl,TLIST
        add hl,de
        ld b,a
.ad:    ld a,(hl)
        call .put
        inc hl
        djnz .ad
        ld a,(TCNT)
        dec a
        ret nz
        ld a,' '
        jp .put
.zero:  ld a,(TCNT)
        dec a
        jr nz,.list
        ld a,' '                ; ya estaba completo
        jp .put
.list:  call crlf
        ld hl,TLIST
        ld a,(TCNT)
        ld b,a
.ls:    push bc
        push hl
        call puts
        ld a,' '
        call putc
        call putc
        pop hl
        ld de,12
        add hl,de
        pop bc
        djnz .ls
        call crlf
        call prompt
        ld hl,LINE
        jp puts
.put:   push hl                 ; un caracter al final de la linea
        push bc
        ld c,a
        ld a,(LEN)
        cp LINEMAX
        jr nc,.pz
        ld e,a
        ld d,0
        ld hl,LINE
        add hl,de
        ld (hl),c
        inc hl
        ld (hl),0
        inc a
        ld (LEN),a
        ld a,c
        call putc
.pz:    pop bc
        pop hl
        ret
; .scan: busca TFCB y agrega los nombres a TLIST
.scan:  ld de,TFCB
        ld c,17
.s0:    call BDOS
        cp 0FFh
        ret z
        add a,a                 ; la entrada en TDMA + A*32
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,TDMA+1
        add hl,de
        push hl
        call .add
        pop hl
        ld de,TFCB
        ld c,18
        jr .s0
.add:   ld a,(TCNT)
        cp TABMAX
        ret nc
        ld a,(TCMD)             ; primera palabra: COM o SUB
        or a
        jr z,.a1
        push hl
        ld de,8
        add hl,de
        ld a,(hl)
        and 7Fh
        inc hl
        ld b,a
        ld a,(hl)
        and 7Fh
        inc hl
        ld c,a
        ld a,(hl)
        and 7Fh
        pop hl
        ld d,a
        ld a,b
        cp 'C'
        jr nz,.as
        ld a,c
        cp 'O'
        ret nz
        ld a,d
        cp 'M'
        ret nz
        jr .a1
.as:    cp 'S'
        ret nz
        ld a,c
        cp 'U'
        ret nz
        ld a,d
        cp 'B'
        ret nz
.a1:    ; el texto: NOMBRE[.EXT] en el lugar TCNT de TLIST
        push hl
        ld a,(TCNT)
        ld b,a
        ld de,TLIST
        or a
        jr z,.a3
.a2:    ld a,e
        add a,12
        ld e,a
        jr nc,$+3
        inc d
        djnz .a2
.a3:    ld (TPTR),de
        pop hl
        ld b,8
.a4:    ld a,(hl)
        and 7Fh
        inc hl
        cp ' '
        jr z,.a5
        ld (de),a
        inc de
.a5:    djnz .a4
        ld a,(TCMD)
        or a
        jr nz,.a8
        ld a,(hl)
        and 7Fh
        cp ' '
        jr z,.a8
        ld a,'.'
        ld (de),a
        inc de
        ld b,3
.a6:    ld a,(hl)
        and 7Fh
        inc hl
        cp ' '
        jr z,.a7
        ld (de),a
        inc de
.a7:    djnz .a6
.a8:    xor a
        ld (de),a
        ; repetido (el mismo programa en la unidad actual y en H:)?
        ld a,(TCNT)
        or a
        jr z,.a10
        ld b,a
        ld hl,TLIST
.a9:    push bc
        push hl
        ld de,(TPTR)
        call tstreq
        pop hl
        pop bc
        ret z
        ld de,12
        add hl,de
        djnz .a9
.a10:   ld hl,TCNT
        inc (hl)
        ret
; strlen0: HL -> B = largo (hasta el 0)
strlen0:
        ld b,0
.l:     ld a,(hl)
        or a
        ret z
        inc hl
        inc b
        jr .l
; tstreq: Z si las cadenas de HL y DE son iguales
tstreq: ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr tstreq

; ---------------------------------------------------------------- indicador
prompt: ld c,32
        ld e,0FFh
        call BDOS
        or a
        jr z,.nu
        ld l,a
        ld h,0
        call pdec
.nu:    ld c,25
        call BDOS
        ld (DRV),a
        add a,'A'
        call putc
        ld a,'>'
        jp putc

; ---------------------------------------------------------------- editor de linea
; getline: LINE terminada en 0. Teclas: BS/DEL, ^U/^X, ^C, flechas arriba y
; abajo (historial), ^W (la anterior)
getline:
        xor a
        ld (LEN),a
        ld (LINE),a
        ld (ESCST),a
        ld a,(HISTP)
        ld (HISTV),a
        ld e,1                  ; si otro proceso escribe mientras tanto, getc
        ld c,Z_PROMPTW          ; da 0 y se vuelve a mostrar el indicador
        call BDOS
.k:     call getc
        ld b,a
        or a
        jp z,.fgn
        ld a,(ESCST)
        or a
        jp nz,.esc
        ld a,b
        cp CR
        ret z
        cp LF
        ret z
        cp ESC
        jp z,.e1
        cp BS
        jr z,.bs
        cp 7Fh
        jr z,.bs
        cp 15h
        jr z,.kill
        cp 18h
        jr z,.kill
        cp 3
        jr z,.ctc
        cp 17h                  ; ^W
        jp z,.up
        cp 10h                  ; ^P: la consola tambien a la impresora
        jr nz,.np
        ld e,0FFh
        ld c,0EFh
        call BDOS
        jp .k
.np:    cp 9                    ; TAB: completa el nombre
        jr nz,.nt
        call tabc
        jp .k
.nt:    cp ' '
        jr c,.k
        ld a,(LEN)
        cp LINEMAX
        jr nc,.k
        ld e,a
        ld d,0
        ld hl,LINE
        add hl,de
        ld (hl),b
        inc hl
        ld (hl),0
        inc a
        ld (LEN),a
        ld a,b
        call putc
        jp .k
.bs:    call rub1
        jp .k
.kill:  call rubout
        jp .k
.ctc:   ld hl,s_ctc
        call puts
        call crlf
        xor a
        ld (LEN),a
        ld (LINE),a
        call prompt
        jp .k
.fgn:   ld de,12                ; un programa en segundo plano escribio (AT,
        ld c,Z_SLEEP            ; PRIMOS &...): que termine (100 ms sin que
        call BDOS               ; escriba nada), y de nuevo el indicador con lo
        ld e,2                  ; que se llevaba escrito
        ld c,Z_PROMPTW
        call BDOS
        ld a,l
        or a
        jr nz,.fgn
        ld c,Z_CONLF
        call BDOS
        ld a,l
        or a
        call z,crlf
        call prompt
        ld hl,LINE
        call puts
        ld e,1
        ld c,Z_PROMPTW
        call BDOS
        jp .k
.e1:    ld a,1
        ld (ESCST),a
        jp .k
.esc:   ; ESC [ A / B
        cp 1
        jr nz,.e2
        ld a,b
        cp '['
        jr z,.e1b
        cp 'O'
        jr z,.e1b
        xor a
        ld (ESCST),a
        jp .k
.e1b:   ld a,2
        ld (ESCST),a
        jp .k
.e2:    xor a
        ld (ESCST),a
        ld a,b
        cp 'A'
        jr z,.up
        cp 'B'
        jr z,.down
        jp .k
.up:    ld a,(HISTV)
        dec a
        and HISTN-1
        jr .show
.down:  ld a,(HISTV)
        ld c,a
        ld a,(HISTP)
        cp c
        jp z,.k
        ld a,c
        inc a
        and HISTN-1
        ld c,a
        ld a,(HISTP)
        cp c
        jr nz,.sh2
        ld a,c
        ld (HISTV),a
        call rubout
        jp .k
.sh2:   ld a,c
.show:  ld c,a
        call hist_ptr           ; HL = entrada
        ld a,(hl)
        or a
        jp z,.k                 ; vacia
        ld a,c
        ld (HISTV),a
        push hl
        call rubout
        pop hl
        ld de,LINE
        ld b,0
.cp:    ld a,(hl)
        ld (de),a
        or a
        jr z,.cpe
        call putc
        inc hl
        inc de
        inc b
        jr .cp
.cpe:   ld a,b
        ld (LEN),a
        jp .k

rub1:   ld a,(LEN)
        or a
        ret z
        dec a
        ld (LEN),a
        ld e,a
        ld d,0
        ld hl,LINE
        add hl,de
        ld (hl),0
        ld a,BS
        call putc
        ld a,' '
        call putc
        ld a,BS
        jp putc
rubout: ld a,(LEN)
        or a
        ret z
        call rub1
        jr rubout

hist_ptr:                       ; A = indice -> HL
        and HISTN-1
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; *128
        ld de,HIST
        add hl,de
        ret

hist_add:
        ; no repite la ultima
        ld a,(HISTP)
        dec a
        call hist_ptr
        ld de,LINE
        call strcmp
        ret z
        ld a,(HISTP)
        call hist_ptr
        ex de,hl
        ld hl,LINE
        ld bc,128
        ldir
        ld a,(HISTP)
        inc a
        and HISTN-1
        ld (HISTP),a
        ret

; strcmp: HL, DE -> Z si iguales
strcmp: ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr strcmp

; ---------------------------------------------------------------- ordenes
run:    ; segundo plano: '&' al final
        xor a
        ld (BG),a
        ld (LASTRC),a           ; el codigo del ultimo programa (para ':' en .SUB)
        ld hl,LINE
        call strend             ; HL al 0
.tr:    dec hl
        ld a,(hl)
        cp ' '
        jr z,.tr0
        cp '&'
        jr nz,.trx
        ld a,1
        ld (BG),a
.tr0:   ld (hl),0
        ld a,l
        cp low LINE
        jr nz,.tr
.trx:   ; tuberia?
        ld hl,LINE
.fp:    ld a,(hl)
        or a
        jr z,.one
        cp '|'
        jp z,pipeline
        inc hl
        jr .fp
.one:   xor a
        ld (RFL),a
        ld hl,LINE
        jp exec1

; pipeline: a | b | c. Cada etapa escribe en un archivo temporal que la
; siguiente lee (en la unidad actual, o en A: si la actual es H:)
pipeline:
        xor a
        ld (BG),a
        ld (PSTG),a
        ; nombres de los temporales: en la unidad de SETDEF [TEMPORARY=], o en la
        ; actual (en A: si la actual es H:)
        ld a,50h
        call scbget
        dec a
        cp 16
        jr c,.tset
        ld a,(DRV)
        cp 7
        jr nz,.tset
        xor a
.tset:  add a,'A'
        ld (TMPN0),a
        ld (TMPN1),a
        ld hl,LINE
.stage: ld (PSEG),hl
        ; fin de esta etapa
.f:     ld a,(hl)
        or a
        jr z,.last
        cp '|'
        jr z,.cut
        inc hl
        jr .f
.cut:   ld (hl),0
        inc hl
        ld (PNEXT),hl
        ; salida a un temporal
        ld a,(PSTG)
        and 1
        ld hl,TMPN0
        jr z,$+5
        ld hl,TMPN1
        ld de,OUTN
        call strcpy
        ld a,2
        ld (RFL),a
        jr .in
.last:  xor a
        ld (RFL),a
        ld hl,0
        ld (PNEXT),hl
.in:    ld a,(PSTG)
        or a
        jr z,.run
        ; entrada del temporal anterior
        dec a
        and 1
        ld hl,TMPN0
        jr z,$+5
        ld hl,TMPN1
        ld de,INN
        call strcpy
        ld a,(RFL)
        or 4
        ld (RFL),a
.run:   ld hl,(PSEG)
        call exec1
        ld hl,(PNEXT)
        ld a,h
        or l
        jr z,.end
        ld a,(PSTG)
        inc a
        ld (PSTG),a
        jr .stage
.end:   ; borra los temporales
        ld hl,TMPN0
        call era_name
        ld hl,TMPN1
        jp era_name

; scbget: A = desplazamiento en el SCB -> A = ese byte (BDOS 49)
scbget: ld (SCBPB),a
        xor a
        ld (SCBPB+1),a
        ld c,49
        ld de,SCBPB
        call BDOS
        ld a,l
        ret

era_name:
        ld de,FCB
        call parse
        ld c,19
        ld de,FCB
        jp BDOS

strcpy: ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,strcpy
        ret

; exec1: HL = una orden (sin '|'). RFL/OUTN/INN pueden venir puestos (tuberia);
; los > >> < de la orden los cambian. Corre la orden interna o el programa.
exec1:  ld de,CMD
.cp:    ld a,(hl)
        or a
        jr z,.done
        cp '>'
        jr z,.out
        cp '<'
        jr z,.inr
        ld (de),a
        inc hl
        inc de
        jr .cp
.out:   inc hl
        ld a,(RFL)
        and 0F5h
        or 2
        ld (RFL),a
        ld a,(hl)
        cp '>'
        jr nz,.o1
        inc hl
        ld a,(RFL)
        or 8
        ld (RFL),a
.o1:    push de
        ld de,OUTN
        call getword
        pop de
        jr .cp
.inr:   inc hl
        ld a,(RFL)
        or 4
        ld (RFL),a
        push de
        ld de,INN
        call getword
        pop de
        jr .cp
.done:  xor a
        ld (de),a
        ld hl,CMD
        call skipsp
        ld a,(hl)
        or a
        ret z
        ; d: solo
        inc hl
        ld a,(hl)
        dec hl
        cp ':'
        jr nz,.cmd
        push hl
        inc hl
        inc hl
        call skipsp
        ld a,(hl)
        pop hl
        or a
        jr nz,.cmd
        ld a,(hl)
        call upper
        sub 'A'
        cp 16
        jp nc,err_drv
        push af
        ld c,25                 ; la de antes: si la nueva no anda, se vuelve
        call BDOS               ; a ella (la BDOS 14 la deja puesta igual)
        ld (TMP),a
        pop af
        ld e,a
        ld c,14
        call BDOS
        or a
        ret z
        ld a,(TMP)
        ld e,a
        ld c,14
        call BDOS
        jp err_drv
.cmd:   ; busca en la tabla de ordenes internas
        ld (ARGP),hl
        ld ix,cmdtab
.next:  ld e,(ix+0)
        ld d,(ix+1)
        ld a,d
        or e
        jr z,.ext
        ld hl,(ARGP)
        call wordeq             ; Z si la palabra en HL es la de DE; HL despues
        jr z,.found
        ld de,4
        add ix,de
        jr .next
.found: call skipsp
        ld (ARGP),hl
        ld l,(ix+2)
        ld h,(ix+3)
        ld (CMDP),hl
        ; orden interna con redireccion: el shell mismo se redirige
        ld a,(RFL)
        and 6
        jr z,.nrd
        call mkblock            ; WORK = {RFL, salida 0, entrada 0}
        ld c,Z_REDIR
        ld de,WORK
        call BDOS
        or a
        jp nz,rd_err
        call .callc
        ld c,Z_UNRED
        jp BDOS
.nrd:
.callc: ld hl,(CMDP)
        jp (hl)
.ext:   ; programa: spawn (con SETDEF [ORDER=(SUB,COM)], antes el .SUB)
        ld a,(RFL)
        ld b,a
        ld a,(BG)
        or b
        ld (WORK),a
        jr nz,.ext1             ; ni en segundo plano ni redirigido
        ld a,18h
        call scbget
        and 10h
        jr z,.ext1
        ld hl,(ARGP)
        call try_subf
        ret nc
        xor a
        ld (WORK),a
.ext1:
        ld hl,(ARGP)
        ld de,WORK+1
        call strcpy
        call mknames            ; los nombres despues de la orden
        ld c,Z_SPAWN
        ld de,WORK
        call BDOS
        ld a,l
        cp 0FFh
        jr z,.serr
        ld (TMP),a
        ld a,(BG)
        or a
        jr z,.wait
        ld a,'['
        call putc
        ld a,(TMP)
        ld l,a
        ld h,0
        call pdec
        ld a,']'
        call putc
        jp crlf
.wait:  ld a,(TMP)
        ld e,a
        ld c,Z_WAIT
        call BDOS
        ld a,l                  ; XSUB: el programa pide una linea del .SUB
        inc a
        jr nz,.wt
        ld a,h
        cp 0FCh
        jr nz,.wt
        call xs_feed
        jr .wait
.wt:    ld a,h
        ld (LASTRC),a
        cp 0FEh
        ret nz
        ld a,1                  ; si corre un .SUB, se para
        ld (SUBAB),a
        ld hl,s_killed
        jp puts_nl
.serr:  ld a,h
        cp 3                    ; no esta el programa: un .SUB con ese nombre?
        jr nz,.se0
        ld a,(BG)
        ld hl,RFL
        or (hl)
        jr nz,.se3              ; ni en segundo plano ni redirigido
        ld a,18h                ; SETDEF [ORDER=(COM)]: solo .COM
        call scbget
        and 08h
        jr z,.se3
        ld hl,(ARGP)
        call try_sub
        ret nc
.se3:   ld a,(BG)               ; DF sin H:DF.COM (ZOS en la flash: esta en el
        ld hl,RFL               ; disco 152): el DF del shell, mas corto
        or (hl)
        jr nz,.se4
        ld hl,(ARGP)
        ld de,SFCB
        call parse
        ld (TWORD),hl           ; (lo que sigue: las unidades)
        ld hl,SFCB
        ld de,w_dfn
        ld b,12
.dq:    ld a,(de)
        cp (hl)
        jr nz,.se4
        inc hl
        inc de
        djnz .dq
        ld hl,(TWORD)
        jp df_int
.se4:   ld a,3
.se0:   ld hl,s_e1
        dec a
        jr z,.se
        ld hl,s_e2
        dec a
        jr z,.se
        ld hl,s_e3
        dec a
        jr z,.se
        ld hl,s_e4
        dec a
        jr z,.se
        ld hl,s_e5
.se:    jp puts_nl

rd_err: ld a,h
        ld hl,s_rde1
        dec a
        jr z,.p
        ld hl,s_rde2
        dec a
        jr z,.p
        ld hl,s_e2
.p:     jp puts_nl

; mkblock: WORK = {RFL, nombres}
mkblock:
        ld a,(RFL)
        ld (WORK),a
        ld de,WORK+1
; mknames: DE = donde van los nombres (salida y despues entrada, si los hay)
mknames:
        ld a,(RFL)
        bit 1,a
        jr z,.i
        ld hl,OUTN
        call strcpy
.i:     ld a,(RFL)
        bit 2,a
        ret z
        ld hl,INN
        jp strcpy

; getword: HL = texto (salta espacios) -> palabra a DE, termina en 0. HL despues
getword:
        call skipsp
.l:     ld a,(hl)
        or a
        jr z,.e
        cp ' '
        jr z,.e
        cp '>'
        jr z,.e
        cp '<'
        jr z,.e
        ld (de),a
        inc hl
        inc de
        jr .l
.e:     xor a
        ld (de),a
        ret

; reap: avisa de los trabajos de segundo plano que terminaron
reap:   ld e,0FEh
        ld c,Z_WAIT
        call BDOS
        ld a,h
        and l
        inc a
        ret z                   ; FFFF: sin hijos
        ld a,l
        cp 0FEh
        jr nz,.r
        ld a,h
        cp 0FFh
        ret z                   ; FFFE: ninguno termino
.r:     push hl
        ld a,'['
        call putc
        pop hl
        push hl
        ld h,0
        call pdec
        ld hl,s_done
        call puts
        pop hl
        ld a,h
        cp 0FEh
        ld hl,s_killed2
        call z,puts
        call crlf
        jr reap

cmdtab: dw w_dir, c_dir
        dw w_ls, c_dir
        dw w_type, c_type
        dw w_era, c_era
        dw w_rm, c_era
        dw w_ren, c_ren
        dw w_user, c_user
        dw w_ps, c_ps
        dw w_kill, c_kill
        dw w_fg, c_fg
        dw w_mem, c_mem
        dw w_free, c_mem
        dw w_sync, c_sync
        dw w_date, c_date
        dw w_uptime, c_uptime
        dw w_mount, c_mount
        dw w_cls, c_cls
        dw w_ver, c_ver
        dw w_help, c_help
        dw w_sleep, c_sleep
        dw w_time, c_time
        dw w_top, c_top
        dw w_ramdisk, c_ramdisk
        dw w_baud, c_baud
        dw w_reboot, c_reboot
        dw w_submit, c_submit
        dw w_xsub, c_xsub
        dw w_prot, c_prot
        dw w_copy, c_copy
        dw w_cp, c_copy
        dw w_chkdsk, c_chkdsk
        dw w_format, c_format
        dw 0

w_dir:  db "DIR",0
w_ls:   db "LS",0
w_type: db "TYPE",0
w_era:  db "ERA",0
w_rm:   db "RM",0
w_ren:  db "REN",0
w_user: db "USER",0
w_ps:   db "PS",0
w_kill: db "KILL",0
w_fg:   db "FG",0
w_mem:  db "MEM",0
w_free: db "FREE",0
w_sync: db "SYNC",0
w_date: db "DATE",0
w_uptime: db "UPTIME",0
w_mount: db "MOUNT",0
w_cls:  db "CLS",0
w_ver:  db "VER",0
w_help: db "HELP",0
w_sleep: db "SLEEP",0
w_time: db "TIME",0
s_tin:  db " <",0
s_tout: db " >",0
s_tapp: db " >>",0
w_top:  db "TOP",0
w_ramdisk: db "RAMDISK",0
w_baud: db "BAUD",0
w_reboot: db "REBOOT",0
w_submit: db "SUBMIT",0
w_xsub: db "XSUB",0
w_prot: db "PROTECT",0
w_copy: db "COPY",0
w_cp:   db "CP",0
w_chkdsk: db "CHKDSK",0
w_format: db "FORMAT",0

; wordeq: HL = texto, DE = palabra (mayusculas, 0). Z si coincide y
; despues viene espacio o fin; HL queda despues de la palabra
wordeq: push hl
.l:     ld a,(de)
        or a
        jr z,.end
        ld a,(hl)
        call upper
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,.no
        inc hl
        inc de
        jr .l
.end:   ld a,(hl)
        or a
        jr z,.yes
        cp ' '
        jr nz,.no
.yes:   pop af                  ; descarta
        xor a
        ret
.no:    pop hl
        or 1
        ret

; ---------------------------------------------------------------- DIR
c_dir:  call pg_on
        ld hl,(ARGP)
        ld de,FCB
        call parse
        ld a,(FCB+1)
        cp ' '
        jr nz,.pat
        ld hl,FCB+1
        ld b,11
.q:     ld (hl),'?'
        inc hl
        djnz .q
.pat:   ld a,(FCB+9)
        cp ' '
        jr nz,.p2
        ld a,(FCB+10)
        cp ' '
        jr nz,.p2
        ld hl,FCB+9
        ld (hl),'?'
        inc hl
        ld (hl),'?'
        inc hl
        ld (hl),'?'
.p2:    xor a
        ld (FCB+12),a
        call setdma
        xor a
        ld (COL),a
        ld hl,0
        ld (CNT),hl
        ld c,17
.sl:    ld de,FCB
        call BDOS
        cp 0FFh
        jr z,.end
        ; entrada en DMA + A*32
        rrca
        rrca
        rrca
        ld e,a
        ld d,0
        ld hl,DMA
        add hl,de
        push hl
        ld a,(COL)
        or a
        jr z,.first
        ld a,' '
        call putc
        ld a,':'
        call putc
        jr .sep
.first: ld a,(FCB)
        or a
        jr nz,.dd
        ld a,(DRV)
        inc a
.dd:    add a,'A'-1
        call putc
        ld a,':'
        call putc
.sep:   ld a,' '
        call putc
        pop hl
        inc hl
        ld b,8
.n:     ld a,(hl)
        and 7Fh
        call putc
        inc hl
        djnz .n
        ld a,' '
        call putc
        ld b,3
.e:     ld a,(hl)
        and 7Fh
        call putc
        inc hl
        djnz .e
        ld hl,(CNT)
        inc hl
        ld (CNT),hl
        ld a,(COL)
        inc a
        cp 4
        jr c,.c2
        call crlf
        xor a
.c2:    ld (COL),a
        ld c,18
        jr .sl
.end:   ld a,(COL)
        or a
        call nz,crlf
        ld hl,(CNT)
        ld a,h
        or l
        jr nz,.cnt
        ld hl,s_nofile
        jp puts_nl
.cnt:   call pdec
        ld hl,s_files
        jp puts_nl

setdma: ld c,26
        ld de,DMA
        jp BDOS

; ---------------------------------------------------------------- TYPE
c_type: call pg_on
        ld hl,(ARGP)
        ld de,FCB
        call parse
        call setdma
        xor a
        ld (FCB+12),a
        ld (FCB+32),a
        ld c,15
        ld de,FCB
        call BDOS
        cp 0FFh
        jp z,err_nf
.r:     ld a,(PGABT)
        or a
        ret nz
        ld c,20
        ld de,FCB
        call BDOS
        or a
        ret nz
        ld hl,DMA
        ld b,128
.c:     push hl                 ; los imprimibles seguidos, de una vez (putn);
        ld de,0                 ; el resto de a uno con putc (BDOS 2: tabs,
.s:     ld a,(hl)               ; CR, LF y la pausa de [PAGE])
        cp ' '
        jr c,.se
        cp 7Fh
        jr nc,.se
        inc hl
        inc e
        djnz .s
.se:    ex (sp),hl              ; HL = el comienzo del tramo
        ld a,e
        or a
        push bc
        call nz,putn
        pop bc
        pop hl
        ld a,b
        or a
        jr z,.r                 ; se acabo el registro
        ld a,(hl)
        cp 1Ah
        ret z
        push hl
        push bc
        call putc
        pop bc
        pop hl
        inc hl
        djnz .c
        jr .r

; ---------------------------------------------------------------- ERA
c_era:  ld hl,(ARGP)
        ld a,(hl)
        or a
        jp z,err_arg
        ld de,FCB
        call parse
        ld c,19
        ld de,FCB
        call BDOS
nf_chk: cp 0FFh
        ret nz
        ld a,h                  ; un error de CP/M 3 (R/O): ya lo dijo la BDOS
        or a
        ret nz
        jp err_nf

; ---------------------------------------------------------------- REN nuevo=viejo
c_ren:  ld hl,(ARGP)
        ld de,FCB2
        call parse              ; nuevo
        ld a,(hl)
        cp '='
        jp nz,err_arg
        inc hl
        ld de,FCB
        call parse              ; viejo
        ld hl,FCB2
        ld de,FCB+16
        ld bc,16
        ldir
        ld c,23
        ld de,FCB
        call BDOS
        jr nf_chk

; ---------------------------------------------------------------- USER
c_user: ld hl,(ARGP)
        call getnum
        jp c,err_arg
        ld a,l
        cp 16
        jp nc,err_arg
        ld e,a
        ld c,32
        jp BDOS

; ---------------------------------------------------------------- PS
c_ps:   ld hl,s_pshdr
        call puts_nl
        call setdma
        ld b,0
.l:     push bc
        ld e,b
        ld c,Z_PINFO
        call BDOS
        ld a,l
        or a
        jr z,.n
        call ps_line
.n:     pop bc
        inc b
        ld a,b
        cp NPROC
        jr c,.l
        ret

ps_line:
        ld ix,DMA
        ld l,(ix+P_PID)
        ld h,0
        call pdec5
        ld l,(ix+P_PPID)
        ld h,0
        call pdec5
        ld a,' '
        call putc
        call putc
        ld a,(ix+P_STATE)
        ld hl,s_st
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        call putc
        bit PF_BG,(ix+P_FLAGS)
        ld a,' '
        jr z,$+4
        ld a,'&'
        call putc
        ld a,' '
        call putc
        call putc
        ld a,(ix+P_TTY)
        add a,'0'
        call putc
        ld a,' '
        call putc
        ; memoria: paginas de RAM * 16
        ld a,(ix+P_NPG)
        or a
        jr nz,.pg
        ld a,1                  ; los de la flash: solo la pagina alta
.pg:    ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        call pdec5
        ld a,'K'
        call putc
        ; tiempo de CPU en segundos (tics / 120)
        ld l,(ix+P_TICKS)
        ld h,(ix+P_TICKS+1)
        ld e,(ix+P_TICKS+2)
        ld a,TICKHZ
        call div24              ; E:HL / A
        call pdec6
        ld a,'s'
        call putc
        ld a,' '
        call putc
        call putc
        ld b,8
        push ix
        pop hl
        ld de,P_NAME
        add hl,de
.nm:    ld a,(hl)
        call putc
        inc hl
        djnz .nm
        jp crlf

s_st:   db "-RSZ"

; ---------------------------------------------------------------- KILL / FG
c_kill: ld hl,(ARGP)
        call getnum
        jp c,err_arg
        ld e,l
        ld c,Z_KILL
        call BDOS
        or a
        ret z
        ld hl,s_nopid
        jp puts_nl

c_fg:   ld hl,(ARGP)
        call getnum
        jp c,err_arg
        ld a,l
        ld (TMP),a
        ld e,l
        ld c,Z_SETFG
        call BDOS
        ld a,h
        and l
        inc a
        jr z,.np
        ld a,(TMP)
        ld e,a
        ld c,Z_WAIT
        call BDOS
        ret
.np:    ld hl,s_nopid
        jp puts_nl

; ---------------------------------------------------------------- MEM
c_mem:  call setdma
        ld c,Z_SYS
        call BDOS
        ld ix,DMA
        ld hl,s_mram
        call puts
        ld a,(ix+4)
        sub (ix+3)
        inc a
        call pkb                ; paginas * 16 KB
        ld hl,s_mfree
        call puts
        ld a,(ix+5)
        call pkb
        ld hl,s_mcache
        call puts
        ld a,(ix+6)
        call pkb
        ld hl,s_mproc
        call puts
        ld a,(ix+4)
        sub (ix+3)
        inc a
        sub (ix+5)
        sub (ix+6)
        call pkb
        call crlf
        ; aciertos de la cache y la SD (E = 1: los 24 bytes)
        ld e,1
        ld c,Z_CSTAT
        call BDOS
        ld hl,s_hits
        call puts
        ld hl,(DMA)
        call pdec
        ld hl,s_miss
        call puts
        ld hl,(DMA+4)
        call pdec
        call crlf
        ; la SD desde el MEM anterior: bloques y vueltas de espera (cstat
        ; las pone en 0; desde la 1.0.3)
        ld hl,s_sdrd
        call puts
        ld hl,(DMA+8)
        call pdec
        ld hl,s_sdwt
        call puts
        ld hl,(DMA+16)
        call pdec
        ld hl,s_sdwr
        call puts
        ld hl,(DMA+12)
        call pdec
        ld hl,s_sdbs
        call puts
        ld hl,(DMA+20)
        call pdec
        ld a,')'
        call putc
        jp crlf

pkb:    ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        call pdec
        ld hl,s_kb
        jp puts

; DF: es el programa H:DF (con la tabla de cada unidad). Si no esta (ZOS en
; la flash: DF.COM vive en el disco 152), el shell hace uno igual:
; Drive / Size / Used / Free / Use% / Files / Device, de las unidades dadas
; (HL = "B: C: ...") o de todas las montadas
w_dfn:  db 0,"DF         "
df_int: call skipsp
        ld de,0                 ; DE: las unidades pedidas (bit 0 = A:)
.ar:    ld a,(hl)
        or a
        jr z,.ae
        call upper
        sub 'A'
        jp c,.use
        cp 16
        jp nc,.use
        inc hl
        ld c,a
        ld a,(hl)
        cp ':'
        jp nz,.use
        inc hl
        push hl
        ld hl,1
        ld b,c
        inc b
        jr .s1
.s0:    add hl,hl
.s1:    djnz .s0
        ld a,l
        or e
        ld e,a
        ld a,h
        or d
        ld d,a
        pop hl
        call skipsp
        jr .ar
.ae:    ld (CK_X),de
        ld c,25
        call BDOS
        ld (CK_OLD),a
        ld hl,s_dfh
        call puts_nl
        xor a
        ld (CK_D),a
.dl:    ld a,(CK_D)
        cp 16
        jp nc,.fin
        call setdma             ; montada?
        ld a,(CK_D)
        ld e,a
        ld c,Z_DINFO
        call BDOS
        ld hl,(CK_X)
        ld a,h
        or l
        ld a,(DMA)
        jr nz,.pedida
        or a
        jp z,.nx                ; sin pedir: solo las montadas
        jr .una
.pedida:
        push af
        ld a,(CK_D)
        ld b,a
        inc b
        ld hl,(CK_X)
.pb:    srl h
        rr l
        djnz .pb
        pop bc                  ; B = el tipo
        jp nc,.nx               ; no se pidio
        ld a,b
        or a
        jr nz,.una
        call df_drv
        ld hl,s_nomnt
        call puts_nl
        jp .nx
.una:   ld a,(DMA)              ; el dispositivo, antes de que el DMA se use
        ld (CK_DPB+14),a
        ld a,(DMA+1)
        ld (CK_BAD),a
        ld a,(DMA+3)            ; el disco de la SD: sector / 8192
        rlca
        rlca
        rlca
        and 7
        ld e,a
        ld a,(DMA+4)
        add a,a
        add a,a
        add a,a
        or e
        ld l,a
        ld a,(DMA+4)
        rlca
        rlca
        rlca
        and 7
        ld h,a
        ld (CK_BLK),hl          ; el disco
        ld a,(CK_D)
        ld e,a
        ld c,14
        call BDOS
        ld c,31
        call BDOS               ; HL = DPB
        ld de,CK_DPB
        ld bc,14
        ldir
        ld c,27
        call BDOS               ; HL = mapa de bloques
        ld de,(CK_DPB+5)        ; DSM
        inc de                  ; DE = bloques
        ld (CK_TOT),de
        ld bc,0                 ; BC = usados
.al:    ld a,(hl)
        inc hl
        push hl
        ld h,8
.ab:    rla
        jr nc,.ab0
        inc bc
.ab0:   dec de
        ld l,a
        ld a,d
        or e
        ld a,l
        jr z,.abf
        dec h
        jr nz,.ab
        pop hl
        jr .al
.abf:   pop hl
        ld (CK_USED),bc
        ; archivos: las primeras extensiones, de todos los usuarios
        ld hl,0
        ld (CK_FIL),hl
        ld hl,FCB
        ld (hl),'?'
        ld d,h
        ld e,l
        inc de
        ld bc,14
        ldir
        call setdma
        ld c,17
.fs:    ld de,FCB
        call BDOS
        cp 0FFh
        jr z,.fe
        rrca
        rrca
        rrca
        ld e,a
        ld d,0
        ld ix,DMA
        add ix,de
        ld a,(ix+0)
        cp 32
        jr nc,.fn
        ld a,(CK_DPB+4)
        cpl
        and (ix+12)
        or (ix+14)
        jr nz,.fn
        ld hl,(CK_FIL)
        inc hl
        ld (CK_FIL),hl
.fn:    ld c,18
        jr .fs
.fe:    call df_drv
        ld a,(CK_DPB+2)         ; KB por bloque: 2^(BSH-3)
        sub 3
        ld (CK_DPB+13),a
        ld hl,(CK_TOT)
        call df_kb              ; tamano
        ld hl,(CK_USED)
        call df_kb              ; usado
        ld hl,(CK_TOT)
        ld de,(CK_USED)
        or a
        sbc hl,de
        call df_kb              ; libre
        ; % : usados * 100 / bloques, con los dos achicados a 8 bits
        ld hl,(CK_TOT)
        ld de,(CK_USED)
.pc:    ld a,h
        or a
        jr z,.pc1
        srl h
        rr l
        srl d
        rr e
        jr .pc
.pc1:   ld a,l
        or a
        jr z,.pc2
        push af
        ex de,hl
        ld d,h
        ld e,l
        add hl,hl               ; *100 = *64 + *32 + *4
        add hl,hl
        push hl
        add hl,hl
        add hl,hl
        add hl,hl
        push hl
        add hl,hl
        pop de
        add hl,de
        pop de
        add hl,de
        pop af
        ld e,0
        call div24
.pc2:   ld a,' '
        call putc
        call putc
        call pdec3
        ld a,'%'
        call putc
        ld a,' '
        call putc
        call putc
        ld hl,(CK_FIL)
        call pdec5
        ld a,' '
        call putc
        call putc
        ld a,(CK_DPB+14)        ; el dispositivo
        ld hl,s_dflash
        cp 2
        jr z,.dv
        ld hl,s_dram
        cp 3
        jr z,.dv
        ld hl,s_sd
        call puts
        ld a,(CK_BAD)
        ld l,a
        ld h,0
        call pdec
        ld a,':'
        call putc
        ld hl,(CK_BLK)
        call pdec
        call crlf
        jr .nx
.dv:    call puts_nl
.nx:    ld hl,CK_D
        inc (hl)
        jp .dl
.fin:   ld a,(CK_OLD)
        ld e,a
        ld c,14
        jp BDOS
.use:   ld hl,s_dfu
        jp puts_nl
df_drv: ld a,(CK_D)
        add a,'A'
        call putc
        ld a,':'
        call putc
        ld a,' '
        call putc
        jp putc
; df_kb: HL bloques -> en KB, de 9 con la K
df_kb:  ld a,(CK_DPB+13)
        or a
        jr z,.k1
        ld b,a
.k0:    add hl,hl
        djnz .k0
.k1:    ld c,8
        call pdw
        ld a,'K'
        jp putc
pdec3:  ld c,3                  ; HL con espacios hasta 3
        jp pdw

c_sync: ld c,Z_SYNC
        jp BDOS

; ---------------------------------------------------------------- DATE
; DATE              muestra la fecha (hora local del DS1307)
; DATE AAAA-MM-DD HH:MM:SS  la cambia
c_date: ld hl,(ARGP)
        ld a,(hl)
        or a
        jp nz,.set
        call setdma
        ld c,Z_GETT
        call BDOS
        inc l
        jp z,err_rtc
        ld a,0Ch                ; el formato de SETDEF: 0 [US], 1 [UK], 2 [YMD]
        call scbget
        cp 1
        jr z,.uk
        jr c,.us
        call pyear
        ld a,'-'
        call putc
        ld a,(DMA+5)
        call pbcd
        ld a,'-'
        call putc
        ld a,(DMA+4)
        call pbcd
        jr .tm
.us:    ld a,(DMA+5)            ; MM/DD/AAAA
        call pbcd
        ld a,'/'
        call putc
        ld a,(DMA+4)
        jr .yr
.uk:    ld a,(DMA+4)            ; DD/MM/AAAA
        call pbcd
        ld a,'/'
        call putc
        ld a,(DMA+5)
.yr:    call pbcd
        ld a,'/'
        call putc
        call pyear
.tm:    ld a,' '
        call putc
        ld a,(DMA+2)
        and 3Fh
        call pbcd
        ld a,':'
        call putc
        ld a,(DMA+1)
        call pbcd
        ld a,':'
        call putc
        ld a,(DMA)
        and 7Fh
        call pbcd
        ld hl,s_utc
        jp puts_nl
.set:   ; AAAA-MM-DD HH:MM:SS
        inc hl
        inc hl                  ; "20"
        call bcd2
        ld (DMA+6),a
        inc hl
        call bcd2
        ld (DMA+5),a
        inc hl
        call bcd2
        ld (DMA+4),a
        inc hl
        call bcd2
        ld (DMA+2),a
        inc hl
        call bcd2
        ld (DMA+1),a
        inc hl
        call bcd2
        ld (DMA),a
        ld a,1
        ld (DMA+3),a
        call setdma
        ld c,Z_SETT
        call BDOS
        inc l
        jp z,err_rtc
        ret

pyear:  ld a,'2'
        call putc
        ld a,'0'
        call putc
        ld a,(DMA+6)
        jp pbcd

bcd2:   ld a,(hl)
        sub '0'
        rlca
        rlca
        rlca
        rlca
        ld b,a
        inc hl
        ld a,(hl)
        sub '0'
        or b
        inc hl
        ret

pbcd:   push af
        rrca
        rrca
        rrca
        rrca
        and 0Fh
        add a,'0'
        call putc
        pop af
        and 0Fh
        add a,'0'
        jp putc

; ---------------------------------------------------------------- UPTIME
c_uptime:
        call setdma
        ld c,Z_SYS
        call BDOS
        ld hl,s_up
        call puts
        ; segundos en DMA+12 (los 3 bytes bajos)
        ld hl,(DMA+12)
        ld a,(DMA+14)
        ld e,a
        ld a,60
        call div24              ; E:HL = minutos, A = segundos
        ld (TMP),a
        ld a,60
        call div24
        ld (TMP+1),a            ; minutos
        ; HL = horas
        call pdec
        ld a,':'
        call putc
        ld a,(TMP+1)
        call p2d
        ld a,':'
        call putc
        ld a,(TMP)
        call p2d
        ; carga: tics ociosos del ultimo segundo
        ld hl,s_cpu
        call puts
        ld hl,(DMA+16)
        ld a,TICKHZ
        sub l
        jr nc,$+3
        xor a
        ; a = ocupados (0-120): % = a*5/6
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; *5
        ld a,6
        ld e,0
        call div24
        call pdec
        ld a,'%'
        call putc
        jp crlf

p2d:    ld l,a
        ld h,0
        cp 10
        jr nc,.n
        push hl
        ld a,'0'
        call putc
        pop hl
.n:     jp pdec

; ---------------------------------------------------------------- MOUNT d: n [card]
c_mount:
        ld hl,(ARGP)
        ld a,(hl)
        or a
        jr z,.show
        call upper
        sub 'A'
        cp 16
        jp nc,err_drv
        ld (DMA),a
        inc hl
        ld a,(hl)
        cp ':'
        jp nz,err_arg
        inc hl
        call skipsp
        ld a,1
        ld (DMA+1),a
        call getnum
        jp c,err_arg
        ld (DMA+3),hl
        xor a
        ld (DMA+2),a
        ld hl,(ARGP)
        ld a,(hl)
        or a
        jr z,.go
        call getnum
        jp c,err_arg
        ld a,l
        ld (DMA+2),a
.go:    ld a,h
        or l
        jr nz,.go2
        ld a,(DMA+3)
        or a
        jr nz,.go2
        xor a
        ld (DMA+1),a            ; disco 0: sin disco
.go2:   call setdma
        ld c,Z_MOUNT
        jp BDOS
.show:  ; el mapa de unidades
        ld b,0
.s:     push bc
        call setdma
        pop bc
        push bc
        ld e,b
        ld c,Z_DINFO
        call BDOS
        pop bc
        ld a,(DMA)
        or a
        jr z,.sn
        push bc
        ld a,b
        add a,'A'
        call putc
        ld a,':'
        call putc
        ld a,' '
        call putc
        ld a,(DMA)
        cp 2
        jr z,.fl
        cp 3
        jr z,.ram
        ld hl,s_sd
        call puts
        ld a,(DMA+1)
        add a,'0'
        call putc
        ld a,':'
        call putc
        ; disco = base >> 13
        ld hl,(DMA+3)           ; bytes 1 y 2 de la base
        ld a,h
        ld b,5
.sh:    srl a
        rr l
        djnz .sh
        ld h,a
        ld a,l
        ld l,a
        ; (base>>8)>>5
        call pdec
        jr .se
.fl:    ld hl,s_flash
        call puts
        jr .se
.ram:   ld hl,s_ram
        call puts
.se:    call crlf
        pop bc
.sn:    inc b
        ld a,b
        cp 16
        jr c,.s
        ret

c_cls:  ld hl,s_cls
        jp puts

c_ver:  ld hl,s_hello
        jp puts

c_help: call pg_on
        ld hl,s_help
        jp puts

c_sleep:
        ld hl,(ARGP)
        call getnum
        jp c,err_arg
.l:     ld a,h                  ; de a 500 s como mucho (60000 tics)
        or l
        ret z
        ld de,500
        or a
        sbc hl,de
        jr nc,.big
        add hl,de
        ex de,hl
        ld hl,0
        jr .s
.big:   ; DE = 500, HL = lo que sigue
.s:     push hl                 ; lo que queda
        ld h,d
        ld l,e
        ld b,TICKHZ-1           ; segundos * 120
.m:     add hl,de
        djnz .m
        ex de,hl
        ld c,Z_SLEEP
        call BDOS
        pop hl
        jr .l

; ---------------------------------------------------------------- TIME orden
; mide cuanto tarda una orden (interna o programa)
c_time: ; la redireccion es de la orden, no de TIME: el shell la deshace (el
        ; tiempo sale en la consola) y la orden la vuelve a llevar en LINE
        ld a,(RFL)
        and 6
        jr z,.nr
        ld c,Z_UNRED
        call BDOS
.nr:    ; la orden: lo que sigue a TIME pasa al principio de LINE
        ld hl,(ARGP)
        ld de,TLINE
        call strcpy
        dec de                  ; al 0
        ld a,(RFL)
        bit 2,a
        jr z,.no_in
        ld hl,s_tin             ; " <" y el nombre
        call strcpy
        dec de
        ld hl,INN
        call strcpy
        dec de
.no_in: ld a,(RFL)
        bit 1,a
        jr z,.no_out
        ld hl,s_tout            ; " >" (o " >>") y el nombre
        bit 3,a
        jr z,.o1
        ld hl,s_tapp
.o1:    call strcpy
        dec de
        ld hl,OUTN
        call strcpy
.no_out:
        call getticks
        ld (T0),hl
        ld a,e
        ld (T0+2),a
        xor a                   ; la orden, sola (sin '&' ni '|': esos ya los
        ld (RFL),a              ; separo el shell antes de llegar a TIME)
        ld hl,TLINE
        call exec1
        call getticks           ; E:HL - T0
        ld bc,(T0)
        or a
        sbc hl,bc
        ld a,(T0+2)
        ld b,a
        ld a,e
        sbc a,b
        ld e,a
        ld hl,s_real
        push de
        push hl
        call getticks
        pop hl
        call puts
        pop de
        ; (recalcula: E:HL de nuevo)
        call getticks
        ld bc,(T0)
        or a
        sbc hl,bc
        ld a,(T0+2)
        ld b,a
        ld a,e
        sbc a,b
        ld e,a
        ld a,TICKHZ
        call div24              ; E:HL segundos, A tics
        push af
        call pdec
        ld a,'.'
        call putc
        pop af
        ; centesimas = tics * 100 / 120 = tics * 5 / 6
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld e,0
        ld a,6
        call div24
        ld a,l
        call p2d
        ld a,'s'
        call putc
        jp crlf

; getticks: E:HL = tics desde el arranque
getticks:
        call setdma
        ld c,Z_SYS
        call BDOS
        ld hl,(DMA+8)
        ld a,(DMA+10)
        ld e,a
        ret

; ---------------------------------------------------------------- TOP
; procesos y memoria, cada segundo, hasta que se presiona una tecla
c_top:  ld hl,s_cls
        call puts
.l:     ld hl,s_home
        call puts
        ld hl,s_topt
        call puts
        call c_uptime
        call c_mem
        call c_ps
        ld hl,s_eos
        call puts
        ; un segundo, mirando el teclado cada decimo
        ld b,10
.w:     push bc
        ld c,11
        call BDOS
        pop bc
        or a
        jr nz,.key
        push bc
        ld de,TICKHZ/10
        ld c,Z_SLEEP
        call BDOS
        pop bc
        djnz .w
        jr .l
.key:   ld c,6
        ld e,0FFh
        call BDOS
        ret

; ---------------------------------------------------------------- RAMDISK
; RAMDISK         muestra G:
; RAMDISK n       G: con n KB de RAM (multiplo de 16; 0 lo quita)
c_ramdisk:
        ld hl,(ARGP)
        ld a,(hl)
        or a
        jr z,.show
        call getnum
        jp c,err_arg
        ; KB / 16
        ld a,l
        and 0Fh
        jr z,.r16
        ld de,16
        add hl,de               ; redondea hacia arriba
.r16:
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld e,l
        ld c,Z_RAMD
        call BDOS
        ld a,h
        and l
        inc a
        jr z,.nomem
        ld a,h
        or l
        jr z,.off
        push hl
        ld hl,s_rdg
        call puts
        pop hl
        call pdec
        ld hl,s_kb
        jp puts_nl
.off:   ld hl,s_rdoff
        jp puts_nl
.nomem: ld hl,s_e2
        jp puts_nl
.show:  ld e,6
        ld c,Z_DFREE
        call setdma
        ld e,6
        ld c,Z_DINFO
        call BDOS
        ld a,(DMA)
        cp 3
        jr nz,.off
        ld e,6
        ld c,Z_DFREE
        call BDOS
        push hl
        ld hl,s_rdg2
        call puts
        pop hl
        call pdec
        ld hl,s_kbfree
        jp puts_nl

; ---------------------------------------------------------------- BAUD
; BAUD             velocidades guardadas
; BAUD A|B rate    cambia una (y la guarda en la NVRAM)
c_baud: ld hl,(ARGP)
        ld a,(hl)
        or a
        jr z,.show
        call upper
        sub 'A'
        cp 2
        jp nc,err_arg
        ld (TMP),a
        inc hl
        call skipsp
        ; busca la velocidad en la tabla
        ld de,rates
        ld b,0
.f:     ld a,(de)
        or a
        jp z,err_arg
        push hl
        push de
        call streq
        pop de
        pop hl
        jr z,.got
.sk:    ld a,(de)
        inc de
        or a
        jr nz,.sk
        inc b
        jr .f
.got:   ld a,(TMP)
        ld e,a
        ld d,b
        ld c,Z_BAUD
        jp BDOS
.show:  call setdma
        ld c,Z_NVRD
        call BDOS
        ld b,0
.ch:    push bc
        ld a,b
        add a,'A'
        call putc
        ld a,':'
        call putc
        ld a,' '
        call putc
        pop bc
        push bc
        ld e,b
        ld d,0
        ld hl,DMA+1
        add hl,de
        ld a,(hl)               ; WR4
        or a
        jr nz,$+4
        ld a,0C4h
        ld hl,rates             ; 230400
        cp 84h
        jr z,.pr
        call nxs                ; 115200
        cp 0C4h
        jr z,.pr
        ; x16 con el CTC: segun la constante
        ld a,(DMA+3)
        or a
        jr nz,$+4
        ld a,3
        ld c,a
        call nxs                ; 9600
        ld b,3
.ct:    ld a,c
        cp b
        jr z,.pr
        call nxs
        sla b
        ld a,b
        cp 192
        jr c,.ct
.pr:    call puts
        call crlf
        pop bc
        inc b
        ld a,b
        cp 2
        jr c,.ch
        ret
nxs:    push af
.l:     ld a,(hl)
        inc hl
        or a
        jr nz,.l
        pop af
        ret
; streq: HL texto (termina en espacio o 0), DE palabra -> Z si igual
streq:  ld a,(de)
        or a
        jr z,.e
        cp (hl)
        ret nz
        inc hl
        inc de
        jr streq
.e:     ld a,(hl)
        or a
        ret z
        cp ' '
        ret
rates:  db "230400",0,"115200",0,"9600",0,"4800",0,"2400",0,"1200",0,"600",0,"300",0,0

c_reboot:
        ld c,Z_BOOT
        jp BDOS

; ---------------------------------------------------------------- ZOS.RC y archivos .SUB
; al arrancar el shell de la consola 0: corre las ordenes de A:ZOS.RC
rc_run: ld c,Z_PID
        call BDOS
        ld a,h                  ; padre init y primera consola: el pid mas bajo
        or a
        ret nz
        ld a,l
        cp 1
        ret nz
        ld hl,s_rcname
        call try_sub
        ret

; SUBMIT archivo [parametros]
c_submit:
        ld hl,(ARGP)
        ld a,(hl)
        or a
        jp z,err_arg
        call try_sub
        ret nc
        jp err_nf

; try_sub: HL = "NOMBRE parametros". Busca NOMBRE.SUB (o con la extension dada)
; en la unidad dada, o en la actual y despues en H:, con el usuario actual y
; despues con el 0, como los programas. Si esta, corre sus lineas (con $0-$9
; cambiados por las palabras de HL) y vuelve con NC; si no, con carry.
; Se anidan hasta SUBMAX: el de afuera sigue despues del de adentro.
; try_subf: lo mismo, antes de buscar el programa (solo sin extension)
try_subf:
        ld a,1
        ld (SUBF),a
        call try_sub
        push af
        xor a
        ld (SUBF),a
        pop af
        ret
try_sub:
        ld (SUBHL),hl
        ld de,SFCB
        call parse
        ld a,(SFCB+1)           ; sin nombre o con comodines: no
        cp ' '
        scf
        ret z
        ld hl,SFCB+1
        ld b,11
.wq:    ld a,(hl)
        cp '?'
        scf
        ret z
        inc hl
        djnz .wq
        ld a,(SFCB+9)           ; sin extension: .SUB
        cp ' '
        jr z,.noex
        ld a,(SUBF)             ; con extension y antes del .COM: no
        or a
        scf
        ret nz
        jr .ext
.noex:
        ld hl,s_subext
        ld de,SFCB+9
        ld bc,3
        ldir
.ext:   ld c,32
        ld e,0FFh
        call BDOS
        ld (SUBU0),a            ; el usuario de ahora
        ld c,25
        call BDOS
        ld (SUBD0),a            ; la unidad de ahora
        ld a,(SFCB)
        or a
        jr z,.cur
        call .drv               ; unidad dada: solo esa
        jr .no
.cur:   ld a,(SUBD0)
        inc a
        call .drv
        ld a,(SUBD0)
        cp 7
        jr z,.no
        ld a,8                  ; despues H:
        call .drv
.no:    scf
        ret
; .drv: A = unidad (1 = A:); prueba con el usuario actual y con el 0
.drv:   ld (SFCB),a
        ld a,(SUBU0)
        call .usr
        ld a,(SUBU0)
        or a
        ret z
        xor a
        call .usr
        ret
.usr:   ld (SUBUT),a
        ld e,a
        ld c,32
        call BDOS
        xor a
        ld (SFCB+12),a
        ld (SFCB+32),a
        ld de,SFCB
        ld c,15
        call BDOS
        push af
        ld a,(SUBU0)
        ld e,a
        ld c,32
        call BDOS
        pop af
        cp 0FFh
        ret z
        pop hl                  ; esta: no se vuelve a .drv
        pop hl                  ; ni a try_sub
        ld a,18h                ; SETDEF [DISPLAY]: d:NOMBRE.SUB
        call scbget
        and 1
        call nz,sub_disp
        ld a,(SUBD)
        cp SUBMAX
        jr c,.ok
        ld hl,s_subdeep
        call puts_nl
        or a
        ret
.ok:    or a
        jr nz,.save
        ld (SUBAB),a            ; el primero: sin Ctrl-C de antes
        jr .top
.save:  ; guarda el que estaba corriendo
        dec a
        ld hl,SUBSAV
        jr z,.sv
        ld de,SUBCTX
        add hl,de
.sv:    ex de,hl                ; DE = lugar en SUBSAV
        ld hl,SCTX
        ld bc,SUBCTX
        ldir
.top:   ld hl,SFCB
        ld de,RCFCB
        ld bc,36
        ldir
        ld a,(SUBUT)
        ld (SUBUSR),a
        ld a,128
        ld (RCPOS),a
        ld hl,(SUBHL)           ; los parametros: las palabras de la orden
        call skipsp
        ld de,SUBARG
        ld bc,127
.ca:    ld a,(hl)
        ld (de),a
        or a
        jr z,.cae
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.ca
        xor a
        ld (de),a
.cae:   ld hl,SUBD
        inc (hl)
        call sub_loop
        ld hl,SUBD
        dec (hl)
        ld a,(hl)
        or a
        jr nz,.rest
        ld (SUBAB),a            ; afuera de todos: se olvida el Ctrl-C
        ld hl,XSON              ; y el XSUB
        or (hl)
        ret z                   ; (NC)
        ld (hl),0
        ld e,0
        ld c,Z_XSUB
        call BDOS
        or a
        ret
.rest:  ; vuelve el de afuera
        dec a
        ld hl,SUBSAV
        jr z,.rs
        ld de,SUBCTX
        add hl,de
.rs:    ld de,SCTX
        ld bc,SUBCTX
        ldir
        or a
        ret

; sub_loop: corre las lineas del archivo abierto en RCFCB
sub_loop:
.line:  ld a,(SUBAB)            ; un programa terminado con Ctrl-C: se para
        or a
        ret nz
        call sub_rdl
        ret c                   ; nada en la ultima linea
        call sub_exp            ; SLINE -> LINE, con los $n
        ld hl,LINE
        call skipsp
        ld a,(hl)
        or a
        jr z,.next
        cp ';'
        jr z,.next
        cp ':'                  ; como en CP/M 3: solo si el anterior no dio error
        jr nz,.go
        ld a,(LASTRC)
        or a
        jr nz,.next
        ld (hl),' '
.go:    call reap               ; los de segundo plano que terminaron: su
        call prompt             ; memoria vuelve ya, no al final del .SUB
        ld hl,LINE
        call puts
        call crlf
        call runch
.next:  ld a,(SUBEOF)
        or a
        ret nz
        jr .line

; sub_rdl: la linea siguiente del .SUB a SLINE (terminada en 0). Carry si
; el archivo se acabo sin nada; SUBEOF = 1 si es la ultima
sub_rdl:
        ld hl,SLINE
        ld (RCP),hl
.ch:    call rc_getc
        jr c,.eof
        cp LF
        jr z,.ch
        cp CR
        jr z,.run
        ld hl,(RCP)
        ld (hl),a
        inc hl
        ld (RCP),hl
        ld de,SLINE+LINEMAX
        or a
        sbc hl,de
        jr nz,.ch
        jr .run
.eof:   ld hl,(RCP)
        ld de,SLINE
        or a
        sbc hl,de
        ld a,1
        ld (SUBEOF),a
        scf
        ret z                   ; nada en la ultima linea
        jr .run1                ; la ultima, sin CR
.run:   xor a
        ld (SUBEOF),a
.run1:  ld hl,(RCP)
        ld (hl),0
        or a
        ret

; xs_feed: un programa pidio una linea (XSUB): la siguiente del .SUB, o
; nada si se acabo (entonces lee del teclado)
xs_feed:
        ld de,0
        ld a,(SUBD)
        or a
        jr z,.give
        ld a,(SUBEOF)
        or a
        jr nz,.give
        call sub_rdl
        ld de,0
        jr c,.give
        call sub_exp            ; con los $n, a LINE (la orden ya corre)
        ld de,LINE
.give:  ld c,Z_XLINE
        jp BDOS

; sub_disp: d:NOMBRE.SUB del .SUB que se va a correr (SFCB)
sub_disp:
        ld a,(SFCB)
        add a,'A'-1
        call putc
        ld a,':'
        call putc
        ld hl,SFCB+1
        ld b,11
.n:     ld a,b
        cp 3
        jr nz,.n1
        ld a,'.'
        call putc
.n1:    ld a,(hl)
        and 7Fh
        cp ' '
        push bc
        push hl
        call nz,putc
        pop hl
        pop bc
        inc hl
        djnz .n
        jp crlf

; ---------------------------------------------------------------- PROTECT
; PROTECT d: ON|OFF [clave]: las claves de CP/M 3 en d: (bit 7 de la
; etiqueta, con la BDOS 100). El SET de CP/M 3 escribe la etiqueta por la
; BIOS y su [PROTECT=ON] no pone ese bit. La clave es la de la etiqueta, si
; tiene (SET d:[PASSWORD=...])
c_prot: call drvarg
        jp c,err_arg
        ld (CK_D),a
        inc hl                  ; despues de "d:"
        inc hl
        call skipsp
        ld a,(hl)
        call upper
        cp 'O'
        jp nz,err_arg
        inc hl
        ld a,(hl)
        call upper
        ld b,80h                ; ON
        cp 'N'
        jr z,.o1
        ld b,0
        cp 'F'
        jp nz,err_arg
.o2:    inc hl                  ; OFF
        ld a,(hl)
        call upper
        cp 'F'
        jr z,.o2
        dec hl
.o1:    inc hl
        ld a,b
        ld (CK_OLD),a
        call skipsp
        push hl                 ; la clave: a DMA (0-7 y 8-15), en blancos
        ld hl,DMA
        ld b,16
.cl:    ld (hl),' '
        inc hl
        djnz .cl
        pop hl
        ld de,DMA
        ld b,8
.cp:    ld a,(hl)
        or a
        jr z,.ce
        cp ' '
        jr z,.ce
        call upper
        ld (de),a
        inc hl
        inc de
        djnz .cp
.ce:    ld hl,DMA               ; la nueva = la misma
        ld de,DMA+8
        ld bc,8
        ldir
        ; la etiqueta que hay: una busqueda de todo en esa unidad
        ld c,25
        call BDOS
        ld (TMP),a
        ld a,(CK_D)
        ld e,a
        ld c,14
        call BDOS
        ld de,TDMA              ; las entradas van a TDMA (DMA tiene la clave)
        ld c,26
        call BDOS
        ld hl,FCB
        ld (hl),'?'
        inc hl
        ld b,15
.q:     ld (hl),'?'
        inc hl
        djnz .q
        ld de,FCB
        ld c,17
.s:     call BDOS
        cp 0FFh
        jr z,.nol
        add a,a                 ; *32
        add a,a
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,TDMA
        add hl,de
        ld a,(hl)
        cp 20h
        jr z,.lbl
        ld c,18
        ld de,FCB
        jr .s
.nol:   ld hl,s_nolbl           ; sin etiqueta: una nueva, "LABEL"
        ld de,FCB+1
        ld bc,11
        ldir
        xor a
        jr .set
.lbl:   inc hl
        ld de,FCB+1
        ld bc,11
        ldir
        ld a,(hl)               ; su byte
.set:   and 7Fh
        and 0FEh                ; (bit 0 en el FCB: poner clave nueva: no)
        ld b,a
        ld a,(CK_OLD)
        or b
        ld (FCB+12),a
        ld a,(CK_D)
        inc a
        ld (FCB),a
        ld a,(TMP)              ; la unidad de antes
        ld e,a
        ld c,14
        call BDOS
        call setdma             ; DMA: la clave
        ld de,FCB
        ld c,100
        call BDOS
        cp 0FFh
        ret nz
        ld a,h
        cp 7                    ; clave equivocada: ya lo dijo la BDOS
        ret z
        ld hl,s_eprot
        jp puts_nl

; c_xsub: XSUB (en un .SUB)
c_xsub: ld a,(SUBD)
        or a
        ld hl,s_xsub
        jp z,puts_nl
        ld a,1
        ld (XSON),a
        ld e,a
        ld c,Z_XSUB
        jp BDOS

; sub_exp: SLINE -> LINE: $0-$9 la palabra n de SUBARG (0 = el nombre), $$ = $
sub_exp:
        ld hl,SLINE
        ld de,LINE
.c:     ld a,(hl)
        or a
        jr z,.e
        inc hl
        cp '$'
        jr nz,.put
        ld a,(hl)
        cp '$'
        jr z,.dl
        sub '0'
        cp 10
        jr nc,.dol
        inc hl
        push hl
        ld hl,SUBARG
        ld b,a
.w:     call skipsp
        ld a,b
        or a
        jr z,.cw
.sw:    ld a,(hl)               ; salta una palabra
        or a
        jr z,.nw
        cp ' '
        jr z,.nx
        inc hl
        jr .sw
.nx:    dec b
        jr .w
.cw:    ld a,(hl)               ; copia la palabra
        or a
        jr z,.nw
        cp ' '
        jr z,.nw
        ld (de),a
        inc hl
        call .inc
        jr .cw
.nw:    pop hl
        jr .c
.dl:    inc hl
.dol:   ld a,'$'
.put:   ld (de),a
        call .inc
        jr .c
.e:     ld (de),a
        ret
.inc:   push hl                 ; sin pasar del final de LINE
        ld hl,LINE+LINEMAX-1
        or a
        sbc hl,de
        pop hl
        ret z
        inc de
        ret

; rc_getc: siguiente caracter del archivo abierto en RCFCB -> A; carry al final
rc_getc:
        ld a,(RCPOS)
        cp 128
        jr c,.h
        ld c,32                 ; con el usuario del archivo
        ld e,0FFh
        call BDOS
        ld (SUBUT),a
        ld a,(SUBUSR)
        ld e,a
        ld c,32
        call BDOS
        ld de,RCBUF
        ld c,26
        call BDOS
        ld de,RCFCB
        ld c,20
        call BDOS
        push af
        ld a,(SUBUT)
        ld e,a
        ld c,32
        call BDOS
        pop af
        or a
        scf
        ret nz
        xor a
        ld (RCPOS),a
.h:     ld e,a
        ld d,0
        ld hl,RCBUF
        add hl,de
        inc a
        ld (RCPOS),a
        ld a,(hl)
        cp 1Ah
        scf
        ret z
        or a
        ret

; ---------------------------------------------------------------- errores
err_drv: ld hl,s_edrv
        jr puts_nl
err_nf: ld hl,s_enf
        jr puts_nl
err_arg: ld hl,s_earg
        jr puts_nl
err_rtc: ld hl,s_ertc
puts_nl: call puts
        jp crlf


; ---------------------------------------------------------------- COPY origen destino
; Copia con lecturas y escrituras de 16 registros (BDOS 44). El destino puede
; ser una unidad, un nombre, o un patron con '?' / '*' (COPY *.TXT B:*.BAK).
c_copy: ld hl,(ARGP)
        ld a,(hl)
        or a
        jp z,err_arg
        ld de,FCB2
        call parse              ; origen
        call skipsp
        ld a,(hl)
        or a
        jp z,err_arg
        ld de,FCB
        call parse              ; destino
        ; los nombres primero (copiar mueve la busqueda)
        call setdma
        ld hl,CLIST
        ld (CP_P),hl
        xor a
        ld (CP_N),a
        ld c,17
.s:     ld de,FCB2
        call BDOS
        cp 0FFh
        jr z,.se
        rrca
        rrca
        rrca
        ld l,a
        ld h,0
        ld de,DMA+1
        add hl,de
        ld de,(CP_P)
        ld b,11
.c:     ld a,(hl)
        and 7Fh
        ld (de),a
        inc hl
        inc de
        djnz .c
        ld (CP_P),de
        ld hl,CP_N
        inc (hl)
        ld a,(hl)
        cp CMAX
        jr nc,.se
        ld c,18
        jr .s
.se:    ld a,(CP_N)
        or a
        jp z,err_nf
        ld (CP_C),a
        ld hl,CLIST
        ld (CP_P),hl
.f:     call copy1
        jr c,.end
        ld hl,(CP_P)
        ld de,11
        add hl,de
        ld (CP_P),hl
        ld hl,CP_N
        dec (hl)
        jr nz,.f
        ld a,(CP_C)
        ld l,a
        ld h,0
        call pdec
        ld hl,s_copied
        call puts_nl
.end:   ld e,1
        ld c,44
        jp BDOS

; copy1: copia el archivo de CP_P. Carry si hay que parar
copy1:  ; origen
        ld hl,CFS
        ld a,(FCB2)
        call fcbclr
        ld hl,(CP_P)
        ld de,CFS+1
        ld bc,11
        ldir
        ; destino: el nombre de FCB, con '?' y blancos tomados del origen
        ld hl,CFD
        ld a,(FCB)
        call fcbclr
        ld a,(FCB+1)
        cp ' '
        ld hl,(CP_P)
        ld de,CFD+1
        ld bc,11
        jr nz,.pat
        ldir
        jr .dn
.pat:   ld ix,FCB+1
.pl:    ld a,(ix+0)
        cp '?'
        jr nz,.pk
        ld a,(hl)
.pk:    ld (de),a
        inc hl
        inc de
        inc ix
        dec c
        jr nz,.pl
.dn:    ; ¿el mismo archivo?
        ld a,(CFS)
        call realdrv
        ld b,a
        ld a,(CFD)
        call realdrv
        cp b
        jr nz,.go
        ld hl,CFS+1
        ld de,CFD+1
        ld b,11
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.go
        inc hl
        inc de
        djnz .cmp
        ld hl,s_esame           ; se salta (los demas se copian)
        call puts_nl
        ld hl,CP_C
        dec (hl)
        or a
        ret
.go:    ld hl,CFD               ; el nombre
        call pfcb
        call crlf
        ld c,15
        ld de,CFS
        call BDOS
        cp 0FFh
        ld hl,s_eopen
        jp z,.err
        ld c,19
        ld de,CFD
        call BDOS
        inc a                   ; FF con H = 0: no estaba
        jr nz,.mk
        ld a,h
        or a
        scf
        ret nz                  ; R/O o lo escribe otro: ya lo dijo la BDOS
.mk:    ld c,22
        ld de,CFD
        call BDOS
        cp 0FFh
        ld hl,s_edfull
        jp z,.err
        xor a
        ld (CP_EOF),a
.rd:    ; lee hasta CBREC registros
        ld hl,CBUF
        ld b,CBREC/16
        ld c,0
.r1:    push bc
        push hl
        ex de,hl
        ld c,26
        call BDOS
        ld e,16
        ld c,44
        call BDOS
        ld de,CFS
        ld c,20
        call BDOS
        pop de
        pop bc
        or a
        jr nz,.reof
        ld a,c
        add a,16
        ld c,a
        ld hl,16*128
        add hl,de
        djnz .r1
        jr .wr
.reof:  cp 1
        jr z,.r2
        ld hl,s_eread
        jr .werr
.r2:    ld a,h                  ; los que se leyeron
        rrca
        rrca
        rrca
        rrca
        and 0Fh
        add a,c
        ld c,a
        ld a,1
        ld (CP_EOF),a
.wr:    ; escribe C registros
        ld hl,CBUF
.w1:    ld a,c
        or a
        jr z,.wd
        cp 16
        jr c,.w2
        ld a,16
.w2:    ld b,a
        push bc
        push hl
        ld e,b
        ld c,44
        call BDOS
        pop de
        push de
        ld c,26
        call BDOS
        ld de,CFD
        ld c,21
        call BDOS
        pop hl
        pop bc
        or a
        ld de,s_ewrite
        jr nz,.werr2
        ld a,c
        sub b
        ld c,a
        ld de,128
.w3:    add hl,de
        djnz .w3
        jr .w1
.wd:    ld a,(CP_EOF)
        or a
        jp z,.rd
        ld c,16
        ld de,CFD
        call BDOS
        cp 0FFh
        ld hl,s_ewrite
        jr z,.err
        or a
        ret
.werr2: ex de,hl
.werr:  push hl                 ; no queda un archivo a medias
        ld c,16
        ld de,CFD
        call BDOS
        ld c,19
        ld de,CFD
        call BDOS
        pop hl
.err:   call puts_nl
        scf
        ret

; fcbclr: HL = FCB, A = unidad -> 36 bytes en cero con la unidad
fcbclr: push hl
        ld b,36
.z:     ld (hl),0
        inc hl
        djnz .z
        pop hl
        ld (hl),a
        ret

; realdrv: A = unidad del FCB (0 = la actual) -> A = 1-16
realdrv: or a
        ret nz
        push hl                 ; (pfcb sigue con HL: COPY sin unidad en el
        push bc                 ; destino mostraba basura en vez del nombre)
        ld c,25
        call BDOS
        pop bc
        pop hl
        inc a
        ret

; pfcb: HL = FCB -> "D:NOMBRE.EXT"
pfcb:   ld a,(hl)
        call realdrv
        add a,'A'-1
        call putc
        ld a,':'
        call putc
        inc hl
        ld b,8
        call .n
        ld a,(hl)
        cp ' '
        ret z
        ld a,'.'
        call putc
        ld b,3
.n:     ld a,(hl)
        inc hl
        cp ' '
        call nz,putc
        djnz .n
        ret

; drvarg: ARGP -> A = unidad 0-15. Carry si no se dio (A = la actual);
; Z en cero si la unidad no vale
drvarg: ld hl,(ARGP)
        call skipsp
        ld a,(hl)
        or a
        jr z,.cur
        inc hl
        ld a,(hl)
        dec hl
        cp ':'
        jr nz,.bad
        ld a,(hl)
        call upper
        sub 'A'
        cp 16
        jr nc,.bad
        or a                    ; NC
        ret
.cur:   ld c,25
        call BDOS
        scf
        ret
.bad:   ld a,0FFh
        scf
        ret

; ---------------------------------------------------------------- CHKDSK [d:]
c_chkdsk:
        call drvarg
        cp 0FFh
        jp z,err_drv
        ld (CK_D),a
        ld c,25
        call BDOS
        ld (CK_OLD),a
        ld a,(CK_D)
        ld e,a
        ld c,14
        call BDOS
        or a
        jp nz,.bdrv
        ld c,31
        call BDOS               ; HL = DPB
        ld de,CK_DPB
        ld bc,15
        ldir
        ld hl,(CK_DPB+5)        ; el mapa de bloques: hasta 4096
        ld a,h
        cp 10h
        jp nc,.bdrv
        ld hl,CLIST
        ld bc,511
        ld (hl),0
        ld d,h
        ld e,1
        ldir
        ld hl,0
        ld (CK_USED),hl
        ld (CK_FIL),hl
        ld (CK_BLK),hl
        ld (CK_BAD),hl
        ld (CK_X),hl
        ld (CK_TOT),hl
        ld a,(CK_DPB+9)         ; los bloques del directorio
        ld (CLIST),a
        ld a,(CK_DPB+10)
        ld (CLIST+1),a
        ; todas las entradas
        ld hl,FCB
        ld (hl),'?'
        ld d,h
        ld e,l
        inc de
        ld bc,14
        ldir
        call setdma
        ld c,17
.s:     ld de,FCB
        call BDOS
        cp 0FFh
        jp z,.done
        ld hl,(CK_TOT)
        inc hl
        ld (CK_TOT),hl
        rrca
        rrca
        rrca
        ld e,a
        ld d,0
        ld ix,DMA
        add ix,de
        ld a,(ix+0)
        cp 32
        jr nc,.nx               ; libre (E5) o etiqueta
        ld hl,(CK_USED)
        inc hl
        ld (CK_USED),hl
        ld a,(CK_DPB+4)         ; primera extension: un archivo
        cpl
        and (ix+12)
        or (ix+14)
        jr nz,.nf
        ld hl,(CK_FIL)
        inc hl
        ld (CK_FIL),hl
.nf:    ld a,(CK_DPB+6)         ; DSM > 255: punteros de 16 bits
        or a
        jr nz,.big
        ld b,16
.p8:    ld l,(ix+16)
        ld h,0
        call ck_blk
        inc ix
        djnz .p8
        jr .nx
.big:   ld b,8
.p16:   ld l,(ix+16)
        ld h,(ix+17)
        call ck_blk
        inc ix
        inc ix
        djnz .p16
.nx:    ld c,18
        jr .s
.done:  ld a,(CK_OLD)
        ld e,a
        ld c,14
        call BDOS
        ; informe
        ld a,(CK_D)
        add a,'A'
        call putc
        ld a,':'
        call putc
        ld a,' '
        call putc
        ld hl,(CK_FIL)
        call pdec
        ld hl,s_ck1
        call puts
        ld hl,(CK_USED)
        call pdec
        ld hl,s_ck2
        call puts
        ld hl,(CK_DPB+7)
        inc hl
        call pdec
        ld hl,s_ck3
        call puts_nl
        ; KB por bloque = (BLM+1)/8
        ld a,(CK_DPB+3)
        inc a
        rrca
        rrca
        rrca
        and 1Fh
        ld (CP_C),a
        ld a,' '
        call putc
        call putc
        call putc
        ld hl,(CK_BLK)
        call ck_kb
        call pdec
        ld hl,s_ck4
        call puts
        ld hl,(CK_DPB+5)        ; DSM+1 - usados - los del directorio
        inc hl
        ld de,(CK_BLK)
        or a
        sbc hl,de
        ld a,(CK_DPB+9)
        call ck_bits
        ld a,(CK_DPB+10)
        call ck_bits
        call ck_kb
        call pdec
        ld hl,s_ck5
        call puts
        ld a,(CP_C)
        ld l,a
        ld h,0
        call pdec
        ld hl,s_ck6
        call puts_nl
        ld hl,(CK_BAD)
        ld a,h
        or l
        jr z,.b1
        call pdec
        ld hl,s_ckbad
        call puts_nl
.b1:    ld hl,(CK_X)
        ld a,h
        or l
        jr z,.b2
        call pdec
        ld hl,s_ckx
        jp puts_nl
.b2:    ld hl,(CK_BAD)
        ld a,h
        or l
        ret nz
        ld hl,s_ckok
        jp puts_nl
.bdrv:  ld a,(CK_OLD)
        ld e,a
        ld c,14
        call BDOS
        jp err_drv

; ck_blk: HL = bloque de una entrada
ck_blk: ld a,h
        or l
        ret z
        push bc
        ld de,(CK_DPB+5)        ; > DSM?
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        jr nc,.in
        ld hl,(CK_BAD)
        inc hl
        ld (CK_BAD),hl
        pop bc
        ret
.in:    ld a,l                  ; bit 7-(b&7) del byte b/8
        and 7
        ld b,a
        ld a,80h
        jr z,.m1
.m:     rrca
        djnz .m
.m1:    ld c,a
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld de,CLIST
        add hl,de
        ld a,(hl)
        and c
        jr z,.new
        ld hl,(CK_X)
        inc hl
        ld (CK_X),hl
        pop bc
        ret
.new:   ld a,(hl)
        or c
        ld (hl),a
        ld hl,(CK_BLK)
        inc hl
        ld (CK_BLK),hl
        pop bc
        ret

; ck_bits: HL -= bits en A
ck_bits: ld b,8
.l:     rla
        jr nc,.n
        dec hl
.n:     djnz .l
        ret

; ck_kb: HL = bloques -> HL = KB
ck_kb:  ld a,(CP_C)
.l:     rrca
        ret c
        add hl,hl
        jr .l

; ---------------------------------------------------------------- FORMAT d:
c_format:
        call drvarg
        jp c,err_arg            ; la unidad, siempre explicita
        ld (CK_D),a
        ld hl,s_fmtq
        call puts
        ld a,(CK_D)
        add a,'A'
        call putc
        ld a,':'
        call putc
        ld hl,s_fmtq2
        call puts
.k:     call getc
        or a
        jr z,.k
        push af
        call putc
        call crlf
        pop af
        call upper
        cp 'Y'
        ret nz
        ld a,(CK_D)
        ld e,a
        ld c,Z_FMT
        call BDOS
        ld a,h
        and l
        inc a
        ld hl,s_efmt
        jp z,puts_nl
        ld a,(CK_D)
        add a,'A'
        call putc
        ld a,':'
        call putc
        ld hl,s_fmtok
        jp puts_nl

; ---------------------------------------------------------------- utilidades
putc:   push hl
        push de
        push bc
        push af
        ld e,a
        ld a,(PGABT)            ; cortado con ^C en la pausa
        or a
        jr nz,.x
        ld c,2
        call BDOS
        ld a,(PGON)
        or a
        jr z,.x
        pop af
        push af
        cp LF
        call z,pg_lf
.x:     pop af
        pop bc
        pop de
        pop hl
        ret

; putn: DE caracteres imprimibles desde HL, de una vez (BDOS 111: el nucleo
; los saca por c_run). Nada si se corto con ^C en la pausa
putn:   ld a,(PGABT)
        or a
        ret nz
        ld (PCCB),hl
        ld (PCCB+2),de
        ld de,PCCB
        ld c,111
        jp BDOS

; pg_on: TYPE, DIR, HELP. Con SETDEF [PAGE] (SCB+2Ch = 0) y la salida en la
; consola, paran cada (largo de la pantalla - 1) lineas
pg_on:  xor a
        ld (PGON),a
        ld (PGABT),a
        ld (PGCNT),a
        ld c,Z_STDIO
        call BDOS
        bit 0,l
        ret nz                  ; la salida va a un archivo
        ld a,2Ch
        call scbget
        or a
        ret nz
        ld a,1Ch                ; el largo de la pantalla
        call scbget
        cp 3
        ret c
        dec a
        ld (PGLEN),a
        ld a,1
        ld (PGON),a
        ret
pg_lf:  ld hl,PGCNT
        inc (hl)
        ld a,(PGLEN)
        cp (hl)
        ret nz
        ld (hl),0
        xor a
        ld (PGON),a
        ld hl,s_more
        call puts
        call getc
        push af
        ld hl,s_nomore
        call puts
        pop af
        cp 3                    ; ^C: lo que queda no sale
        jr nz,.go
        ld (PGABT),a
        ret
.go:    ld a,1
        ld (PGON),a
        ret
getc:   ld c,6
        ld e,0FDh
        jp BDOS
puts:   ld a,(hl)
        or a
        ret z
        call putc
        inc hl
        jr puts
crlf:   ld a,CR
        call putc
        ld a,LF
        jp putc
skipsp: ld a,(hl)
        cp ' '
        ret nz
        inc hl
        jr skipsp
strend: ld a,(hl)
        or a
        ret z
        inc hl
        jr strend
upper:  cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret

; getnum: HL = texto decimal -> HL = numero; ARGP = lo que sigue. Carry si no hay
getnum: call skipsp
        ld a,(hl)
        sub '0'
        cp 10
        ccf
        ret c
        ld de,0
.l:     ld a,(hl)
        sub '0'
        cp 10
        jr nc,.e
        push hl
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl               ; *10
        ld e,a
        ld d,0
        add hl,de
        ex de,hl
        pop hl
        inc hl
        jr .l
.e:     call skipsp
        ld (ARGP),hl
        ex de,hl
        or a
        ret

; utoa: HL -> NUMBUF (terminado en 0); NUMP al final
utoa:   ld de,NUMBUF
        ld (NUMP),de
        xor a
        ld (NUMZ),a
        ld de,-10000
        call .d
        ld de,-1000
        call .d
        ld de,-100
        call .d
        ld de,-10
        call .d
        ld a,l
        add a,'0'
        call .put
        ld hl,(NUMP)
        ld (hl),0
        ret
.d:     ld a,'0'-1
.d1:    inc a
        add hl,de
        jr c,.d1
        sbc hl,de
        cp '0'
        jr nz,.p
        ld b,a
        ld a,(NUMZ)
        or a
        ld a,b
        ret z
.p:     push af
        ld a,1
        ld (NUMZ),a
        pop af
.put:   push hl
        ld hl,(NUMP)
        ld (hl),a
        inc hl
        ld (NUMP),hl
        pop hl
        ret

; pdec: HL en decimal
pdec:   push de
        push bc
        call utoa
        ld hl,NUMBUF
        call puts
        pop bc
        pop de
        ret

; pdec5 / pdec6: con espacios a la izquierda
pdec5:  ld c,5
        jr pdw
pdec6:  ld c,6
pdw:    push bc
        call utoa
        pop bc
        ld hl,(NUMP)
        ld de,NUMBUF
        or a
        sbc hl,de
        ld a,c
        sub l
        jr c,.p
        jr z,.p
        ld b,a
.s:     ld a,' '
        call putc
        djnz .s
.p:     ld hl,NUMBUF
        jp puts

; div24: E:HL / A -> E:HL cociente, A resto
div24:  ld c,a
        ld b,24
        xor a
.l:     add hl,hl
        rl e
        rla
        jr c,.s
        cp c
        jr c,.n
.s:     sub c
        inc l
.n:     djnz .l
        ret

; parse: HL = texto, DE = FCB (36). Unidad, nombre, extension, '*'.
; Devuelve HL en el separador
parse:  push hl
        push de
        ld h,d
        ld l,e
        ld (hl),0
        inc de
        ld bc,35
        ldir
        pop de
        push de
        inc de
        ld h,d
        ld l,e
        ld (hl),' '
        inc de
        ld bc,10
        ldir
        pop de
        pop hl
        call skipsp
        inc hl
        ld a,(hl)
        dec hl
        cp ':'
        jr nz,.nm
        ld a,(hl)
        call upper
        sub 'A'-1
        ld (de),a
        inc hl
        inc hl
.nm:    inc de
        ld b,8
        call .fld
        ld a,(hl)
        cp '.'
        jr nz,.sk
        inc hl
        ld b,3
        call .fld
.sk:    ld a,(hl)
        call isdel
        ret z
        inc hl
        jr .sk
.fld:   ld a,(hl)
        call isdel
        jr z,.pad
        cp '*'
        jr z,.st
        call upper
        ld (de),a
        inc hl
        inc de
        djnz .fld
.ov:    ld a,(hl)
        call isdel
        ret z
        inc hl
        jr .ov
.st:    inc hl
.st2:   ld a,'?'
        ld (de),a
        inc de
        djnz .st2
        jr .ov
.pad:   inc de
        djnz .pad
        ret
isdel:  or a
        ret z
        cp ' '
        ret z
        cp '.'
        ret z
        cp '='
        ret z
        cp ','
        ret z
        cp ':'
        ret

; ---------------------------------------------------------------- textos
s_hello: db "ZOS ",VERSTR," (",VERDATE,") shell. HELP lists the commands.",CR,LF,0
s_pid:  db "sh: pid ",0
s_tmpn: db "A:$PIPE0.$$$",0,0
s_ctc:  db "^C",0
s_killed: db "Killed",0
s_xsub: db "XSUB: only in a .SUB file",0
s_nolbl: db "LABEL      "
s_eprot: db "Cannot set the label",0
s_dfh:   db "Drive     Size     Used     Free  Use%  Files  Device",0
s_dfu:   db "Usage: DF [d: ...]",0
s_nomnt: db " not mounted",0
s_dflash: db "flash",0
s_dram:  db "RAM",0
s_more:  db "[more]",0
s_nomore: db CR,"      ",CR,0
s_killed2: db " (killed)",0
s_done: db "] done",0
s_e1:   db "Too many processes",0
s_e2:   db "Not enough memory",0
s_e3:   db "Command not found",0
s_e4:   db "Program too big",0
s_e5:   db "No room for the RSX",0
s_ccp3: db "$CCP3",0
s_rdg:  db "G: RAM disk, ",0
s_rdg2: db "G: RAM disk, ",0
s_rdoff: db "No RAM disk",0
s_rcname: db "A:ZOS.RC",0
s_subext: db "SUB"
s_subdeep: db "SUB files nested too deep",0
s_rde1: db "Cannot create the output file",0
s_rde2: db "Input file not found",0
s_edrv: db "Invalid drive",0
s_enf:  db "File not found",0
s_earg: db "Bad argument",0
s_ertc: db "Clock not responding",0
s_esame: db "Can't copy a file onto itself",0
s_eopen: db "Can't open",0
s_edfull: db "Directory full",0
s_ewrite: db "Disk full or write error",0
s_eread: db "Read error",0
s_copied: db " file(s) copied",0
s_ck1:  db " files, ",0
s_ck2:  db " of ",0
s_ck3:  db " directory entries",0
s_ck4:  db " KB used, ",0
s_ck5:  db " KB free (",0
s_ck6:  db " KB blocks)",0
s_ckok: db "   No errors",0
s_ckbad: db " block pointers out of range",0
s_ckx:  db " blocks used by more than one file",0
s_fmtq: db "Erase ALL files on ",0
s_fmtq2: db "? (y/N) ",0
s_fmtok: db " formatted",0
s_efmt: db "Can't format that drive",0
s_nofile: db "No files",0
s_files: db " file(s)",0
s_nopid: db "No such process",0
s_pshdr: db "  PID PPID  S   TTY   MEM     CPU  NAME",0
s_mram: db "RAM ",0
s_mfree: db ": free ",0
s_mcache: db ", disk cache ",0
s_mproc: db ", programs and system ",0
s_kb:   db " KB",0
s_kbfree: db " KB free",0
s_hits: db "Cache hits ",0
s_miss: db ", misses ",0
s_sdrd: db "SD since last MEM: ",0
s_sdwt: db " blocks read (waits ",0
s_sdwr: db "), ",0
s_sdbs: db " written (waits ",0
s_utc:  db 0                    ; la hora del DS1307 es la local (como la pone ZLoader)
s_up:   db "Up ",0
s_cpu:  db ", CPU ",0
s_sd:   db "SD",0
s_ram:  db "RAM disk",0
s_flash: db "flash (read only)",0
s_cls:  db ESC,"[H",ESC,"[2J",0
s_home: db ESC,"[H",0
s_eos:  db ESC,"[J",0
s_real: db "real ",0
s_topt: db "ZOS ",VERSTR," - TOP (any key: exit)",CR,LF,0
s_help: db "Commands:",CR,LF
        db "  d:                 change drive",CR,LF
        db "  DIR / LS [pat]     list files",CR,LF
        db "  TYPE file          show a text file (CAT: H:CAT)",CR,LF
        db "  ERA / RM pat       delete files",CR,LF
        db "  REN new=old        rename",CR,LF
        db "  USER n             user area",CR,LF
        db "  PS                 processes",CR,LF
        db "  KILL pid           stop a process",CR,LF
        db "  FG pid             bring a job to the foreground",CR,LF
        db "  MEM / FREE         memory",CR,LF
        db "  DF                 disk space (H:DF)",CR,LF
        db "  MOUNT [d: n [sd]]  drive map / map d: to SD disk n",CR,LF
        db "  SYNC               write pending blocks to the SD",CR,LF
        db "  DATE [AAAA-MM-DD HH:MM:SS]  date and time",CR,LF
        db "  TOP                processes and memory, every second",CR,LF
        db "  RAMDISK [KB]       G: in RAM (0 removes it)",CR,LF
        db "  BAUD [A|B rate]    serial speeds (saved in the NVRAM)",CR,LF
        db "  REBOOT             write everything and start again",CR,LF
        db "  SUBMIT f [args]    run the commands in f.SUB ($1-$9); also just f",CR,LF
        db "  XSUB               (in a .SUB) the next lines go to the programs",CR,LF
        db "  a ! b              several commands in one line",CR,LF
        db "  PROTECT d: ON|OFF [pw]  require the CP/M 3 file passwords on d:",CR,LF
        db "  COPY / CP pat dest copy files (dest: d:, d:name, d:*.EXT)",CR,LF
        db "  CHKDSK [d:]        check a drive",CR,LF
        db "  FORMAT d:          erase all files on a drive",CR,LF
        db "  TIME command       how long a command takes",CR,LF
        db "  UPTIME, SLEEP s, CLS, VER",CR,LF
        db "  prog [args] [&]    run a program (& = background)",CR,LF
        db "  cmd > f, >> f, < f, a | b   redirection and pipes",CR,LF
        db "Keys: Up/Down or ^W history, TAB completes a name, ^C stops the program,",CR,LF
        db "      ^P echoes the console to the printer, ^S/^Q pause the output,",CR,LF
        db "      Ctrl-F1..F4 or ^\\ 1..4 switch console (^\\ ^\\ sends ^\\)",CR,LF,0

shend:
        ASSERT shend <= 4000h
        ASSERT $ < 0C000h
        DISPLAY "shell: ", /D, shend, " bytes"
        SAVEBIN "../kernel/build/shell.bin", 0, 4000h
