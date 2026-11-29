scale=20
define e(x) {
  auto a, k, r, s, t, w, i
  s = scale
  if (x < 0) { a = 1; x = -x }
  scale = 2
  t = x
  while (t > 0.25) { t = t / 2; k = k + 1 }
  scale = 0
  w = s + x * 44 / 100 + k * 3 / 10 + 6
  scale = w
  x = x / 2 ^ k
  r = 1; t = 1; i = 1
  while (1) { t = t * x / i; if (t == 0) break; r = r + t; i = i + 1 }
  while (k > 0) { r = r * r; k = k - 1 }
  if (a) r = 1 / r
  scale = s
  return (r / 1)
}
define l(x) {
  auto k, n, r, s, t, u, w, i
  s = scale
  if (x <= 0) return ((1 - 10 ^ scale) / 1)
  scale = 2
  t = x
  while (t >= 2) { t = sqrt(t); n = n + 1 }
  while (t <= 0.5) { t = sqrt(t); n = n + 1 }
  scale = 0
  w = s + n * 3 / 10 + 8
  scale = w
  k = 2
  while (x >= 2) { x = sqrt(x); k = k * 2 }
  while (x <= 0.5) { x = sqrt(x); k = k * 2 }
  u = (x - 1) / (x + 1)
  t = u; r = u; x = u * u; i = 1
  while (1) { t = t * x; i = i + 2; u = t / i; if (u == 0) break; r = r + u }
  r = r * k
  scale = s
  return (r / 1)
}
define a(x) {
  auto k, m, r, s, t, u, i
  s = scale
  m = 1
  if (x < 0) { m = -1; x = -x }
  scale = s + 8
  k = 1
  while (x > 0.2) { x = x / (1 + sqrt(1 + x * x)); k = k * 2 }
  t = x; r = x; u = -x * x; i = 1
  while (1) { t = t * u; i = i + 2; x = t / i; if (x == 0) break; r = r + x }
  r = r * k * m
  scale = s
  return (r / 1)
}
define s(x) {
  auto m, n, p, r, s, t, u, w, i
  s = scale
  scale = 0
  w = s + length(x / 1) + 8
  scale = w
  p = 4 * a(1)
  m = 1
  if (x < 0) { m = -1; x = -x }
  scale = 0
  n = x / (2 * p)
  scale = w
  x = x - n * 2 * p
  if (x > p) { x = x - p; m = -m }
  if (x > p / 2) x = p - x
  r = x; t = x; u = -x * x; i = 1
  while (1) { t = t * u / ((i + 1) * (i + 2)); if (t == 0) break; r = r + t; i = i + 2 }
  scale = s
  return (m * r / 1)
}
define c(x) {
  auto p, s
  s = scale
  scale = 0
  scale = s + length(x / 1) + 8
  p = 4 * a(1)
  x = s(x + p / 2)
  scale = s
  return (x / 1)
}
define j(n, x) {
  auto a, i, m, r, s, t, u, w
  s = scale
  scale = 0
  n = n / 1
  if (n < 0) { n = -n; if (n % 2 == 1) m = 1 }
  a = x
  if (a < 0) a = -a
  w = s + a * 44 / 100 + 8
  scale = w
  t = 1
  for (i = 1; i <= n; i++) t = t * x / (2 * i)
  r = t; u = -x * x / 4; i = 1
  while (1) { t = t * u / (i * (n + i)); if (t == 0) break; r = r + t; i = i + 1 }
  if (m) r = -r
  scale = s
  return (r / 1)
}
