# Line and solid glyphs matched to the user's mockup. usage: python glyphs.py -- <out> <samples> 0 [names]
import sys
src=open(__file__.replace('glyphs.py','hq.py')).read().split("J=[(n+")[0];exec(src)
from shapely.geometry import Polygon,LineString,Point,box
from shapely.ops import unary_union as U
from shapely import affinity as A
def st(P,w=.15):return LineString(P).buffer(w/2,quad_segs=24)
def rd(g,r):return g.buffer(-r,quad_segs=24).buffer(2*r,quad_segs=24).buffer(-r,quad_segs=24)
def ring(g,w=.15):return g.difference(g.buffer(-w,quad_segs=24))
def circ(x,y,r):return Point(x,y).buffer(r,quad_segs=48)
def pl(P,r=.08):return rd(Polygon(P),r)
HOUSE=pl([(-.78,-.8),(.78,-.8),(.78,.12),(0,.84),(-.78,.12)],.16)
door=U([box(-.2,-.9,.2,-.32),circ(0,-.32,.2)])
hp=[]
for k in range(200):
    t=2*pi*k/200;hp.append((.052*16*math.sin(t)**3,.052*(13*math.cos(t)-5*math.cos(2*t)-2*math.cos(3*t)-math.cos(4*t))+.1))
HEART=Polygon(hp).buffer(0);HEART=HEART.buffer(-.09,quad_segs=24).buffer(.09,quad_segs=24)
pin=rd(U([circ(.42,.42,.34),Polygon([(.12,.28),(.72,.28),(.42,-.22)])]),.05)
sheet=pl([(-.88,-.72),(.88,-.72),(.62,.3),(-.46,.3)],.08)
def mapg(f):
    s=sheet if f else ring(sheet,.165)
    if not f:s=U([s,st([(-.62,-.2),(.7,-.2)],.155).intersection(sheet.buffer(-.05)),st([(-.1,.3),(-.26,-.72)],.155).intersection(sheet),st([(.3,-.2),(.36,-.72)],.155).intersection(sheet)])
    else:s=s.difference(U([st([(-.9,-.2),(.9,-.2)],.08),st([(-.1,.3),(-.26,-.75)],.08)]))
    return U([rd(s.difference(pin.buffer(.12)),.02),pin.difference(circ(.42,.44,.13))])
gear=U([circ(0,0,.62)]+[A.rotate(rd(box(-.17,.4,.17,.86),.05),k*45,origin=(0,0)) for k in range(8)]);gear=rd(gear,.05)
star=lambda r,q,n=5,x=0,y=0:Polygon([(x+math.sin(k*pi/n)*(r if k%2==0 else q),y+math.cos(k*pi/n)*(r if k%2==0 else q)) for k in range(2*n)])
flame=rd(Polygon([(0,.95),(.24,.55),(.36,.28),(.6,.42),(.7,.0),(.62,-.45),(.36,-.78),(0,-.88),(-.38,-.78),(-.64,-.42),(-.66,.02),(-.42,.42),(-.14,.62)]),.1)
def soft(g,n=4):
    P=list(g.exterior.coords)[:-1]
    for _ in range(n):P=[q for i,a in enumerate(P) for q in((a[0]*.75+P[(i+1)%len(P)][0]*.25,a[1]*.75+P[(i+1)%len(P)][1]*.25),(a[0]*.25+P[(i+1)%len(P)][0]*.75,a[1]*.25+P[(i+1)%len(P)][1]*.75))]
    return Polygon(P)
