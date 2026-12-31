# Glyphs for the tab bar, Record, Groups and Maps. usage: python bar.py -- gl 48 0 [names]; then python bar.py webp
import sys
NEW=['groups-off','groups-on','rec-off','layers','locate','make','ride','ride-on','path','grow','pin','start','pause','down-on','hike']
if sys.argv[-1]=='webp':
    from PIL import Image;import numpy as np
    for n in NEW:
        m=Image.open('gl/'+n+'.png').convert('RGBA');a=np.asarray(m).astype(float);on=n.endswith('-on');L=a[...,:3].mean(-1);k=np.median(L[a[...,3]>200]);c=np.array((240,96,40) if on else (250,250,250))
        m=Image.fromarray(np.dstack([np.clip(np.clip(1+(L/k-1)*.6,.55,1.06)[...,None]*c,0,255),a[...,3]]).astype('uint8'));m.resize((150,150),Image.LANCZOS).save('../app/site/img/g-'+n+'.webp',quality=92)
    sys.exit()
import os
__file__=os.path.join(os.path.dirname(os.path.abspath(__file__)),'glyphs.py')
exec(open(__file__).read().split('for n in G:\n')[0])
def cap(P,w=.165):return LineString(P).buffer(w/2,quad_segs=24)
def flat(P,w=.165):return LineString(P).buffer(w/2,cap_style='flat',join_style='mitre')
def dia(x,y,a,b,r=.09):return rd(Polygon([(x,y+b),(x+a,y),(x,y-b),(x-a,y)]),r)
M=rd(Polygon([(0,.88),(1.0,-.28),(.48,-.88),(0,-.32),(-.48,-.88),(-1.0,-.28)]),.12)
G['groups-off']=U([ring(M),U([flat([(-.52,.3),(.02,-.36)]),flat([(.52,.3),(-.02,-.36)])]).intersection(M)])
G['groups-on']=U([dia(0,.4,.46,.56,.05),dia(-.56,-.34,.46,.56,.05),dia(.56,-.34,.46,.56,.05)])
G['rec-off']=U([ring(circ(0,0,.96),.17),circ(0,0,.57)])
t=dia(0,.3,.86,.5,.07);b=dia(0,-.26,.86,.5,.07)
G['layers']=U([ring(t,.15),ring(b,.15).difference(t)])
G['locate']=U([ring(circ(0,0,.68),.15),ring(circ(0,0,.33),.14)]+[flat([(x*.62,y*.62),(x*.98,y*.98)],.15) for x,y in((1,0),(-1,0),(0,1),(0,-1))])
P_=A.rotate(rd(Polygon([(-.24,1.0),(.24,1.0),(.24,-.5),(.1,-.86),(-.1,-.86),(-.24,-.5)]),.07),-45,origin=(0,0));P_=A.translate(P_,.2,-.12)
bar=A.translate(A.rotate(U([flat([(-.3,.62),(.3,.62)],.13),flat([(-.3,-.42),(.3,-.42)],.13)]),-45,origin=(0,0)),.2,-.12).intersection(P_)
G['make']=U([ring(P_,.15),bar,flat([(-.98,.56),(-.3,.56)],.15),flat([(-.64,.9),(-.64,.22)],.15)])
G['ride']=U([ring(circ(-.6,-.3,.4),.12),ring(circ(.6,-.3,.4),.12),cap([(-.6,-.3),(-.32,.3),(.36,.3),(-.06,-.3),(-.6,-.3)],.11),cap([(-.06,-.3),(-.4,.52)],.11),cap([(-.6,.54),(-.24,.54)],.12),cap([(.6,-.3),(.3,.56),(.62,.56),(.7,.42)],.11)]);G['ride-on']=G['ride']
s=[(-.42,.56),(.5,.56)]+[(.5+.28*math.sin(k*pi/12),.28+.28*math.cos(k*pi/12)) for k in range(13)]+[(-.5-.28*math.sin(k*pi/12),-.28+.28*math.cos(k*pi/12)) for k in range(13)]+[(.4,-.56)]
G['path']=U([cap(s,.16).difference(U([circ(-.62,.56,.24),circ(.62,-.56,.24)])),ring(circ(-.62,.56,.27),.15),ring(circ(.62,-.56,.27),.15)])
G['grow']=U([flat([(.12,.12),(.72,.72)],.15),flat([(.2,.78),(.78,.78),(.78,.2)],.15),flat([(-.12,-.12),(-.72,-.72)],.15),flat([(-.2,-.78),(-.78,-.78),(-.78,-.2)],.15)])
_c=circ(0,.3,.62);r=.62;d=1.24;a=math.acos(r/d);pn=U([_c,Polygon([(0,.3-d),(-r*math.sin(a),.3-r*math.cos(a)),(r*math.sin(a),.3-r*math.cos(a))])])
G['pin']=U([ring(rd(pn,.03),.15),ring(circ(0,.3,.27),.13)])
G['start']=pl([(-.5,.74),(.78,0),(-.5,-.74)],.1);G['pause']=U([rd(box(k*.36-.17,-.66,k*.36+.17,.66),.06) for k in(-1,1)])
G['down-on']=G['down']
G['hike']=U([ring(rd(Polygon([(-1.0,-.7),(-.22,.72),(.18,.02),(.42,.36),(1.0,-.7)]),.08),.15),cap([(-.52,.16),(-.3,-.06),(-.16,.14),(.02,-.04)],.13)])
for n in(ONLY or NEW):glyph(n)
