; ============================================================================
;  XFER - archivos por XMODEM (128 y 1K, CRC o suma) o YMODEM por la consola. Para ZOS.
;    XFER R archivo     recibe   (en el PC: sx -k archivo)
;    XFER S archivo     manda    (en el PC: rx archivo)
;    XFER RB [d:]       recibe varios por YMODEM (en el PC: sb archivos...)
;    XFER SB archivos   manda varios por YMODEM, admite * y ? (en el PC: rb)
;  Lee y escribe la SIO de su consola directamente, con las interrupciones
;  apagadas mientras llega un bloque: con ellas prendidas el nucleo las apaga
;  tramos de unos 2000 ciclos y a 115200 (640 ciclos por caracter, FIFO de 3)
;  sin RTS/CTS se perdian caracteres. OLIVEROS 2026
; ============================================================================
        DEVICE NOSLOT64K
        org 100h

SOH     equ 01h
STX     equ 02h
EOT     equ 04h
ACK     equ 06h
NAK     equ 15h
CAN     equ 18h
Z_RREAD equ 0E4h
PLOOP   equ 1254            ; vueltas de pwait por tic (61440 ciclos a 7,3728 MHz / 49)
TPS     equ 120             ; tics por segundo de ZOS

start:  ld sp,stack
        ; ZOS?
        ld a,(0FFDCh)
        cp 'Z'
        jr nz,.notz
        ld a,(0FFDDh)
        cp 'O'
        jr z,.z
.notz:  ld de,m_zos
        jp die
.z:     call mkcrc
        ; argumentos: R|S archivo
        ld hl,81h
        call skipsp
        ld a,(hl)
        and 0DFh
        ld (mode),a
        inc hl
        ld a,(hl)               ; RB o SB: YMODEM por lotes
        and 0DFh
        cp 'B'
        jr nz,.x
        inc hl
        ld a,(hl)
        or a
        jr z,.yb
        cp ' '
        jr nz,.use
.yb:    ld (argp),hl
        ld a,(mode)
        cp 'R'
        jp z,recvb
        cp 'S'
        jp z,sendb
        jr .use
.x:     call skipsp
        ld a,(hl)
        or a
        jr z,.use
        ld a,(mode)
        cp 'R'
        jp z,recv
        cp 'S'
        jp z,send
.use:   ld de,m_use
        jp die

; ---------------------------------------------------------------- recibir
recv:   ; el FCB 2 tiene el nombre (el CCP/ZOS lo arma en 6Ch); se pasa a fcb
        ld hl,6Ch
        ld de,fcb
        ld bc,16
        ldir
        call totmp              ; se recibe en XFERTMP.$$$: el archivo que ya
        call clrfcb             ; estaba no se toca hasta que llega todo bien
        ld de,fcb
        ld c,19
        call BDOS
        call clrfcb
        ld de,fcb
        ld c,22
        call BDOS
        inc a
        jp z,e_make
        ld de,m_recv
        call pstr
        xor a
        ld (limit),a
        call rxdata
        call fromtmp
        ld de,m_done
        call pstr
        ld hl,(nblk)
        call pdec
        ld de,m_blocks
        call pstr
        jp 0

; rxdata: recibe los datos de un archivo (ya creado en fcb) hasta EOT y lo cierra.
; Con (limit) <> 0 escribe solo (remrec) registros; el ultimo con (lastb) bytes
; validos y el resto en 1Ah
rxdata: ld a,1
        ld (blk),a
        ld hl,0
        ld (nblk),hl
        ld a,'C'
        ld (start_c),a
        xor a
        ld (swn),a
        ld b,20                 ; hasta 20 'C' (o NAK) cada 3 s
.st:    push bc
        ld a,(start_c)
        call putb
        ld hl,3*TPS
        call swait
        pop bc
        jr nc,.hdr
        djnz .st
        jp e_tmo
.next:  ld hl,10*TPS
        call getb
        jp c,e_tmo
.hdr:   cp EOT
        jp z,.eot
        call rdblk
        jr c,.bad
        ; el bloque esperado, o el anterior repetido
        ld a,(rbuf)
        ld hl,blk
        cp (hl)
        jr z,.good
        inc a
        cp (hl)
        jr z,.ack               ; repetido: ya esta escrito
        ld a,CAN
        call putb
        call putb
        jp e_seq
.good:  ; a disco: dlen/128 registros
        ld hl,rbuf+2
        ld a,(dlen+1)
        add a,a
        jr nz,$+4
        ld a,1                  ; 128 -> 1, 1024 -> 8
        ld b,a
.w:     push bc
        push hl
        call wrrec
        pop hl
        pop bc
        or a
        jp nz,e_full
        ld de,128
        add hl,de
        djnz .w
        ld hl,blk
        inc (hl)
        ld hl,(nblk)
        inc hl
        ld (nblk),hl
