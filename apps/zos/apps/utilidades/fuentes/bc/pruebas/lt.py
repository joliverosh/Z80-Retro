import random,subprocess,sys
from decimal import Decimal, getcontext
random.seed(5)
fails=0;n=0;worst=0
for i in range(int(sys.argv[1])):
    f=random.choice('eslcaj')
    sc=random.choice([5,10,20,30,50])
    if f=='e': x=str(round(random.uniform(-30,30),random.randint(0,6)))
    elif f=='l': x=str(abs(round(random.uniform(-6,6),4))*10**random.randint(-3,6) or 1)
    elif f in 'sc': x=str(round(random.uniform(-100,100),random.randint(0,8)))
    elif f=='a': x=str(round(random.uniform(-50,50),random.randint(0,6)))
    else: x=str(random.randint(-3,6))+','+str(round(random.uniform(-15,15),3))
    prog=f'scale={sc}\n{f}({x})\n'
    a=subprocess.run(['/tmp/claude-0/bc/hbc','-l'],input=prog,capture_output=True,text=True,timeout=60).stdout.replace('\\\n','').strip()
    b=subprocess.run(['bc','-l'],input=prog,capture_output=True,text=True).stdout.replace('\\\n','').strip()
    n+=1
    try:
        getcontext().prec=200
        d=abs(Decimal(a)-Decimal(b))*Decimal(10)**sc
    except Exception as e:
        print('ERR',prog.strip().replace('\n','; '),a,b); fails+=1; continue
    worst=max(worst,d)
    if d>2: fails+=1; print('DIF',prog.strip().replace('\n','; '),'\n  mio',a,'\n  gnu',b)
print(n,'casos',fails,'fallas, peor diferencia (en la ultima cifra):',worst)
