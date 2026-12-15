; **********************************************
; ovlcpu.asm (v6) - parte de CPU de TEST (se importa en ovl.asm, pagina 02)
;   CPUID   identifica la CPU: eZ80, Z180, Z280, U880 (nueva/vieja), NMOS o
;           CMOS, y el fabricante por el comportamiento de XF/YF despues de SCF
;   CPUTST  pruebas de funcionamiento de la CPU (con A = 1 tambien calcula pi)
;
; La identificacion sigue el metodo publicado por Sergey Kiselev (z80-tests,
; "XF/YF" con SCF) y la tabla de resultados del Z80 CPU Tester de Stephan
; Slabihoud (MIT); el codigo es propio. NMOS/CMOS: OUT (C),0 escribe 00h en
; una CPU NMOS y FFh en una CMOS; aqui se escribe en WR2 del canal B de la
; SIO (el vector) y se lee de vuelta por RR2. U880: SCF + OUTI con HL=xxFFh
; deja C=1 solo en la U880.
; Los resultados esperados de las pruebas salen de tools/cputest_ref.py, un
; modelo aparte de los flags del Z80 (XF e YF se enmascaran: dependen del
; fabricante).
; **********************************************

; Variables de las pruebas, en una pagina de RAM libre que se pone en el banco 1
CW        EQU   4000h
CS1       EQU   CW              ; suma de Fletcher (16 bits)
CS2       EQU   CW+2
MA        EQU   CW+4            ; multiplicacion: MA * MB -> MR
MB        EQU   CW+8
MR        EQU   CW+12           ; 8 bytes
SQN       EQU   CW+20           ; raiz cuadrada
SQRES     EQU   CW+24
SQBIT     EQU   CW+28
SQT       EQU   CW+32
HCNT      EQU   CW+36           ; Hanoi: movimientos
LFX       EQU   CW+38           ; LFSR
ITER      EQU   CW+40
PRED      EQU   CW+42           ; pi
NINES     EQU   CW+43
PJ        EQU   CW+44
PQ        EQU   CW+46
PII       EQU   CW+48
PIP       EQU   CW+50
DIG       EQU   CW+100h         ; cifras de pi (101)
ARR       EQU   CW+200h         ; 334 palabras
BLKS      EQU   CW+800h         ; LDIR/LDDR/CPIR: origen
BLKD      EQU   CW+900h         ;                 destino
PILEN     EQU   334             ; 10*100/3+1
PIN       EQU   100

; En OVLBUF (OVLBUF es externo: no puede ir en un EQU):
;   OVLBUF+2..5 contadores de XF/YF, +6 resultado de XF/YF, +7 CMOS (80h),
;   +38 pagina pedida para las pruebas

PFREE     EQU   1Fh             ; puerto sin nada (A4=1: el 138 no responde)

; ================================================================ CPUID
CPUID:    LD    HL,_c_cpu
          CALL  PRINT
          ; -- eZ80: LD E,E es el prefijo .LIL y LD HL,nn se come el INC A
          XOR   A
          DEFB  5Bh             ; LD E,E (.LIL en el eZ80)
          LD    HL,0
          INC   A
          LD    HL,_c_ez80
          JP    Z,_cidp
          ; -- Z180: DAA despues de 00h-1 da F9h (el Z80 da 99h)
          XOR   A
          DEC   A
          DAA
          CP    0F9h
          LD    HL,_c_z180
          JP    Z,_cidp
          ; -- Z280: CB 37 con 40h deja el signo en 0 (en el Z80 es SLL: 81h)
          LD    A,40h
          DEFB  0CBh,37h
          LD    HL,_c_z280
          JP    P,_cidp
          ; -- NMOS o CMOS: OUT (C),0 al vector de la SIO B y leerlo por RR2
          DI
          LD    C,SIOB_C
          LD    A,2
          OUT   (C),A           ; WR0: el siguiente es WR2
          DEFB  0EDh,71h        ; OUT (C),0: 00h en NMOS, FFh en CMOS
          OUT   (C),A           ; WR0: leer RR2
          IN    E,(C)           ; (los bits 3-1 pueden traer el estado)
          OUT   (C),A
          LD    A,SIO_INTV      ; devolver el vector de ZIOS
          OUT   (C),A
          EI
          LD    A,E
          AND   80h
          LD    (OVLBUF+7),A
          ; -- U880: SCF y OUTI con L=FFh y un byte distinto de 0
          DI
          LD    HL,40FFh
          LD    D,(HL)
          LD    (HL),0AAh
          LD    BC,0100h+PFREE
          SCF
          OUTI                  ; U880: C=1; Zilog y clones: C=0
          DEC   HL
          LD    (HL),D          ; (no toca el flag C)
          EI
          JR    NC,_cid1
          CALL  XYTEST
          CP    0FFh
          LD    HL,_c_u880n
          JR    Z,_cidp
          LD    HL,_c_u880v
          JR    _cidp