.ack:   xor a
        ld (retry),a
        ld a,ACK
        call putb
        jp .next
.bad:   cp CAN
        jp z,e_can
        call purge
        ld hl,retry
        inc (hl)
        ld a,(hl)
        cp 10
        jp nc,e_retry
        ld a,NAK
        call putb
        jp .next
.eot:   ld a,ACK
        call putb
        ld de,fcb
        ld c,16
        jp BDOS

; wrrec: escribe el registro de HL (respetando el limite). A = 0 bien
wrrec:  ld a,(limit)
        or a
        jr z,.wr
        ld bc,(remrec)
        ld a,b
        or c
        ret z                   ; ya se escribio todo: lo demas es relleno
        dec bc
        ld (remrec),bc
        ld a,b
        or c
        jr nz,.wr
        ld a,(lastb)            ; el ultimo: lo que pasa del tamano, en 1Ah
        or a
        jr z,.wr
        push hl
        ld e,a
        ld d,0
        add hl,de
        neg
        add a,128
        ld b,a
.f:     ld (hl),1Ah
        inc hl
        djnz .f
        pop hl
.wr:    ex de,hl
        ld c,26
        call BDOS
        ld de,fcb
        ld c,21
        jp BDOS

; rdblk: A = el primer byte (SOH o STX). Lee el bloque en rbuf (numero, complemento,
; datos y CRC) y lo revisa. Carry si esta mal (A = CAN si llego un CAN)
rdblk:  cp CAN
        scf
        ret z
        ld hl,128
        cp SOH
        jr z,.len
        ld hl,1024
        cp STX
        jr z,.len
        xor a
        scf
        ret
.len:   ld (dlen),hl
        ld de,4                 ; numero, complemento, CRC (2)
        add hl,de
        ex de,hl
        ld hl,rbuf
        ld bc,1*TPS
        call getn               ; DE bytes a HL, BC tics de espera
        ld a,0
        ret c
        ; numero y complemento
        ld a,(rbuf)
        ld b,a
        ld a,(rbuf+1)
        cpl
        cp b
        jr nz,.no
        ; CRC
        ld hl,rbuf+2
        ld bc,(dlen)
        call crc16
        ld hl,rbuf+2
        ld bc,(dlen)
        add hl,bc
        ld a,(hl)
        cp d
        jr nz,.no
        inc hl
        ld a,(hl)
        cp e
        jr nz,.no
        or a
        ret
.no:    xor a
        scf
        ret

; ---------------------------------------------------------------- mandar
send:   ld hl,6Ch
        ld de,fcb
        ld bc,16
        ldir
        call clrfcb
        ld de,fcb
        ld c,15
        call BDOS
        inc a
        jp z,e_nf
        ld de,m_send
        call pstr
        call txdata
        ld de,m_done
        call pstr
        ld hl,(nblk)
        call pdec
        ld de,m_blocks
        call pstr
        jp 0

; txdata: manda el archivo abierto en fcb (espera la 'C' o el NAK, bloques, EOT)
txdata:
        ; espera la 'C' (CRC, bloques de 1K) o NAK (suma, de a 128)
        ld b,60
.w0:    push bc
        ld hl,1*TPS
        call getb
        pop bc
        jr c,.w1
        cp CAN
        jp z,e_can
        ld c,1
        cp 'C'
        jr z,.mode
        ld c,0
        cp NAK
        jr z,.mode
.w1:    djnz .w0
        jp e_tmo
.mode:  ld a,c
        ld (crcm),a
        ld a,1
        ld (blk),a
        ld hl,0
        ld (nblk),hl
.batch: ; lee hasta 8 registros (1 con suma) en rbuf
        ld hl,rbuf
        ld b,0
.rd:    push bc
        push hl
        ex de,hl
        ld c,26
        call BDOS
        ld de,fcb
        ld c,20
        call BDOS
        pop hl
        pop bc
        or a
        jr nz,.rx
        ld de,128
        add hl,de
        inc b
        ld a,(crcm)
        or a
        jr z,.rx
        ld a,b
        cp 8
        jr c,.rd
.rx:    ld a,b
        or a
        jp z,.eot
        ld (nrec),a
        ld hl,rbuf
        ld (dptr),hl
        ; 8 registros con CRC: un bloque de 1K; si no, de a 128
        cp 8
        ld hl,1024
        ld a,STX
        jr z,.one
        ld hl,128
        ld a,SOH
.one:   ld (dlen),hl
        ld (hdr),a
