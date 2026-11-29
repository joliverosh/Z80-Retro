; ============================================================================
;  ZOS - copiar el puente (segunda pagina; la plantilla esta en shim_img)
; ============================================================================
; x_shim_cur: la plantilla en la ventana 3 (el proceso que corre)
x_shim_cur:
        ld hl,shim_img
        ld de,SHIM
        ld bc,shim_len
        ldir
        ld a,(KCPG)
        ld (SH_KPG),a
        ret

; x_shim_new: la pagina alta del proceso nuevo (IX) ya en la ventana 2,
; A = su indice: la plantilla y los datos del puente
x_shim_new:
        push af
        ld hl,shim_img
        ld de,SHIM-4000h
        ld bc,shim_len
        ldir
        pop af                  ; pila del nucleo de este proceso
        inc a
        ld h,a
        ld l,0
        ld de,KSTK
        add hl,de               ; tope de su pila
        ld (SH_KSP-4000h),hl
        ld a,1
        ld (SH_KMODE-4000h),a
        ld a,(KCPG)
        ld (SH_KPG-4000h),a
        ld a,(ix+P_MAP)         ; mapa del programa
        ld (SH_UM-4000h),a
        ld a,(ix+P_MAP+1)
        ld (SH_UM+1-4000h),a
        ld a,(ix+P_MAP+2)
        ld (SH_UM+2-4000h),a
        ld a,(ix+P_MAP+3)
        ld (SH_UM+3-4000h),a
        ret
