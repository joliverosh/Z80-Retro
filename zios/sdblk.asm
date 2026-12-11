; Wrapper around SD access to allow efficient 128 byte read/writes within 512 byte sectors. This
; is a specific optimisation to help with CP/M implementations. This blocking and de-blocking
; was originally done directly in the BIOS however that reduces the size of the TPA. By moving it
; here there that overhead is removed from application code space AND the additional meory available
; to the supervisor allows caching more data. Specifically two cached sectors allows file
; copies to be much more efficient.
import defs.asm
import config.asm
import pcb_def.asm

IS_DEBUG EQU 0
IS_TRACE EQU 0

      extrn  SD_INIT,SD_RBLK,SD_WBLK,SD_PRES,SD_SEL,SDMPADD,ADD8T16
      extrn  MD_CARD,MD_REC

      public SD_BKRD,SD_BKWR,SD_PRG,SD_STAT,SD_CINV,ENDBLK
      public CACHE,CPAGE

      ; --------------- DEBUG SYMBOLS --------------
if IS_DEBUG || IS_TRACE
      extrn  PRINT,PRINT_LN,NL,RESINP
      extrn  WRITE_D,WRITE_8,WRITE_16,INHEX,INHEX_2,INHEX_4
      public META,STAMP,DIRTY
endif

      CSEG

; --------- HLDE contains the virtual drive and offset in 128 byte blocks:
;   +------------+------------+------------+------------+
;   |  virtdisk  |  Not Used  | N |<---15 bit offset--->|
;   +------------+------------+------------+------------+
; Unlike the native calls the offset in this case is in 128 byte CP/M
; like sectors and needs to be divided down to get to a 512 byte block
; INPUTS: HLDE   - Sector address
;
; The output buffer must have been set with a call to A_DSKDM
SD_BKRD:  ; Discos en memoria (unidades mapeadas a las tarjetas 2 y 3)
          LD     A,H
          CALL   MD_CARD
          CP     2
          JR     C,_bkrsd
          RES    7,D
          LD     B,0
          JP     MD_REC
_bkrsd:   ; Translate the logical address into an SDCard address we can use.
if IS_TRACE
          PUSH   HL
          PUSH   AF
          LD     HL,_m19
          CALL   PRINT_LN
          POP    AF
          POP    HL
          CALL   _showlog
endif
          LD     B,0        ; It's a read operation so need the data.
          CALL   prep

if IS_DEBUG
          ; Display resolved address
          ;---------------- DEBUG ---------------
          PUSH   HL
          PUSH   AF
          LD     HL,_m9
          CALL   PRINT
          LD     A,(SDCARD)
          CALL   WRITE_8
          LD     A,':'
          RST    08h
          LD     HL,(SECTOR+2)
          CALL   WRITE_16
          LD     A,':'
          RST    08h
          LD     HL,(SECTOR)
          CALL   WRITE_16
          CALL   NL
          POP    AF
          POP    HL
          ;---------------- DEBUG ---------------
endif


          ; Get the right block into a buffer area. BC points to the loaded
          ; block on return.
          CALL   primebuf
          RET    NZ         ; Error de lectura: A = 1 (antes se ignoraba y se
                            ; devolvian datos de otro sector)

          ; Write the data to the application address space.
          CALL   cpout
          XOR    A          ; Z y A = 0: correcto
          RET

if IS_DEBUG
_m9       DEFB   'SDCard Sector Address: ',0
endif

if IS_TRACE
_m19      DEFB   '------------- READ ------------',0
endif

; --------- HLDE contains the virtual drive and offset in 128 byte blocks:
;   +------------+------------+------------+------------+
;   |  virtdisk  |  Not Used  | N |<---15 bit offset--->|
;   +------------+------------+------------+------------+
; Unlike the native calls the offset in this case is in 128 byte CP/M
; like sectors and needs to be divided down to get to a 512 byte block
; INPUTS: HLDE   - Sector address
;         B      - 00: deferable write,
;                  01: non-deferable (directory) write - purge data
;                  02: first write to unallocated block (no read required)
;
; The values in B is the CP/M BIOS write mode parameter (passed in 'C'
; in the BIOS call). I don't know how to deal with 02 at the moment. What
; I think CAN happed, but not yet, is that a value of 00 doesn't require
; immediate disk writes so can lazy write when cache page is required
; but also purge all pages when B=01
;
; The output buffer must have been set with a call to A_DSKDM
SD_BKWR:  ; Discos en memoria
          LD     A,H
          CALL   MD_CARD
          CP     2
          JR     C,_bkwsd
          RES    7,D
          LD     B,1
          JP     MD_REC
_bkwsd:   ; Translate the logical address into an SDCard address we can use.
if IS_TRACE
          PUSH   HL
          PUSH   AF
          LD     HL,_m20
          CALL   PRINT
          LD     A,B
          CALL   WRITE_8
          CALL   NL
          POP    AF
          POP    HL
          ; CALL   _showlog
endif
          CALL   prep