.sblk:  xor a
        ld (retry),a
        ; arma en sbuf: cabecera, datos, CRC o suma
        ld a,(hdr)
        ld (sbuf),a
        ld a,(blk)
        ld (sbuf+1),a
        cpl
        ld (sbuf+2),a
        ld hl,(dptr)
        ld de,sbuf+3
        ld bc,(dlen)
        ldir
        ld hl,sbuf+3
        ld bc,(dlen)
        ld a,(crcm)
        or a
        jr z,.sum
        call crc16
        ld hl,sbuf+3
        ld bc,(dlen)
        add hl,bc
        ld (hl),d
        inc hl
        ld (hl),e
        ld bc,5
        jr .len
.sum:   call csum
        ld hl,sbuf+3
        ld bc,(dlen)
        add hl,bc
        ld (hl),a
        ld bc,4
.len:   ld hl,(dlen)
        add hl,bc
        ld (slen),hl
.again: ld hl,sbuf
        ld bc,(slen)
        call putn
        ld hl,10*TPS
        call getb
        jr c,.nak
        cp ACK
        jr z,.ok
        cp CAN
        jp z,e_can
.nak:   call purge
        ld hl,retry
        inc (hl)
        ld a,(hl)
        cp 10
        jp nc,e_retry
        jr .again
.ok:    ld hl,blk
        inc (hl)
        ld hl,(nblk)
        inc hl
        ld (nblk),hl
        ld a,(dlen+1)
        cp 4
        jp z,.batch             ; era de 1K
        ld a,(nrec)
        dec a
        ld (nrec),a
        jp z,.batch
        ld hl,(dptr)
        ld de,128
        add hl,de
        ld (dptr),hl
        jp .sblk
.eot:   ld b,10
.e1:    push bc
        ld a,EOT
        call putb
        ld hl,5*TPS
        call getb
        pop bc
        jr c,.e2
        cp ACK
        jr z,.e3
.e2:    djnz .e1
.e3:    ret

; ---------------------------------------------------------------- YMODEM
; recvb: XFER RB [d:]. Cada archivo empieza con el bloque 0 (nombre y tamano);
; un bloque 0 sin nombre termina
recvb:  ld de,m_recvb
        call pstr
        xor a
        ld (ydrv),a
        ld hl,(argp)            ; d: (la unidad donde quedan)
        call skipsp
        ld a,(hl)
        or a
        jr z,.file
        inc hl
        ld b,a
        ld a,(hl)
        cp ':'
        jp nz,e_use
        ld a,b
        and 0DFh
        sub 'A'-1
        ld (ydrv),a
.file:  xor a
        ld (swn),a
        ld b,20
.st:    push bc
        ld a,'C'
        call putb
        ld hl,3*TPS
        call swait
        pop bc
        jr nc,.h
        djnz .st
        jp e_tmo
.h:     call rdblk
        jr c,.bad0
        ld a,(rbuf)             ; tiene que ser el bloque 0
        or a
        jr nz,.bad0
        ld a,(rbuf+2)           ; sin nombre: se termino
        or a
        jr z,.end
        call yname              ; nombre -> fcb, tamano -> remrec y lastb
        call keepname           ; (no se muestra ahora: la consola es la linea)
        call totmp
        ld de,fcb
        ld c,19
        call BDOS
        call clrfcb
        ld de,fcb
        ld c,22
        call BDOS
        inc a
        jp z,e_make
        ld a,ACK
        call putb
        call rxdata
        call fromtmp
        ld hl,(nfiles)
        inc hl
        ld (nfiles),hl
        jr .file
.bad0:  cp CAN
        jp z,e_can
        call purge
        ld hl,retry
        inc (hl)
        ld a,(hl)
        cp 10
        jp nc,e_retry
        ld a,NAK
        call putb
        ld hl,10*TPS
        call getb
        jp c,e_tmo
        jr .h
.end:   ld a,ACK
        call putb
        call purge
        call shownames
        ld de,m_done
        call pstr
        ld hl,(nfiles)
        call pdec
        ld de,m_files
        call pstr
        jp 0

; yname: el nombre del bloque 0 (rbuf+2) a fcb, en 8.3 y mayusculas, y el tamano
yname:  ld hl,fcb
        ld a,(ydrv)
        ld (hl),a
        inc hl
        ld b,11
.sp:    ld (hl),' '
        inc hl
        djnz .sp
        ; desde la ultima '/'
        ld hl,rbuf+2
        ld de,rbuf+2
.sl:    ld a,(hl)
        or a
        jr z,.sl2
        inc hl
        cp '/'
        jr nz,.sl
        ld d,h
        ld e,l
        jr .sl
.sl2:   ex de,hl                ; HL = el nombre sin camino
        ; el ultimo punto
        push hl
        ld de,0
.pt:    ld a,(hl)
        or a
        jr z,.pt2
        cp '.'
        jr nz,.pt1
        ld d,h
        ld e,l