_cid1:    CALL  XYTEST
          LD    B,A
          LD    A,(OVLBUF+7)
          OR    A
          LD    A,B
          JR    NZ,_cidc
          ; -- NMOS
          LD    HL,_c_lh5080
          CP    30h
          JR    Z,_cidp
          LD    HL,_c_nmos
          CP    0FFh
          JR    Z,_cidp
          LD    HL,_c_d780
          CP    0FDh
          JR    Z,_cidp
          LD    HL,_c_kr
          CP    0F4h
          JR    Z,_cidp
          ; con AF=00FFh, SCF deja XF e YF en 0 o solo YF en los clones NEC
          LD    BC,00FFh
          PUSH  BC
          POP   AF
          SCF
          NOP
          PUSH  AF
          POP   BC
          LD    A,C
          AND   28h
          LD    HL,_c_necn
          JR    Z,_cidp
          CP    20h
          JR    Z,_cidp
          LD    HL,_c_nmosx
          JR    _cidp
          ; -- CMOS
_cidc:    LD    HL,_c_cmos
          CP    0FFh
          JR    Z,_cidp
          LD    HL,_c_tosh
          CP    3Fh
          JR    Z,_cidp
          LD    HL,_c_cmosx
          CP    20h
          JR    NC,_cidp        ; 20h o mas: no es NEC
          LD    B,A
          AND   0Fh
          CP    3
          JR    C,_cidp         ; 00h-02h: tampoco
          LD    A,B
          AND   3
          JR    Z,_cidp         ; 03h, 0Bh...: desconocida
          LD    HL,_c_nec
_cidp:    CALL  PRINT
          LD    HL,_c_xy        ; y el resultado de XF/YF, para comparar
          CALL  PRINT
          LD    A,(OVLBUF+6)
          CALL  WRITE_8
          LD    A,')'
          RST   08h
          JP    NL

; XYTEST - 255 vueltas de 4 casos: A, F, SCF y mirar YF o XF. Cada contador
; se resume en 2 bits (00 nunca, 01 pocas, 10 muchas, 11 siempre) y los 4 dan
; un byte, el primer caso en los bits 7-6. Sale con A = OVLBUF+6.
XYTEST:   LD    HL,OVLBUF+2
          LD    B,4
_xy0:     LD    (HL),0
          INC   HL
          DJNZ  _xy0
          LD    C,0FFh
_xy1:     LD    HL,OVLBUF+2
          ; 1. F = 0, A = C con el bit 5 en 1 y el 3 en 0: YF
          LD    A,C
          OR    20h
          AND   0F7h
          LD    D,A
          LD    E,0
          CALL  _xyscf
          AND   20h
          CALL  _xycnt
          ; 2. F = 0, A = C con el bit 3 en 1 y el 5 en 0: XF
          LD    A,C
          OR    08h
          AND   0DFh
          LD    D,A
          LD    E,0
          CALL  _xyscf
          AND   08h
          CALL  _xycnt
          ; 3. A = 0, F = C con el bit 5 en 1 y el 3 en 0: YF
          LD    A,C
          OR    20h
          AND   0F7h
          LD    E,A
          LD    D,0
          CALL  _xyscf
          AND   20h
          CALL  _xycnt
          ; 4. A = 0, F = C con el bit 3 en 1 y el 5 en 0: XF
          LD    A,C
          OR    08h
          AND   0DFh
          LD    E,A
          LD    D,0
          CALL  _xyscf
          AND   08h
          CALL  _xycnt
          DEC   C
          JR    NZ,_xy1
          ; resumir
          LD    HL,OVLBUF+2
          LD    B,4
          LD    E,0
_xy2:     SLA   E
          SLA   E
          LD    A,(HL)
          OR    A
          JR    Z,_xy4          ; 0: 00
          LD    D,1
          CP    7Fh
          JR    C,_xy3          ; 1-7Eh: 01
          INC   D
          CP    0FFh
          JR    NZ,_xy3         ; 7Fh-FEh: 10
          INC   D               ; FFh: 11
_xy3:     LD    A,E
          OR    D
          LD    E,A
