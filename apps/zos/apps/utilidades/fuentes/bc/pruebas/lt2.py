import random,subprocess
from decimal import Decimal, getcontext
getcontext().prec=300
random.seed(9)
def run(b,prog): return subprocess.run(b,input=prog,capture_output=True,text=True,timeout=120).stdout.replace('\\\n','').strip()
def trunc(v,sc):
    q=Decimal(1).scaleb(-sc); return v.quantize(q,rounding='ROUND_DOWN')
me=gn=n=0
for i in range(120):
    f=random.choice('eslca'); sc=random.choice([10,20,40])
    if f=='e': x=str(round(random.uniform(-20,20),4))
    elif f=='l': x=str(abs(round(random.uniform(0.01,6),4))*10**random.randint(-2,5))
    elif f in 'sc': x=str(round(random.uniform(-50,50),5))
    else: x=str(round(random.uniform(-30,30),4))
    ref=Decimal(run(['bc','-l'],f'scale={sc+30}\n{f}({x})\n'))
    t=trunc(ref,sc)
    a=Decimal(run(['/tmp/claude-0/bc/hbc','-l'],f'scale={sc}\n{f}({x})\n'))
    b=Decimal(run(['bc','-l'],f'scale={sc}\n{f}({x})\n'))
    n+=1; me+= a!=t; gn+= b!=t
print(n,'casos; distintos de la verdad (cortada): mio',me,' GNU',gn)