if IS_DEBUG
          ;---------------- DEBUG ---------------
          PUSH   HL
          PUSH   AF
          LD     HL,_m9
          CALL   PRINT
          LD     A,(SDCARD)
          CALL   WRITE_8
          LD     A,':'
          RST    08h
          LD     HL,(SECTOR+2)
          CALL   WRITE_16
          LD     A,':'
          RST    08h
          LD     HL,(SECTOR)
          CALL   WRITE_16
          CALL   NL
          POP    AF
          POP    HL
          ;---------------- DEBUG ---------------
endif

          ; Get the right block into a buffer area. BC points to the loaded
          ; block on return.
          CALL   primebuf
          RET    NZ            ; Error al leer o al liberar un hueco: A = 1

          ; BC points to the data currently held on the SDCard. Overlay our 128 bytes
          CALL   cpin

          ; Mark this cache page dirty
          LD     A,(SLOT)
          CALL   MARK

if IS_DEBUG
          ;---------------- DEBUG ---------------
          PUSH   AF
          PUSH   BC
          PUSH   HL
          LD     HL,_m14
          CALL   PRINT
          LD     HL,DIRTY
          LD     B,NUMSECT
_nxtdrt2: LD     A,(HL)
          CALL   WRITE_8
          LD     A,':'
          RST    08h
          INC    HL
          DJNZ   _nxtdrt2
          CALL   NL
          POP    HL
          POP    BC
          POP    AF
          ;---------------- DEBUG ---------------
endif

          ; Purge data to disk. NOTE: This may seem inefficient at the moment
          ; but I'm aiming for a write cache model to avoid CP/M writing the
          ; same sector to the SDCard 4 times to write each of the 4 contained
          ; 128 byte CP/M sectors.
          LD     A,(WRT_MDE)
          DEC    A             ; If it was 1 then purge.
          JR     NZ,_defer
          XOR    A
          JR     SD_PRG        ; Devuelve el resultado de la escritura (A=0 bien, 1 error)

_defer:   XOR    A             ; Z y A = 0: correcto
          RET

if IS_DEBUG
_m14:     DEFB   'DIRTY PAGES: ',0
_m16:     DEFB   'Purge complete...',0
endif
if IS_TRACE
_m20      DEFB   '------------- WRITE------------',0
endif

; -------- MARK --------
; Mark the cache page referenced in A as DIRTY by setting the matchng
; byte in the DIRTY array.
MARK:     PUSH   HL
          LD     HL,DIRTY
          CALL   ADD8T16
          LD     (HL),1         ; Set dirty flag
          POP    HL
          RET


; -------- SD_PRG --------
; Walk through all cache pages and write any that are dirty out
; to the appropriate SDCard. If 'A' contains a non-zero value then
; also discard all cached data from memory and force reload from
; disk.
; INPUTS: A - if non-zero then ALSO flush all data from the cache
;             and force a reload from the device.
; OUTPUT: A = 0 y Z si todo se escribio; A = 1 y NZ si alguna escritura fallo
;         (esas paginas siguen marcadas como sucias).
SD_PRG:   PUSH    AF
          LD      HL,IDX
          LD      DE,DIRTY
          LD      BC,NUMSECT << 8   ; B = contador, C = 0: sin errores
_nxtdrt:  LD      A,(DE)
          OR      A
          CALL    NZ,DOPURG   ; HL points to IDX entry,
          JR      Z,_prgok    ; Z: no estaba sucia o se escribio bien
          LD      C,1         ; Fallo la escritura: recordarlo
_prgok:   INC     HL          ; Next IDX
          INC     HL
          INC     HL
          INC     HL
          INC     DE          ; Next DIRTY flag
          ; And go aroubd again
          DJNZ    _nxtdrt
          POP     AF
          OR      A
          JR      Z,_prgret   ; Don't invalidate the cached data

if IS_DEBUG
          LD      HL,_m13
          CALL    PRINT_LN
endif

          ; Invalidate all stored data and force reload from device.
          PUSH    BC          ; C = resultado de las escrituras (los LDIR lo borran)
          LD      HL,META
          LD      DE,META+1
          LD      A,2
          LD      (HL),A
          LD      BC,METASZ * NUMSECT - 1   ; Antes N: escribia un byte de mas (LRU)
          LDIR

          ; Las paginas que no se pudieron escribir se descartan: ya no
          ; pertenecen a ningun sector y no deben escribirse despues.
          LD      HL,DIRTY
          LD      B,NUMSECT
_clrdrt:  LD      (HL),0
          INC     HL
          DJNZ    _clrdrt

          ; Clear entire cache area to zero so there's no data laying around
          LD      A,(CPAGE)
          OR      A
          JR      Z,_noclr      ; (todavia sin pagina: nada que borrar)
          OUT     (PG_PORT0+2),A
          LD      HL,CBASE
          LD      DE,CBASE+1
          XOR     A
          LD      (HL),A
          LD      BC,SECTSZ * NUMSECT - 1   ; Antes N: escribia un byte de mas
          LDIR