flame=soft(Polygon([(-.08,1.02),(.2,.62),(.34,.2),(.52,.42),(.74,.0),(.66,-.55),(.3,-.9),(-.3,-.9),(-.68,-.5),(-.66,.05),(-.34,.4),(-.2,.7)]))
G={'home-off':U([ring(HOUSE),ring(door,.13).intersection(HOUSE)]).difference(door.buffer(-.13)),'home-on':HOUSE.difference(door),
'map-off':mapg(0),'map-on':mapg(1),
'add-off':U([ring(circ(0,0,.88),.13),st([(-.38,0),(.38,0)],.16),st([(0,-.38),(0,.38)],.16)]),'add-on':circ(0,0,.88).difference(U([st([(-.42,0),(.42,0)],.17),st([(0,-.42),(0,.42)],.17)])),
'heart-off':ring(HEART),'heart-on':HEART,
'plus':U([st([(-.68,0),(.68,0)],.15),st([(0,-.68),(0,.68)],.15)]),'search':U([ring(circ(-.18,.18,.56),.15),st([(.26,-.26),(.74,-.74)],.27)]),
'gear':U([ring(gear,.18),ring(circ(0,0,.3),.17)]) ,'down':st([(-.62,.3),(0,-.32),(.62,.3)],.16),'back':st([(.28,.62),(-.32,0),(.28,-.62)],.17),
'dots':U([circ(x,0,.15) for x in(-.6,0,.6)]),'share':U([st([(0,-.1),(0,.86)],.15),st([(-.32,.56),(0,.88),(.32,.56)],.15),st([(-.34,.22),(-.62,.22),(-.62,-.78),(.62,-.78),(.62,.22),(.34,.22)],.15)]),
'flame':flame,'progress':U([pl([(-.62,-.86),(.62,-.86),(.62,.66),(-.62,.66)],.1),rd(box(-.26,.55,.26,.9),.08)]).difference(U([rd(box(x-.075,-.56,x+.075,h),.05) for x,h in((-.32,-.16),(0,.04),(.32,.28))])),
'waves':U([st([(-.85+i*.0085,y+(0 if i<44 or i>156 else .3*math.sin((i-44)/112*2*pi)*(1 if 1 else 0))) for i in range(201)],.16) for y in(.36,-.36)]),
'list':U([st([(-.76,y),(.76,y)],.14) for y in(.6,0,-.6)]),
'star':rd(star(.92,.42,5,0,-.04),.06),'lock':U([rd(box(-.52,-.8,.52,.14),.12),ring(U([circ(0,.36,.36),box(-.36,.0,.36,.36)]),.14).difference(box(-1,-1,1,.06))]),
'info':U([ring(circ(0,0,.86),.13),box(-.085,.3,.085,.47),box(-.085,-.44,.085,.12)])}
COL={'flame':'ff4600','star':'ffb400','lock':'a5a5ac','info':'f2f2f4'}
CAL=rd(box(-.76,-.8,.76,.66),.16)
G['plan']=U([ring(CAL),box(-.7,.2,.7,.34),st([(-.36,.5),(-.36,.86)],.16),st([(.36,.5),(.36,.86)],.16),st([(-.3,-.26),(-.06,-.5),(.34,-.04)],.16)])
bub=lambda x0,y0,x1,y1:rd(U([rd(box(x0,y0,x1,y1),.14),Polygon([(x0+.2,y0+.1),(x0+.62,y0+.1),(x0+.2,y0-.3)])]),.03)
_b1=ring(bub(-.86,-.1,.3,.8),.15);_b2=rd(U([rd(box(-.28,-.6,.86,.32),.14),Polygon([(.3,-.5),(.68,-.5),(.68,-.88)])]),.03)
G['chat']=U([_b1.difference(_b2.buffer(.1)),ring(_b2,.15)])
G['note']=U([ring(bub(-.86,-.5,.86,.76),.15),st([(-.46,.34),(.46,.34)],.13),st([(-.46,-.02),(.2,-.02)],.13)])
_bl=soft(Polygon([(-.2,.9),(.2,.9),(.6,.6),(.66,.1),(.9,-.42),(.86,-.52),(-.86,-.52),(-.9,-.42),(-.66,.1),(-.6,.6)]))
G['bell']=U([ring(_bl,.15),st([(-.26,-.74),(-.12,-.86),(.12,-.86),(.26,-.74)],.17)])
_th=rd(U([box(-.36,-.78,.62,.1),Polygon([(-.36,.1),(-.08,.86),(.16,.86),(.24,.7),(.14,.1)]),rd(box(.2,-.8,.86,.16),.14)]),.09)
G['like-off']=U([ring(_th,.15),ring(rd(box(-.84,-.8,-.3,.12),.08),.15)]);G['like-on']=U([_th,rd(box(-.86,-.8,-.44,.12),.08)])
shoe=rd(Polygon([(-.88,.5),(-.62,.56),(-.5,.36),(-.24,.36),(-.12,.56),(.02,.56),(.34,.2),(.74,.08),(.9,-.1),(.9,-.4),(-.88,-.4)]),.09)
_sh=U([ring(shoe,.16),st([(-.8,-.1),(.84,-.1)],.15).intersection(shoe),st([(.02,.2),(.18,.38)],.15).intersection(shoe.buffer(.05))])
G['walk']=_sh;G['run']=A.rotate(_sh,-42,origin=(0,0));G['run-on']=G['run'];G['walk-on']=G['walk']
_db=U([st([(-.4,0),(.4,0)],.17)]+[ring(rd(box(k*.56-.16,-.56,k*.56+.16,.56),.08),.0).buffer(0) if 0 else rd(box(k*.5-.12,-.56,k*.5+.12,.56),.07) for k in(-1,1)]+[st([(k*.8,-.3),(k*.8,.3)],.18) for k in(-1,1)])
G['strength']=A.rotate(_db,45,origin=(0,0));G['strength-on']=G['strength']
G['flag-on']=U([st([(-.56,-.86),(-.56,.86)],.17),rd(Polygon([(-.56,.8),(.72,.8),(.42,.36),(.72,-.1),(-.56,-.1)]),.05)])
G['play']=ring(pl([(-.5,.72),(.72,0),(-.5,-.72)],.14),.16)

