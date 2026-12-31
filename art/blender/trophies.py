# Trophy and challenge badges, plus the You tab's small icons. usage: python trophies.py -- <out> <samples> 0 [names]
import sys
__file__=__file__.replace('trophies.py','empties.py');exec(open(__file__).read().split("\nfor n in ('route'")[0])
def word(s,h,m,x=0,y=-.3,z=0,w=9,d=.05,b=.012):
    c=bpy.data.curves.new('t','FONT');c.font=FT;c.body=s;c.size=h;c.align_x='CENTER';c.align_y='CENTER';c.extrude=d;c.bevel_depth=b;c.bevel_resolution=6
    o=bpy.data.objects.new('t',c);add(o,m);bpy.context.view_layer.update();k=min(1,w/max(.01,o.dimensions.x));B=[v[1] for v in o.bound_box];X_=[v[0] for v in o.bound_box]
    o.scale=(k,k,1);o.rotation_euler=(pi/2,0,0);o.location=(x-k*(max(X_)+min(X_))/2,y,z-k*(max(B)+min(B))/2)
HEX=lambda r,q=.12:rd(Polygon([(r*math.sin(k*pi/3),r*math.cos(k*pi/3)) for k in range(6)]),q)
OCT=lambda r:rd(Polygon([((r if k%2 else r*.88)*math.sin(k*pi/8),(r if k%2 else r*.88)*math.cos(k*pi/8)) for k in range(16)]),.05)
def stage(n):
    global FT
    sc=reset(480,480,IS,(.5,.56,.68),.16);sc.view_settings.view_transform='Standard';FT=bpy.data.fonts.load('/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf');return sc
def shoot(sc,n):
    c=camera((0,-10,0),(0,0,0),50);c.type='ORTHO';c.ortho_scale=2.06
    light((-3.2,-3.2,4.6),(0,0,0),620,1.3,(1,.97,.93));light((3.6,-2.2,-2.6),(0,0,0),130,1.6,(1,.72,.5));light((2.6,-4,3.4),(0,0,0),70,.8,(.8,.88,1),4);light((-1,-8,2),(0,0,0),140,3)
    save(sc,n,True)
def brushed(h,r=.36):
    m=mat(h,r,.35,1);t=m.node_tree;b=t.nodes['Principled BSDF'].inputs;b['Anisotropic'].default_value=.7;g=t.nodes.new('ShaderNodeTangent');g.direction_type='RADIAL';g.axis='Z';t.links.new(g.outputs[0],b['Tangent']);return m
# Hexagon: satin orange rim, coloured metal face, silver numerals.
def trophy(n,big,small,face):
    sc=stage(n);sil=mat('f4f4f8',.3,.3,.75);hot=mat('ff4a05',.32,.5,1)
    layer(HEX(.98).difference(HEX(.83)),hot,0,.24,.05,16);layer(HEX(.86),brushed(face),.05,.1,.02);layer(HEX(.76).difference(HEX(.735)),mat('ffffff',.4,0,1),-.01,.03,.006)
    word(big,.92 if len(big)<4 else .66,sil,z=.03 if small else 0,w=1.14)
    if small:word(small,.2,sil,z=-.42,w=.8,b=.006)
    else:layer(rd(box(-.2,-.47,.2,-.42),.02),hot,-.06,.05,.012)
    layer(A.translate(A.scale(flame,.13,.13,origin=(0,0)),0,.56),hot,-.06,.06,.015);shoot(sc,n)
# Eight-point seal for a month's challenge.
def chal(n,big,small,face,edge):
    sc=stage(n);sil=mat('f6f6fa',.3,.3,.75);dk=mat('14181a',.35,.4,.9)
    layer(OCT(.99).difference(OCT(.99).buffer(-.09)),mat('e4e6ea',.26,.4,1),0,.24,.045,16);layer(OCT(.9),brushed(face),.05,.1,.02);layer(OCT(.78).difference(OCT(.78).buffer(-.022)),mat(edge,.35,.3,1),-.01,.03,.006)
    layer(rd(box(-.74,-.27,.74,.3),.14),dk,-.03,.1,.03);word(big,.6,sil,y=-.12,z=.015,w=1.26);word(small,.19,sil,y=-.05,z=-.45,w=.9,b=.005)
    layer(A.translate(A.scale(flame,.13,.13,origin=(0,0)),0,.49),sil,-.05,.06,.015);shoot(sc,n)