_xy4:     INC   HL
          DJNZ  _xy2
          LD    A,E
          LD    (OVLBUF+6),A
          RET

; AF = DE, SCF, y A = F (sin interrupciones entre POP AF y SCF)
_xyscf:   DI
          PUSH  DE
          POP   AF
          SCF
          PUSH  AF
          POP   DE
          EI
          LD    A,E
          RET
; si NZ suma uno en (HL); siempre avanza HL
_xycnt:   JR    Z,_xyc1
          INC   (HL)
_xyc1:    INC   HL
          RET

; ================================================================ CPUTST
; Pruebas de funcionamiento. A = 0 sin pi, 1 con pi.
CPUTST:   PUSH  AF
          CALL  P_ALLOC
          JR    NC,_ct0
          POP   AF
          LD    HL,_c_nopg
          JP    PRINT_LN
_ct0:     LD    (OVLBUF+38),A
          OUT   (PG_PORT0+1),A
          LD    HL,_c_t1
          CALL  PRINT
          CALL  CT1
          LD    DE,_e_t1
          CALL  CKSUM
          LD    HL,_c_t2
          CALL  PRINT
          CALL  CT2
          LD    DE,_e_t2
          CALL  CKSUM
          LD    HL,_c_t3
          CALL  PRINT
          CALL  CT3
          LD    DE,_e_t3
          CALL  CKSUM
          LD    HL,_c_t4
          CALL  PRINT
          CALL  CT4
          LD    DE,_e_t4
          CALL  CKSUM
          LD    HL,_c_t5
          CALL  PRINT
          CALL  CT5
          CALL  OKFAIL
          LD    HL,_c_t6
          CALL  PRINT
          CALL  CT6
          CALL  OKFAIL
          LD    HL,_c_t7
          CALL  PRINT
          CALL  CT7
          CALL  OKFAIL
          LD    HL,_c_t8
          CALL  PRINT
          CALL  CT8
          LD    DE,_e_t8
          CALL  CKSUM
          POP   AF
          OR    A
          JR    Z,_ctend
          LD    HL,_c_t9
          CALL  PRINT
          CALL  CPI
          JR    NZ,_ct9f
          LD    HL,_t_ok
          CALL  PRINT
          LD    HL,_c_pi1       ; "  3."
          CALL  PRINT
          LD    HL,DIG+2
          LD    B,PIN-1
_ct9p:    LD    A,(HL)
          RST   08h
          INC   HL
          DJNZ  _ct9p
          CALL  NL
          JR    _ctend
_ct9f:    CALL  FAILN
_ctend:   LD    A,(OVLBUF+38)
          JP    P_FREE

; Resultado de una prueba de si o no: Z bien
OKFAIL:   LD    HL,_t_ok
          JP    Z,PRINT_LN
FAILN:    LD    HL,_c_fail
          CALL  PRINT_LN
          JP    _fail

; Comparar la suma (CS1, CS2) con 4 bytes en (DE); si no da, mostrarla
CKSUM:    LD    HL,CS1
          LD    B,4
_ck1:     LD    A,(DE)
          CP    (HL)
          JR    NZ,_ck2
          INC   HL
          INC   DE
          DJNZ  _ck1
          LD    HL,_t_ok
          JP    PRINT_LN
_ck2:     LD    HL,_c_got
          CALL  PRINT
          LD    HL,(CS1)
          CALL  WRITE_16
          LD    A,' '
          RST   08h
          LD    HL,(CS2)
          CALL  WRITE_16
          LD    A,')'
          RST   08h
          CALL  NL
          JP    _fail

; ---------------------------------------------------------------- suma
CSCLR:    LD    HL,0
          LD    (CS1),HL
          LD    (CS2),HL
          RET
; sumar A (s1 += A; s2 += s1). Conserva BC, DE, HL
CFOLD:    PUSH  HL
          PUSH  DE
          LD    HL,(CS1)
          LD    E,A
          LD    D,0
          ADD   HL,DE
          LD    (CS1),HL
          EX    DE,HL
          LD    HL,(CS2)
          ADD   HL,DE
          LD    (CS2),HL
          POP   DE
          POP   HL
          RET
; sumar A y F (sin XF ni YF). Conserva BC, DE, HL
CFOLDAF:  PUSH  HL
          PUSH  AF
          POP   HL
          LD    A,H
          CALL  CFOLD
          LD    A,L
          AND   0D7h
          CALL  CFOLD
          POP   HL
          RET
