# usage: python hq.py -- <out> <icon samples> <scene samples> [names]   names: home-on, scene-home ...
import bpy,bmesh,math,sys,time
from mathutils import Vector,Matrix
a=sys.argv[sys.argv.index('--')+1:];OUT,IS,SS=a[0],int(a[1]),int(a[2]);ONLY=a[3:]
pi=math.pi
def lin(h):return [x/12.92 if x<=.04045 else((x+.055)/1.055)**2.4 for x in(int(h[i:i+2],16)/255 for i in(0,2,4))]+[1]
def mat(h,rough=.35,coat=0,metal=0,sss=0,bump=None,emit=0,sheen=0):
    m=bpy.data.materials.new('m');m.use_nodes=True;t=m.node_tree;b=t.nodes['Principled BSDF'];I=b.inputs
    I['Base Color'].default_value=lin(h);I['Roughness'].default_value=rough;I['Metallic'].default_value=metal;I['Coat Weight'].default_value=coat;I['Coat Roughness'].default_value=.06
    I['Subsurface Weight'].default_value=sss;I['Subsurface Radius'].default_value=(.3,.12,.05);I['Subsurface Scale'].default_value=.25;I['Sheen Weight'].default_value=sheen
    if emit:I['Emission Color'].default_value=lin(h);I['Emission Strength'].default_value=emit
    if bump:
        kind,scale,s=bump;co=t.nodes.new('ShaderNodeTexCoord');bp=t.nodes.new('ShaderNodeBump');bp.inputs['Strength'].default_value=s;bp.inputs['Distance'].default_value=.02
        if kind=='mesh':
            v=t.nodes.new('ShaderNodeTexVoronoi');v.inputs['Scale'].default_value=scale;out=v.outputs['Distance']
        else:
            v=t.nodes.new('ShaderNodeTexNoise');v.inputs['Scale'].default_value=scale;v.inputs['Detail'].default_value=6
            if kind=='grain':
                mp=t.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(1,1,.08);t.links.new(co.outputs['Object'],mp.inputs[0]);t.links.new(mp.outputs[0],v.inputs['Vector'])
            out=v.outputs[0]
        if kind!='grain':t.links.new(co.outputs['Object'],v.inputs['Vector'])
        t.links.new(out,bp.inputs['Height']);t.links.new(bp.outputs[0],I['Normal'])
    return m
def add(o,m):
    bpy.context.collection.objects.link(o)
    if m:o.data.materials.append(m)
    return o
def fillet(P,r,n=20):
    o=[]
    for i,p in enumerate(P):
        R=p[2] if len(p)>2 else r;p=Vector(p[:2]);A=Vector(P[i-1][:2]);B=Vector(P[(i+1)%len(P)][:2]);u=A-p;v=B-p;t=min(R,u.length*.48,v.length*.48);s=p+u.normalized()*t;e=p+v.normalized()*t
        o+=[s*(1-k/n)**2+p*2*(k/n)*(1-k/n)+e*(k/n)**2 for k in range(n+1)]
    return o
def solid(P,d,m,at=(0,0,0),bev=.06,rz=0):
    c=bpy.data.curves.new('s','CURVE');c.dimensions='2D';c.fill_mode='BOTH';s=c.splines.new('POLY');s.points.add(len(P)-1)
    for q,p in zip(s.points,P):q.co=(p[0],p[1],0,1)
    s.use_cyclic_u=True;c.extrude=d/2-bev;c.bevel_depth=bev;c.bevel_resolution=12;c.offset=-bev;o=bpy.data.objects.new('s',c);o.matrix_world=Matrix.Translation(at)@Matrix.Rotation(rz,4,'Z')@Matrix.Rotation(pi/2,4,'X');return add(o,m)