_noclr:   POP     BC
_prgret:  LD      A,C
          OR      A
          RET

if IS_DEBUG
_m12      DEFB    'Purging dirty pages...',0
_m13      DEFB    'Flushing stored cache data',0
endif

; -------- SD_STAT --------
; Copy out the disk stats to the buffer proviced (if not null). If B is zero
; then also clear the stats after they are copied.
; INPUTS:  HL  - Points to buffer to receive stats (or zero for no copy)
;          B   - if not zero then clear the stats after the copy
; HL,A not preserved
SD_STAT:  LD      A,L
          OR      H
          JR      Z,.nocopy

          ; Copy stats to the buffer pointed to by HL
          LD      DE,ST_READ
          EX      DE,HL
          PUSH    BC
          LD      BC,ENDSTAT-ST_READ
          LDIR
          POP     BC

.nocopy:  LD      A,B      ; Clear stats?
          OR      A
          RET     Z        ; No clear required

          XOR     A
          LD      HL,ST_READ
          LD      B,ENDSTAT-ST_READ
.clr      LD      (HL),A
          INC     HL
          DJNZ    .clr
          RET



; -------- SD_CINV --------
; Invalida la entrada de la cache que tenga este sector (si la hay). Se usa
; despues de una escritura directa (servicios 15/16) para que la cache no
; siga devolviendo la version anterior del sector.
; INPUTS:  A    - Tarjeta fisica
;          HLDE - Sector absoluto
; Conserva BC, DE y HL.
SD_CINV:  PUSH    BC
          PUSH    DE
          PUSH    HL
          LD      (SDCARD),A
          LD      (SECTOR),DE
          LD      (SECTOR+2),HL
          LD      HL,META
          LD      C,NUMSECT
_cinxt:   PUSH    HL
          LD      DE,SDCARD
          LD      B,TESTSZ
_cicmp:   LD      A,(DE)
          CP      (HL)
          JR      NZ,_cino
          INC     DE
          INC     HL
          DJNZ    _cicmp
          POP     HL
          LD      (HL),2      ; Tarjeta 2: no coincide nunca
          PUSH    HL
          LD      A,NUMSECT   ; Si seguia sucia (fallo la escritura previa) se
          SUB     C           ; descarta: la escritura directa es la version
          LD      HL,DIRTY    ; buena y la vieja no debe escribirse encima
          CALL    ADD8T16
          LD      (HL),0
_cino:    POP     HL
          LD      DE,METASZ
          ADD     HL,DE
          DEC     C
          JR      NZ,_cinxt
          POP     HL
          POP     DE
          POP     BC
          RET

; -------- DOPURG --------
; Purge cache page 'C' to SDCard.
; INPUTS:  HL  - Points to IDX entry
;          DE  - Points to the dirty marker which needs to be cleared
; A not preserved
DOPURG:   PUSH    BC
          PUSH    DE
          PUSH    HL

if IS_DEBUG
          PUSH    HL
          LD      HL,_m15
          CALL    PRINT
          POP     HL
          PUSH    HL
          CALL    WRITE_16
          CALL    NL
          POP     HL
endif

          LD      E,(HL)         ; Load META data pointer from IDX
          INC     HL
          LD      D,(HL)
          INC     HL
          LD      C,(HL)         ; Load CACHE data pointer from IDX+1
          INC     HL
          LD      B,(HL)
          EX      DE,HL          ; HL: Meta data pointer, BC: Cache data pointer
          CALL    PURGE
          POP     HL
          POP     DE
          JR      NZ,_dpfail     ; Si la escritura fallo la pagina sigue sucia
          XOR     A              ; (antes se marcaba limpia ANTES de escribir y el
          LD      (DE),A         ; error se ignoraba: los datos se perdian)
_dpfail:  POP     BC
          RET

if IS_DEBUG
_m15      DEFB    'Purge to disk. PAGE: ',0
endif

; -------- PURGE --------
; Write the data pointed to by BC (CACHE[]) to the sector address
; pointed to by HL (META[]). Purge dirty data to the SDCard for a single
; cache entry.
; INPUTS: BC    - Address of data
;         HL    - Points to the meta data block (SDCard number then 4 byte sector address)
; Registers NOT preserved
PURGE:   LD     A,(CPAGE)  ; los datos estan en la pagina de la cache (banco 2)
         OUT    (PG_PORT0+2),A
         LD     A,(HL)    ; SDCard number
         CALL   SD_SEL    ; And select it...

         INC    HL
         LD     E,(HL)    ; Low 16 bits of SDCard sector address
         INC    HL
         LD     D,(HL)
         PUSH   DE
         INC    HL
         LD     E,(HL)    ; High 16 bits of SDCard sector address
         INC    HL
         LD     D,(HL)
         EX     DE,HL
         POP    DE        ; Address data loaded (HLDE). BC already contains buffer address
         CALL   SD_WBLK
         PUSH   AF        ; Z si la tarjeta acepto el bloque

         ; Update stats
         LD     HL,ST_WRITE
         CALL   INC64
         POP    AF
         RET

