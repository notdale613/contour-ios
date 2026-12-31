from PIL import Image;import glob,os
for f in glob.glob('em/*.png'):
    n=os.path.basename(f)[:-4]
    if n=='v':continue
    m=Image.open(f).convert('RGBA');e=n.startswith('e-');s=300 if e else 120
    o='../app/site/img/'+(n if e else 'g-'+n)+'.webp';m.resize((s,s),Image.LANCZOS).save(o,quality=88 if e else 92);print(o[-16:],os.path.getsize(o))
