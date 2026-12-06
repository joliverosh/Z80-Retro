# ACTIO en la Z80 (CP/M)

ACTIO es el lenguaje propio de la familia SBC 6502: estructurado, de una pasada, con tipos de 8 y 16 bits y acceso directo al hardware, inspirado en Action! (Atari, 1983). Su compilador se llama COMPILATOR. Esta carpeta trae ACTIO a la Z80-Retro y la ZEPHYRUS: el mismo fuente `.act` se compila a un `.COM` de CP/M que corre en CP/M 2.2, CP/M 3, MP/M II y ZOS.

## Cómo funciona

No hay un segundo compilador. COMPILATOR (`lang/compiler.py` del repositorio sbc6502) genera ensamblador 6502, y `z80back.py` lo **traduce instrucción por instrucción** a Z80, junto con su biblioteca:

| En el 6502 | En el Z80 |
|---|---|
| registros A, X, Y | A, B, C (HL, DE y AF' quedan de trabajo) |
| acarreo | la bandera C del Z80, siempre con el sentido del 6502 (después de `SUB`/`SBC`/`CP` se invierte con `CCF`) |
| Z y N al cargar (`LDA`, `TAX`, `PLA`…) | antes de un salto que depende de una carga se agrega `INC r` / `DEC r`, que pone Z y S sin tocar el acarreo |
| `AND`, `ORA`, `EOR` (no tocan el acarreo) | se guarda y se repone el acarreo; `EOR #$FF` es `CPL` |
| el monitor (`CHRIN`, `CHKIN`, `CHROUT`, `CRLF`, `PRBYTE`, `PRSTR`) | rutinas sobre el BDOS de CP/M (`z80rt.inc`) |
| fin de `MAIN` | vuelve a CP/M |

El programa queda en 100h. Después del código van 256 bytes de pila y luego las variables y los arreglos sin valor inicial.

## Compilar

Hace falta el repositorio sbc6502 (por `lang/compiler.py`) y zmac:

```sh
SBC6502=~/sbc6502 bash actio_z80.sh SIEVE.act
```

Deja `SIEVE.COM` en la carpeta actual. Con `KEEP=1` deja también `SIEVE.z80`, el ensamblador Z80 traducido, para ver qué salió. El `.COM` se pasa a la placa con `XFER` o se pone en un disco virtual de la SD.

`test_actio.sh` compila los ejemplos del lenguaje (`lang/examples` de sbc6502), los corre en `cpmrun` (`apps/pi/run`) a la velocidad de la placa (7,3728 MHz) y compara la salida con su `.out`. Deja lo que arma en `build/`.

## El lenguaje, en resumen

La especificación completa es `lang/GRAMMAR.md` del repositorio sbc6502 (en inglés). Lo esencial:

- **Todo en mayúsculas**: palabras clave, nombres y dígitos hexadecimales. Las minúsculas solo van dentro de cadenas, caracteres y comentarios (`;` hasta el fin de la línea).
- **Tipos:** `BYTE` (0..255), `CARD` (0..65535) e `INT` (-32768..32767). No hay punto flotante.
- **Declaraciones:** variables globales y locales (las locales son estáticas: guardan su valor entre llamadas), valores iniciales, `DEFINE N = 8000`, `AT` para poner una variable en una dirección fija.
- **Arreglos:** `BYTE ARRAY FLAGS[N]`, `CARD ARRAY POT = [1 10 100 1000]`, `BYTE ARRAY MSG = "Hola"`. Sin valor inicial no se ponen en cero.
- **Punteros:** `BYTE POINTER P`; `P^` lee o escribe, `@X` es la dirección de algo, `@BUF[I]` la de un elemento.
- **Operadores:** `+ - * / MOD & | XOR LSH RSH`, comparaciones `= <> < > <= >=`, y `AND`/`OR`/`NOT` lógicos con cortocircuito.
- **Control:** `IF … ELSEIF … ELSE … FI`, `WHILE … DO … OD`, `FOR I = 1 TO 10 [STEP n] DO … OD`, `EXIT` y `RETURN`.
- **Rutinas:** `PROC NOMBRE(BYTE A, CARD B)` y `CARD FUNC NOMBRE(...)`. Todo se declara antes de usarse y **no hay recursión**: cada rutina tiene sus variables en direcciones fijas. El programa empieza en `PROC MAIN()`.
- **Ancho de las cuentas:** una operación se hace en 16 bits si algún operando es de 16 o si el resultado va a un destino de 16. `*` siempre da 16 bits. La división por cero da 65535 y no detiene el programa.

### Biblioteca

| Rutina | Qué hace | En CP/M |
|---|---|---|
| `PUT(c)` | escribe un carácter | BDOS 2 |
| `GET()` | espera una tecla | BDOS 6 hasta que llegue una |
| `KEY()` | la tecla que haya, o 0 | BDOS 6 con FFh |
| `PRINT(cadena o dirección)` | texto terminado en 0 | |
| `PRINTB`, `PRINTC`, `PRINTI` | números en decimal (BYTE, CARD, INT) | |
| `PRINTH` | número en hexadecimal | |
| `CRLF()` | nueva línea | |

### Lo que no se puede en la Z80

- **`CODE [ … ]`** inserta bytes de máquina del 6502: `z80back.py` no puede traducirlos y da error. Por eso el ejemplo `control` no compila para Z80.
- **`AT`** con direcciones del hardware del SBC 6502 (`$A000` del ACIA, `$8000` de la VIA) no tiene sentido aquí: en CP/M esas direcciones son memoria del programa.
- **QUADRIGA** (`SHARED`, `CPU()`, `LOCK()`…) es de la máquina de cuatro 6502.

## Ejemplos

`com/` tiene los ejemplos ya compilados, y `com/act/` los fuentes de tres de ellos (`funcs`, `guess`, `sieve`). Los demás fuentes y sus salidas esperadas (`.out`) están en `lang/examples` de sbc6502.

| Programa | Qué muestra | En la Z80 |
|---|---|---|
| `ALPHABET` | lo mínimo | pasa |
| `ARITH` | aritmética de 8 bits, operadores de bits, corrimientos | pasa |
| `ARRAYS` | arreglos, punteros, `@`, `AT` | pasa |
| `ECHO` | lee el teclado y lo repite en mayúsculas; `.` termina | pasa |
| `FUNCS` | factorial, máximo común divisor, máximo, llamadas anidadas | pasa |
| `GUESS` | juego de adivinar un número | interactivo |
| `LOGIC` | comparaciones y lógica con cortocircuito | pasa |
| `MULDIV` | multiplicación, división y corrimientos | pasa |
| `SIEVE` | criba de Eratóstenes hasta 8000: 1007 primos | pasa, 1,4 s |
| `SIXTEEN` | `CARD`, `INT`, promoción de tipos, comparaciones con signo, `FOR` | pasa |
| `control` | `IF/ELSEIF/ELSE`, `EXIT`, `RETURN`, `AT`, `CODE` | no compila: usa `CODE` |

Resultado de `test_actio.sh` (17-nov-2026): 9 pasan y 1 no compila (`control`, por `CODE`). `SIEVE` tarda 1,4 s a 7,37 MHz en la Z80, casi lo mismo que en el SBC 6502 a 1,84 MHz (1,41 s): el código traducido es más largo, pero el Z80 va cuatro veces más rápido.

En el emulador corren también desde el disco 147 de la SD con el CP/M 2.2 corregido (`SIEVE` da los 1007 primos).

## Archivos

| Archivo | Qué es |
|---|---|
| `z80back.py` | el traductor de 6502 a Z80 |
| `z80rt.inc` | el "monitor" sobre el BDOS |
| `actio_z80.sh` | compila un `.act` a `.COM` |
| `test_actio.sh` | compila y prueba los ejemplos |
| `com/` | los ejemplos compilados; `com/act/`, tres fuentes |
