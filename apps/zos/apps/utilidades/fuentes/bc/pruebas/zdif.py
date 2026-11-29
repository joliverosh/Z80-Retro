# zdif.py casos.txt [opciones]: corre los casos en BC.COM (zemu) y en GNU bc, y compara
import sys,subprocess,os,re
cases=[l.rstrip('\n') for l in open(sys.argv[1]) if l.strip()]
opt=sys.argv[2] if len(sys.argv)>2 else ''
prog=''
for c in cases:
    prog+='scale=0;ibase=A;obase=A\n'+c.replace('\\\\','\\')+'\nprint "@@\\n"\n'
prog+='quit\n'
d='/tmp/claude-0/bc/t/z'; os.makedirs(d,exist_ok=True)
open(d+'/CASOS.B','w').write(prog.replace('\n','\r\n'))
open(d+'/casos_lf.b','w').write(prog)
gnu=subprocess.run(['bc','-q']+([opt.lower()] if opt else [])+[d+'/casos_lf.b'],capture_output=True,text=True,stdin=subprocess.DEVNULL).stdout
if os.path.exists(d+'/s.img'): os.remove(d+'/s.img')
subprocess.run(['python3','/tmp/claude-0/zb/zos/tools/mksd.py',d+'/s.img','24','/tmp/claude-0/bc/BC.COM',d+'/CASOS.B'],capture_output=True)
open(d+'/g.txt','w').write(f'BC {opt} CASOS.B > SAL.TXT\n~A>\nTYPE SAL.TXT\n~A>\n')
r=subprocess.run(['/tmp/claude-0/zemu2','/tmp/claude-0/zos.nuevo.bin','-s',d+'/s.img','-i',d+'/g.txt','-E','4','-c','400000000000'],capture_output=True,timeout=3000)
o=r.stdout.decode('latin1').replace('\r','')
o=o[o.find('A>TYPE SAL.TXT\n')+15:]
o=o[:o.rfind('\nA>')+1]
mine=o.split('@@\n'); theirs=gnu.split('@@\n')
f=0
for i,c in enumerate(cases):
    a=mine[i] if i<len(mine) else '<falta>'; b=theirs[i] if i<len(theirs) else '<falta>'
    if a!=b: f+=1; print('DIF:',c,'\n  z80:',repr(a[:200]),'\n  gnu:',repr(b[:200]))
print(len(cases),'casos,',f,'diferencias;',re.findall(r'\[zemu\][^\n]*',r.stdout.decode('latin1'))[-1:])