.pt1:   inc hl
        jr .pt
.pt2:   pop hl
        ld (ydot),de
        ld de,fcb+1
        ld b,8
.n:     ld a,(hl)
        or a
        jr z,.ext
        push de
        ld de,(ydot)
        or a                    ; el punto de la extension?
        push hl
        sbc hl,de
        pop hl
        pop de
        jr z,.ext
        call ychar
        inc hl
        ld a,c
        or a
        jr z,.n                 ; (caracter que no va)
        ld (de),a
        inc de
        djnz .n
.ext:   ld hl,(ydot)
        ld a,h
        or l
        jr z,.size
        inc hl
        ld de,fcb+9
        ld b,3
.e:     ld a,(hl)
        or a
        jr z,.size
        call ychar
        inc hl
        ld a,c
        or a
        jr z,.e
        ld (de),a
        inc de
        djnz .e
.size:  ; el tamano: despues del 0 del nombre, en decimal
        ld hl,rbuf+2
.z:     ld a,(hl)
        inc hl
        or a
        jr nz,.z
        xor a
        ld (limit),a
        ld (ysz),a
        ld (ysz+1),a
        ld (ysz+2),a
        ld a,(hl)
        cp '0'
        ret c
        cp '9'+1
        ret nc
.d:     ld a,(hl)
        sub '0'
        jr c,.dz
        cp 10
        jr nc,.dz
        push hl
        call ysz10              ; ysz = ysz*10 + A
        pop hl
        inc hl
        jr .d
.dz:    ; registros = (tamano + 127) / 128, el resto en lastb
        ld a,(ysz)
        and 7Fh
        ld (lastb),a
        ld hl,(ysz)             ; ysz son 3 bytes: ysz, ysz+1, ysz+2
        ld a,(ysz+2)
        ; (A:HL) >> 7 = (A:H:L) / 128
        add hl,hl               ; << 1
        rla
        ld l,h
        ld h,a                  ; HL = tamano >> 7
        ld a,(lastb)
        or a
        jr z,.ok
        inc hl
.ok:    ld (remrec),hl
        ld a,1
        ld (limit),a
        ret
; ychar: A -> C, el caracter para el nombre de CP/M (0 si no va)
ychar:  ld c,0
        cp 'a'
        jr c,.u
        cp 'z'+1
        jr nc,.u
        sub 20h
.u:     cp '!'
        ret c
        cp 7Fh
        ret nc
        cp '.'
        ret z
        cp ','
        jr z,.x
        cp ';'
        jr z,.x
        cp ':'
        jr z,.x
        cp '='
        jr z,.x
        cp '?'
        jr z,.x
        cp '*'
        jr z,.x
        cp '['
        jr z,.x
        cp ']'
        jr z,.x
        cp '<'
        jr z,.x
        cp '>'
        jr z,.x
        cp '|'
        jr z,.x
        ld c,a
        ret
.x:     ld c,'_'
        ret
; ysz10: ysz (24 bits) = ysz * 10 + A
ysz10:  push af
        ld hl,(ysz)
        ld a,(ysz+2)
        ld c,a
        ld d,h
        ld e,l
        ld b,c                  ; B:DE = n
        add hl,hl
        rl c                    ; *2
        add hl,hl
        rl c                    ; *4
        add hl,de
        ld a,c
        adc a,b
        ld c,a                  ; *5
        add hl,hl
        rl c                    ; *10
        pop af
        ld e,a
        ld d,0
        add hl,de
        ld a,c
        adc a,0
        ld (ysz),hl
        ld (ysz+2),a
        ret
; keepname: el nombre de fcb a la lista (para mostrarla al final)
keepname:
        ld hl,(nfiles)
        ld a,h
        or a
        ret nz
        ld a,l
        cp 64
        ret nc
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,flist
        add hl,de
        ex de,hl
        ld hl,fcb
        ld bc,12
        ldir
        ret
; shownames: los nombres de la lista (los primeros nfiles, hasta 64)
shownames:
        ld hl,(nfiles)
        ld a,h
        or a
        jr z,.s
        ld hl,64
.s:     ld a,l
        or a
        ret z
        ld b,a
        ld hl,flist
.l:     push bc
        push hl
        ld de,fcb
        ld bc,12
        ldir
        call pfname
        pop hl
        ld de,12
        add hl,de
        pop bc
        djnz .l
        ret
; pfname: muestra el nombre de fcb
pfname: ld hl,fcb+1
        ld b,11
.l:     ld a,b
        cp 3
        jr nz,.c
        ld a,(hl)
        cp ' '
        jr z,.s
        push hl
        push bc
        ld e,'.'
        ld c,2
        call BDOS
        pop bc
        pop hl