def rect(x0,z0,x1,z1):return [(x0,z0),(x1,z0),(x1,z1),(x0,z1)]
def surf(f,nu,nv,m,wrap=True):
    V=[f(i/nu,j/nv) for j in range(nv+1) for i in range(nu)];F=[(j*nu+i,j*nu+(i+1)%nu,(j+1)*nu+(i+1)%nu,(j+1)*nu+i) for j in range(nv) for i in range(nu if wrap else nu-1)]
    me=bpy.data.meshes.new('f');me.from_pydata(V,[],F);bm=bmesh.new();bm.from_mesh(me);bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-4);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free();me.shade_smooth();return add(bpy.data.objects.new('f',me),m)
def text(s,size,m,at,d=.02,rz=0):
    c=bpy.data.curves.new('t','FONT');c.body=s;c.size=size;c.align_x='CENTER';c.align_y='CENTER';c.extrude=d;c.bevel_depth=.006;c.offset=.018;o=bpy.data.objects.new('t',c);o.matrix_world=Matrix.Translation(at)@Matrix.Rotation(rz,4,'Z')@Matrix.Rotation(pi/2,4,'X');return add(o,m)
def pal(on):
    if on:return dict(a=mat('fc4a00',.24,1,sss=.08),w=mat('f3efe9',.4,.5),d=mat('2a2a2e',.3,.6),k=mat('ffb066',.4,emit=5),f=mat('fc4a00',.75,0,sheen=.6,bump=('mesh',42,.22)),met=mat('d8d8de',.18,0,1),wood=mat('e3b47c',.55,bump=('grain',22,.5)),pap=mat('f4efe6',.7,bump=('noise',30,.12)),gr=mat('8fbf7a',.6),bl=mat('6fb2e6',.5))
    g='b4b4be';return dict(a=mat(g,.26,1),w=mat('83838e',.4,.5),d=mat('3a3a40',.3,.6),k=mat('55555e',.3,.5),f=mat(g,.75,0,sheen=.4,bump=('mesh',42,.22)),met=mat('d8d8de',.18,0,1),wood=mat('8b8b95',.55,bump=('grain',22,.5)),pap=mat('c4c4cc',.7,bump=('noise',30,.12)),gr=mat('9a9aa4',.6),bl=mat('7c7c88',.5))
def home(p):
    solid(fillet(rect(-.72,-.9,.72,.3),.08),1.1,p['w'],bev=.05);th=math.atan2(.98,1.12)
    for s in(-1,1):
        for k in range(4):
            L=.4;c=Vector((s*(1.0-.29*k),0,.17+.25*k));o=solid(fillet(rect(-L/2,-.055,L/2,.055),.05),1.42,p['a'],bev=.045);o.matrix_world=Matrix.Translation(c)@Matrix.Rotation(s*(th-.12),4,'Y')@Matrix.Rotation(pi/2,4,'X')
    solid([(-.95,.12),(.95,.12),(0,.98)],1.12,p['w'],bev=.03);solid(fillet(rect(-.09,-.09,.09,.09),.05),1.44,p['a'],(0,0,1.09),bev=.05)
    solid(fillet(rect(.38,.45,.64,1.12),.05),.28,p['w'],(0,.1,0),bev=.03);solid(fillet(rect(.34,1.08,.68,1.2),.04),.36,p['d'],(0,.1,0),bev=.03)
    solid(fillet(rect(-.5,-.9,-.08,-.02),.05),.12,p['d'],(0,-.56,0),bev=.03);solid(fillet(rect(-.45,-.87,-.13,-.07),.04),.12,p['a'],(0,-.6,0),bev=.03);solid(fillet(rect(-.21,-.5,-.17,-.4),.02),.08,p['met'],(0,-.67,0),bev=.015)
    solid(fillet(rect(.12,-.5,.56,-.04),.05),.12,p['d'],(0,-.56,0),bev=.03)
    for x in(.17,.36):
        for z in(-.45,-.25):solid(fillet(rect(x,z,x+.15,z+.15),.02),.08,p['k'],(0,-.6,0),bev=.02)
    solid(fillet(rect(-.6,-.98,.02,-.88),.04),.34,p['d'],(0,-.72,0),bev=.03)
