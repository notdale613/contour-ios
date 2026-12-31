# Satin-metal medallions for empty screens, and small step icons. usage: python empties.py -- em <samples> 0 [names]
import sys
__file__=__file__.replace('empties.py','glyphs.py');src=open(__file__).read().split("\nfor n in G:\n")[0];exec(src)
def layer(g,m,y,d,b,res=10):
    for h in getattr(g,'geoms',[g]):
        h=h.buffer(-b-.004,quad_segs=24).buffer(.004,quad_segs=24)
        for z in getattr(h,'geoms',[h]):
            if z.is_empty:continue
            c=bpy.data.curves.new('s','CURVE');c.dimensions='2D';c.fill_mode='BOTH'
            for L in [z.exterior,*z.interiors]:
                k=max(16,int(L.length/.0035));P=[L.interpolate(i*L.length/k) for i in range(k)];s=c.splines.new('POLY');s.points.add(k-1)
                for a_,p in zip(s.points,P):a_.co=(p.x,p.y,0,1)
                s.use_cyclic_u=True
            c.extrude=max(.001,d/2-b);c.bevel_depth=b;c.bevel_resolution=res;o=bpy.data.objects.new('s',c);o.rotation_euler=(pi/2,0,0);o.location=(0,y,0);add(o,m)
def spline(P,w,n=40):
    Q=[P[0]]+P+[P[-1]];o=[]
    for i in range(1,len(Q)-2):
        a,b,c,d=[Vector(q) for q in Q[i-1:i+3]]
        for k in range(n):t=k/n;o.append(tuple(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3)))
    return LineString(o+[tuple(P[-1])]).buffer(w/2,quad_segs=24)
def arc(r,a,b,w):return LineString([(r*math.cos(math.radians(a+(b-a)*k/90)),r*math.sin(math.radians(a+(b-a)*k/90))) for k in range(91)]).buffer(w/2,quad_segs=24)
def med(n):
    sc=reset(640,640,IS,(.5,.56,.68),.12);sc.view_settings.view_transform='Standard'
    dark=mat('26262a',.36,.3,1);well=mat('17171a',.42,.2,1);t=well.node_tree;b=t.nodes['Principled BSDF'].inputs;b['Anisotropic'].default_value=.75
    tg=t.nodes.new('ShaderNodeTangent');tg.direction_type='RADIAL';tg.axis='Z';t.links.new(tg.outputs[0],b['Tangent'])
    hot=mat('ff5208',.38,.45,1);sil=mat('d4d4da',.27,.3,1)
    layer(circ(0,0,.97).difference(circ(0,0,.83)),dark,0,.22,.055,16);layer(circ(0,0,.85),well,.05,.1,.02)
    e,h=-.2,.17
    if n=='route':
        layer(spline([(-.44,-.4),(-.2,-.42),(.02,-.2),(-.12,.06),(-.02,.27),(.22,.26),(.4,.4)],.115),hot,e,h,.04)
        layer(circ(-.46,-.4,.15).difference(circ(-.46,-.4,.065)),sil,e-.08,h,.03);layer(circ(.42,.4,.15),sil,e-.08,h,.06)
    if n=='map':
        for i in range(3):
            x=-.33+.33*i;t_=.07*(1 if i%2 else -1);layer(pl([(x-.165,-.4-t_),(x+.165,-.4+t_),(x+.165,.34+t_),(x-.165,.34-t_)],.03),sil if i!=1 else mat('a9a9b0',.3,.3,1),e+(.03 if i%2 else 0),.12,.03)
        p=rd(U([circ(.12,.24,.23),Polygon([(-.08,.15),(.32,.15),(.12,-.2)])]),.03);layer(p.difference(circ(.12,.25,.08)),hot,e-.17,.16,.055)
    if n=='heart':
        g=A.scale(HEART,.68,.68,origin=(0,0));pu=LineString([(-.7,.02),(-.2,.02),(-.1,.2),(.04,-.2),(.14,.02),(.7,.02)]).buffer(.032,quad_segs=8);layer(A.translate(g,0,-.03),hot,e,.24,.085,16)
        layer(rd(LineString([(-.38,-.02),(-.17,-.02),(-.08,.17),(.06,-.24),(.15,-.02),(.38,-.02)]).buffer(.03,quad_segs=12),.01),sil,e-.14,.07,.018)
    if n=='watch':
        layer(circ(0,-.07,.5).difference(circ(0,-.07,.38)),sil,e,h,.05);layer(circ(0,-.07,.4),mat('0d0d0f',.3,.4,.6),e+.05,.08,.01)
        layer(rd(box(-.085,.45,.085,.64),.03),sil,e,.14,.035);layer(A.rotate(rd(box(-.055,.45,.055,.57),.02),-42,origin=(0,-.07)),sil,e,.12,.03)
        for k in range(12):layer(A.rotate(rd(box(-.012,.23,.012,.29),.005),k*30,origin=(0,-.07)),sil,e-.02,.03,.006)
        layer(A.rotate(rd(box(-.034,-.16,.034,.2),.03),-38,origin=(0,-.07)),hot,e-.08,.08,.03);layer(circ(0,-.07,.07),hot,e-.11,.09,.03)
    if n=='pulse':layer(rd(LineString([(-.62,0),(-.3,0),(-.17,.36),(.06,-.4),(.22,.14),(.3,0),(.62,0)]).buffer(.062,quad_segs=24),.02),hot,e,h,.055)
    if n=='moon':layer(rd(circ(-.03,0,.5).difference(circ(.2,.16,.42)),.05),hot,e,.2,.06);layer(rd(star(.15,.07,4,.3,.26),.012),sil,e,.1,.02)
    if n=='gauge':
        layer(arc(.44,215,40,.12),hot,e,h,.055);layer(arc(.44,22,-35,.12),sil,e,h,.055);layer(A.rotate(rd(box(-.045,-.04,.045,.3),.03),-42,origin=(0,0)),sil,e-.03,.09,.025);layer(circ(0,0,.09),sil,e-.05,.12,.04)
    if n=='bars':
        for x,h_,m_ in((-.34,-.1,sil),(0,.16,sil),(.34,.42,hot)):layer(rd(box(x-.115,-.42,x+.115,h_),.1),m_,e,h,.055)
    if n=='shoe':
        def cr(P,m=14):
            o=[];Q=[P[0],*P,P[-1]]
            for a,b,c_,d in zip(Q,Q[1:],Q[2:],Q[3:]):
                for k in range(m):
                    t=k/m;o.append(tuple(.5*(2*b[i]+(c_[i]-a[i])*t+(2*a[i]-5*b[i]+4*c_[i]-d[i])*t*t+(3*b[i]-a[i]-3*c_[i]+d[i])*t**3) for i in(0,1)))
            return o+[P[-1]]
        up=cr([(-.62,-.13),(-.645,.06),(-.6,.33),(-.52,.36),(-.42,.25),(-.27,.23),(-.15,.36),(-.06,.4),(.06,.29),(.24,.14),(.46,.055),(.6,-.02),(.645,-.13)])
        U_=rd(Polygon(up+[(.645,-.135),(-.62,-.135)]).buffer(0),.018)
        S_=rd(Polygon(cr([(-.69,-.16),(-.72,-.27),(-.66,-.37),(-.4,-.375),(-.1,-.35),(.2,-.37),(.5,-.36),(.68,-.28),(.75,-.16)])).buffer(0),.02)
        layer(U_,hot,e,.18,.05,16);layer(S_,sil,e-.02,.22,.05,16)
        for q in ([(-.1,.17),(.03,.3)],[(.03,.08),(.16,.21)],[(.17,.01),(.29,.13)]):layer(st(q,.042),sil,e-.1,.055,.016)
    if n[:2]=='s-':
        a,b=duo()[n[2:]];z=.62 if n!='s-watch' else .66;S_=lambda g:A.translate(A.scale(g,z,z,origin=(0,0)),0,0)
        layer(S_(a),sil,e,.2,.045,16)
        if b:layer(S_(b),hot,e-.05,.2,.04,16)
    if n=='find':layer(circ(-.1,.1,.36).difference(circ(-.1,.1,.25)),sil,e,h,.05);layer(st([(.2,-.2),(.44,-.44)],.15),hot,e,h,.065)
    c=camera((0,-10,0),(0,0,0),50);c.type='ORTHO';c.ortho_scale=2.06
    light((-3.2,-3.2,4.6),(0,0,0),620,1.3,(1,.97,.93));light((3.6,-2.2,-2.6),(0,0,0),130,1.6,(1,.72,.5));light((2.6,-4,3.4),(0,0,0),70,.8,(.8,.88,1),4);light((-1,-8,2),(0,0,0),120,3)
    save(sc,'e-'+n,True)