.c:     ld a,(hl)
        cp ' '
        jr z,.s
        push hl
        push bc
        ld e,a
        ld c,2
        call BDOS
        pop bc
        pop hl
.s:     inc hl
        djnz .l
        ld de,m_crlf
        jp pstr

; sendb: XFER SB archivos... Arma la lista (con * y ?) y manda cada uno
sendb:  ld hl,0
        ld (nfiles),hl
        ld (nlist),hl
.arg:   ld hl,(argp)
        call skipsp
        ld a,(hl)
        or a
        jr z,.go
        ld (pfcb),hl
        ld hl,sfcb
        ld (pfcb+2),hl
        ld de,pfcb
        ld c,152
        call BDOS
        ld a,h
        and l
        inc a
        jp z,e_nf
        ld a,h
        or l
        jr nz,.nx
        ld hl,eol
.nx:    ld (argp),hl
        ; los que casan con sfcb, a la lista
        ld de,dirbuf
        ld c,26
        call BDOS
        xor a
        ld (sfcb+12),a
        ld de,sfcb
        ld c,17
.s1:    call BDOS
        cp 0FFh
        jr z,.arg
        ; la entrada A del registro: 32*A
        rrca
        rrca
        rrca
        ld l,a
        ld h,0
        ld de,dirbuf+1
        add hl,de               ; los 11 caracteres
        push hl
        ld hl,(nlist)
        ld a,h
        or a
        jr nz,.full
        ld a,l
        cp 64
        jr nc,.full
        add hl,hl               ; *12
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,flist
        add hl,de
        ld a,(sfcb)
        ld (hl),a               ; la unidad
        inc hl
        ex de,hl
        pop hl
        ld bc,11
        ldir
        ld hl,(nlist)
        inc hl
        ld (nlist),hl
        jr .s2
.full:  pop hl
.s2:    ld c,18
        jr .s1
.go:    ld hl,(nlist)
        ld a,h
        or l
        jp z,e_nf
        ld de,m_sendb
        call pstr
        ld hl,flist
        ld (lptr),hl
.one:   ld hl,(nlist)
        ld a,h
        or l
        jp z,.last
        dec hl
        ld (nlist),hl
        ; el FCB
        ld hl,(lptr)
        ld de,fcb
        ld bc,12
        ldir
        ld (lptr),hl
        call clrfcb
        ld de,fcb
        ld c,15
        call BDOS
        inc a
        jr z,.one               ; (ya no esta)
        call blk0               ; nombre y tamano
        call ysend0
        call txdata
        ld hl,(nfiles)
        inc hl
        ld (nfiles),hl
        jr .one
.last:  ; el bloque 0 vacio: se termino
        ld hl,rbuf
        ld b,128
.z:     ld (hl),0
        inc hl
        djnz .z
        call ysend0
        call purge
        ld hl,(nfiles)
        ld (nlist),hl
        call shownames
        ld de,m_done
        call pstr
        ld hl,(nfiles)
        call pdec
        ld de,m_files
        call pstr
        jp 0

; blk0: arma en rbuf el bloque 0 del archivo de fcb: "nombre.ext",0,"tamano",0
blk0:   ld hl,rbuf
        ld b,128
.z:     ld (hl),0
        inc hl
        djnz .z
        ld de,rbuf
        ld hl,fcb+1
        ld b,8
.n:     ld a,(hl)
        and 7Fh
        cp ' '
        jr z,.n2
        call lower
        ld (de),a
        inc de
.n2:    inc hl
        djnz .n
        ld a,(fcb+9)
        and 7Fh
        cp ' '
        jr z,.sz
        ld a,'.'
        ld (de),a
        inc de
        ld hl,fcb+9
        ld b,3
.e:     ld a,(hl)
        and 7Fh
        cp ' '
        jr z,.e2
        call lower
        ld (de),a
        inc de
.e2:    inc hl
        djnz .e
.sz:    inc de                  ; el 0
        push de
        ; el tamano: registros * 128 (BDOS 35)
        ld de,fcb
        ld c,35
        call BDOS
        ld hl,(fcb+33)          ; registros
        xor a
        ld (ysz),a              ; ysz = registros << 7
        srl h
        rr l
        rra
        ld (ysz),a
        ld (ysz+1),hl
        ld a,(ysz+2)            ; (el byte alto: ysz+2 = H tras el corrimiento)
        pop de
        ; a decimal: se divide por 10 hasta que quede 0, al reves
        ld b,0
.dv:    push bc
        push de
        call ysz_d10            ; ysz /= 10, A = resto
        pop de
        pop bc
        add a,'0'
        push af
        inc b
        ld hl,(ysz)
        ld a,(ysz+2)
        or h
        or l
        jr nz,.dv