; sumar H, L y F (sin XF ni YF). Conserva BC, DE, HL
CFOLDHL:  PUSH  HL
          PUSH  AF
          LD    A,H
          CALL  CFOLD
          LD    A,L
          CALL  CFOLD
          POP   HL
          LD    A,L
          AND   0D7h
          CALL  CFOLD
          POP   HL
          RET

; ---------------------------------------------------------------- 1. ALU 8
; 16 valores de B x 256 de A: ADD, ADC (C=1), SUB, SBC (C=1), AND, XOR, OR, CP
CT1:      CALL  CSCLR
          LD    HL,_t1b
          LD    C,16
_c1o:     LD    B,(HL)
          INC   HL
          PUSH  HL
          LD    E,0
_c1i:     LD    A,E
          ADD   A,B
          CALL  CFOLDAF
          LD    A,E
          SCF
          ADC   A,B
          CALL  CFOLDAF
          LD    A,E
          SUB   B
          CALL  CFOLDAF
          LD    A,E
          SCF
          SBC   A,B
          CALL  CFOLDAF
          LD    A,E
          AND   B
          CALL  CFOLDAF
          LD    A,E
          XOR   B
          CALL  CFOLDAF
          LD    A,E
          OR    B
          CALL  CFOLDAF
          LD    A,E
          CP    B
          CALL  CFOLDAF
          INC   E
          JR    NZ,_c1i
          POP   HL
          DEC   C
          JR    NZ,_c1o
          RET

; ---------------------------------------------------------------- 2. rotaciones
; 256 valores de A x acarreo 0/1 (F = solo C): RLCA RRCA RLA RRA y, del grupo
; CB, RLC RRC RL RR SLA SRA SRL
CT2:      CALL  CSCLR
          LD    D,0
_c2o:     LD    E,0
_c2i:     PUSH  DE
          POP   AF
          RLCA
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          RRCA
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          RLA
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          RRA
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          RLC   A
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          RRC   A
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          RL    A
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          RR    A
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          SLA   A
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          SRA   A
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          SRL   A
          CALL  CFOLDAF
          INC   E
          LD    A,E
          CP    2
          JR    C,_c2i
          INC   D
          JR    NZ,_c2o
          RET

; ---------------------------------------------------------------- 3. DAA
; 256 valores de A x 8 combinaciones de H, N y C: DAA, INC A, DEC A, NEG, CPL
CT3:      CALL  CSCLR
          LD    D,0
_c3o:     LD    HL,_fins
          LD    B,8
_c3i:     LD    E,(HL)
          PUSH  DE
          POP   AF
          DAA
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          INC   A
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          DEC   A
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          NEG
          CALL  CFOLDAF
          PUSH  DE
          POP   AF
          CPL
          CALL  CFOLDAF
          INC   HL
          DJNZ  _c3i
          INC   D
          JR    NZ,_c3o
          RET

; ---------------------------------------------------------------- 4. ALU 16
; 512 pares de un LFSR: ADD HL,DE; ADC HL,DE; SBC HL,DE (acarreo 0/1 alternado)
CT4:      CALL  CSCLR
          LD    HL,0ACE1h
          LD    (LFX),HL
          LD    HL,0
          LD    (ITER),HL
_c4l:     CALL  LFSR
          PUSH  HL
          CALL  LFSR
          EX    DE,HL
          POP   HL
          PUSH  HL
          CALL  _c4f
          ADD   HL,DE
          CALL  CFOLDHL
          POP   HL
          PUSH  HL
          CALL  _c4f
          ADC   HL,DE
          CALL  CFOLDHL
          POP   HL
          CALL  _c4f
          SBC   HL,DE
          CALL  CFOLDHL
          LD    HL,(ITER)
          INC   HL
          LD    (ITER),HL
          LD    A,H
          CP    2
          JR    C,_c4l
          RET
; F = acarreo de esta vuelta (bit 0 de ITER), A = 0. Conserva DE y HL
_c4f:     PUSH  HL
          PUSH  BC
          LD    A,(ITER)
          AND   1
          LD    C,A
          LD    B,0
          PUSH  BC
          POP   AF
          POP   BC
          POP   HL
          RET
; LFSR de Galois de 16 bits (B400h): HL = siguiente valor
LFSR:     LD    HL,(LFX)
          SRL   H
          RR    L
          JR    NC,_lf1
          LD    A,H
          XOR   0B4h
          LD    H,A
_lf1:     LD    (LFX),HL
          RET

