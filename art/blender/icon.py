# The app icon: contour lines of a hill in satin orange and silver on a dark brushed plate.
# usage: python icon.py -- em <samples> 0      (writes em/icon.png)
import sys,random
_f=__file__;__file__=_f.replace('icon.py','empties.py');src=open(__file__).read().split("def med(n):")[0];exec(src)
def ring_(r,w,ph,m,y):
    c=bpy.data.curves.new('r','CURVE');c.dimensions='3D';c.bevel_depth=w/2;c.bevel_resolution=16;s=c.splines.new('POLY');s.points.add(359)
    for i in range(360):
        a=2*math.pi*i/360;q=r*(1+.085*math.sin(2*a+.6+ph)+.05*math.sin(3*a-1.1+ph*1.7)+.015*math.sin(5*a+ph*2))
        s.points[i].co=(q*math.cos(a)*1.02+.05*(1-r),y,q*math.sin(a)*.98-.04*(1-r),1)
    s.use_cyclic_u=True;add(bpy.data.objects.new('r',c),m)
sc=reset(1024,1024,IS,(.5,.56,.68),.12);sc.view_settings.view_transform='Standard'
plate=mat('08080a',.9,.0,0);hot=mat('ff5208',.34,.45,1);sil=mat('d4d4da',.27,.3,1);dim=mat('8a8a92',.3,.3,1)
layer(box(-1.3,-1.3,1.3,1.3),plate,.12,.1,.01)
for r,w,m,y in((.78,.085,dim,.02),(.565,.095,sil,0),(.35,.105,hot,-.03)):ring_(r,w,r*1.3,m,y)
layer(circ(.045,-.035,.125),hot,-.05,.2,.06,16)
c=camera((0,-10,0),(0,0,0),50);c.type='ORTHO';c.ortho_scale=2.06
light((-3.2,-3.2,4.6),(0,0,0),620,1.3,(1,.97,.93));light((3.6,-2.2,-2.6),(0,0,0),130,1.6,(1,.72,.5));light((2.6,-4,3.4),(0,0,0),70,.8,(.8,.88,1),4);light((-1,-8,2),(0,0,0),120,3)
save(sc,'icon',False)
