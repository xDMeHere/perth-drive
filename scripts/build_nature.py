"""Trees (4 kinds + shrub, close-up and mid-distance versions, each 1 unit tall) and the street lamp.
blender -b --factory-startup -P scripts/build_nature.py  -> godot/nature/nature.glb"""
import bpy,math,os,random
from mathutils import Vector,Quaternion
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/';bpy.ops.wm.read_factory_settings(use_empty=True)
mat={n:bpy.data.materials.new(n) for n in('Leaf','Bark','LampPole','LampGlow')}
class B:
    def __init__(s):s.v=[];s.f=[];s.u=[];s.n=[];s.m=[]
    def tube(s,pts,rad,k,m,vs=1.):
        o=len(s.v);ring=[];L=0
        for i,(p,r) in enumerate(zip(pts,rad)):
            d=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized();a=d.orthogonal().normalized() if i==0 else (a-d*a.dot(d)).normalized();b=d.cross(a)
            if i:L+=(p-pts[i-1]).length
            for j in range(k+1):t=j/k*math.tau;n=a*math.cos(t)+b*math.sin(t);s.v.append(p+n*r);s.n.append(n);ring.append((j/k*(2 if k>5 else 1),L*vs))
        for i in range(len(pts)-1):
            for j in range(k):q=o+i*(k+1)+j;s.f.append((q,q+1,q+k+2,q+k+1));s.m.append(m);s.u+=[ring[x-o] for x in s.f[-1]]
    def card(s,p,size,cell,cen,r,tilt=1.):
        n=Vector((r.gauss(0,1),r.gauss(0,1),r.gauss(0,.8)*tilt+.35)).normalized();a=n.orthogonal().normalized();a=Quaternion(n,r.uniform(0,6.3))@a;b=n.cross(a);o=len(s.v);ox,oy=(cell%2)*.5,(cell//2)*.5
        for x,y in((-1,-1),(1,-1),(1,1),(-1,1)):
            q=p+(a*x+b*y)*size*.5;s.v.append(q);s.n.append(((q-cen)*Vector((1,1,1))+Vector((0,0,.12))).normalized())
        s.f.append((o,o+1,o+2,o+3));s.m.append(0);s.u+=[(ox+.004,1-oy-.496),(ox+.496,1-oy-.496),(ox+.496,1-oy-.004),(ox+.004,1-oy-.004)]
    def done(s,name,mats):
        me=bpy.data.meshes.new(name);me.from_pydata(s.v,[],s.f)
        for m in mats:me.materials.append(mat[m])
        me.polygons.foreach_set('material_index',s.m);me.uv_layers.new(name='UVMap').data.foreach_set('uv',[c for q in s.u for c in q]);me.polygons.foreach_set('use_smooth',[True]*len(s.f));me.update();me.normals_split_custom_set_from_vertices([tuple(n) for n in s.n]);o=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(o);return o
#        trunk share, spread, branches, droop, leaf cell, card size, crown flatness, trunk radius
KIND=[(.42,.30,7,.05,0,.17,.75,.022),(.28,.34,8,.10,1,.17,.85,.026),(.22,.36,9,-.30,2,.20,.80,.030),(.30,.26,7,.15,3,.15,1.0,.024)]
for k,(tr,sp,nb,rise,cell,cs,fl,rad) in enumerate(KIND):
    for lod in('near','mid'):
        r=random.Random(40+k);b=B();bend=Vector((r.uniform(-.05,.05),r.uniform(-.05,.05),0));tp=[Vector((0,0,-.03))]+[bend*math.sin(i/5*2.4)+Vector((0,0,.86*i/5)) for i in range(1,6)];b.tube(tp,[rad*1.35]+[rad*(1-.17*i) for i in range(1,6)],8 if lod=='near' else 4,1,3.);tips=[]
        for i in range(nb):
            a=i*2.4+r.uniform(-.4,.4);h=tr+(.80-tr)*(i/(nb-1));base=tp[0].lerp(tp[5],h/.86) if False else Vector((*(bend*math.sin(h/.86*2.4)).xy,h));L=sp*(1.15-.5*abs(i/(nb-1)-.35))*r.uniform(.85,1.15);d=Vector((math.cos(a),math.sin(a),0));p1=base+d*L*.5+Vector((0,0,L*.33));p2=base+d*L+Vector((0,0,L*(.42+rise)))
            b.tube([base,p1,p2],[rad*.45,rad*.3,rad*.12],5 if lod=='near' else 3,1,3.)
            for q in(p1,p2):
                tips.append((q,.13))
                for _ in range(3):
                    e=q+Vector((r.gauss(0,.085),r.gauss(0,.085),r.gauss(.03,.06)*fl));tips.append((e,.10))
                    if lod=='near':b.tube([q,e],[rad*.14,rad*.06],3,1,3.)
        tips+=[(tp[5]+Vector((r.gauss(0,.05),r.gauss(0,.05),r.uniform(-.06,.06))),.1) for _ in range(6)];cen=Vector((0,0,tr+.22))
        n=620 if lod=='near' else 62
        for i in range(n):
            q,s=tips[i%len(tips)] if lod=='near' else tips[(i*7)%len(tips)];e=q+Vector((r.gauss(0,s*.5),r.gauss(0,s*.5),r.gauss(0,s*.42)*fl))
            if k==2:e.z-=abs(r.gauss(0,.09))
            e.z=min(max(e.z,tr*.72),.97);b.card(e,cs*r.uniform(.7,1.15)*(1 if lod=='near' else 1.95),cell,cen,r)
        b.done('tree%d_%s'%(k,lod),('Leaf','Bark'))
for lod,n in(('near',130),('mid',18)):
    r=random.Random(9);b=B()
    for i in range(n):
        t=r.uniform(0,6.3);h=r.uniform(.1,.85);q=math.sqrt(r.random())*.42*math.sqrt(1-h*h*.8);b.card(Vector((math.cos(t)*q,math.sin(t)*q,h)),.34*(1 if lod=='near' else 2.),3 if i%3 else 1,Vector((0,0,.2)),r)
    b.done('tree4_%s'%lod,('Leaf','Bark'))
# street lamp 1 unit tall, arm along +X (towards the road)
b=B();V=Vector;b.tube([V((0,0,-.03)),V((0,0,.05)),V((0,0,.05001)),V((0,0,.90)),V((.02,0,.96)),V((.07,0,.99)),V((.2,0,1.))],[.016,.016,.010,.007,.006,.005,.005],8,0)
b.tube([V((.19,0,.999)),V((.2,0,.999)),V((.28,0,1.001)),V((.285,0,1.001))],[.001,.013,.011,.001],8,0);o=len(b.v);b.v+=[V((.205,-.009,.986)),V((.275,-.009,.988)),V((.275,.009,.988)),V((.205,.009,.986))];b.n+=[V((0,0,-1))]*4;b.f.append((o+3,o+2,o+1,o));b.m.append(1);b.u+=[(0,0)]*4
b.done('lamp',('LampPole','LampGlow'))
bpy.ops.export_scene.gltf(filepath=R+'godot/nature/nature.glb',export_format='GLB',export_yup=True,export_normals=True,export_texcoords=True,export_animations=False)
print('NATURE',{o.name:len(o.data.polygons) for o in bpy.data.objects})