; ---------------------------------------------------------------- 5. bloques
; LDIR de 256 bytes, LDDR solapado y CPIR. Z bien
CT5:      LD    HL,BLKS         ; origen: i*7+3 (todos distintos)
          LD    B,0
          LD    A,3
_c5f:     LD    (HL),A
          ADD   A,7
          INC   HL
          DJNZ  _c5f
          LD    HL,BLKD
          LD    B,0
_c5z:     LD    (HL),0
          INC   HL
          DJNZ  _c5z
          LD    HL,BLKS
          LD    DE,BLKD
          LD    BC,256
          LDIR
          LD    A,B
          OR    C
          JR    NZ,_c5bad
          LD    A,H
          CP    (BLKS+256)/256
          JR    NZ,_c5bad
          LD    A,D
          CP    (BLKD+256)/256
          JR    NZ,_c5bad
          LD    A,L
          OR    E
          JR    NZ,_c5bad
          LD    HL,BLKS
          LD    DE,BLKD
          LD    B,0
_c5c:     LD    A,(DE)
          CP    (HL)
          JR    NZ,_c5bad
          INC   HL
          INC   DE
          DJNZ  _c5c
          ; LDDR: correr el destino un byte hacia arriba
          LD    HL,BLKD+254
          LD    DE,BLKD+255
          LD    BC,255
          LDDR
          LD    HL,BLKS
          LD    DE,BLKD+1
          LD    B,255
_c5d:     LD    A,(DE)
          CP    (HL)
          JR    NZ,_c5bad
          INC   HL
          INC   DE
          DJNZ  _c5d
          ; CPIR: buscar el byte 9Ch del origen
          LD    A,(BLKS+9Ch)
          LD    HL,BLKS
          LD    BC,256
          CPIR
          JR    NZ,_c5bad
          JP    PO,_c5bad       ; P/V = 1: quedan bytes (BC no es 0)
          LD    A,B
          OR    A
          JR    NZ,_c5bad
          LD    A,C
          CP    256-9Dh
          JR    NZ,_c5bad
          LD    A,L
          CP    (BLKS+9Dh)&0FFh
          JR    NZ,_c5bad
          XOR   A
          RET
_c5bad:   OR    1
          RET

; ---------------------------------------------------------------- 6. 32x32
; Multiplicacion de 32 x 32 bits -> 64 bits (sumar y correr). Z bien
CT6:      LD    HL,_t6t
          LD    C,4
_c6l:     LD    DE,MA
          PUSH  BC
          LD    BC,8
          LDIR                  ; MA y MB
          POP   BC
          PUSH  HL
          PUSH  BC
          CALL  MUL32             ; (usa BC)
          POP   BC
          POP   HL
          LD    DE,MR
          LD    B,8
_c6c:     LD    A,(DE)
          CP    (HL)
          JR    NZ,_c6bad
          INC   HL
          INC   DE
          DJNZ  _c6c
          DEC   C
          JR    NZ,_c6l
          XOR   A
          RET
_c6bad:   OR    1
          RET
; MR = MA * MB
MUL32:    LD    HL,MB
          LD    DE,MR
          LD    BC,4
          LDIR
          LD    HL,MR+4
          LD    B,4
_m0:      LD    (HL),0
          INC   HL
          DJNZ  _m0
          LD    B,32
_m1:      PUSH  BC
          LD    A,(MR)
          RRA                   ; C = bit 0
          JR    NC,_m3
          LD    HL,MR+4
          LD    DE,MA
          LD    B,4
          OR    A
_m2:      LD    A,(DE)
          ADC   A,(HL)
          LD    (HL),A
          INC   HL
          INC   DE
          DJNZ  _m2             ; C = acarreo del byte alto
          JR    _m4
_m3:      OR    A
_m4:      LD    HL,MR+7
          LD    B,8
_m5:      RR    (HL)
          DEC   HL
          DJNZ  _m5
          POP   BC
          DJNZ  _m1
          RET

; ---------------------------------------------------------------- 7. raiz
; Raiz cuadrada entera de 32 bits (bit por bit). Z bien
CT7:      LD    HL,_t7t
          LD    C,8
_c7l:     LD    DE,SQN
          PUSH  BC
          LD    BC,4
          LDIR
          POP   BC
          PUSH  HL
          PUSH  BC
          CALL  SQRT32            ; (usa BC)
          POP   BC
          POP   HL
          LD    DE,SQRES
          LD    B,4
_c7c:     LD    A,(DE)
          CP    (HL)
          JR    NZ,_c6bad
          INC   HL
          INC   DE
          DJNZ  _c7c
          DEC   C
          JR    NZ,_c7l
          XOR   A
          RET