.pp:    pop af
        ld (de),a
        inc de
        djnz .pp
        xor a
        ld (fcb+32),a           ; (para leer desde el principio)
        ld hl,0
        ld (fcb+33),hl
        ld (fcb+35),a
        ret
lower:  cp 'A'
        ret c
        cp 'Z'+1
        ret nc
        add a,20h
        ret
; ysz_d10: ysz (24 bits) /= 10; A = el resto
ysz_d10: ld hl,ysz+2
        ld b,3
        xor a
.l:     ; A = resto (0-9); el byte (HL) con el resto arriba / 10
        push bc
        ld c,(hl)
        ld b,8
.bit:   sla c
        rla
        cp 10
        jr c,.nb
        sub 10
        inc c
.nb:    djnz .bit
        ld (hl),c
        dec hl
        pop bc
        djnz .l
        ret

; ysend0: manda rbuf como bloque 0 (128, CRC) cuando llega la 'C', hasta el ACK
ysend0: ld b,60
.w:     push bc
        ld hl,1*TPS
        call getb
        pop bc
        jr c,.w1
        cp CAN
        jp z,e_can
        cp 'C'
        jr z,.go
.w1:    djnz .w
        jp e_tmo
.go:    xor a
        ld (retry),a
        ld a,SOH
        ld (sbuf),a
        xor a
        ld (sbuf+1),a
        cpl
        ld (sbuf+2),a
        ld hl,rbuf
        ld de,sbuf+3
        ld bc,128
        ldir
        ld hl,sbuf+3
        ld bc,128
        call crc16
        ld a,d
        ld (sbuf+131),a
        ld a,e
        ld (sbuf+132),a
.again: ld hl,sbuf
        ld bc,133
        call putn
        ld hl,10*TPS
        call getb
        jr c,.nak
        cp ACK
        ret z
        cp CAN
        jp z,e_can
.nak:   call purge
        ld hl,retry
        inc (hl)
        ld a,(hl)
        cp 10
        jp nc,e_retry
        jr .again

; ---------------------------------------------------------------- E/S cruda
; putb: A al PC
; BDOS: las llamadas al sistema, con las interrupciones prendidas (la E/S de la
; linea las deja apagadas mientras dura un bloque)
BDOS:   ei
        jp 5

; pinit: la primera vez, el puerto de control de la SIO de la consola (B si es
; la consola 1; si no, A) y una pausa para que salga lo que el sistema tenia
; por mandar (el mensaje de XFER). C = puerto de control
pinit:  ld a,(pctl)
        or a
        jr nz,.c
        ld c,153                ; numero de consola
        call BDOS
        cp 1
        ld a,82h                ; SIO B
        jr z,$+4
        ld a,83h                ; SIO A
        ld (pctl),a
        ld de,15                ; 1/4 s (tics de 60 Hz)
        ld c,141
        call BDOS
        ld a,(pctl)
        ld c,a
        di
        ld a,30h                ; borra un desborde de antes
        out (c),a
        ld a,5                  ; RTS arriba (el nucleo pudo bajarlo)
        out (c),a
        ld a,0EAh
        out (c),a
        ld a,(pctl)
.c:     ld c,a
        di
        xor a                   ; puntero en RR0
        out (c),a
        ret

; putb: A a la linea. putn: BC bytes desde HL
putb:   ld (iob),a
        ld hl,iob
        ld bc,1
putn:   push bc
        call pinit
        pop de
.l:     ld a,d
        or e
        ret z
.w:     in a,(c)                ; RR0 bit 2: transmisor libre
        bit 2,a
        jr z,.w
        dec c
        dec c
        ld a,(hl)
        out (c),a
        inc c
        inc c
        inc hl
        dec de
        jr .l

; pwait: espera hasta HL tics que llegue algo (sin leerlo). Carry si no llego.
; C = control, interrupciones apagadas
pwait:  ld de,PLOOP
.l:     in a,(c)                ; 12
        rrca                    ; 4
        jr c,.ok                ; 7
        dec de                  ; 6
        ld a,d                  ; 4
        or e                    ; 4
        jr nz,.l                ; 12: 49 ciclos la vuelta
        dec hl
        ld a,h
        or l
        jr nz,pwait
        scf
        ret
.ok:    or a
        ret

; getb: espera HL tics un byte -> A. Carry si no llego. Tres Ctrl-C seguidos
; mientras se espera (no dentro de un bloque) cancelan
getb:   call pinit
        call pwait
        ret c
        dec c
        dec c
        in a,(c)
        cp 3
        jr z,.cc
        ld hl,nctlc
        bit 7,(hl)
        jr nz,.nr
        ld (hl),0
.nr:    or a
        ret
