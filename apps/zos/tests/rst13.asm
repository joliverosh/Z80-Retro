        device noslot64k
        org 100h
        ld b,150
l:      push bc
        ld c,13
        call 5
        ld de,3
        ld c,141
        call 5
        pop bc
        djnz l
        rst 0
        savebin "RST13.COM",100h,$-100h