SQRT32:   LD    HL,SQRES
          CALL  ZERO32
          LD    HL,SQBIT
          CALL  ZERO32
          LD    A,40h
          LD    (SQBIT+3),A
_sq1:     LD    HL,SQN          ; mientras bit > numero: bit /= 4
          LD    DE,SQBIT
          CALL  CP32
          JR    NC,_sq2
          LD    HL,SQBIT
          CALL  SHR32
          CALL  SHR32
          JR    _sq1
_sq2:     LD    HL,SQBIT        ; mientras bit no sea 0
          CALL  IS032
          RET   Z
          LD    HL,SQRES        ; T = resultado + bit
          LD    DE,SQBIT
          LD    BC,SQT
          CALL  ADD32
          LD    HL,SQN
          LD    DE,SQT
          CALL  CP32
          JR    C,_sq3
          CALL  SUB32           ; numero -= T
          LD    HL,SQRES
          CALL  SHR32
          LD    DE,SQBIT
          LD    B,H
          LD    C,L
          CALL  ADD32           ; resultado = resultado/2 + bit
          JR    _sq4
_sq3:     LD    HL,SQRES
          CALL  SHR32
_sq4:     LD    HL,SQBIT
          CALL  SHR32
          CALL  SHR32
          JR    _sq2
; (HL) - (DE): C si (HL) < (DE). Conserva BC, DE, HL
CP32:     PUSH  HL
          PUSH  DE
          PUSH  BC
          LD    B,4
          OR    A
_cp1:     LD    A,(DE)
          LD    C,A
          LD    A,(HL)
          SBC   A,C
          INC   HL
          INC   DE
          DJNZ  _cp1
          POP   BC
          POP   DE
          POP   HL
          RET
; (HL) -= (DE). Conserva BC, DE, HL
SUB32:    PUSH  HL
          PUSH  DE
          PUSH  BC
          LD    B,4
          OR    A
_sb1:     LD    A,(DE)
          LD    C,A
          LD    A,(HL)
          SBC   A,C
          LD    (HL),A
          INC   HL
          INC   DE
          DJNZ  _sb1
          POP   BC
          POP   DE
          POP   HL
          RET
; (BC) = (HL) + (DE). Conserva HL y DE
ADD32:    PUSH  HL
          PUSH  DE
          OR    A
          LD    A,(DE)
          ADC   A,(HL)
          LD    (BC),A
          INC   HL
          INC   DE
          INC   BC
          LD    A,(DE)
          ADC   A,(HL)
          LD    (BC),A
          INC   HL
          INC   DE
          INC   BC
          LD    A,(DE)
          ADC   A,(HL)
          LD    (BC),A
          INC   HL
          INC   DE
          INC   BC
          LD    A,(DE)
          ADC   A,(HL)
          LD    (BC),A
          POP   DE
          POP   HL
          RET
; (HL) /= 2. Conserva HL
SHR32:    PUSH  HL
          INC   HL
          INC   HL
          INC   HL
          OR    A
          RR    (HL)
          DEC   HL
          RR    (HL)
          DEC   HL
          RR    (HL)
          DEC   HL
          RR    (HL)
          POP   HL
          RET
; Z si (HL) es 0. Conserva HL
IS032:    PUSH  HL
          LD    A,(HL)
          INC   HL
          OR    (HL)
          INC   HL
          OR    (HL)
          INC   HL
          OR    (HL)
          POP   HL
          RET
ZERO32:   XOR   A
          LD    (HL),A
          INC   HL
          LD    (HL),A
          INC   HL
          LD    (HL),A
          INC   HL
          LD    (HL),A
          RET

; ---------------------------------------------------------------- 8. Hanoi
; Torres de Hanoi con 10 discos, recursiva: 1023 movimientos
CT8:      CALL  CSCLR
          LD    HL,0
          LD    (HCNT),HL
          LD    A,10
          LD    B,1             ; de
          LD    C,3             ; a
          LD    D,2             ; por
          CALL  HANOI
          LD    HL,(HCNT)       ; el numero de movimientos entra en la suma
          LD    A,L
          CALL  CFOLD
          LD    A,H
          JP    CFOLD