# --- second pass: proportions measured on the mockup (box 24pt = 2 units, centre 0,0) ---
def X(P):return [((x-160)/113,(160-y)/113) for x,y in P]
W_=.165
def outl(P,r=.1,w=W_):return ring(rd(Polygon(X(P)),r),w)
def ln(P,w=W_):return LineString(X(P)).buffer(w/2,cap_style='flat',join_style='mitre')
HO=rd(Polygon(X([(66,254),(66,140),(170,48),(274,140),(274,254)])).intersection(Polygon(X([(66,254),(66,150),(158,54),(182,54),(274,150),(274,254)]))),.13);HO=A.translate(HO,-.09,0)
DO=rd(Polygon(X([(113,300),(113,196),(151,157),(169,157),(207,196),(207,300)])),.1)
G['home-off']=U([ring(HO),ring(DO).intersection(HO)]);G['home-on']=HO.difference(rd(Polygon(X([(119,236),(119,196),(150,166),(164,166),(195,196),(195,236)])),.05))
def pinp(k=0):
    c=circ((210-160)/113,(160-93)/113,.42+k);t=((210-160)/113,(160-187)/113-k*1.5);r=.42+k;cx,cy=(210-160)/113,(160-93)/113;d=cy-t[1];a=math.acos(r/d);return U([c,Polygon([t,(cx-r*math.sin(a),cy-r*math.cos(a)),(cx+r*math.sin(a),cy-r*math.cos(a))])])
SH=rd(Polygon(X([(48,250),(116,109),(268,109),(268,250)])),.1)
_in=U([ln([(110,262),(172,100)]),ln([(140,193),(280,193)]),ln([(186,262),(204,193)])]).intersection(SH)
G['map-off']=U([U([ring(SH),_in]).difference(pinp(.0)),ring(pinp(),W_)])
G['map-on']=U([SH.difference(U([ln([(110,262),(172,100)],.09),ln([(140,193),(280,193)],.09),ln([(186,262),(204,193)],.09)])).difference(pinp(.1)),pinp().difference(circ((210-160)/113,(160-93)/113,.15))])
def poly_gear(R,q,n=6):
    P=[]
    for i in range(n):
        for da,r in((-21,q),(-13,R),(13,R),(21,q)):P.append((r*math.sin(rad_(i*60+da)),r*math.cos(rad_(i*60+da))))
    return rd(Polygon(P),.07)
