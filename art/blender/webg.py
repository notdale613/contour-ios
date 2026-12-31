from PIL import Image;import numpy as np,glob,os
import sys;ON=sys.argv[1:]
I=sorted(glob.glob('gl/*.png'));W=Image.new('RGB',(1320,920),'#141414')
T={'flame':(231,96,41),'run-on':(238,104,46),'walk-on':(238,104,46),'strength-on':(238,104,46),'flag-on':(252,82,0),'seal':(252,82,0),'medal-gold':(238,175,11),'medal-silver':(76,83,85),'medal-bronze':(150,88,46)}
for i,f in enumerate(I):
    n=os.path.basename(f)[:-4];m=Image.open(f).convert('RGBA');a=np.asarray(m).astype(float)
    if n.startswith('medal'):
        k=np.median(a[...,:3][a[...,3]>250],axis=0);t=a[...,:3].mean(-1)/k.mean();f=np.interp(t,[0,.55,.93,1.1],[0,0 if 'silver' in n else .05,1,1.04]);m=Image.fromarray(np.dstack([np.clip(f[...,None]*np.array(T[n]),0,255),a[...,3]]).astype('uint8'))
    elif n.endswith('-on') or n in('flame','seal'):
        r,gg,b=T.get(n,(240,120,54));L=a[...,:3]@[.3,.55,.15];k=np.median(L[a[...,3]>200]);t=L/k
        m=Image.fromarray(np.dstack([np.interp(t,[0,.55,1,1.7],c) for c in((r*.3,r*.78,r,min(255,r*1.05)),(gg*.25,gg*.72,gg,gg*1.3),(b*.2,b*.7,b,min(255,b*1.6+20)))]+[a[...,3]]).astype('uint8'))
    elif n!='star':# whites: mockup white with a faint metal shade
        L=a[...,:3].mean(-1);k=np.median(L[a[...,3]>200]);c=np.array((189,189,182) if n=='lock' else (250,250,250));m=Image.fromarray(np.dstack([np.clip(np.clip(1+(L/k-1)*.6,.55,1.03)[...,None]*c,0,255),a[...,3]]).astype('uint8'))
    m.resize((150,150),Image.LANCZOS).save('../app/site/img/g-'+n+'.webp',quality=92);m=m.resize((140,140),Image.LANCZOS);W.paste(m,(5+146*(i%9),5+150*(i//9)),m)
W.save('view5.png')
