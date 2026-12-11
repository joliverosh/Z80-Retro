#!/bin/bash
# mk.sh: arma CAMEL80.COM con zmac desde los fuentes originales (camel80*.azm, para
# Z80MR). expcamel.py hace en una copia lo que zmac no entiende: expande las macros
# head/immed (nombres con comillas, comas o <), renombra las etiquetas que chocan
# con zmac (AND, OR, XOR, ABS, MOD, TYPE, IF, ELSE -> F_...) y cambia *INCLUDE.
# Ademas BYE va en mayusculas (el original lo tenia en minusculas).
set -e
cd "$(dirname "$0")"
ZMAC=${ZMAC:-zmac}
T=$(mktemp -d)
cp camel80.azm camel80d.azm camel80h.azm "$T"/
sed -i 's/^    head bye,3,bye,docode/    head BYE,3,BYE,docode   ; (BYE en mayusculas, como dice readme.z80)/' "$T"/camel80.azm
python3 expcamel.py "$T"/camel80.azm "$T"/camel80d.azm "$T"/camel80h.azm
(cd "$T" && $ZMAC --oo cim,lst camel80.azm)
cp "$T"/zout/camel80.cim CAMEL80.COM
rm -rf "${T:?}"
ls -l CAMEL80.COM