.cc:    ld hl,nctlc
        bit 7,(hl)              ; (ya se esta cancelando)
        jr nz,.c3
        inc (hl)
        ld a,(hl)
        cp 3
        jp nc,e_can
.c3:    ld a,3
        or a
        ret

; getn: DE bytes a HL, esperando hasta BC tics cada uno. Carry si faltaron
getn:   ld (ptmo),bc
        push hl
        call pinit
        pop hl
.n:     ld a,d
        or e
        ret z
        in a,(c)                ; ya esta: sin pasar por pwait
        rrca
        jr c,.g
        push hl
        push de
        ld hl,(ptmo)
        call pwait
        pop de
        pop hl
        ret c
.g:     dec c
        dec c
        in a,(c)
        ld (hl),a
        inc c
        inc c
        inc hl
        dec de
        jr .n

; swait: espera HL tics el primer bloque (despues de mandar la 'C' o el NAK
; del principio). La primera vez lee la SIO directo, como los bloques; las
; demas espera con el nucleo, con las interrupciones prendidas, para no parar
; todo el sistema mientras el PC no empieza. Si en esa espera llega algo, el
; bloque llego a medias: se descarta y se pide de nuevo (NAK), ya leyendo
; directo. Un Ctrl-C en esa espera cancela
swait:  ld a,(swn)
        or a
        jr nz,.k
        inc a
        ld (swn),a
        jp getb
.k:     call kgetb
        ret c
        push af
        call kpurge
        pop af
        cp 3
        jp z,e_can
        ld a,NAK
        call putb
        ld hl,10*TPS
        jp getb
; kgetb: como getb, por el nucleo (94h rawread, con las interrupciones prendidas)
kgetb:  ld (rw+4),hl
        ld hl,iob
        ld (rw),hl
        ld hl,1
        ld (rw+2),hl
        ld de,rw
        ld c,Z_RREAD
        call BDOS
        ld a,h
        or l
        scf
        ret z
        ld a,(iob)
        or a
        ret
kpurge: ld hl,TPS*3/10
        call kgetb
        jr nc,kpurge
        ret

; purge: descarta lo que llegue hasta que haya 0,3 s de silencio
purge:  ld hl,TPS*3/10
        call getb
        jr nc,purge
        ret

; ---------------------------------------------------------------- CRC
; mkcrc: tabla de 512 bytes (CRC-16 XMODEM, polinomio 1021h)
mkcrc:  ld ix,crctab
        ld c,0
.b:     ld h,c
        ld l,0
        ld b,8
.bit:   add hl,hl
        jr nc,.n
        ld a,h
        xor 10h
        ld h,a
        ld a,l
        xor 21h
        ld l,a
.n:     djnz .bit
        ld (ix+0),h
        ld (ix+1),l
        inc ix
        inc ix
        inc c
        jr nz,.b
        ret
; crc16: HL datos, BC bytes -> DE = CRC
crc16:  ld de,0
.l:     ld a,b
        or c
        ret z
        push bc
        push hl
        ld a,(hl)
        xor d                   ; indice = (crc >> 8) ^ byte
        ld l,a
        ld h,0
        add hl,hl
        ld bc,crctab
        add hl,bc
        ld a,(hl)
        xor e
        ld d,a                  ; crc = (crc << 8) ^ tabla
        inc hl
        ld e,(hl)
        pop hl
        pop bc
        inc hl
        dec bc
        jr .l
; csum: HL datos, BC bytes -> A = suma
csum:   xor a
.l:     add a,(hl)
        inc hl
        dec bc
        ld e,a
        ld a,b
        or c
        ld a,e
        jr nz,.l
        ret

; ---------------------------------------------------------------- varios
; totmp: guarda en tgt el nombre de fcb y pone en fcb XFERTMP.$$$ (misma unidad)
totmp:  ld hl,fcb
        ld de,tgt
        ld bc,16
        ldir
        ld hl,s_tmp
        ld de,fcb+1
        ld bc,11
        ldir
        jp clrfcb

; fromtmp: ya cerrado XFERTMP.$$$: borra el archivo de antes y le da su nombre
fromtmp:
        ld hl,tgt               ; borrar el de antes
        ld de,rfcb
        ld bc,16
        ldir
        call clrr
        ld de,rfcb
        ld c,19
        call BDOS
        ld hl,fcb               ; rfcb: XFERTMP.$$$ y en +16 el nombre nuevo
        ld de,rfcb
        ld bc,16
        ldir
        ld hl,tgt
        ld de,rfcb+16
        ld bc,16
        ldir
        ld a,(rfcb)
        ld (rfcb+16),a
        ld de,rfcb
        ld c,23
        jp BDOS
clrr:   xor a
        ld hl,rfcb+12
        ld b,24
