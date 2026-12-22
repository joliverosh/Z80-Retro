        device noslot64k
        org 100h                ; ITEST: I = 0 e IM 1 con las interrupciones cortadas, y llama a la BDOS
        ld b,20
l:      push bc
        di
        xor a
        ld i,a
        im 1
        ld e,'.'
        ld c,2
        call 5
        ld de,6
        ld c,141
        call 5
        pop bc
        djnz l
        rst 0
        savebin "ITEST.COM",100h,$-100h
