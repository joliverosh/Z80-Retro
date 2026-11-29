# mklib.py: lib.b (la biblioteca de -l, en bc) a lib.h (una cadena de C)
src=open('lib.b').read()
lines=[l.strip() for l in src.split('\n') if l.strip()]
out='static const char libsrc[] =\n'+'\n'.join('    "'+l.replace('\\','\\\\').replace('"','\\"')+'\\n"' for l in lines)+';\n'
open('lib.h','w').write('/* lib.h - la biblioteca matematica (-l): la hace mklib.py desde lib.b */\n'+out)
