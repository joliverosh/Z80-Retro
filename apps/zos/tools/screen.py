#!/usr/bin/env python3
# screen.py: pasa la salida cruda de la SIO A por un terminal VT100 de 80x24
# y muestra como queda la pantalla (para probar las consolas virtuales)
import sys, pyte
scr = pyte.Screen(80, 24); st = pyte.ByteStream(scr)
st.feed(sys.stdin.buffer.read())
for i, l in enumerate(scr.display):
    print("%2d|%s|" % (i + 1, l.rstrip()))
print("cursor", scr.cursor.y + 1, scr.cursor.x + 1)