; ----- PURGONE  ------
; Purge data in page 'A'. Data is written to the SDCard and the DIRTY flag cleared
; INPUTS: HL   - Points to the dirty flag
;         A    - Cache page number
PURGONE:  PUSH   HL
if IS_DEBUG
          PUSH   AF
          LD     HL,_m1
          CALL   PRINT
          POP    AF
          PUSH   AF
          CALL   WRITE_8
          CALL   NL
          POP    AF
endif
          LD     HL,IDX
          OR     A
          JR     Z,_fndisx  ; Zero slot so save the arithmatic
          RLCA              ; Multiple slot number by 4 (size of IDX record)
          RLCA
          CALL   ADD8T16    ; Get the IDX slot. HL points to the pointers to the data we want
_fndisx:  LD     E,(HL)     ; Address of the metadata
          INC    HL
          LD     D,(HL)
          INC    HL
          LD     C,(HL)     ; Address of the data cache
          INC    HL
          LD     B,(HL)
          INC    HL
          EX     DE,HL      ; BC=cache data area, HL=Mata data slot
          CALL   PURGE
          POP    HL
          RET    NZ         ; Fallo: la pagina sigue sucia
          LD     (HL),0     ; Escrita: ya no esta sucia (antes nunca se limpiaba
          RET               ; y se volvia a escribir con datos viejos)

if IS_DEBUG
_m1:      DEFB   'PURGE ONE PAGE: ',0
endif

; ---- cpout
; Copy the data from the loaded, cached block into the application
; space 128 byte buffer. The buffer must have been set via a call to
; the A_DSKDM services API.
cpout:  LD     BC,(SLOTADD)
        LD     A,(SCT_OFF)   ; Add blk offset to base in BC
        CALL   calcoff       ; HL = el registro en la cache (banco 2)
        LD     A,(CPAGE)
        OUT    (PG_PORT0+2),A
        BANK   1,(DMA_PAGE)  ; El buffer de la aplicacion en el banco 1
        LD     DE,(DMA_ADDR) ; Where to put the data
        LD     A,E           ; Cabe en el banco 1? (DMA_ADDR + 127 <= 7FFF)
        ADD    A,APPSZ-1
        LD     A,D
        ADC    A,0
        CP     80h
        JR     NC,_cpob
        LD     BC,APPSZ      ; Number of bytes to copy
_cpol:                       ; LDI de a 16: 16,5 ciclos por byte en vez de 21
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        JP     PE,_cpol
        RET
_cpob:  LD     DE,CBNC       ; Cruza al banco 2, donde esta la cache: por CBNC
        LD     BC,APPSZ
        LDIR
        BANK   2,(DMA_PG2)   ; y la pagina siguiente de la aplicacion
        LD     HL,CBNC
        LD     DE,(DMA_ADDR)
        LD     BC,APPSZ
        LDIR
        RET

; ---- cpin
; Copy the data into the loaded, cached block from the application
; space 128 byte buffer. The buffer must have been set via a call to
; the A_DSKDM services API.
cpin:   LD     A,(SCT_OFF)   ; Add blk offset to base in BC
        LD     BC,(SLOTADD)
        CALL   calcoff       ; HL = el registro en la cache (banco 2)
        EX     DE,HL         ; DE = destino
        BANK   1,(DMA_PAGE)  ; El buffer de la aplicacion en el banco 1
        LD     HL,(DMA_ADDR) ; Where to get the data
        LD     A,L           ; Cabe en el banco 1?
        ADD    A,APPSZ-1
        LD     A,H
        ADC    A,0
        CP     80h
        JR     NC,_cpib
        LD     A,(CPAGE)
        OUT    (PG_PORT0+2),A
        LD     BC,APPSZ      ; Number of bytes to copy
_cpil:                       ; LDI de a 16 (como en cpout)
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        LDI
        JP     PE,_cpil
        RET
_cpib:  PUSH   DE            ; Cruza al banco 2: primero a CBNC
        BANK   2,(DMA_PG2)
        LD     DE,CBNC
        LD     BC,APPSZ
        LDIR
        LD     A,(CPAGE)
        OUT    (PG_PORT0+2),A
        POP    DE
        LD     HL,CBNC
        LD     BC,APPSZ
        LDIR
        RET

; ----- prep -----
; Split out the data in HLDE into the information needed by this call and
; store in working data area (SCT_OFF, SDCARD, SECTOR+4). These values are also
; returned in registers as:
;    HLDE:    SDCard 512byte sector address
;    A:       The physical SDCard number
prep:     LD     A,B
          LD     (WRT_MDE),A  ; Save the write mode
          LD     A,11b
          AND    E         ; This tells us the 128 byte offset into a 512K sector we need
          LD     (SCT_OFF),A

          ; Divide the 15 bit blk address by 4 to get the sector offset address.
          LD     A,E
          SRL    D
          RRA
          SRL    D
          RRA
          LD     E,A
          LD     A,3Fh
          AND    D             ; Make sure it's not out of scope
          LD     D,A

          ; Convert to an ABSOLUTE address we can use to access
          ; the SDCard.
          CALL   SDMPADD
          LD     (SDCARD),A     ; Which SDCard
          LD     (SECTOR),DE    ; The sector within that SDCard
          LD     (SECTOR+2),HL  ; The sector within that SDCard

          RET


