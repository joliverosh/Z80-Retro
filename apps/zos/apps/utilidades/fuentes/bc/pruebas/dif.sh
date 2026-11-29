#!/bin/bash
# dif.sh archivo-de-casos: cada linea es un programa; compara hbc con GNU bc
B=/tmp/claude-0/bc/hbc; n=0; f=0
while IFS= read -r t; do
  n=$((n+1))
  a=$(printf '%b\n' "$t" | timeout 60 $B $OPT 2>&1 | tr '\n' '|')
  b=$(printf '%b\n' "$t" | timeout 60 bc $OPT 2>/dev/null | tr '\n' '|')
  if [ "$a" != "$b" ]; then f=$((f+1)); echo "DIF: $t"; echo "   mio: ${a:0:300}"; echo "   gnu: ${b:0:300}"; fi
done < "$1"
echo "$n casos, $f diferencias"
