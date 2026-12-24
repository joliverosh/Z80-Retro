; ============================================================================
; ZOS - los archivos que se estan escribiendo (1.0.7)
;
; Borrar (BDOS 19), renombrar (23) o truncar (99) un archivo que otro proceso
; esta escribiendo dejaba libres sus bloques: el que escribia seguia en ellos
; y otro archivo los podia tomar. Ahora se niega, como un archivo R/O: A = FF,
; H = 5 (el codigo de MP/M para esto) y "File Currently Open". Crear (22) otro
; con el mismo nombre tambien: quedaria dos veces en el directorio.
;
; ULOCK: ULN entradas de proceso (0 libre), unidad, usuario y nombre. Se anota
; al tomar un bloque y en la primera escritura despues de abrir; se borra al
; cerrar (BDOS 16), al terminar el proceso y, los de un shell, cuando pide una
; orden. Lo propio no estorba: un programa puede borrar lo que escribe. Si no
; hay lugar no se anota, y ese archivo queda sin proteger, como antes.
; ============================================================================
ULOCK   equ PTAB+NPROC*PSIZE    ; lo que sobra de la pagina de la tabla de procesos
ULSZ    equ 14
ULN     equ 18
        ASSERT ULOCK+ULN*ULSZ <= HASH

; ul_cmp: IX = entrada, HL = nombre, C = usuario -> Z si es ese archivo de
; FDRV. Cambia A y DE
ul_cmp: ld a,(FDRV)
        cp (ix+1)
        ret nz
        ld a,c
        cp (ix+2)
        ret nz
        push hl
        push bc
        push ix
        pop de
        inc de
        inc de
        inc de
        ld b,11
.l:     ld a,(de)
        xor (hl)
        and 7Fh
        jr nz,.x
        inc hl
        inc de
        djnz .l
.x:     pop bc
        pop hl
        ret

; ul_me: A = el proceso que corre, C = su usuario, HL = el nombre de KFCB
ul_me:  ld ix,(CURP)
        ld c,(ix+P_USER)
        ld a,(ix+P_PID)
        ld hl,KFCB+1
        ret

; x_ulmark: el que corre escribe en el archivo de KFCB. Conserva DE e IX
x_ulmark:
        push ix
        push de
        call ul_me
        ld de,0                 ; DE = la primera libre
        ld b,ULN
        ld ix,ULOCK
.l:     push af
        ld a,(ix+0)
        or a
        jr nz,.o
        ld a,d
        or e
        jr nz,.n
        push ix
        pop de
        jr .n
.o:     pop af
        push af
        cp (ix+0)
        jr nz,.n
        push de
        call ul_cmp
        pop de
        jr z,.x                 ; ya estaba
.n:     push bc
        ld bc,ULSZ
        add ix,bc
        pop bc
        pop af
        djnz .l
        ld b,a
        ld a,d
        or e
        jr z,.r                 ; no hay lugar
        ld a,b
        ld (de),a
        inc de
        ld a,(FDRV)
        ld (de),a
        inc de
        ld a,c
        ld (de),a
        inc de
        ld bc,11
        ldir
.r:     pop de
        pop ix
        ret
.x:     pop af
        jr .r

; ul_other: HL = nombre, C = usuario -> carry (y ERRX = 5) si lo escribe OTRO
; proceso. Cambia todo menos HL y C
ul_other:
        ld ix,(CURP)
        ld a,(ix+P_PID)
        ld ix,ULOCK
        ld b,ULN
.l:     push af
        ld e,a
        ld a,(ix+0)
        or a
        jr z,.n
        cp e
        jr z,.n
        call ul_cmp
        jr z,.y
.n:     ld de,ULSZ
        add ix,de
        pop af
        djnz .l
        or a
        ret
.y:     pop af
        ld a,5
        ld (ERRX),a
        scf
        ret

; x_uluse: carry si otro proceso escribe en el archivo de KFCB
x_uluse:
        call ul_me
        jr ul_other

; x_rofent: para rof_scan. HL = entrada que se va a borrar o renombrar: carry
; si la escribe otro, o si pide una clave que no se dio (x_pwent)
x_rofent:
        ld a,(ROFLAG)           ; (0: solo los atributos)
        or a
        jr z,.p
        push ix
        push hl
        ld c,(hl)
        inc hl
        call ul_other
        pop hl
        pop ix
        ret c
.p:     jp x_pwent

; x_ulcls: el que corre cerro el archivo de KFCB
; ul_rel: HL = entrada del directorio que el que corre borra o renombra. Conserva HL e IX
x_ulcls:
        call ul_me
        jr ul_r1
ul_rel: push ix                 ; (la ranura, que usa dir_write)
        push hl
        ld c,(hl)
        inc hl
        call ul_r1
        pop hl
        pop ix
        ret
ul_r1:  ld ix,(CURP)
        ld a,(ix+P_PID)
        ld ix,ULOCK
        ld b,ULN
.l:     push af
        cp (ix+0)
        jr nz,.n
        call ul_cmp
        jr nz,.n
        ld (ix+0),0
.n:     ld de,ULSZ
        add ix,de
        pop af
        djnz .l
        ret

; x_close: BDOS 16
x_close:
        CALL0 f_close
        push af
        call x_ulcls
        pop af
        ret

; x_ulexit: termina el proceso que corre, o es un shell que pide una orden
x_ulexit:
        ld ix,(CURP)
        ld a,(ix+P_PID)
        ld hl,ULOCK
        ld de,ULSZ
        ld b,ULN
.l:     cp (hl)
        jr nz,.n
        ld (hl),0
.n:     add hl,de
        djnz .l
        ret
