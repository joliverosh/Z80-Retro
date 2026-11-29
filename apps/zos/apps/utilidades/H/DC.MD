# DC: calculadora de notación polaca inversa

El `dc` de Unix para ZOS y CP/M, con los mismos números de precisión arbitraria que BC. Los números se ponen en la pila y las operaciones los toman de ahí.

```
DC              lee el teclado (q para salir)
DC ARCH.DC      corre ARCH.DC y después lee el teclado
DC -V           la versión
```

```
2 3 + p                       5
5k 10 3 / p                   3.33333
2 100 ^ p                     1267650600228229401496703205376
50k 2 v p                     1.41421356237309504880168872420969807856967187537694
16o 255 p                     FF
[d1-d1<F*]sF 20lFxp           2432902008176640000   (factorial con una macro)
```

## Números

`12.5`, y `_3` para los negativos (el `-` es la resta). Se leen en la base `i` (cifras 0–9 y A–F).

## Órdenes

| | |
|---|---|
| `+ - * / % ^` | con los dos de arriba; `/` y `%` con `k` decimales; `^` con exponente entero |
| `~` | cociente y resto |
| `\|` | a^b mod c (los tres de arriba) |
| `v` | raíz cuadrada |
| `p` | muestra el de arriba (sin sacarlo) |
| `n` | lo saca y lo muestra sin fin de línea |
| `P` | lo saca y lo muestra: una cadena tal cual, un número como bytes |
| `f` | muestra toda la pila |
| `c d r R` | vacía, duplica, cambia los dos de arriba, rota n (`3R`) |
| `z Z X` | cuántos hay en la pila; cifras del número (o largo de la cadena); sus decimales |
| `k K` | pone y da la escala (decimales) |
| `i I o O` | pone y da la base de entrada (2–16) y de salida (2–1000) |
| `sX lX` | guarda y trae del registro X (cualquier carácter) |
| `SX LX` | pone y saca de la pila del registro X |
| `:X ;X` | guarda y trae del arreglo X (`valor índice :X`, `índice ;X`) |
| `[texto]` | una cadena (con corchetes anidados) |
| `x` | ejecuta la cadena de arriba |
| `a` | un número a una cadena de un carácter |
| `<X >X =X` | compara los dos de arriba y ejecuta X si el de arriba es menor, mayor o igual |
| `!<X !>X !=X` | lo contrario |
| `?` | lee una línea y la ejecuta |
| `q` | sale de la macro y de la que la llamó (en el nivel de arriba, termina) |
| `nQ` | sale de n niveles de macro |
| `#` | comentario hasta el fin de la línea |

## Diferencias con GNU dc

No están `!` (órdenes del sistema) ni las opciones `-e` y `-f`. Los arreglos van hasta el índice 2047. Las macros se anidan hasta unas 100 (en GNU, más).

Probado contra GNU dc 1.4.1: 400 operaciones al azar y programas con macros, registros, arreglos y condiciones dan lo mismo, en Linux y en la Z80 (zemu con ZOS), con un factorial de 100 por recursión.

OLIVEROS 2026