# small line glyphs, same maker as the tab bar
G2={'folder':U([ring(rd(U([box(-.84,-.62,.84,.42),pl([(-.84,.3),(-.84,.68),(-.2,.68),(.0,.42),(0,.3)],.08)]),.1),.15),box(-.78,.07,.78,.21)]),
'person':U([ring(circ(0,.38,.4),.15),st([(-.7,-.82)]+[(.7*math.cos(math.radians(a)),-.72+.52*math.sin(math.radians(a))) for a in range(180,-1,-6)]+[(.7,-.82)],.15)]),
'file':U([ring(pl([(-.6,-.86),(.6,-.86),(.6,.4),(.14,.86),(-.6,.86)],.09),.15),st([(-.28,.02),(.28,.02)],.13),st([(-.28,-.34),(.28,-.34)],.13)]),
'out':U([st([(0,-.36),(0,.84)],.15),st([(-.34,.5),(0,.86),(.34,.5)],.15),st([(-.8,-.3),(-.8,-.8),(.8,-.8),(.8,-.3)],.15)]),
'get':U([st([(0,.84),(0,-.3)],.15),st([(-.36,.06),(0,-.32),(.36,.06)],.15),st([(-.8,-.3),(-.8,-.8),(.8,-.8),(.8,-.3)],.15)]),
'watch':U([ring(rd(box(-.52,-.56,.52,.56),.2),.15),ring(rd(box(-.32,-.94,.32,.94),.08),.14).difference(rd(box(-.52,-.56,.52,.56),.2)),st([(0,.24),(0,-.04),(.18,-.16)],.13),st([(.62,.16),(.62,-.04)],.1)]),
'close':U([st([(-.56,-.56),(.56,.56)],.17),st([(-.56,.56),(.56,-.56)],.17)]),
'pen':U([ring(A.rotate(rd(Polygon([(-.2,.82),(.2,.82),(.2,-.52),(0,-.92),(-.2,-.52)]),.05),-45,origin=(0,0)),.14),A.rotate(box(-.18,.44,.18,.56),-45,origin=(0,0))]),
'tick':st([(-.66,.0),(-.2,-.46),(.68,.46)],.2),
'pickr':U([st([(-.42,.3),(0,.72),(.42,.3)],.17),st([(-.42,-.3),(0,-.72),(.42,-.3)],.17)])}
COL['pickr']='9a9aa0';G.update(G2)
for n in ('route','map','heart','watch','pulse','moon','gauge','bars','shoe','find','s-person','s-folder','s-out','s-get','s-watch'):
    if not ONLY or 'e-'+n in ONLY:med(n)
for n in G2:
    if not ONLY or n in ONLY:glyph(n)