; -- primebuf
; Try and locate the requested SDCard page in the cache. If it 's
; there reuse otherwise load the block into the least recently
; used block.
; INPUTS:   HLDE - Absolute sector number required
;           A    - The SDCard number (0 or 1)
; OUTPUTS:  BC   - Address of the loaded block (also SLOTADD)
; Devuelve A = 0 y Z si el bloque esta listo; A = 1 y NZ si hubo error.
primebuf:  LD      A,(CPAGE)       ; Sin la pagina de la cache (antes de
           OR      A               ; MD_INI): error
           JR      Z,_pberr
           CALL    getslot         ; BC receiving buffer address
           JR      C,_pberr        ; No se pudo liberar un hueco de la cache
           LD      (SLOTADD),BC    ; The cached block address
           LD      A,(CPAGE)       ; la pagina de la cache en el banco 2 (LD y
           OUT     (PG_PORT0+2),A  ; OUT no cambian las banderas de getslot)

if IS_DEBUG
           ; ----------------- DEBUG ----------------
           PUSH   HL
           PUSH   AF
           LD     HL,_m6
           CALL   PRINT
           LD     A,(SLOT)
           CALL   WRITE_8
           LD     A,':'
           RST    08h
           LD     HL,(SLOTADD)
           CALL   WRITE_16
           CALL   NL
           POP    AF
           POP    HL
           ; ----------------- DEBUG ----------------
endif

           JR     Z,_pbmiss
           XOR    A                ; Already loaded
           RET

_pbmiss:
if IS_DEBUG
           ; ----------------- DEBUG ----------------
           PUSH   AF
           PUSH   HL
           LD     HL,_m7
           CALL   PRINT_LN
           POP    HL
           POP    AF

           LD      HL,_m2
           CALL    PRINT
           LD      A,(SDCARD)
           CALL    WRITE_8
           LD      A,':'
           RST     08h
           LD      HL,(SECTOR+2)
           CALL    WRITE_16
           LD      A,':'
           RST     08h
           LD      HL,(SECTOR)
           CALL    WRITE_16
           LD      A,'-'
           RST     08h
           LD      A,'>'
           RST     08h
           LD      H,B
           LD      L,C
           CALL    WRITE_16
           CALL    NL
           ; ----------------- DEBUG ----------------
endif
           ; If the access mode is '2' then no need to do a
           ; read before write.
           LD      A,(WRT_MDE)
           CP      2             ; Write to new block
           JR      NZ,_loadchc

           ; First write to an unallocated sector so fill
           ; with zeroes and return.
           LD     HL,ST_CLN
           CALL   INC64

           LD     H,B
           LD     L,C
           LD     D,H
           LD     E,L
           LD     (HL),0
           INC    DE
           PUSH   BC          ; Save address of buffer
           LD     BC,511      ; Size of buffer
           LDIR               ; Clear
           POP    BC
           XOR    A
           RET

           ; Select the correct SDCard for the read operation
_loadchc:  LD      A,(SDCARD)
           CALL    SD_SEL

           ; Update read stats
           PUSH    BC
           LD      HL,ST_READ
           CALL    INC64
           POP     BC

           ; Buffer address is in BC. Need the SDCard address
           LD      DE,(SECTOR)
           LD      HL,(SECTOR+2)

           CALL    SD_INIT
           CALL    SD_RBLK         ; Get the SDCard data
           LD      HL,(SLOTADD)    ; The cached block address
           RET     Z               ; A = 0: correcto

           ; La lectura fallo. Antes la entrada quedaba asociada al sector
           ; nuevo con datos de otro, y los siguientes accesos la daban por
           ; buena. Se invalida (tarjeta 2 = nunca coincide).
           LD      A,(SLOT)
           RLCA                    ; x4: tamano de una entrada de IDX
           RLCA
           LD      HL,IDX
           CALL    ADD8T16
           LD      E,(HL)          ; Puntero a META de esta entrada
           INC     HL
           LD      D,(HL)
           LD      A,2
           LD      (DE),A
_pberr:    LD      A,1
           OR      A               ; NZ: error
           RET

if IS_DEBUG
_m2        DEFB    "Load Address: ",0
_m6        DEFB    "Cache slot: ",0
_m7        DEFB    "Load from SDCard",0
endif

; ------- getslot -------
; Find a slot in the cache to be used for new data.
; EITHER:
;   The requested address is already in the cache so return that page
; OR
;   Use the least recently accessed cache page for the data
;
; INPUT:  A     - Physical SDCard target
;         SDCARD/CECTOR
;               - Retrieved from memory
; OUTPUT: BC    - Address of the 512 byte buffer to be used
getslot:  CALL  _chkcach

