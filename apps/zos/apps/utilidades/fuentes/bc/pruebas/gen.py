import random,sys
random.seed(int(sys.argv[1])); N=int(sys.argv[2])
def num():
    k=random.random()
    il=random.choice([0,0,1,1,2,3,5,9,15,25,40])
    fl=random.choice([0,0,1,2,3,5,9,15,30])
    s=''.join(random.choice('0123456789') for _ in range(il))
    if fl: s+='.'+''.join(random.choice('0123456789') for _ in range(fl))
    if not s or s=='.': s='0'
    if random.random()<0.1: s='0.'+'0'*random.randint(1,8)+'1'+s.replace('.','')[:5]
    if random.random()<0.3: s='-'+s
    return '('+s+')'
for i in range(N):
    sc=random.choice([0,0,1,2,5,10,20,40])
    op=random.choice(['+','-','*','/','%','^','sqrt','cmp'])
    a,b=num(),num()
    if op=='^': b=str(random.randint(-6,12)); 
    if op in '/%' and float(b.strip('()'))==0: b='(7)'
    if op=='sqrt': print(f'scale={sc}; sqrt({a.lstrip("(-").rstrip(")")})'); continue
    if op=='cmp': print(f'{a} < {b}; {a} == {b}'); continue
    if op=='^' and float(a.strip('()'))==0 and int(b)<0: b='3'
    print(f'scale={sc}; {a} {op} {b}')
