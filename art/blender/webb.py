# turns body.py's pictures into small webp files. usage: python webb.py <folder>
from PIL import Image,ImageFilter;import numpy as np,glob,os,sys
D='../app/site/img/'
for f in sorted(glob.glob(sys.argv[1]+'/*.png')):
    n=os.path.basename(f)[:-4];m=Image.open(f).convert('RGBA');a=np.asarray(m).astype(float);L=a[...,:3]@[.3,.59,.11];A=a[...,3]
    if n=='body':
        v=np.interp(L,[0,45,62,80,110,170,255],[2,9,15,58,84,128,150]);o=np.dstack([v,v,v*1.015,A]);s=(540,735);q=84;t='body'
    elif n[:2]=='b-':
        t_=L/np.median(L[A>250]);g=np.asarray(Image.fromarray(A.astype('uint8')).filter(ImageFilter.GaussianBlur(30))).astype(float)/255;g=np.clip((g-.45)/.5,0,1)
        c=[np.interp(g,[0,1],p) for p in((224,255),(66,96),(6,8))];h=np.interp(t_,[0,.6,1,1.5],[.1,.62,1,1.12]);o=np.dstack([np.clip(x*h,0,255) for x in c]+[A]);s=(540,735);q=80;t='body-'+n[2:]
    else:
        if n[0]=='r':o=a
        else:
            k=np.median(L[A>200]);o=np.dstack([np.clip(np.clip(1+(L/k-1)*.6,.55,1.03)*250,0,255)]*3+[A])
        s=(150,150);q=90;t='g-'+n
    Image.fromarray(np.clip(o,0,255).astype('uint8')).resize(s,Image.LANCZOS).save(D+t+'.webp',quality=q,method=6);print(t,os.path.getsize(D+t+'.webp'))