if IS_DEBUG
          ; --------------- DEBUG ------------
          PUSH  AF
          PUSH  HL
          JR    Z,_xx1
          LD    HL,_m4
          CALL  PRINT_LN
_xx1:     POP   HL
          POP   AF
          ; --------------- DEBUG ------------
endif
          RET   NZ         ; Found. BC already set

if IS_DEBUG
          ; --------------- DEBUG ------------
          PUSH  HL
          LD    HL,_m5
          CALL  PRINT_LN
          POP   HL
          ; --------------- DEBUG ------------
endif

          ; Reuse an existing slot. Choose by the contents of the
          ; LRU array. The entry with the highest value is the least
          ; recently used.
          CALL  cycslt
          RET   C          ; Error al escribir la pagina que se iba a reutilizar

          ; At this point 'A' is the best slot to re-use
          ; Copy the current target into this slots meta data area
          CALL  cpymeta

          LD    A,(SLOT)
          CALL  up_lru

          LD    A,(SLOT)
          CALL  getent
          XOR   A          ; Z: hay que cargarlo. Carry = 0
          RET

if IS_DEBUG
_m4       DB    "Found in cache",0
_m5       DB    "Not found in cache",0
endif

; ----- cycslt -----
; La ranura que se va a reutilizar: la usada hace mas tiempo (sello STAMP mas
; bajo). Si esta sucia se escribe antes; si eso falla, la limpia mas vieja.
; OUTPUTS:  A, SLOT - ranura. Carry si no hay ninguna que se pueda usar
cycslt:   PUSH  HL
          PUSH  DE
          PUSH  BC
          LD    C,0        ; todas
          CALL  _oldest
          LD    (SLOT),A

          ; Check to see whether this slot is DIRTY and purge if necessary.
          LD    HL,DIRTY
          CALL  ADD8T16
          LD    A,(HL)     ; Get the dirty flag
          OR    A
          LD    A,(SLOT)   ; Get the slot back into A
          CALL  NZ,PURGONE
          JR    Z,_cyok

          ; No se pudo escribir la pagina sucia: no se reutiliza (se perderian
          ; los datos). Se usa la pagina LIMPIA menos usada; solo si todas
          ; estan sucias se devuelve error. Asi un error de escritura que no
          ; desaparece no deja a CP/M sin cache (antes no podia ni recargar
          ; el CCP).
          LD    C,1        ; solo las limpias
          CALL  _oldest
          JR    C,_cyerr
          LD    (SLOT),A

_cyok:    POP   BC
          POP   DE
          POP   HL
          LD    A,(SLOT)
          OR    A           ; Carry = 0
          RET

_cyerr:   POP   BC
          POP   DE
          POP   HL
          SCF               ; Carry: no hay pagina que se pueda reutilizar
          RET

; _oldest: C = 0 todas, 1 solo las limpias -> A = la ranura de sello mas bajo
; (la usada hace mas tiempo). Carry si no hay ninguna. Cambia B, DE y HL
_oldest:  LD    HL,STAMP
          LD    DE,0FFFFh     ; el menor visto
          LD    B,0           ; la ranura que se mira
          LD    A,0FFh
          LD    (CY_MAX),A    ; la elegida (FF: ninguna)
_ol1:     LD    A,C
          OR    A
          JR    Z,_ol2
          PUSH  HL
          LD    HL,DIRTY
          LD    A,B
          CALL  ADD8T16
          LD    A,(HL)
          POP   HL
          OR    A
          JR    NZ,_olnx      ; sucia: no sirve
_ol2:     PUSH  HL
          LD    A,(HL)
          INC   HL
          LD    H,(HL)
          LD    L,A           ; HL = su sello
          OR    A
          SBC   HL,DE
          JR    Z,_oltk
          JR    NC,_olpop
_oltk:    ADD   HL,DE
          EX    DE,HL         ; el nuevo menor
          LD    A,B
          LD    (CY_MAX),A
_olpop:   POP   HL
_olnx:    INC   HL
          INC   HL
          INC   B
          LD    A,B
          CP    NUMSECT
          JR    C,_ol1
          LD    A,(CY_MAX)
          INC   A
          SCF
          RET   Z             ; FF: ninguna
          DEC   A
          OR    A
          RET

; ----- cpymeta -----
; Copy the current target into one of the cache meta data slots. This is
; used when a new slot has been chosen for the data.
; INPUT:   A - Slot number
; All registers preserved.
cpymeta:  PUSH HL
          PUSH DE
          PUSH BC
          LD   HL,META
          OR   A          ; Slot zero so we have the target address
          JR   Z,_docpy

          LD   B,A        ; Counter
          LD   DE,TESTSZ
_nxtmet:  ADD  HL,DE
          DJNZ _nxtmet

          ; HL points to the start of the meta data area
