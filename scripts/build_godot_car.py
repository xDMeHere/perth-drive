# Delivery van and wheel for the Godot project (the cars come from build_cars.py). blender -b --factory-startup -P scripts/build_godot_car.py
import bpy, bmesh, math, os
OUT=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'godot','car')
bpy.ops.wm.read_factory_settings(use_empty=True)
def mat(n,c,r,m=0,e=None):
    x=bpy.data.materials.new(n); x.use_nodes=True; b=x.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value=(*c,1); b.inputs['Roughness'].default_value=r; b.inputs['Metallic'].default_value=m
    return x
M=dict(paint=mat('Paint',(.42,.035,.025),.28,.35),glass=mat('Glass',(.012,.016,.02),.08),trim=mat('Trim',(.02,.02,.022),.7),
 head=mat('HeadLight',(.85,.88,.9),.1),tail=mat('TailLight',(.35,.01,.01),.2),tyre=mat('Tyre',(.015,.015,.016),.9),rim=mat('Rim',(.55,.56,.58),.3,.9),plate=mat('Plate',(.8,.8,.78),.5))
def loft(name,secs,m,bev=.0):
    """secs: list of (front-back pos, [(x,z)...]) half outlines mirrored into closed rings"""
    bm=bmesh.new(); rings=[]
    for y,pts in secs:
        ring=[bm.verts.new((x,y if not callable(y) else y(z),z)) for x,z in pts]+[bm.verts.new((-x,y if not callable(y) else y(z),z)) for x,z in reversed(pts)]
        rings.append(ring)
    for a,b in zip(rings,rings[1:]):
        for i in range(len(a)): bm.faces.new((a[i],a[(i+1)%len(a)],b[(i+1)%len(a)],b[i]))
    bm.faces.new(rings[0]); bm.faces.new(rings[-1]); bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    return finish(name,bm,m,bev)
def finish(name,bm,m,bev=0):
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o); me.materials.append(M[m])
    if bev: 
        b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=3; b.limit_method='ANGLE'; b.angle_limit=math.radians(28)
    return o
def box(name,c,s,m,bev=0):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); 
    for v in bm.verts: v.co=[v.co[i]*s[i]+c[i] for i in range(3)]
    return finish(name,bm,m,bev)
def cyl(name,x,y,z,r,w,m,seg=28,bev=0):
    bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,segments=seg,radius1=r,radius2=r,depth=w)
    for v in bm.verts: v.co=(v.co.z+x,v.co.x+y,v.co.y+z)
    return finish(name,bm,m,bev)
# nose is -Y here, which becomes +Z in Godot
def sec(y,w,lo,hi,top=None): return (y,[(w*.90,lo),(w,lo+.12),(w,(lo+hi)/2+.05),(w*.95,hi-.03),((top or w*.8),hi)])
body=loft('BodyShell',[sec(-2.13,.70,.36,.66),sec(-2.02,.82,.27,.74),sec(-1.60,.89,.22,.84),sec(-.95,.90,.22,.95),sec(.2,.90,.22,.98),sec(1.3,.90,.22,1.0),sec(1.95,.87,.25,1.0),sec(2.1,.78,.34,.92)],'paint',.045)
for y in (-1.33,1.33):
    for s in (-1,1):
        c=cyl('cut',s*.85,y,.34,.405,.5,'trim',32); md=body.modifiers.new('w','BOOLEAN'); md.object=c; md.operation='DIFFERENCE'; md.solver='EXACT'; c.hide_render=True; c['cut']=1
cab=lambda y,w,z:(y,[(w,.93),(w,z*.5+.465),(w*.97,z)])
# glass house, then painted roof and pillars
G=[(-1.0,.74,.955),(-.18,.665,1.40),(.25,.655,1.445),(1.15,.65,1.42),(1.98,.70,1.0)]
loft('Glasshouse',[(y,[(.79 if z>1.1 else w,.93),(w,z)]) for y,w,z in G],'glass',.02)
loft('Roof',[(y,[(w+.012,z-.045),(w+.005,z+.012),(w*.6,z+.03)]) for y,w,z in [(-.22,.665,1.39),(.25,.66,1.445),(1.2,.655,1.42),(1.42,.65,1.33)]],'paint',.015)
def strut(a,b,w):
    bm=bmesh.new(); vs=[]
    for p in (a,b):
        for dx,dy in ((-.02,-w),(.022,-w),(.022,w),(-.02,w)): vs.append(bm.verts.new((p[0]+math.copysign(1,p[0])*dx,p[1]+dy,p[2])))
    for f in ((0,1,2,3),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)): bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces); finish('Pillar',bm,'paint')
for s in (-1,1):
    strut((s*.79,-.93,.94),(s*.668,-.2,1.40),.04); strut((s*.80,.32,.94),(s*.657,.3,1.44),.045); strut((s*.79,1.62,.96),(s*.652,1.22,1.41),.13)
    box('Head',(s*.60,-2.03,.645),(.34,.16,.13),'head',.03); box('Tail',(s*.68,2.05,.80),(.24,.12,.2),'tail',.03)
    box('Mirror',(s*.95,-.72,1.0),(.17,.1,.12),'paint',.03); box('Sill',(s*.875,0,.25),(.08,1.75,.09),'trim',.01)
    for y in (-.28,.95): box('Handle',(s*.905,y+.28,.83),(.025,.17,.03),'trim')