def fmap(p):
    n=4;w=.56;t=.36
    for i in range(n):
        s=1 if i%2 else -1;x=(i-1.5)*w*math.cos(t);z=0;rz=s*t
        solid(fillet(rect(-w/2,-.82,w/2,.82),.03),.05,p['pap'],(x,0,0),bev=.022,rz=rz)
        q=Matrix.Translation((x,0,0))@Matrix.Rotation(rz,4,'Z')
        def patch(P,m,d=.04,b=.015):
            o=solid(fillet(P,.03),d,m,bev=b);o.matrix_world=q@Matrix.Translation((0,-.04,0))@Matrix.Rotation(pi/2,4,'X')
        h=w/2-.03;Z=[-.5,-.12,-.2,.22,.5];patch([(-h-.03,Z[i]-.075),(h+.03,Z[i+1]-.075),(h+.03,Z[i+1]+.075),(-h-.03,Z[i]+.075)],p['a'],.09,.03)
        patch(rect(-h,.42-.1*i,h-.22,.72),p['gr'] if i%2==0 else p['bl'],.02,.008);patch(rect(-h+.2,-.74,h,-.72+.12*i+.06),p['gr'] if i%2 else p['pap'],.02,.008)
    solid(fillet(rect(.76,.42,.8,1.15),.02),.05,p['met'],(0,-.18,0),bev=.018);solid(fillet([(.8,1.14),(1.22,.99),(.8,.82)],.05),.07,p['a'],(0,-.18,0),bev=.03)
def plus(p):
    def P(a,b):return fillet([(-a,-b),(a,-b),(a,-a),(b,-a),(b,a),(a,a),(a,b),(-a,b),(-a,a),(-b,a),(-b,-a),(-a,-a)],.12)
    solid(P(.36,1.0),.66,p['a'],bev=.15)
def heart(p):
    def f(u,v):
        th=u*2*pi;ph=v*pi;d=Vector((math.sin(ph)*math.cos(th),math.sin(ph)*math.sin(th),math.cos(ph)));lo,hi=0,2
        for _ in range(34):
            r=(lo+hi)/2;x,y,z=d*r;q=(x*x+2.25*y*y+z*z-1)**3-x*x*z**3-.1125*y*y*z**3
            if q<0:lo=r
            else:hi=r
        return d*lo*.86
    o=surf(f,256,160,p['a']);md=o.modifiers.new('s','SMOOTH');md.factor=.5;md.iterations=6
def star(p):
    def R(t):
        t=(t%(2*pi/5))-pi/5;t=abs(t);A=1.08;B=.52;k=pi/5;P=(A,0);x1,y1=B*math.cos(k),B*math.sin(k);s=k-t;ct,st=math.cos(s),math.sin(s);den=(x1-A)*st-y1*ct;r=(-A*y1)/den if abs(den)>1e-9 else A
        return r
    N=720;raw=[R(i/N*2*pi) for i in range(N)];g=9;sm=[sum(raw[(i+k)%N]*math.exp(-(k/5)**2) for k in range(-g,g+1))/sum(math.exp(-(k/5)**2) for k in range(-g,g+1)) for i in range(N)]
    def f(u,v):
        i=round(u*N)%N;t=u*2*pi+pi/2-pi/5*1;c=1-2*v;q=abs(c);rr=math.sqrt(max(0,1-q**1.7));return (sm[i]*rr*math.cos(t),-.42*c,sm[i]*rr*math.sin(t))
    surf(f,N,120,p['a'])