_docpy:   LD   DE,SDCARD
          EX   DE,HL
          LD   BC,TESTSZ
          LDIR
          POP  BC
          POP  DE
          POP  HL
          RET


; ----------- up_lru
; La ranura A pasa a ser la mas reciente: se le pone el sello siguiente
; (STMPC). Antes era un contador de un byte por ranura que se incrementaba en
; todas a cada acceso y se quedaba en FF: con 32 ranuras casi todas llegaban a
; FF y el empate se resolvia por el numero de ranura, no por el uso.
; Register not maintained: A
up_lru:   PUSH  HL
          PUSH  DE
          PUSH  BC
          LD    C,A
          LD    HL,(STMPC)
          INC   HL
          LD    A,H
          OR    L
          JR    NZ,_ul1
          LD    HL,STAMP      ; dio la vuelta (65536 accesos): todos a 0
          LD    B,NUMSECT*2
_ulz:     LD    (HL),0
          INC   HL
          DJNZ  _ulz
          LD    HL,1
_ul1:     LD    (STMPC),HL
          EX    DE,HL
          LD    A,C
          ADD   A,A
          LD    HL,STAMP
          CALL  ADD8T16
          LD    (HL),E
          INC   HL
          LD    (HL),D
          POP   BC
          POP   DE
          POP   HL
          RET

; ----- _chkcach -----
; Look for the SDCARD/SECTOR address in the cached blocks.
; INPUTS: None
; OUTPUT: BC       - address of buffer to use
;         A & Z    - Z (set) if no entry in the cahce, NZ if found.
_chkcach:  ; Primero la ultima ranura usada: un bloque son 4 registros de CP/M
           ; seguidos, asi que casi siempre es esa
           LD   A,(SLOT)
           LD   C,A
           CALL _mtest
           JR   Z,_hit
           ; Si no, todas: primero solo el byte bajo del sector (lo que casi
           ; siempre cambia), y la entrada completa si coincide
           LD   HL,META+1
           LD   B,NUMSECT
           LD   DE,METASZ
           LD   A,(SECTOR)
_sc2:      CP   (HL)
           JR   Z,_sc3
_scn:      ADD  HL,DE
           DJNZ _sc2
           XOR  A          ; Z: no esta en la cache
           RET
_sc3:      LD   A,NUMSECT  ; C = esta ranura
           SUB  B
           LD   C,A
           PUSH HL
           PUSH BC
           PUSH DE
           CALL _mtest
           POP  DE
           POP  BC
           POP  HL
           JR   Z,_hit
           LD   A,(SECTOR) ; no era: la siguiente
           JR   _scn
_hit:      ; Update cache hit stats
           PUSH BC
           LD   HL,ST_HITS
           CALL INC64
           POP  BC
           LD   A,C
           LD   (SLOT),A ; Store for later

if IS_DEBUG
           PUSH  HL
           PUSH  AF
           LD    HL,_m10
           CALL  PRINT
           LD    A,C
           CALL  WRITE_8
           CALL  NL
           POP   AF
           POP   HL
endif
           LD   A,C
           CALL up_lru

           ; Get the address of the slot we're using. Need to return
           ; this in BC.
           LD   A,C
           CALL getent

           ; Clear the Z flag for the return result (cache miss)
           LD   A,1
           OR   A
           RET

; _mtest: C = ranura -> Z si su entrada de META es SDCARD/SECTOR.
; Cambia A, B, DE y HL
_mtest:    LD   A,C
           ADD  A,A
           ADD  A,A
           ADD  A,C        ; *5 (METASZ)
           LD   HL,META
           CALL ADD8T16
           LD   DE,SDCARD
           LD   B,TESTSZ
_mt1:      LD   A,(DE)
           CP   (HL)
           RET  NZ
           INC  DE
           INC  HL
           DJNZ _mt1
           RET             ; Z

if IS_DEBUG
_m10:      DEFB  "Cache match in page: ",0
endif

; ----- getent -----
; Get the address of the cache slot we're using. Need to return
; this in BC. Slot number is in A
; INPUT:   A - Slot number
; OUTPUT  BC - Address of the start of the slot
; A NOT preserved.
getent:    PUSH HL
           LD   HL,CBASE
           OR   A        ; If slot zero then nothing to do
           JR   Z,_retchc
           LD   B,A
nxtchch:   REPT SECINC   ; Add 512 to HL
           INC  H
           ENDM
           DJNZ nxtchch
_retchc:   LD   C,L
           LD   B,H
           POP  HL
           RET



; -- calcoff
; Return HL as the offset into the blkbuf of the currently selected sector.
; INPUT  A  - offset
;        BC - address of source data
; OUTPUT HL  - Calculated buffer offset.
; A, HL not preserved
calcoff:    LD    HL,0
            AND   03h
            RRCA
            RR    L
            RRCA
            RL    H
            LD    A,C
            ADD   L
            LD    L,A
            LD    A,B
            ADC   A,H
            LD    H,A         ; HL: Start of sector data
            RET

