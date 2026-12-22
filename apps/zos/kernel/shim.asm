; ============================================================================
;  ZOS - el puente (FC00-FFFF): la plantilla que se copia en cada proceso.
;  Vive al final de la segunda pagina del nucleo (desde la 0.7, para dejar
;  lugar en la primera); se ensambla para FC00.
; ============================================================================
; ---------------------------------------------------------------------------
;  la plantilla: se ensambla para FC00 y se copia en cada proceso
; ---------------------------------------------------------------------------
        DISP SHIM
sh_base:
        db "ZOS",ZOSVER,0,0     ; FC00 (numero de serie, se puede pisar)
        jp bdos_e               ; FC06: entrada de la BDOS

bdos_e: di
        ld a,0FFh               ; un programa con su propia IM 2 (o IM 1) no deja al
        ld i,a                  ; nucleo sin interrupciones (1.0.5)
        im 2
        ld (SH_USP),sp
        ld a,(SH_KPG)
        out (PG0),a
        ld a,KDPG
        out (PG1),a
        ld sp,(SH_KSP)
        ld a,1
        ld (SH_KMODE),a
        ei
        push ix
        push iy
        call k_bdos             ; C = funcion, DE = parametro -> HL
        pop iy
        pop ix
sh_ret: ld a,l                   ; HL = resultado (A = L, B = H)
        ld b,h
; vuelta al programa con A
sh_x:   di
        ld (SH_TMP),a
        xor a
        ld (SH_KMODE),a
        ld a,(SH_UM+2)
        out (PG2),a
        ld a,(SH_UM+1)
        out (PG1),a
        ld a,(SH_UM)
        out (PG0),a
        ld sp,(SH_USP)
        ld a,(SH_TMP)
        ei
        ret

; servicios de ZIOS (RST 30h): C = servicio, B, DE, HL -> A, DE, HL
zios_e: di
        ld (SH_USP),sp
        ld a,(SH_KPG)
        out (PG0),a
        ld a,KDPG
        out (PG1),a
        ld sp,(SH_KSP)
        ld a,1
        ld (SH_KMODE),a
        ei
        push ix
        push iy
        call k_zios
        pop iy
        pop ix
        jr sh_x

; primera vez que corre un proceso: viene del nucleo con DI
; HL = tope de la TPA (FC00), como CP/M 2.2, que deja en HL la direccion del
; CCP. Con HL = 0 los programas para ZCPR3 (BDS C Z2.0) veian la palabra en
; 001Bh igual a HL, creian tener un entorno Z3 en 0000 y se salian.
; DE = BC = 0 (L = 00 porque TPATOP termina en 00)
sh_start:
        ld hl,TPATOP
        ld d,l
        ld e,l
        ld b,l
        ld c,l
        jr sh_x
        ASSERT low TPATOP == 0

; 0-16: cada destino pone su numero y se salta los siguientes (LD HL,nn se
; come el LD A del siguiente: HL no es dato de ninguna de estas)
bs_0:   ld a,0
        db 21h
bs_1:   ld a,1
        db 21h
bs_2:   ld a,2
        db 21h
bs_3:   ld a,3
        db 21h
bs_4:   ld a,4
        db 21h
bs_5:   ld a,5
        db 21h
bs_6:   ld a,6
        db 21h
bs_7:   ld a,7
        db 21h
bs_8:   ld a,8
        db 21h
bs_9:   ld a,9
        db 21h
bs_10:  ld a,10
        db 21h
bs_11:  ld a,11
        db 21h
bs_12:  ld a,12
        db 21h
bs_13:  ld a,13
        db 21h
bs_14:  ld a,14
        db 21h
bs_15:  ld a,15
        db 21h
bs_16:  ld a,16
; el arranque en caliente con RSX va por la cadena de la BDOS (como la BDOS 0)
        cp 1
        jr nz,bios_e
        ld a,(sh_rsx)
        or a
        ld a,1
        jr z,bios_e
        ld (sh_inwb),a
        ld c,0
        jp 0005h