# Race number rosette, thin line like the recording.
def ros(n,big):
    sc=stage(n);hot=mat('ff4a05',.34,.5,.4);R=soft(Polygon([((.96 if k%2 else .8)*math.sin(k*pi/12),(.96 if k%2 else .8)*math.cos(k*pi/12)) for k in range(24)]),2)
    layer(R.difference(R.buffer(-.085)),hot,0,.12,.03);word(big,.84 if len(big)<3 else .7,hot,y=0,w=1.14,d=.03);shoot(sc,n)
BLUE,GRN,BLK,PUR,RED='1c3f78','0d5a4c','2b2b30','452a78','7a1f2a'
T={'e-t%d'%n:(str(n),None if n>1 else 'FIRST',[BLK,BLUE,GRN,PUR][i%4]) for i,n in enumerate((1,10,25,50,75,100,150,200,250,300,400,500,750,1000))}
T.update({'e-t5k':('5K','FIRST',RED),'e-t10k':('10K','FIRST',BLUE),'e-t15k':('15K','FIRST',GRN),'e-thalf':('HALF','FIRST',PUR),'e-tfull':('26.2','FIRST',BLK)})
T.update({'e-s%d'%n:(str(n),'TOTAL',c) for n,c in ((100,GRN),(250,BLUE),(500,PUR),(1000,RED))})
C_={'e-c400':('400','MINUTES','16a89c','7ff0e4'),'e-c50':('50','MILES','d8480c','ffc09a'),'e-c80':('80','KM','d8480c','ffc09a'),'e-c10k':('10K','FEET UP','2f62c4','a9c8ff'),'e-c3k':('3000','METERS UP','2f62c4','a9c8ff'),'e-c12':('12','DAYS','6a9c1c','d6f59a')}
wh=lambda x,y,r=.4:ring(circ(x,y,r),.13)
G3={'grid':U([ring(rd(box(-.8,-.8,.8,.8),.1),.14)]+[box(-.8,y-.06,.8,y+.06) for y in(-.25,.25)]+[box(x-.06,-.8,x+.06,.8) for x in(-.25,.25)]),
'stats':U([ring(rd(box(-.86,-.8,.86,.8),.14),.14)]+[box(-.24,y-.065,.54,y+.065) for y in(.36,0,-.36)]+[circ(-.46,y,.09) for y in(.36,0,-.36)]),
'pin':ring(rd(U([circ(0,.26,.6),Polygon([(-.54,.0),(.54,.0),(0,-.9)])]),.06),.15),
'bike':U([wh(-.54,-.3),wh(.54,-.3),st([(-.54,-.3),(-.26,.3),(.32,.3),(0,-.3),(-.54,-.3)],.12),st([(0,-.3),(-.26,.3),(-.32,.46)],.12),st([(-.46,.48),(-.18,.48)],.12),st([(.54,-.3),(.28,.52),(.48,.52)],.12)]),
'swim':U([st([(-.86+i*.0086,y+.11*math.sin(i/200*4*pi)) for i in range(201)],.14) for y in(.5,0,-.5)]),
'timer':U([ring(circ(0,-.08,.74),.14),st([(0,-.08),(0,.3)],.14),st([(-.2,.92),(.2,.92)],.14)])}
G.update(G3)
if __name__=='__main__':
    for n,v in T.items():
        if not ONLY or n in ONLY:trophy(n,*v)
    for n,v in C_.items():
        if not ONLY or n in ONLY:chal(n,*v)
    for n,v in {'e-r5k':'5K','e-r10k':'10K','e-rhalf':'HM','e-rfull':'M'}.items():
        if not ONLY or n in ONLY:ros(n,v)
    for n in G3:
        if not ONLY or n in ONLY:glyph(n)
