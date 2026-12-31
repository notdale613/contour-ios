# Turns the pictures from trophies.py into webp. usage: python webt.py <folder of png>
from PIL import Image;import numpy as np,glob,os,sys
for f in sorted(glob.glob(sys.argv[1]+'/*.png')):
    n=os.path.basename(f)[:-4]
    if n[0]=='v' and len(n)==1:continue
    m=Image.open(f).convert('RGBA');e=n.startswith('e-')
    if not e:# icons: white with a faint metal shade, like webg.py
        a=np.asarray(m).astype(float);L=a[...,:3].mean(-1);k=np.median(L[a[...,3]>200]);m=Image.fromarray(np.dstack([np.clip(np.clip(1+(L/k-1)*.6,.55,1.03)[...,None]*np.array((250,250,250)),0,255),a[...,3]]).astype('uint8'))
    s=252 if n[:3] in('e-t','e-s','e-c') else 150
    m.resize((s,s),Image.LANCZOS).save('../app/site/img/'+(n if e else 'g-'+n)+'.webp',quality=88 if e else 92)