; A discos de B a C pasando por D
HANOI:    OR    A
          RET   Z
          PUSH  AF
          PUSH  BC
          PUSH  DE
          DEC   A
          LD    E,C             ; n-1 de B a D por C
          LD    C,D
          LD    D,E
          CALL  HANOI
          POP   DE
          POP   BC
          PUSH  BC
          PUSH  DE
          LD    HL,(HCNT)       ; mover de B a C
          INC   HL
          LD    (HCNT),HL
          LD    A,B
          RLCA
          RLCA
          RLCA
          RLCA
          OR    C
          CALL  CFOLD
          POP   DE
          POP   BC
          POP   AF
          DEC   A               ; n-1 de D a C por B
          LD    E,B
          LD    B,D
          LD    D,E
          JR    HANOI

; ---------------------------------------------------------------- 9. pi
; 100 cifras de pi con el algoritmo de goteo de Rabinowitz y Wagon (16 bits:
; el mayor valor intermedio es 11538). Deja las cifras en DIG ("03141...").
; Z si son las de _pidig
CPI:      LD    HL,ARR
          LD    BC,PILEN
_pi0:     LD    (HL),2
          INC   HL
          LD    (HL),0
          INC   HL
          DEC   BC
          LD    A,B
          OR    C
          JR    NZ,_pi0
          XOR   A
          LD    (NINES),A
          LD    (PRED),A
          LD    HL,DIG
          LD    (PIP),HL
          LD    A,PIN
          LD    (PJ),A
_pij:     LD    HL,0
          LD    (PQ),HL
          LD    HL,PILEN
          LD    (PII),HL
_pii:     LD    HL,(PII)        ; puntero a a[i-1]
          DEC   HL
          ADD   HL,HL
          LD    DE,ARR
          ADD   HL,DE
          PUSH  HL
          LD    E,(HL)
          INC   HL
          LD    D,(HL)
          EX    DE,HL           ; HL = a
          ADD   HL,HL
          LD    D,H
          LD    E,L
          ADD   HL,HL
          ADD   HL,HL
          ADD   HL,DE           ; 10*a
          PUSH  HL
          LD    DE,(PQ)
          LD    BC,(PII)
          CALL  MUL16           ; q*i
          POP   DE
          ADD   HL,DE           ; x
          LD    BC,(PII)
          SLA   C
          RL    B
          DEC   BC              ; 2i-1
          CALL  DIV16
          LD    (PQ),HL
          POP   HL
          LD    (HL),E          ; a[i-1] = x mod (2i-1)
          INC   HL
          LD    (HL),D
          LD    HL,(PII)
          DEC   HL
          LD    (PII),HL
          LD    A,H
          OR    L
          JR    NZ,_pii
          LD    HL,(PQ)         ; a[0] = q mod 10; q = q div 10
          LD    BC,10
          CALL  DIV16
          LD    (ARR),DE
          LD    A,L
          CP    9
          JR    NZ,_pi1
          LD    HL,NINES
          INC   (HL)
          JR    _pin
_pi1:     CP    10
          JR    NZ,_pi2
          LD    A,(PRED)
          INC   A
          CALL  PIOUT
          XOR   A
          CALL  PINS            ; los nueves pendientes salen como ceros
          XOR   A
          LD    (PRED),A
          JR    _pin
_pi2:     PUSH  AF
          LD    A,(PRED)
          CALL  PIOUT
          POP   AF
          LD    (PRED),A
          LD    A,9
          CALL  PINS
_pin:     LD    HL,PJ
          DEC   (HL)
          JR    NZ,_pij
          LD    A,(PRED)
          CALL  PIOUT
          LD    HL,DIG          ; comparar
          LD    DE,_pidig
          LD    B,PIN+1
_pic:     LD    A,(DE)
          CP    (HL)
          RET   NZ
          INC   HL
          INC   DE
          DJNZ  _pic
          RET
; escribir la cifra A
PIOUT:    PUSH  HL
          LD    HL,(PIP)
          ADD   A,'0'
          LD    (HL),A
          INC   HL
          LD    (PIP),HL
          POP   HL
          RET
; escribir la cifra A tantas veces como NINES, y dejar NINES en 0
PINS:     LD    C,A
          LD    A,(NINES)
          OR    A
          RET   Z
          LD    B,A
_pns:     LD    A,C
          CALL  PIOUT
          DJNZ  _pns
          XOR   A
          LD    (NINES),A
          RET
; HL = DE * BC (16 bits bajos)
MUL16:    LD    HL,0
          LD    A,16
_mu1:     ADD   HL,HL
          SLA   C
          RL    B
          JR    NC,_mu2
          ADD   HL,DE
_mu2:     DEC   A
          JR    NZ,_mu1
          RET
; HL / BC -> HL cociente, DE resto
DIV16:    LD    DE,0
          LD    A,16
