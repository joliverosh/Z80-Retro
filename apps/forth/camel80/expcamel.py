import re,sys
def strip_comment(s):
    q=False
    for i,ch in enumerate(s):
        if ch=="'": q=not q
        elif ch==';' and not q: return s[:i]
    return s
def exp(line):
    m=re.match(r"^\s*(head|immed)\s+(.*)$",line,re.I)
    if not m: return line
    body=strip_comment(m.group(2)).rstrip()
    lab,ln,rest=body.split(',',2)
    name,act=rest.rsplit(',',1)
    name=name.strip()
    if len(name)>=2 and name[0]=="'" and name[-1]=="'": name=name[1:-1]
    assert len(name)==int(ln), (line,name)
    flag=1 if m.group(1).lower()=='immed' else 0
    out=["        DW link","        DB %d"%flag,"link    DEFL $",
         "        DB %s,%s"%(ln,",".join(str(ord(c)) for c in name)),
         "%s:"%lab.strip()]
    if act.strip().lower()!='docode': out.append("        call %s"%act.strip())
    return "\n".join(out)+"   ; "+m.group(1)+" "+body+"\n"
for fn in sys.argv[1:]:
    t=open(fn,encoding='latin1').read().splitlines(True)
    o=[]; inmac=False
    for l in t:
        if re.match(r"^\s*(head|immed)\s+MACRO",l,re.I): inmac=True
        if inmac:
            o.append(';'+l)
            if re.match(r"^\s*ENDM",l,re.I): inmac=False
            continue
        o.append(exp(l))
    s="".join(o).replace("*INCLUDE ","        INCLUDE ")
    open(fn,'w',encoding='latin1').write(s)
# renombra las etiquetas que chocan con palabras de zmac
R=re.compile(r"\b(ABS|AND|ELSE|IF|MOD|OR|TYPE|XOR)\b")
for fn in sys.argv[1:]:
    o=[]
    for l in open(fn,encoding='latin1').read().splitlines(True):
        if l.lstrip().startswith(';'): o.append(l); continue
        c=strip_comment(l); rest=l[len(c):]
        o.append(R.sub(r"F_\1",c)+rest)
    open(fn,'w',encoding='latin1').write("".join(o))