.z:     ld (hl),a
        inc hl
        djnz .z
        ret
s_tmp:  db "XFERTMP $$$"

clrfcb: xor a
        ld hl,fcb+12
        ld b,24
.z:     ld (hl),a
        inc hl
        djnz .z
        ret
skipsp: ld a,(hl)
        cp ' '
        ret nz
        inc hl
        jr skipsp
pstr:   ld c,9
        jp BDOS
die:    call pstr
        jp 0
pdec:   ld bc,-10000
        call .d
        ld bc,-1000
        call .d
        ld bc,-100
        call .d
        ld bc,-10
        call .d
        ld a,l
        add a,'0'
        jr .pc
.d:     ld a,'0'-1
.d1:    inc a
        add hl,bc
        jr c,.d1
        sbc hl,bc
        cp '0'
        jr nz,.p
        ld a,(pz)
        or a
        ret z
        ld a,'0'
.p:     push af
        ld a,1
        ld (pz),a
        pop af
.pc:    push hl
        ld e,a
        ld c,2
        call BDOS
        pop hl
        ret

e_use:  ld de,m_use
        jp die
e_make: ld de,m_make
        jp die
e_nf:   ld de,m_nf
        jp die
e_tmo:  ld de,m_tmo
        jr eclose
e_can:  ld de,m_can
        jr eclose
e_seq:  ld de,m_seq
        jr eclose
e_full: ld a,CAN
        call putb
        call putb
        ld de,m_full
        jr eclose
e_retry:
        ld a,CAN
        call putb
        call putb
        ld de,m_retry
eclose: push de
        ld a,80h                ; Ctrl-C ya no cancela (purge)
        ld (nctlc),a
        call purge
        pop de
        call pstr
        ld a,(mode)
        cp 'R'
        jp nz,0
        ld de,fcb               ; lo recibido a medias (XFERTMP.$$$) se borra;
        ld c,16                 ; el archivo que ya estaba queda como estaba
        call BDOS
        call clrfcb
        ld de,fcb
        ld c,19
        call BDOS
        ld de,m_kept
        call pstr
        jp 0

m_zos:  db "XFER needs ZOS",13,10,"$"
m_use:  db "XFER R file      receive (PC: sx -k file)",13,10
        db "XFER S file      send    (PC: rx file)",13,10
        db "XFER RB [d:]     receive several, YMODEM (PC: sb files...)",13,10
        db "XFER SB files    send several, YMODEM, * and ? allowed (PC: rb)",13,10,"$"
m_recv: db "Receiving by XMODEM... (start sending)",13,10,"$"
m_send: db "Sending by XMODEM... (start receiving)",13,10,"$"
m_recvb: db "Receiving by YMODEM... (start sending)",13,10,"$"
m_sendb: db "Sending by YMODEM... (start receiving)",13,10,"$"
m_files: db " files",13,10,"$"
m_crlf: db 13,10,"$"
m_done: db 13,10,"Done: $"
m_blocks: db " blocks",13,10,"$"
m_make: db "Cannot create the file",13,10,"$"
m_nf:   db "File not found",13,10,"$"
m_tmo:  db 13,10,"Timeout$"
m_can:  db 13,10,"Cancelled$"
m_seq:  db 13,10,"Block out of sequence$"
m_full: db 13,10,"Disk full$"
m_retry: db 13,10,"Too many errors$"
m_kept: db 13,10,"Partial file discarded; the old one, if any, is unchanged",13,10,"$"

mode:   db 0
blk:    db 0
nblk:   dw 0
dlen:   dw 0
retry:  db 0
crcm:   db 0
hdr:    db 0
nrec:   db 0
dptr:   dw 0
slen:   dw 0
iob:    db 0
pctl:   db 0                    ; puerto de control de la SIO (0: sin buscar)
ptmo:   dw 0
nctlc:  db 0
swn:    db 0                    ; 0: la primera espera de swait (directa)
pz:     db 0
start_c: db 0
rw:     ds 6
argp:   dw 0
eol:    db 0
limit:  db 0
lastb:  db 0
remrec: dw 0
ysz:    ds 3
ydot:   dw 0
ydrv:   db 0
nfiles: dw 0
nlist:  dw 0
lptr:   dw 0
pfcb:   dw 0,0
sfcb:   ds 36
dirbuf: ds 128
fcb:    ds 36
tgt:    ds 16               ; el nombre de destino mientras se recibe en XFERTMP.$$$
rfcb:   ds 36               ; para borrar y renombrar
        ds 128
stack:
        align 256
crctab: ds 512
rbuf:   ds 1030+128
sbuf:   ds 1030
flist:  ds 64*12
        SAVEBIN "XFER.COM", 100h, crctab-100h