def shirt(p):
    R=[(.6,-1.0,.08),(.58,.0,.3),(.8,.42,.12),(.52,.98,.05),(.3,1.02,.05),(.2,.6,.22)];O=R+[(-x,z,r) for x,z,r in R[::-1]]
    c=solid(fillet(O,.1),.3,p['f'],bev=.13);dg=bpy.context.evaluated_depsgraph_get();me=bpy.data.meshes.new_from_object(c.evaluated_get(dg));M=c.matrix_world.copy();bpy.data.objects.remove(c)
    me.transform(M);o=add(bpy.data.objects.new('sh',me),None);r=o.modifiers.new('r','REMESH');r.mode='VOXEL';r.voxel_size=.011;r.use_smooth_shade=True
    sm=o.modifiers.new('s','SMOOTH');sm.factor=.6;sm.iterations=22;tx=bpy.data.textures.new('w','CLOUDS');tx.noise_scale=.75;d=o.modifiers.new('d','DISPLACE');d.texture=tx;d.strength=.1;d.mid_level=.5;d.texture_coords='GLOBAL'
    if not o.data.materials:o.data.materials.append(p['f'])
    solid(fillet(rect(-.4,-.5,.4,.2),.05),.035,p['pap'],(0,-.25,0),bev=.015);text('26',.52,p['d'],(0,-.275,-.17));solid(rect(-.33,.1,.33,.15),.02,p['a'],(0,-.272,0),bev=.006)
    for x in(-.34,.34):
        for z in(-.44,.14):solid(fillet(rect(x-.025,z-.025,x+.025,z+.025),.02),.05,p['met'],(0,-.275,0),bev=.015)
def pencil(p):
    def seg(P,m,flat=True):
        n=6;V=[(r*math.cos(k*pi/3),r*math.sin(k*pi/3),z) for z,r in P for k in range(n)];F=[(j*n+k,j*n+(k+1)%n,(j+1)*n+(k+1)%n,(j+1)*n+k) for j in range(len(P)-1) for k in range(n)]+[tuple(range(n))[::-1],tuple(range((len(P)-1)*n,len(P)*n))]
        me=bpy.data.meshes.new('p');me.from_pydata(V,[],F);o=add(bpy.data.objects.new('p',me),m);b=o.modifiers.new('b','BEVEL');b.width=.03;b.segments=6;b.limit_method='ANGLE';me.shade_smooth();o.modifiers.new('n','WEIGHTED_NORMAL');o.rotation_euler=(.0,.75,0);return o
    seg([(-.55,.27),(.6,.27)],p['a']);seg([(-1.02,.07),(-.55,.262)],p['wood']);seg([(-1.2,.012),(-1.0,.08)],p['d']);seg([(.6,.285),(.68,.285),(.7,.26),(.74,.26),(.76,.285),(.84,.285)],p['met']);seg([(.84,.255),(1.12,.255)],p['w'])
def chev(p):solid(fillet([(.52,1.0),(.08,1.0),(-.76,0),(.08,-1.0),(.52,-1.0),(-.24,0)],.16),.46,p['a'],bev=.075)
SH=dict(home=home,map=fmap,add=plus,heart=heart,you=shirt,star=star,edit=pencil,back=chev)
def light(loc,to,e,size,col=(1,1,1),sy=None):
    l=bpy.data.lights.new('l','AREA');l.energy=e;l.shape='RECTANGLE';l.size=size;l.size_y=sy or size;l.color=col;o=bpy.data.objects.new('l',l);o.location=loc;o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler();return add(o,None)
def camera(loc,to,lens,sx=0):
    c=bpy.data.cameras.new('c');c.lens=lens;c.shift_x=sx;o=bpy.data.objects.new('c',c);o.location=loc;o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler();add(o,None);bpy.context.scene.camera=o;return c
def reset(w,h,s,col,st):
    bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;sc.render.engine='CYCLES';c=sc.cycles;c.samples=s;c.use_denoising=True;c.max_bounces=8;c.use_adaptive_sampling=True;c.adaptive_threshold=.008;c.sample_clamp_indirect=6
    sc.render.resolution_x,sc.render.resolution_y=w,h;sc.view_settings.view_transform='Khronos PBR Neutral';W=bpy.data.worlds.new('w');sc.world=W;W.use_nodes=True;b=W.node_tree.nodes.get('Background') or W.node_tree.nodes.new('ShaderNodeBackground');b.inputs[0].default_value=(*col,1);b.inputs[1].default_value=st;return sc