; entrada de la BIOS: A = numero de funcion
bios_e: di                      ; (como en bdos_e: hasta SH_KMODE = 1)
        ld (SH_ID),a
        ld (SH_USP),sp
        ld a,(SH_KPG)
        out (PG0),a
        ld a,KDPG
        out (PG1),a
        ld sp,(SH_KSP)
        ld a,1
        ld (SH_KMODE),a
        ld a,(SH_ID)            ; (una interrupcion puede cambiar SH_ID)
        ei
        push ix
        push iy
        call k_bios
        pop iy
        pop ix
        jp sh_ret


; interrupciones: cada vector empuja AF y pone su numero en A
        MACRO ISRSTUB n
        push af
        ld a,n
        jr isr_c
        ENDM
isr0:   ISRSTUB 0
isr1:   ISRSTUB 1
isr2:   ISRSTUB 2
isr3:   ISRSTUB 3
isr4:   ISRSTUB 4
isr5:   ISRSTUB 5
isr6:   ISRSTUB 6
isr7:   ISRSTUB 7

isr_c:  ld (SH_ID),a
        ld a,(SH_KMODE)
        or a
        jr nz,.k
        ld (SH_USP),sp          ; desde el programa
        ld a,(SH_KPG)
        out (PG0),a
        ld a,KDPG
        out (PG1),a
        ld sp,(SH_KSP)
        ld a,1
        ld (SH_KMODE),a
        push bc
        push de
        push hl
        call sh_reti            ; RETI ya: si se cambia de proceso, la cadena de
                                ; prioridades no puede quedar con la interrupcion en servicio
        call k_irq_u            ; puede cambiar de proceso
        di                      ; (si cambio, volvio con EI: una interrupcion
        pop hl                  ; con SH_KMODE en 0 y las paginas del nucleo
        pop de                  ; guardaba la pila del nucleo como la del
        pop bc                  ; programa: el shell volvia a empezar)
        xor a
        ld (SH_KMODE),a
        ld a,(SH_UM+2)
        out (PG2),a
        ld a,(SH_UM+1)
        out (PG1),a
        ld a,(SH_UM)
        out (PG0),a
        ld sp,(SH_USP)
        pop af
        ei
        reti
.k:     push bc                 ; desde el nucleo: no se cambia de proceso
        push de
        push hl
        ld a,(SH_KPG)           ; (el nucleo pudo estar en su segunda pagina)
        out (PG0),a
        call k_irq_k
        ld a,(CURW0)
        out (PG0),a
        pop hl
        pop de
        pop bc
        pop af
        ei
        reti

sh_reti:
        reti
sh_rsx: db 0                    ; 1: el programa tiene RSX (de CP/M 3)
sh_inwb: db 0                   ; 1: ya paso por el arranque en caliente de la BIOS
; antes del programa, con RSX: la llamada 59 (cargar) que hace el CCP de
; CP/M 3 antes de cada programa (SAVE se entera ahi de que viene uno)
sh_c3pre:
        ld c,59
        ld de,0
        db 0CDh                 ; call: a los RSX que ya estaban (no a los del
sh_c3ent: dw BDOSE              ; programa, que CP/M 3 pone en esa llamada)
        ret
sh_codeend:
        ; FD84: la tabla de dispositivos de CP/M 3 (BIOS 20 por la BDOS 50, para
        ; DEVICE): nombre (6), modo (1 entrada, 2 salida, 8 serie), velocidad.
        ; El bit de cada uno en los vectores del SCB: 15 CRT, 14 SIOB
sh_devtbl:
        db "CRT   ",3,0             ; la consola del programa (la suya: SIO A, B o virtual)
        db "SIOB  ",0Bh,0           ; la SIO B
        db 0
        DISPLAY "shim libre antes del SCB: ", /D, SCB-4-$
        ASSERT $ <= SCB-4
        ds SCB-4-$, 0
        dw BDOSE                ; FD98: la BDOS "real" (pagina+98h, la usan GET y PUT)
        dw 0
        ; FD9C: el SCB de CP/M 3 (cada programa tiene el suyo; ver cpm3.asm)