rad_=lambda d:d*pi/180
G['gear']=A.translate(U([ring(poly_gear(1.0,.68),.165),ring(circ(0,0,.335),.165)]),0,0)
G['like-off']=ring(soft(Polygon(X([(60,170),(104,140),(134,62),(146,48),(172,54),(188,76),(180,133),(236,133),(262,152),(262,176),(252,190),(246,214),(238,232),(232,258),(214,266),(134,266),(108,248),(74,248),(60,238)])),2),.165)
G['like-on']=soft(Polygon(X([(60,170),(104,140),(134,62),(146,48),(172,54),(188,76),(180,133),(236,133),(262,152),(262,176),(252,190),(246,214),(238,232),(232,258),(214,266),(134,266),(108,248),(74,248),(60,238)])),2)
c1=rd(Polygon(X([(47,56),(207,56),(207,172),(112,172),(80,214),(66,214),(66,172),(47,172)])),.07);c2=rd(Polygon(X([(113,112),(273,112),(273,236),(254,236),(254,270),(232,270),(196,236),(113,236)])),.07)
G['chat']=U([ring(c1,W_).difference(c2),ring(c2,W_)])
bl=rd(U([Polygon(X([(84,130),(84,170),(56,190),(56,216),(264,216),(264,190),(236,170),(236,130)])),circ(0,(160-123)/113,.673)]),.07)
G['bell']=U([ring(bl,.165),ring(circ(0,(160-216)/113,.42),.165).intersection(box(-1,-2,1,(160-212)/113))])
G['note']=U([ring(rd(Polygon(X([(50,70),(276,70),(276,220),(154,220),(108,268),(88,268),(88,220),(50,220)])),.09),W_),ln([(97,126),(229,126)]),ln([(97,163),(201,163)])])
G['share']=U([ln([(122,135),(74,135),(74,257),(246,257),(246,135),(198,135)]).intersection(rd(box((66-160)/113,(160-266)/113,(254-160)/113,(160-126)/113),.14)),ln([(160,200),(160,64)]),ln([(118,103),(160,61),(202,103)])])
G['progress']=U([rd(Polygon(X([(66,270),(66,62),(108,62),(108,109),(218,109),(218,62),(256,62),(256,270)])),.07).difference(U([box((x-160)/113,(160-222)/113,(x+19-160)/113,(160-h)/113) for x,h in((113,175),(151,156),(189,137))])),circ(.01,(160-81)/113,.34).intersection(box(-1,(160-90)/113,1,2))])
def wv(y0,p):return LineString([((x-160)/113,(160-(y0-p(x)))/113) for x in range(58,267)]).buffer(.082,cap_style='flat')
def bump(x,a,m,b,h1,h2):
    f=lambda t:(1-math.cos(2*pi*t))/2
    return h1*f((x-a)/(m-a)) if a<x<m else -h2*f((x-m)/(b-m)) if m<x<b else 0
G['waves']=U([wv(119,lambda x:bump(x,104,174,232,50,32)),wv(204,lambda x:bump(x,84,154,214,36,46))])
lk=rd(box(-.62,-.86,.62,-.06),.1);G['lock']=U([ring(lk,.165),ring(rd(U([circ(0,.38,.52),box(-.52,-.4,.52,.38)]),.02),.165).difference(box(-1,-2,1,-.06)),ring(U([circ(0,.32,.24),box(-.24,-.4,.24,.32)]),.13).difference(box(-1,-2,1,-.06))])
G['flame']=soft(Polygon([(-.1,1.04),(.12,.7),(.27,.12),(.5,.6),(.66,.62),(.84,.12),(.84,-.5),(.42,-1),(-.36,-1),(-.8,-.6),(-.78,-.08),(-.46,.3),(-.26,.82)]),3)
def kb(w=.15):
    s=rd(Polygon([(-1,.3),(-.8,.3),(-.56,.12),(-.24,.16),(.0,.42),(.22,.36),(.5,.06),(.88,-.06),(1.02,-.26),(.9,-.52),(-.96,-.52)]),.07);s=soft(s,1)
    return U([ring(s,w),st([(-.96,-.2),(-.3,-.22),(.3,-.26),(1.0,-.3)],w).intersection(s),st([(-.02,.14),(.12,.36)],w*.9).intersection(s),st([(.2,.02),(.36,.22)],w*.9).intersection(s)])
