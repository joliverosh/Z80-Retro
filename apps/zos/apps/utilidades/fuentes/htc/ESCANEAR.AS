;	ESCANEAR.AS - el ciclo de la busqueda de LESS (ver LESS.C)
;	int escanear(char *q, int n)
	global	_escanear, _s1, _s2
	psect	text
_escanear:
	ld	hl,2
	add	hl,sp
	ld	e,(hl)
	inc	hl
	ld	d,(hl)		; de = q
	inc	hl
	ld	c,(hl)
	inc	hl
	ld	b,(hl)		; bc = n
	push	bc
	ex	de,hl		; hl = q
	ld	a,(_s1)
	ld	d,a
	ld	a,(_s2)
	ld	e,a
esc1:	ld	a,b
	or	c
	jr	z,esc2
	ld	a,(hl)
	cp	10
	jr	z,esc2
	cp	d
	jr	z,esc2
	cp	e
	jr	z,esc2
	inc	hl
	dec	bc
	jr	esc1
esc2:	pop	hl
	or	a
	sbc	hl,bc		; n - lo que falto
	ret
