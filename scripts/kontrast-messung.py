import zlib,struct,sys
from collections import Counter
def read(path):
    d=open(path,'rb').read(); i=8; idat=b''; 
    while i<len(d):
        n,t=struct.unpack('>I4s',d[i:i+8]); c=d[i+8:i+8+n]
        if t==b'IHDR': w,h,bd,ct,_,_,il=struct.unpack('>IIBBBBB',c)
        if t==b'IDAT': idat+=c
        i+=12+n
    assert bd==8 and il==0 and ct in (2,6)
    bpp=3 if ct==2 else 4; raw=zlib.decompress(idat); stride=w*bpp; rows=[]; prev=bytearray(stride); p=0
    for y in range(h):
        f=raw[p]; line=bytearray(raw[p+1:p+1+stride]); p+=1+stride
        for x in range(stride):
            a=line[x-bpp] if x>=bpp else 0; b=prev[x]; c=prev[x-bpp] if x>=bpp else 0
            if f==1: line[x]=(line[x]+a)&255
            elif f==2: line[x]=(line[x]+b)&255
            elif f==3: line[x]=(line[x]+(a+b)//2)&255
            elif f==4:
                pa=abs(b-c); pb=abs(a-c); pc=abs(a+b-2*c)
                pr=a if pa<=pb and pa<=pc else (b if pb<=pc else c)
                line[x]=(line[x]+pr)&255
        rows.append(line); prev=line
    return w,h,bpp,rows
def lum(c):
    f=lambda v:(v/255/12.92) if v/255<=0.03928 else (((v/255+0.055)/1.055)**2.4)
    return 0.2126*f(c[0])+0.7152*f(c[1])+0.0722*f(c[2])
def ratio(a,b):
    la,lb=lum(a),lum(b); return (max(la,lb)+0.05)/(min(la,lb)+0.05)
def measure(path,box,S=1.31):
    w,h,bpp,rows=read(path); x0,y0,x1,y1=[int(v*S) for v in box]
    px=[tuple(rows[y][x*bpp:x*bpp+3]) for y in range(y0,min(y1,h)) for x in range(x0,min(x1,w))]
    bg=Counter(px).most_common(1)[0][0]; fg=max(px,key=lambda p:ratio(p,bg))
    return bg,fg,ratio(bg,fg)
if __name__=='__main__':
    T='/tmp/claude-501/tour/'
    items=[
     ("Hinweis Als Nächstes","aufgaben-als-naechstes",(38,610,740,700)),
     ("Filter und Etiketten","aufgaben-als-naechstes",(560,305,885,360)),
     ("Segment Heute","aufgaben-als-naechstes",(90,425,190,455)),
    ]
    for n,f,b in items:
        for look in ("hell","dunkel"):
            bg,fg,r=measure(T+f"iphone-{f}-{look}.png",b); print(f"{n} {look}: {r:.1f}:1 text={fg} grund={bg}")
    for look in ("hell","dunkel"):
        for n,b in (("Weitere Ansichten Kopf",(38,1262,340,1305)),("Zeile Jetzt",(70,1345,300,1400)),("Zeitangabe Karte",(138,480,520,505))):
            bg,fg,r=measure(T+f"iphone-weitere-ansichten-{look}.png",b); print(f"{n} {look}: {r:.1f}:1 text={fg} grund={bg}")
