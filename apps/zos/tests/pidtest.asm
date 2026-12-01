; PIDTEST: lanza NOP 300 veces (en segundo plano) y espera a cada uno por su pid
; (D1h con E = pid), como CRON. Con los pid dando la vuelta, uno FD no se
; esperaba (wait FD es "cualquiera, sin esperar") y quedaba zombie.
        DEVICE NOSLOT64K
        org 100h
        ld sp,0F000h
        ld hl,300
        ld (n),hl
.l:     ld de,blk
        ld c,0D0h
        call 5
        ld a,l
        cp 0FFh
        jr z,.serr
        ld (pid),a
        ld e,a
        ld c,0D1h
        call 5
        ld a,(pid)
        cp l
        jr nz,.bad
        cp 0FDh
        jr c,.ok1
        ld a,1                  ; se uso un pid FD o mas
        ld (hi),a
.ok1:   ld hl,(n)
        dec hl
        ld (n),hl
        ld a,h
        or l
        jr nz,.l
        ld e,0FEh               ; no tiene que quedar ningun hijo
        ld c,0D1h
        call 5
        ld a,h
        and l
        inc a
        jr nz,.zomb
        ld a,(hi)
        or a
        ld de,m_hi
        jr nz,.p
        ld de,m_ok
.p:     ld c,9
        call 5
        rst 0
.serr:  ld de,m_serr
        jr .p
.bad:   ld de,m_bad
        jr .p
.zomb:  ld de,m_zomb
        jr .p
blk:    db 1,"NOP",0
m_ok:   db "PIDTEST OK",13,10,"$"
m_hi:   db "PIDTEST: pid FD or more used",13,10,"$"
m_serr: db "PIDTEST: spawn failed",13,10,"$"
m_bad:  db "PIDTEST: wait returned another pid",13,10,"$"
m_zomb: db "PIDTEST: a child is left",13,10,"$"
n:      dw 0
pid:    db 0
hi:     db 0
        SAVEBIN "PIDTEST.COM",100h,$-100h