_dv1:     ADD   HL,HL
          EX    DE,HL
          ADC   HL,HL
          OR    A
          SBC   HL,BC
          JR    NC,_dv2
          ADD   HL,BC
          EX    DE,HL
          JR    _dv3
_dv2:     EX    DE,HL
          INC   L
_dv3:     DEC   A
          JR    NZ,_dv1
          RET

; ---------------------------------------------------------------- datos
_t1b:     DEFB  00h,01h,02h,0Fh,10h,1Fh,3Ch,55h,7Fh,80h,81h,0AAh,0C3h,0F0h,0FEh,0FFh
_fins:    DEFB  00h,01h,02h,03h,10h,11h,12h,13h
; sumas esperadas (s1, s2), de tools/cputest_ref.py
_e_t1:    DEFW  5444h,77D4h
_e_t2:    DEFW  0A000h,0800h
_e_t3:    DEFW  0DB0h,0C6E8h
_e_t4:    DEFW  6D64h,6F43h
_e_t8:    DEFW  884Ah,89ECh
; multiplicaciones: a, b, a*b (todo de byte bajo a alto)
_t6t:     DEFW  5678h,1234h, 0DEF0h,9ABCh, 2080h,242Dh,0EA4Eh,0B00h
          DEFW  0FFFFh,0FFFFh, 0FFFFh,0FFFFh, 0001h,0000h,0FFFEh,0FFFFh
          DEFW  0000h,0001h, 0000h,0001h, 0000h,0000h,0001h,0000h
          DEFW  0BEEFh,0DEADh, 0003h,0000h, 3CCDh,9C09h,0002h,0000h
; raices: n, raiz(n)
_t7t:     DEFW  0,0, 0,0
          DEFW  1,0, 1,0
          DEFW  2,0, 1,0
          DEFW  99,0, 9,0
          DEFW  0001h,0FFFEh, 0FFFFh,0
          DEFW  0FFFFh,0FFFFh, 0FFFFh,0
          DEFW  4240h,000Fh, 1000,0
          DEFW  0000h,4000h, 8000h,0
_pidig:   DEFB  "0314159265358979323846264338327950288419716939937510"
          DEFB  "58209749445923078164062862089986280348253421170679"

_c_cpu:   DEFB  "CPU                      ",0
_c_ez80:  DEFB  "eZ80",0
_c_z180:  DEFB  "Z180 / HD64180",0
_c_z280:  DEFB  "Z280",0
_c_u880n: DEFB  "U880 (newer: MME, Thesys, MMN 80CPU)",0
_c_u880v: DEFB  "U880 (older: MME U880, KR1858VM1)",0
_c_lh5080:DEFB  "Sharp LH5080A",0
_c_nmos:  DEFB  "Zilog Z80 NMOS or compatible (Z8400, MK3880, LH0080)",0
_c_d780:  DEFB  "NEC D780C NMOS (or GoldStar Z8400)",0
_c_kr:    DEFB  "KR1858VM1",0
_c_necn:  DEFB  "NEC-type NMOS clone",0
_c_nmosx: DEFB  "unknown NMOS Z80 clone",0
_c_cmos:  DEFB  "Zilog Z84C00 CMOS",0
_c_tosh:  DEFB  "Toshiba TMPZ84C00 / ST Z84C00 CMOS",0
_c_nec:   DEFB  "NEC D70008AC CMOS",0
_c_cmosx: DEFB  "unknown CMOS Z80 clone",0
_c_xy:    DEFB  " (XF/YF ",0
_c_nopg:  DEFB  "CPU tests: no free RAM page (RD 0 frees the RAM disk)",0
_c_t1:    DEFB  "CPU 8-bit ALU            ",0
_c_t2:    DEFB  "CPU rotates and shifts   ",0
_c_t3:    DEFB  "CPU DAA, INC, DEC, NEG   ",0
_c_t4:    DEFB  "CPU 16-bit ALU           ",0
_c_t5:    DEFB  "CPU LDIR, LDDR, CPIR     ",0
_c_t6:    DEFB  "CPU 32x32 multiply       ",0
_c_t7:    DEFB  "CPU 32-bit square root   ",0
_c_t8:    DEFB  "CPU Hanoi (recursion)    ",0
_c_t9:    DEFB  "CPU pi, 100 digits       ",0
_c_pi1:   DEFB  13,10,"  3.",0
_c_got:   DEFB  " FAIL (sum ",0
_c_fail:  DEFB  " FAIL",0