; -- INC64
; Increment the 64 bit number pointed to by HL
; INPUT  HL -  pointer to the number
; A, HL, B not preserved
INC64:      LD    B,4
.nextb      LD    A,(HL)
            INC   A
            LD    (HL),A
            OR    A
            RET   NZ
            ; If it's wrapped to zero then next byte
            INC   HL
            DJNZ  .nextb
            RET

if IS_DEBUG || IS_TRACE

_showlog:   PUSH  AF
            PUSH  BC
            PUSH  DE
            PUSH  HL

            LD    (_scrt+1),DE
            LD    (_scrt+3),HL

            LD    HL,_m17
            CALL  PRINT
            LD    HL,(_scrt+3)
            CALL  WRITE_16
            LD    HL,(_scrt+1)
            CALL  WRITE_16
            CALL  NL

            POP   HL
            POP   DE
            POP   BC
            POP   AF
            RET

_m17   DEFB  'Logical address: ',0

_scrt  DEFS    16

endif





; SDCard addressing is a 32 bit number with the following format:
;   +------------+------------+------------+------------+
;   |  virtdisk  |  Not Used  | N/U |<--13 bit offset-->|
;   +------------+------------+------------+------------+

; Meta data for each cached sector. There can be any number of these.
; For now there are 2 (=1KB)
NUMSECT  EQU   32   ; Bloques de la cache: una pagina de 16 KB (CPAGE), que
                    ; se pone en el banco 2 (CBASE) cuando se usa. Antes 8 (4 KB)
                    ; dentro de ZIOS.
CBASE    EQU   8000h ; El banco 2
METASZ   EQU   5    ; 5 per meta cache entry
TESTSZ   EQU   5    ; 5 of which are the address identifier
SECTSZ   EQU   512  ; Size of the SDCard sector (should never change!)
SECINC   EQU   SECTSZ >> 8     ; Sector size / 256
APPSZ    EQU   128  ; Number of bytes in an application block

; Working space for new requests being processed
WRT_MDE  DB    0    ; 0: deferable, 1=non-deferable, purge data
SLOT     DB    0    ; Which cache slot is being used for this request
CY_MAX   DB    0    ; Trabajo de _oldest: la ranura elegida
SLOTADD  DW    0    ; The address of the cached block currently being processed
CPAGE    DB    0    ; Pagina de RAM de la cache (la reserva MD_INI; 0 = todavia no)
SCT_OFF  DB    0    ; Offset into the 512 byte sector from which to return 128 bytes

; SDCARD and SECTOR will contain the values for the currently executing
; operation. They are not preserved and are only working values. NOTE
; these two values MUST stay together in this order to match the layput
; of the cache metadata entries.
SDCARD   DB    0    ; Which SDCard to read from
SECTOR   DW    0,0  ; Sector address (512 byte) within that SDCard

CHC_WK   EQU   SECTOR   ; Reuse SECTOR to hold a pointer into cache during purge ops
META_WK  EQU   SECTOR+2 ; And a temporary pointer into the meta data area


; IDX: Set of pointers to each set of cache data information. Each entry in
; this array comprises the following data:
;   Dirty flag
;   Pointer to META data
;   Pointer to CACHE data
; 5 bytes in total
t_cache    DEFL  CBASE
t_meta     DEFL  META
IDX:       REPT NUMSECT
           DW   t_meta        ; Pointer to the associated meta data entry
           DW   t_cache       ; Pointer to this cache entry

t_meta     +=   METASZ
t_cache    +=   SECTSZ

           ENDM



; The cache metadata. Format is:
;   +------------+------------+------------+------------+------------+
;   |  SDDisk    | <--------- 32 bit SDCard Sector Address --------> |
;   +------------+------------+------------+------------+------------+

META     DC    NUMSECT*TESTSZ,2 ; A disk value of 2 means this is never matched on a cache lookup

; ----------------------------------------------------------
; STAMP: un sello de 16 bits por ranura, el valor de STMPC la ultima vez que
; se uso (up_lru). La de sello mas bajo es la que se reutiliza (cycslt).
STAMP    DC    NUMSECT*2,0
STMPC    DW    0

; DIRTY: One byte for each cache page. Zero means no writes, non-zero means
; writes have been made to the cache entry but nothing has been written
; to the SDCard. When a page has been written the matching dirty bits
; should be cleared.
DIRTY    DC    NUMSECT,0

; Los datos de la cache estan en la pagina CPAGE. CACHE queda como espacio de
; trabajo: MEM_PRB (hwsvc.asm) usa 768 bytes al arrancar, y cpout/cpin 128 de
; paso cuando el DMA cruza al banco 2
CACHE    DEFS  768
CBNC     EQU   CACHE

ENDBLK   EQU   $

; Keep some stats
ST_READ  DEFW  0,0
ST_WRITE DEFW  0,0
ST_HITS  DEFW  0,0
ST_CLN   DEFW  0,0
ENDSTAT  EQU   $

  END
