# BC: calculadora de precisión arbitraria

BC 1.0 para ZOS, CP/M 2.2 y MP/M II en la Z80-Retro y la ZEPHYRUS. Es el lenguaje `bc` de POSIX, con algunas cosas de GNU bc: números de cualquier largo, con las decimales que se pidan, variables, arreglos, funciones, `if`, `while` y `for`, y la biblioteca matemática con `-l`.

```
BC              la calculadora: una orden por línea, quit para salir
BC -L           con la biblioteca: seno, coseno, arcotangente, logaritmo, exponencial
BC -Q           sin el saludo
BC ARCH.B       corre el programa ARCH.B y después lee el teclado
BC -L A.B B.B   la biblioteca, A.B y B.B
BC -V           la versión (también --version)
BC -H           las opciones (también --help)
```

En ZOS `BC < ARCH.B > SAL.TXT` también sirve. `quit` termina, y también Ctrl-Z al principio de una línea. Ctrl-C detiene un cálculo largo: en ZOS termina BC; en CP/M 2.2 vuelve al principio y BC sigue.

## Ejemplos

```
2^100
1267650600228229401496703205376
scale=50; sqrt(2)
1.41421356237309504880168872420969807856967187537694
scale=5; 22/7
3.14285
obase=16; 255
FF
```

Con `BC -L`:

```
scale=40; 4*a(1)
3.1415926535897932384626433832795028841968
e(1)
2.7182818284590452353602874713526624977572
```

## Números

- `scale` es la cantidad de decimales de las divisiones, las raíces y las potencias negativas (al empezar es 0; con `-l` es 20). Se corta, no se redondea: `scale=2; 2/3` da `.66`.
- La suma y la resta usan las decimales del que tenga más; la multiplicación, las de los dos juntos, sin pasar de `scale` (salvo que los números ya tengan más).
- `ibase` y `obase`: la base de los números que se escriben y de los que se muestran. `ibase` va de 2 a 16 (cifras 0–9 y A–F, en mayúsculas); `obase`, de 2 a 1000 (de 17 en adelante cada cifra sale como un número decimal).
- Los números largos se cortan en líneas de 68 cifras, con `\` al final de cada una, como en GNU bc.
- `last` es el último valor mostrado.

## Operadores

De menor a mayor precedencia:

| | |
|---|---|
| `\|\|` `&&` | o, y (resultado 0 o 1) |
| `!` | no |
| `<` `<=` `>` `>=` `==` `!=` | comparación (0 o 1) |
| `=` `+=` `-=` `*=` `/=` `%=` `^=` | asignación |
| `+` `-` | |
| `*` `/` `%` | `%` es el resto: `a - (a/b)*b`, con `a/b` a la escala `scale` |
| `^` | potencia: el exponente es entero; se agrupa por la derecha |
| `-` | menos (va antes que `^`: `-2^2` es 4) |
| `++` `--` | antes o después de una variable |

Una expresión sola se muestra; una asignación no (pero `(x=5)` sí).

## Órdenes

```
x = 5                       variables: nombres en minúsculas (a, total, x2...)
a[3] = 7                    arreglos: a[0] a a[16383]
{ orden; orden }
if (x > 0) orden else orden
while (x < 10) orden
for (i = 0; i < 10; i++) orden
break    continue
print "x = ", x, "\n"       \n \t \\ \q (comillas)
"texto"                     se muestra tal cual
quit                        termina (al leerla, aunque esté dentro de un if)
halt                        termina (al ejecutarla)
/* comentario */   # comentario hasta el fin de la línea
\ al final de una línea: sigue en la siguiente
```

## Funciones

```
define f(x, y) {
    auto t, a[]
    t = x * y
    return (t + 1)
}
f(2, 3)
7
```

- Los parámetros y las `auto` son de la función: tapan a las variables del mismo nombre mientras la función corre (también para las funciones que ella llama). Las `auto` empiezan en 0.
- Un arreglo se pasa con `f(a[])` y la función lo recibe como copia: `define f(a[])`.
- Sin `return`, la función da 0.
- `length(x)` cifras de x, `scale(x)` sus decimales, `sqrt(x)` raíz cuadrada.

## La biblioteca (-l)

| | |
|---|---|
| `s(x)` | seno (x en radianes) |
| `c(x)` | coseno |
| `a(x)` | arcotangente |
| `l(x)` | logaritmo natural |
| `e(x)` | exponencial |
| `j(n,x)` | Bessel de orden n |

Dan el resultado cortado a `scale` decimales; trabajan con unas cifras de más por dentro. Comparados con un cálculo de 30 cifras más, dieron las cifras exactas.

## Tiempos en la placa (7,37 MHz)

| | |
|---|---|
| `2^1000` | 1 s |
| `scale=50; sqrt(2)` | 0,8 s |
| `scale=100; 1/7` | 0,2 s |
| `scale=20; e(1)` | 1 s |
| `scale=20; s(1)` | 3,7 s |
| `scale=40; 4*a(1)` | 4 s |
| un `for` de 1000 vueltas con una suma | 5,7 s |
| cargar la biblioteca (`-l`) | 1,2 s |

## Diferencias con GNU bc

- No están `read()`, `.` (el último), `void`, `warranty`, ni las variables de entorno. `limits` sí.
- `else` puede ir en la línea siguiente cuando el `if` está dentro de llaves.
- La potencia con exponente positivo no lleva las intermedias con todas las decimales (GNU llevaría 8000 para `1.0001^1000`); lleva las que hacen falta para el resultado más 12.
- GNU muestra `-0` en algunos resultados negativos que se cortan a cero; BC muestra `0`.
- Un exponente con decimales se corta sin avisar.
- Los errores dicen `Runtime error: ...` o `Syntax error on line n`, y BC sigue con la línea siguiente.

## Memoria

BC usa la memoria que queda entre el programa (38 KB con sus datos) y la pila: unos 21 KB en ZOS, y menos en CP/M 2.2 (depende de su TPA). Un número de n cifras ocupa n+9 bytes; una multiplicación de n por m cifras necesita además 2(n+m) bytes. Si no alcanza, dice `Runtime error: out of memory` y sigue.

## Cómo está hecho

En C (SDCC) con los dos lazos más usados en asm (`bcz.s`: la fila de la multiplicación y la resta de la división larga). Las cifras van una por byte. La multiplicación suma por columnas en 16 bits y pasa los acarreos al final; la división es la de Knuth en base 10 (normaliza para que la primera cifra del divisor sea ≥ 5 y estima cada cifra con tres del dividendo y dos del divisor); con divisores de hasta 3 cifras es división corta. La raíz es Newton entero desde la raíz de las primeras 8 cifras. Cada orden se traduce a código de una máquina de pila y se ejecuta enseguida; las funciones se guardan traducidas. La biblioteca está escrita en bc (`LIB.B`) y se traduce al arrancar con `-l`.

Se probó contra GNU bc 1.07: miles de operaciones al azar (suma, resta, multiplicación, división, resto, potencias, raíces, comparaciones, con escalas de 0 a 60 y números de hasta 80 cifras), las bases de entrada y salida, y programas con funciones, arreglos y recursión. En la Z80 (zemu) corrieron unos 950 de esos casos con el mismo resultado.

OLIVEROS 2026