G['walk']=kb();G['walk-on']=G['walk']
rs=soft(Polygon([(-1.0,.3),(-.84,.42),(-.66,.4),(-.5,.2),(-.2,.24),(.02,.5),(.2,.5),(.42,.24),(.7,.1),(1.0,.0),(1.12,-.2),(1.0,-.5),(.3,-.52),(-.4,-.4),(-1.0,-.4)]),1)
rs=U([ring(rs,.15),st([(-.98,-.04),(-.4,-.06),(.3,-.2),(1.06,-.22)],.15).intersection(rs)]+[st([(x,y),(x+.13,y+.24)],.13).intersection(rs) for x,y in((-.12,.1),(.1,.08),(.3,-.0))])
G['run']=A.scale(A.rotate(rs,-40,origin=(0,0)),.98,.98,origin=(0,0));G['run-on']=G['run']
db=U([ring(rd(box(-.36,-.12,.36,.12),.02),.0)]) if 0 else U([st([(-.38,.0),(.38,.0)],.26).difference(st([(-.38,0),(.38,0)],.0001))]+[ring(rd(box(k*.52-.15,-.52,k*.52+.15,.52),.06),.13) for k in(-1,1)]+[ring(rd(box(k*.83-.17,-.33,k*.83+.17,.33),.06),.13) for k in(-1,1)])
G['strength']=A.rotate(db,45,origin=(0,0));G['strength-on']=G['strength']
G['down']=ln([(88,132),(160,200),(232,132)],.135);G['plus']=U([ln([(80,160),(240,160)],.15),ln([(160,80),(160,240)],.15)])
G['go']=ln([(132,88),(200,160),(132,232)],.2)
COL['lock']='bdbdb6'
def runner():
    s=soft(rd(Polygon([(-1.06,-.5),(-1.1,.2),(-1.04,.62),(-.72,.64),(-.6,.36),(-.3,.34),(-.06,.7),(.2,.62),(.42,.26),(.74,.1),(1.06,.0),(1.16,-.24),(1.08,-.5)]),.03),2)
    lace=[st([(x,y),(x+.17,y+.26)],.12) for x,y in((-.16,.16),(.06,.06),(.28,-.04))]
    return U([ring(s,.145),st([(-1.1,-.1),(-.5,-.12),(.3,-.24),(1.16,-.24)],.135).intersection(s)]+[l.intersection(s) for l in lace])
_t=rd(Polygon(X([(56,166),(103,140),(134,60),(140,48),(158,46),(180,54),(191,76),(182,131),(238,131),(258,142),(266,162),(254,190),(247,214),(240,234),(234,258),(218,268),(134,268),(108,250),(66,250),(56,240)])),.1);G['like-off']=ring(_t,.165);G['like-on']=_t
G['go']=ln([(136,92),(200,160),(136,228)],.165)
G['run']=A.scale(A.rotate(runner(),-48,origin=(0,0)),.9,.9,origin=(0,0));G['run-on']=G['run']
def _q(P):return [((x-229)*.71+160,(y-213)*.71+160) for x,y in P]
def _cr(P,n=8,closed=True):
    o=[];N=len(P)
    for i in range(N if closed else N-1):
        a,b,c,d=[P[j%N] if closed else P[max(0,min(N-1,j))] for j in(i-1,i,i+1,i+2)]
        for k in range(n):
            t=k/n;o.append(tuple(.5*(2*b[e]+(c[e]-a[e])*t+(2*a[e]-5*b[e]+4*c[e]-d[e])*t*t+(3*b[e]-a[e]-3*c[e]+d[e])*t**3) for e in(0,1)))
    return o if closed else o+[P[-1]]
_o=[(203,134),(197,112),(184,83),(166,92),(143,114),(116,126),(90,137),(94,170),(112,197),(140,222),(160,256),(184,300),(216,330),(262,344),(315,345),(352,334),(369,312),(362,290),(330,266),(304,242),(293,204),(279,152),(264,110),(248,101),(228,106)]
_k=_o[:3]+_cr(_o,6)[18:]
_m=_cr([(131,124),(163,165),(188,212),(212,262),(243,294),(292,305),(362,299)],6,False)
G['run']=U([ln(_q(_k+[_o[0]]),.155),ln(_q(_m),.15),ln(_q([(232,178),(284,178)]),.14),ln(_q([(250,215),(294,215)]),.14)]);G['run-on']=G['run']
def bell(w=.12):
    P=lambda k,x,h,t:ring(rd(box(k*x-t,-h,k*x+t,h),.07),w)
    bar=ring(box(-.42,-.13,.42,.13),.1)
    return U([bar.difference(U([box(k*.55-.17,-1,k*.55+.17,1) for k in(-1,1)]))]+[P(k,.55,.6,.17) for k in(-1,1)]+[P(k,.86,.36,.15) for k in(-1,1)])
