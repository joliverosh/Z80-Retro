# uprof.py mapa profu.out [n]: el tiempo de un programa de usuario por funcion
import re,bisect,sys
syms=[]
for l in open(sys.argv[1]):
    m=re.match(r'\s+0000([0-9A-F]{4})\s+(\S+)',l)
    if m and not m.group(2).startswith(('l__','s__','.')): syms.append((int(m.group(1),16),m.group(2)))
syms=sorted(set(syms)); addrs=[a for a,n in syms]; tot={}
for l in open(sys.argv[2]):
    a,c=l.split(); a=int(a,16); c=int(c)
    i=bisect.bisect_right(addrs,a)-1
    n=syms[i][1] if i>=0 else '?'
    tot[n]=tot.get(n,0)+c
s=sum(tot.values())
for n,c in sorted(tot.items(),key=lambda x:-x[1])[:int(sys.argv[3]) if len(sys.argv)>3 else 30]: print(f'{c*100/s:5.1f}% {c:11d} {n}')
