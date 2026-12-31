# the Flyover tile's contour lines as fine raised metal wire, made in Blender
import bpy,re,sys
sys.path.insert(0,'.')
s=open('../app/topo.txt').read();d=re.search(r'const TOPO = .*?<path d="([^"]+)"',s).group(1)
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
c=bpy.data.curves.new('t','CURVE');c.dimensions='3D';c.bevel_depth=.0026;c.bevel_resolution=2
for M in re.findall(r'M([^M]+)',d):
    a,b=(M.split('l')+[''])[:2];x,y=map(int,a.split());P=[(x,y)];n=list(map(int,re.findall(r'-?\d+',b)))
    for i in range(0,len(n)-1,2):x+=n[i];y+=n[i+1];P.append((x,y))
    q=c.splines.new('POLY');q.points.add(len(P)-1)
    for p,(u,v) in zip(q.points,P):p.co=(u/318-1,(344-v)/318,0,1)
o=bpy.data.objects.new('t',c);sc.collection.objects.link(o)
m=bpy.data.materials.new('m');m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(.9,.9,.93,1);b.inputs['Metallic'].default_value=.6;b.inputs['Roughness'].default_value=.4;c.materials.append(m)
w=bpy.data.worlds.new('w');w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(1,1,1,1);w.node_tree.nodes['Background'].inputs[1].default_value=.9;sc.world=w
L=bpy.data.lights.new('l','SUN');L.energy=2;l=bpy.data.objects.new('l',L);l.rotation_euler=(.6,-.6,0);sc.collection.objects.link(l)
k=bpy.data.cameras.new('c');k.type='ORTHO';k.ortho_scale=344/159;K=bpy.data.objects.new('c',k);K.location=(0,0,5);sc.collection.objects.link(K);sc.camera=K
sc.render.engine='CYCLES';sc.cycles.samples=48;sc.render.film_transparent=True;sc.render.resolution_x=636;sc.render.resolution_y=688;sc.view_settings.view_transform='Standard';sc.render.filepath='em/topo.png';sc.render.image_settings.color_mode='RGBA';bpy.ops.render.render(write_still=True)
