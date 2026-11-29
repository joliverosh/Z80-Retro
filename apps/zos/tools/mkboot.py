import sys
sysf=open(sys.argv[1],'rb').read(); ld=open(sys.argv[2],'rb').read()
assert len(sysf)==49280 and sysf[0xC000:0xC006]==b'ZOSSYS' and len(ld)<=0x2FC
img=bytearray((sysf[:0xC000]+ld.ljust(0x300,b'\0')+sysf[0xC000:0xC080]).ljust(0xC400,b'\0'))
img[0xC2FC:0xC2FF]=sysf[0:3]
open(sys.argv[3],'wb').write(img); print(sys.argv[3], len(img))