G['strength']=A.scale(A.rotate(bell(),45,origin=(0,0)),1.0,1.0,origin=(0,0));G['strength-on']=G['strength']
lk=rd(box(-.72,-.86,.72,-.02),.12);G['lock']=U([ring(lk,.16),ring(U([circ(0,.36,.56),box(-.56,-.4,.56,.36)]),.16).difference(box(-1,-2,1,-.02)),ring(U([circ(0,.3,.25),box(-.25,-.4,.25,.3)]),.13).difference(box(-1,-2,1,-.02))])
_h=A.rotate(rd(box(-.18,-.62,.18,.36),.06),45,origin=(0,0));G['search']=U([ring(circ(-.2,.2,.6),.145),ring(A.translate(_h,.46,-.46),.12).difference(circ(-.2,.2,.6))])
c1=rd(Polygon(X([(47,56),(207,56),(207,172),(112,172),(80,214),(66,214),(66,172),(47,172)])),.0);c2=Polygon(X([(113,112),(273,112),(273,236),(254,236),(254,270),(232,270),(196,236),(113,236)]))
_r=lambda q:q.buffer(-.13,join_style='round',quad_segs=24).buffer(.13,quad_segs=24).union(q.buffer(-.045).buffer(.045,quad_segs=24).intersection(box(-2,-2,2,(160-168)/113) if q is c1 else box(-2,-2,2,(160-232)/113)))
_q1,_q2=_r(c1),_r(c2);G['chat']=U([ring(_q1,W_).difference(_q2),ring(_q2,W_)])
COL['seal']='ff3a00'
import json as _j
for _n,_L in _j.load(open('traced.json')).items():
    _g=None
    for _p in sorted((Polygon(l).buffer(0) for l in _L if len(l)>3),key=lambda q:-q.area):_g=_p if _g is None else _g.symmetric_difference(_p)
    G[_n]=_g.simplify(.004).buffer(.012,quad_segs=12).buffer(-.012,quad_segs=12)
    if _n in('walk','strength'):G[_n+'-on']=G[_n]
G['seal']=ring(Polygon([((.94+.07*math.cos(10*t))*math.sin(t),(.94+.07*math.cos(10*t))*math.cos(t)) for t in [i*pi/360 for i in range(720)]]),.11)
G['list']=U([ln([(66,y),(254,y)],.155) for y in(74,160,246)])
MED={'medal-gold':('f0ae0c','PR'),'medal-silver':('596063','2'),'medal-bronze':('9a5a2c','3')}
def medal(n):
    col,tx=MED[n];sc=reset(300,300,IS,(.7,.73,.8),.35);sc.view_settings.view_transform='Standard'
    K=lambda P:[((x-164)/150,(160-y)/150) for x,y in P]
    top=ring(rd(Polygon(K([(97,83),(229,83),(229,128),(200,152),(126,152),(97,128)])),.06),.09)
    bars=U([LineString(K(p)).buffer(.04,cap_style='flat') for p in(([(108,110),(218,110)]),([(104,92),(140,140)]),([(222,92),(186,140)]))])
    disc=circ(0,(160-183)/150,.345)
    def lay(g,c_,y,d,b):
        m=mat(c_,.4,.45,0)
        for h in getattr(g,'geoms',[g]):
            c=bpy.data.curves.new('s','CURVE');c.dimensions='2D';c.fill_mode='BOTH';h=h.buffer(-b)
            for L in [h.exterior,*h.interiors]:
                k=max(12,int(L.length/.012));P=[L.interpolate(i*L.length/k) for i in range(k)];s=c.splines.new('POLY');s.points.add(k-1)
                for a_,p in zip(s.points,P):a_.co=(p.x,p.y,0,1)
                s.use_cyclic_u=True
            c.extrude=d;c.bevel_depth=b;c.bevel_resolution=8;o=bpy.data.objects.new('s',c);o.rotation_euler=(pi/2,0,0);o.location=(0,y,0);add(o,m)
    lay(circ(0,0,1),col,0,.05,.025);lay(U([top,bars,disc]),'0a0a0a',-.08,.02,.008)
    f=bpy.data.curves.new('t','FONT');f.body=tx;f.align_x='CENTER';f.align_y='CENTER';f.size=.42 if tx=='PR' else .46;f.extrude=.01;f.offset=.012
    import glob as _g;F=[p for p in _g.glob('/usr/share/fonts/**/*Bold*.ttf',recursive=True) if 'Italic' not in p and 'Oblique' not in p]
    F.sort(key=lambda p:('Narrow' not in p,'Condensed' not in p))
    if F:f.font=bpy.data.fonts.load(F[0])
    o=bpy.data.objects.new('t',f);o.rotation_euler=(pi/2,0,0);o.location=(0,-.13,(160-184)/150);add(o,mat(col,.4,.45,0))
    c=camera((0,-10,0),(0,0,0),50);c.type='ORTHO';c.ortho_scale=2.04
    light((-2.6,-5,4.6),(0,0,0),150,5);light((0,-8,0),(0,0,0),150,6);save(sc,n,True)