def group(fn,p,at,rz,sc=1):
    B=set(bpy.data.objects);fn(p);T=Matrix.Translation(at)@Matrix.Rotation(rz,4,'Z')@Matrix.Scale(sc,4)
    bpy.context.view_layer.update()
    for o in set(bpy.data.objects)-B:o.matrix_world=T@o.matrix_world
def save(sc,n,rgba):
    sc.render.film_transparent=rgba;f=sc.render.image_settings;f.file_format='PNG';f.color_mode='RGBA' if rgba else 'RGB';sc.render.filepath=f'{OUT}/{n}.png';t=time.time();bpy.ops.render.render(write_still=True);print('DONE',n,round(time.time()-t,1),flush=True)
def icon(n,on):
    sc=reset(512,512,IS,(.55,.6,.7),.35);group(SH[n],pal(on),(0,0,0),math.radians({'back':-16,'you':-20,'map':-10,'edit':0}.get(n,-26)))
    camera((0,-10,2.9),(0,0,.05),125)
    light((-3.2,-4,5.2),(0,0,0),520,1.4,(1,.96,.9));light((4.5,-2.5,.6),(0,0,0),70,1,(.75,.85,1),4);light((2.5,4,3.5),(0,0,.3),520,1.2,(1,.75,.55));light((-4,3,1),(0,0,0),160,.8,(.8,.9,1),4);light((0,-6,-3),(0,0,0),25,4)
    save(sc,f"{n}-{'on' if on else 'off'}",True)
def scene(n):
    sc=reset(1290,600,SS,(.35,.42,.6),.035)
    fl=mat('34343c',.5,.12,bump=('noise',14,.04));bpy.ops.mesh.primitive_plane_add(size=60,location=(0,0,-1.0));bpy.context.object.data.materials.append(fl)
    on,off=pal(True),pal(False);X=1.62
    if n=='home':group(home,on,(X,0,0),-.5);group(plus,off,(X-9,9,0),0,.01)
    if n=='map':group(fmap,on,(X,0,-.15),-.28,1.04)
    if n=='add':group(plus,on,(X,0,.02),-.55);group(plus,off,(X+1.75,1.5,-.42),.45,.58);group(plus,off,(X-1.75,1.2,-.62),-.2,.38)
    if n=='heart':group(heart,on,(X,0,-.14),-.42,1.02);group(heart,off,(X+1.7,1.3,-.5),.4,.55);group(heart,off,(X-1.55,1.1,-.67),-.7,.36)
    if n=='you':group(shirt,on,(X,0,0),-.38);group(star,on,(X+1.45,.55,-.52),.35,.56);group(star,off,(X-1.45,.9,-.68),-.5,.36)
    camera((0,-12.5,3.4),(0,0,.0),68)
    def nospec(o):o.data.specular_factor=.0;return o
    nospec(light((X+4.6,-1.9,4.6),(X,0,-.1),900,.32,(1,.93,.84)))
    light((X-2.6,-5.5,3.6),(X,0,0),70,2.2,(.86,.92,1))
    light((X+1.5,-6,5),(X,0,.2),60,1.2)
    nospec(light((X-1.2,4.6,3.4),(X,0,.3),620,.5,(1,.5,.2),2))
    save(sc,'scene-'+n,False)
J=[(n+'-'+v,icon,(n,v=='on')) for n in('home','map','add','heart','you') for v in('on','off')]+[('star-on',icon,('star',True)),('edit-off',icon,('edit',False)),('back-off',icon,('back',False))]+[('scene-'+n,scene,(n,)) for n in('home','map','add','heart','you')]
for n,f,x in J:
    if not ONLY or n in ONLY:f(*x)
