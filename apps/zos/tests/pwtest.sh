#!/bin/bash
# tests/pwtest.sh: las claves de CP/M 3. SET pone la clave de la etiqueta
# (MAESTRA); PROTECT B: ON sin la clave da Password Error y con ella pone
# el bit 7 (SHOW: Passwds Reqd on); SET T.TXT [PASSWORD=CLAVE,PROTECT=READ]
# (BDOS 103); TYPE del shell no lo abre (Password Error), TYPE de CP/M 3 con
# ;CLAVE si, con ;MALA no; ERA y REN no; ERASE con ;CLAVE si; PROTECT OFF.
# Al final, SET [PROTECT=ON] y [PROTECT=OFF] (con la clave de la etiqueta)
# y SHOW: la etiqueta tiene su fecha de creacion (en el formato YMD de ZOS).
# Cuenta: 5 "Password Error" y "secreto" (6)
cd "$(dirname "$0")/.."
U=${ZR:-/home/claude/zr}/apps/cpm3/dri/util
T=$(mktemp -d); cp $U/SET.COM $U/SHOW.COM $U/DIR.COM $U/ERASE.COM $T/; cp $U/TYPE.COM $T/TYPE3.COM
printf 'secreto\r\n\x1a' > $T/T.TXT
rm -f build/sd.img; python3 tools/mksd.py build/sd.img 80 $T/* >/dev/null
./emu/zemu build/zos.bin -s build/sd.img -i tests/t_pw.txt -E 5 -c 30000000000 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | grep -v "^---\|^Directory\|^Label  \|^$"
rm -rf $T