_mk=lambda:Polygon([(-.73,.9),(.73,.9),(.73,-1.06),(0,-.3),(-.73,-1.06)]).buffer(-.1,quad_segs=24).buffer(.1,quad_segs=24)
G['mark-off']=_mk().difference(_mk().buffer(-.17,join_style='mitre'));G['mark-on']=_mk()
COL['mark-on']='ececf0'
SATIN={'pen','file','folder','watch','get','out','person'}
def duo():
    r=lambda g:A.rotate(g,-45,origin=(0,0));P=rd(Polygon([(-.2,.86),(.2,.86),(.2,-.52),(0,-.92),(-.2,-.52)]),.04)
    W=rd(box(-.56,-.56,.56,.56),.2);B=rd(box(-.32,-.94,.32,.94),.08);T=st([(-.8,-.3),(-.8,-.78),(.8,-.78),(.8,-.3)],.2)
    F=rd(U([box(-.86,-.64,.86,.44),pl([(-.86,.3),(-.86,.7),(-.2,.7),(.0,.44),(0,.3)],.08)]),.1)
    return {'pen':(r(P.difference(box(-1,.4,1,.52)).intersection(box(-1,-2,1,.4))),r(P.intersection(box(-1,.52,1,2)))),
    'file':(pl([(-.64,-.88),(.64,-.88),(.64,.4),(.16,.88),(-.64,.88)],.09).difference(U([st([(-.3,.06),(.3,.06)],.15),st([(-.3,-.36),(.3,-.36)],.15)]).buffer(.03)),U([st([(-.3,.06),(.3,.06)],.13),st([(-.3,-.36),(.3,-.36)],.13)])),
    'folder':(F.intersection(box(-1,.2,1,1)),rd(box(-.86,-.64,.86,.1),.1)),
    'watch':(U([W,B]).difference(U([st([(0,.3),(0,-.04),(.22,-.18)],.24)])),st([(0,.3),(0,-.04),(.22,-.18)],.14)),
    'get':(T,U([st([(0,.84),(0,-.24)],.2),st([(-.38,.12),(0,-.28),(.38,.12)],.2)])),
    'out':(T,U([st([(0,-.3),(0,.76)],.2),st([(-.38,.4),(0,.8),(.38,.4)],.2)])),
    'person':(U([circ(0,.42,.4),rd(box(-.76,-1.2,.76,-.08),.44).intersection(box(-1,-.84,1,1))]),None)}
def glyph(n,part=None):
    if n in SATIN and part is None:
        a,b=duo()[n];return glyph(n,(a,b))
    sc=reset(300,300,IS,(.7,.73,.8),.3);sc.view_settings.view_transform='Standard'
    m=mat(COL.get(n,'ff3a00' if n.endswith('-on') else 'ececf0'),.34,.5,0);b=.03;g=G[n]
    if n in SATIN:m=mat('c6c8d0',.3,1,0);b=.045
    for q,m in ([(x,m) for x in getattr(g,'geoms',[g])] if not part else [(x,k) for z,k in ((part[0],m),(part[1],mat('ff3a00',.34,.5,0))) if z for x in getattr(z,'geoms',[z])]):
        h=q.buffer(-b-.004,quad_segs=24).buffer(.004,quad_segs=24)
        for z in getattr(h,'geoms',[h]):
            if z.is_empty:continue
            c=bpy.data.curves.new('s','CURVE');c.dimensions='2D';c.fill_mode='BOTH'
            for L in [z.exterior,*z.interiors]:
                k=max(12,int(L.length/.012));P=[L.interpolate(i*L.length/k) for i in range(k)];s=c.splines.new('POLY');s.points.add(k-1)
                for a_,p in zip(s.points,P):a_.co=(p.x,p.y,0,1)
                s.use_cyclic_u=True
            c.extrude=.1;c.bevel_depth=b;c.bevel_resolution=12;o=bpy.data.objects.new('s',c);o.rotation_euler=(pi/2,0,0);add(o,m)
    c=camera((0,-10,0),(0,0,0),50);c.type='ORTHO';c.ortho_scale=2.1
    light((-2.6,-3.6,4.6),(0,0,0),360,1.6);light((3,-2,-3),(0,0,0),50,2,(1,.75,.6));light((0,-8,2),(0,0,0),150,3)
    save(sc,n,True)
for n in G:
    if not ONLY or n in ONLY:glyph(n)
for n in MED:
    if not ONLY or n in ONLY:medal(n)
