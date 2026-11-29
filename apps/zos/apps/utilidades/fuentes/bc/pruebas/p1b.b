/* programa de prueba:
   varias lineas */
scale = 40
define pi() {
  auto s, x, t, i
  s = scale
  scale = s + 5
  x = 16 * at(1/5) - 4 * at(1/239)
  scale = s
  return (x / 1)
}
define at(x) {
  auto t, r, u, i
  t = x; r = x; u = -x * x; i = 1
  while (1) {
    t = t * u
    i = i + 2
    if (t / i == 0) break
    r = r + t / i
  }
  return (r)
}
pi()
# primos
define isprime(n) {
  auto i
  if (n < 2) return (0)
  for (i = 2; i * i <= n; i++) {
    if (n % i == 0) {
      return (0)
    }
  }
  return (1)
}
scale = 0
c = 0
for (n = 1; n < 200; n++) {
  if (isprime(n)) {
    c = c + 1
  } else {
    /* nada */
  }
}
c
x = 12345678901234567890\
12345678901234567890
x
if (x > 5) {
  print "grande\n"
} else print "chico\n"
define fib(n) {
  auto a, b, t, i
  a = 0; b = 1
  for (i = 0; i < n; i++) { t = a + b; a = b; b = t }
  return a
}
fib(300)
define sum(a[], n) { auto i, s; for (i = 0; i < n; i++) s = s + a[i]; return s; }
for (i = 0; i < 50; i++) v[i] = i ^ 3
sum(v[], 50)
define rec(n) { if (n > 0) { print n, " "; rec(n - 1) } else print "\n" }
rec(10)
define sc(x) { scale = 7; return x }
sc(1)/3
scale
obase = 2
1023
obase = 10
last
print "fin\n"