box('Grille',(0,-2.125,.50),(.95,.05,.13),'trim',.01); box('Intake',(0,-2.09,.35),(1.1,.08,.09),'trim',.01); box('RearBumper',(0,2.06,.38),(1.25,.1,.16),'trim',.02)
box('PlateF',(0,-2.155,.50),(.37,.015,.11),'plate'); box('PlateR',(0,2.11,.62),(.37,.03,.11),'plate'); box('Floor',(0,0,.3),(1.3,3.7,.12),'trim')
def export(name,objs):
    for o in objs:
        bpy.context.view_layer.objects.active=o; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
        for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.ops.object.shade_auto_smooth(angle=math.radians(35)) if False else bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32))
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]; bpy.ops.object.join(); o=bpy.context.object; o.name=name
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT,name+'.glb'),use_selection=True,export_yup=True); print(name,len(o.data.polygons))
cuts=[o for o in bpy.data.objects if o.get('cut')]; [bpy.data.objects.remove(o) for o in list(bpy.data.objects) if o is not body and o not in cuts] and None;(lambda *a:None)('car_body',[body]+[o for o in bpy.data.objects if o is not body and o not in cuts])
for c in cuts: bpy.data.objects.remove(c)
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
# ---- delivery van, same wheel positions as the hatchback
V=lambda y,w,lo,hi:(y,[(w*.92,lo),(w,lo+.12),(w,lo+.55),(w*.985,hi-.14),(w*.86,hi)])
vb=loft('VanShell',[V(-2.15,.78,.36,.92),V(-2.02,.88,.27,1.02),V(-1.62,.92,.22,1.13),V(-.95,.92,.22,1.95),V(-.7,.92,.22,2.02),V(1.9,.92,.22,2.02),V(2.15,.89,.3,1.96)],'paint',.045)
for y in (-1.33,1.33):
    for s in (-1,1):
        c=cyl('cut',s*.87,y,.34,.405,.5,'trim',32); md=vb.modifiers.new('w','BOOLEAN'); md.object=c; md.operation='DIFFERENCE'; md.solver='EXACT'; c['cut']=1
def quad(name,pts,m):
    bm=bmesh.new(); bm.faces.new([bm.verts.new(p) for p in pts]); return finish(name,bm,m)
quad('Windscreen',[(-.74,-1.56,1.22),(.74,-1.56,1.22),(.70,-1.06,1.84),(-.70,-1.06,1.84)],'glass')
for s in (-1,1):
    box('SideGlass',(s*.915,-.55,1.48),(.02,.72,.42),'glass'); box('Head',(s*.55,-2.13,.74),(.32,.16,.16),'head',.03); box('Tail',(s*.76,2.15,1.1),(.12,.1,.42),'tail',.02); box('Mirror',(s*1.0,-1.0,1.22),(.17,.1,.24),'trim',.03)
    box('Rail',(s*.925,.75,.95),(.02,2.3,.04),'trim')
box('RearGlass',(0,2.13,1.55),(1.2,.03,.4),'glass'); box('Grille',(0,-2.15,.56),(1.0,.06,.16),'trim',.01); box('RearBumper',(0,2.14,.4),(1.5,.1,.16),'trim',.02); box('PlateR',(0,2.2,.62),(.37,.02,.11),'plate'); box('Floor',(0,0,.3),(1.3,3.7,.12),'trim')
cuts=[o for o in bpy.data.objects if o.get('cut')]; export('van_body',[vb]+[o for o in bpy.data.objects if o is not vb and o not in cuts])
for c in cuts: bpy.data.objects.remove(c)
old=set(bpy.data.objects)
cyl('Tyre',0,0,0,.34,.215,'tyre',36,.03); cyl('RimDisc',.07,0,0,.215,.09,'trim',36)
for i in range(5):
    a=i*2*math.pi/5; o=box('Spoke',(.118,0,.11),(.02,.06,.2),'rim',.008); o.rotation_euler[0]=a
cyl('Hub',.12,0,0,.045,.03,'rim',16)
bm=bmesh.new()
n=36
R=[[bm.verts.new((x,r*math.cos(2*math.pi*i/n),r*math.sin(2*math.pi*i/n))) for i in range(n)] for x,r in ((.10,.235),(.125,.235),(.125,.2),(.10,.2))]
for k in range(4):
    for i in range(n): bm.faces.new((R[k][i],R[k][(i+1)%n],R[(k+1)%4][(i+1)%n],R[(k+1)%4][i]))
bmesh.ops.recalc_face_normals(bm,faces=bm.faces); finish('RimRing',bm,'rim')
export('car_wheel',[o for o in bpy.data.objects if o not in old])
