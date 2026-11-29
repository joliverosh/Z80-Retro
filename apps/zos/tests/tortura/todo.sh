#!/bin/bash
# todo.sh: la bateria entera en zemu, en paralelo; deja cada salida en rX/out.txt
cd /tmp/claude-0/tort
declare -A G
for s in 7 99 1234 5 31337; do G[f$s]="FUZZ C: 4000 $s\n~A>\nVER\n~A>\nCHKDSK C:\n~A>\nPS\n~A>\n"; done
for s in 77 4242; do G[b$s]="FUZZ C: 3000 $s /B\n~A>\nVER\n~A>\nCHKDSK C:\n~A>\nPS\n~A>\n"; done
G[bridge]="BRIDGE\n~BRIDGE \nVER\n~A>\n"
G[fs1]="FSTORM C: A 30\n~FSTORM \nCHKDSK C:\n~A>\n"
for k in "${!G[@]}"; do mkdir -p r_$k; printf "${G[$k]}" > r_$k/g.txt; done
for t in p1 p2 p3 p4 p5 p6 p7 p8; do mkdir -p r_$t; cp $t.txt r_$t/g.txt; done
for d in r_*; do (E=30 C=20000000000 ./zrun2.sh $d $d/g.txt > $d/out.txt 2>&1) & done
wait