sh_scb: db 0,0,0,0,0,31h        ; +05: version
        ds 10h-6, 0
        dw 0                    ; +10: codigo de retorno
        ds 1Ah-12h, 0
        db 79                   ; +1A: ancho de la consola - 1
        db 0                    ; +1B: columna
        db 24                   ; +1C: lineas
        ds 22h-1Dh, 0
        dw 8000h                ; +22: CIVEC (consola)
        dw 8000h                ; +24: COVEC
        dw 4000h                ; +26: AIVEC (auxiliar)
        dw 4000h                ; +28: AOVEC
        dw 4000h                ; +2A: LOVEC (impresora: la SIO B)
        ds 33h-2Ch, 0
        dw 0                    ; +33: modo de consola
        ds 37h-35h, 0
        db '$'                  ; +37: delimitador de la funcion 9
        db 0                    ; +38: impresora
        ds 3Ah-39h, 0
        dw SCB                  ; +3A: donde esta el SCB
        dw 0080h                ; +3C: DMA
        db 0                    ; +3E: unidad
        ds 44h-3Fh, 0
        db 0                    ; +44: usuario
        ds 4Ah-45h, 0
        db 1                    ; +4A: registros por lectura
        db 0                    ; +4B: modo de error
        db 0,0FFh,0FFh,0FFh     ; +4C: cadena de busqueda de unidades
        db 0                    ; +50: unidad temporal
        ds 58h-51h, 0
        ds 5                    ; +58: fecha y hora
        dw 0FCFCh               ; +5D: base de la memoria comun: el puente (CP/M 3 con bancos: SET deja poner claves)
        ds 62h-5Fh, 0
        dw BDOSE                ; +62 (pagina+FEh): la entrada de la BDOS
        ASSERT $ = SCB+64h
        ds ALVCOPY-$, 0
        ds 256, 0               ; FE00: copia del vector de asignacion
        ; FF00: la BIOS de CP/M 3, 33 entradas. 0-16 (las de CP/M 2.2) son JP,
        ; cada una a su propio destino (MBASIC y otros copian esos destinos y
        ; los llaman directo); 17-32 son CALL bb_d (saca el numero de la vuelta)
bb_0:   ; (etiquetas solo para contar)
        jp bs_0
        jp bs_1
        jp bs_2
        jp bs_3
        jp bs_4
        jp bs_5
        jp bs_6
        jp bs_7
        jp bs_8
        jp bs_9
        jp bs_10
        jp bs_11
        jp bs_12
        jp bs_13
        jp bs_14
        jp bs_15
        jp bs_16
        REPT 16
        call bb_d
        ENDR
; bb_d: (SP) = FF03 + 3n -> A = n
bb_d:   ex (sp),hl
        ld a,l
        ld h,0FEh
.d:     inc h
        sub 3
        jr nc,.d
        ld a,h
        pop hl
        jp bios_e
; las ultimas interrupciones (no caben abajo)
isr8:   push af
        ld a,8
        jp isr_c
isr9:   push af
        ld a,9
        jp isr_c
isr10:  push af
        ld a,10
        jp isr_c
isr11:  push af
        ld a,11
        jp isr_c
isr12:  push af
        ld a,12
        jp isr_c
        DISPLAY "shim libre antes del DPB: ", /D, DPBCOPY-$
        ASSERT $ <= DPBCOPY
        ds DPBCOPY-$, 0
        ds 32, 0                ; FF90: copia del DPB
        ds 44, 0                ; FFB0: datos del puente (SH_USP..., BIOS de disco, DPH)
        db "ZOS",ZOSVER         ; FFDC: firma (los programas la miran para saber que corren en ZOS)
        ds VECTAB-$, 0
        ; FFE0: vectores. SIO: E0-EE (estado en el vector), CTC: F0-F6
        dw isr0, isr1, isr2, isr3, isr4, isr5, isr6, isr7
        dw isr8, isr9, isr10, isr11, isr12, isr12, isr12, isr12
        ENT
