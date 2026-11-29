; bcz.s - los dos lazos de bc.c que mas tiempo llevan, en asm (SDCC 4.2, sdcccall 1)
; Usan una pagina de 256 bytes (_zpage es su byte alto):
;   +0..+9     la fila de productos q*0 .. q*9 (la arma cada llamada)
;   +10..+109  NW: la cifra nueva de w, por d = q*v + prestamo - w (de -9 a 90)
;   +110..+209 BR: el prestamo que sale
; (C) OLIVEROS 2026
        .module bcz
        .globl  _zpage
        .area   _CODE

; arma la fila: q (en L) * 0..9 en la pagina. Cambia A, B, DE.
fila:   ld      a,(_zpage)
        ld      d,a
        ld      e,#0
        xor     a
        ld      b,#10
fila1:  ld      (de),a
        inc     e
        add     a,l
        djnz    fila1
        ret

; void mulrow(uint16_t *rp, const uint8_t *bp, uint16_t ai, uint16_t cnt)
;   cnt veces: *rp += ai * *bp; rp -= 1 (palabra); bp -= 1
_mulrow::
        pop     iy              ; el retorno
        ex      (sp),hl         ; HL = ai, (sp) = rp
        push    de              ; bp
        call    fila
        pop     de              ; bp
        pop     hl              ; rp
        pop     bc              ; cnt
        push    iy
        ld      a,b
        or      a,c
        ret     z
        push    hl              ; el fin: bp - cnt
        ld      h,d
        ld      l,e
        or      a,a
        sbc     hl,bc
        ld      a,l
        ld      (mr_el+1),a
        ld      a,h
        ld      (mr_eh+1),a
        pop     hl
        ld      a,(_zpage)
        ld      b,a
mr_lp:  ld      a,(de)
        dec     de
        ld      c,a
        ld      a,(bc)
        add     a,(hl)
        ld      (hl),a
        jr      nc,mr_nc
        inc     hl
        inc     (hl)
        dec     hl
mr_nc:  dec     hl
        dec     hl
        ld      a,e
mr_el:  cp      a,#0
        jp      nz,mr_lp
        ld      a,d
mr_eh:  cp      a,#0
        jp      nz,mr_lp
        ret

; uint8_t mulsub(uint8_t *wp, const uint8_t *vp, uint16_t nv, uint16_t q)
;   wp = &w[nv], vp = &v[nv-1]: w[1..nv] -= q * v[0..nv-1], de derecha a izquierda,
;   con prestamo; devuelve el prestamo que queda para w[0]
_mulsub::
        pop     iy              ; el retorno
        pop     bc              ; nv
        ex      (sp),hl         ; HL = q, (sp) = wp
        push    de
        push    bc
        call    fila
        pop     bc              ; nv
        pop     de              ; vp
        pop     hl              ; wp
        push    iy
        ld      a,b
        or      a,c
        ret     z               ; (A = 0)
        push    hl              ; el fin: wp - nv
        or      a,a
        sbc     hl,bc
        ld      a,l
        ld      (ms_el+1),a
        ld      a,h
        ld      (ms_eh+1),a
        pop     hl
        xor     a,a
        ld      (ms_br+1),a
        ld      a,(_zpage)
        ld      b,a
ms_lp:  ld      a,(de)
        dec     de
        ld      c,a
        ld      a,(bc)          ; q * v
ms_br:  add     a,#0            ; + el prestamo
        sub     a,(hl)          ; - w
        add     a,#19           ; el indice en NW
        ld      c,a
        ld      a,(bc)
        ld      (hl),a
        ld      a,c
        add     a,#100
        ld      c,a
        ld      a,(bc)
        ld      (ms_br+1),a
        dec     hl
        ld      a,l
ms_el:  cp      a,#0
        jp      nz,ms_lp
        ld      a,h
ms_eh:  cp      a,#0
        jp      nz,ms_lp
        ld      a,(ms_br+1)
        ret
