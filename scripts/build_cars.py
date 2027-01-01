"""Smooth car bodies: sport (player), hatch, sedan, police. Van and wheel still come from build_godot_car.py.
blender -b --factory-startup -P scripts/build_cars.py  -> godot/car/*.glb   Nose is -Y here, +Z in Godot."""
import bpy,bmesh,math,os,sys
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/';OUT=R+'godot/car/';bpy.ops.wm.read_factory_settings(use_empty=True);M={}
def mat(n,c,r,m=0.,coat=0.):
    x=bpy.data.materials.new(n);x.use_nodes=True;b=x.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*c,1);b.inputs['Roughness'].default_value=r;b.inputs['Metallic'].default_value=m;b.inputs['Coat Weight'].default_value=coat;M[n]=x
mat('Paint',(.50,.02,.015),.22,.45,1.);mat('Glass',(.010,.014,.018),.04,.3);mat('Trim',(.016,.016,.018),.55);mat('HeadLight',(.85,.88,.9),.08);mat('TailLight',(.35,.01,.01),.15);mat('Plate',(.8,.8,.78),.5);mat('Chrome',(.6,.61,.63),.18,1.);mat('PoliceBlue',(.01,.05,.32),.3,.2);mat('LightRed',(.5,.01,.01),.1);mat('LightBlue',(.01,.05,.6),.1);NM=list(M)
def spline(keys,y): # smooth curve through keyed values, no overshoot
    k=keys
    if y<=k[0][0]:return k[0][1]
    for i in range(len(k)-1):
        if y<=k[i+1][0]:
            x0,a=k[i];x1,b=k[i+1];h=x1-x0;t=(y-x0)/h;d=(b-a)/h
            def sl(j):
                if j==0 or j==len(k)-1:return 0
                p=(k[j][1]-k[j-1][1])/(k[j][0]-k[j-1][0]);q=(k[j+1][1]-k[j][1])/(k[j+1][0]-k[j][0]);return 0 if p*q<=0 else 2*p*q/(p+q)
            m0,m1=sl(i),sl(i+1);return a*(2*t**3-3*t*t+1)+m0*h*(t**3-2*t*t+t)+b*(3*t*t-2*t**3)+m1*h*(t**3-t*t)
    return k[-1][1]
E_=2.16
def body(name,P):
    w_,lo_,be_,to_,tw_=(P[k] for k in('w','lo','belt','top','topw'))
    def ends(y): # rounds off nose and tail
        u=max(0,(abs(y)-(E_-P.get('round',.34)))/P.get('round',.34));return max(0,1-min(u,1)**2.6)**(1/2.6)
    def section(y):
        f=.42+.58*ends(y);w=spline(w_,y)*(.72+.28*ends(y));mid=.50;q=lambda z:mid+(z-mid)*f;lo,be,to=q(spline(lo_,y)),q(spline(be_,y)),q(spline(to_,y));tw=min(spline(tw_,y),w*.93);h=to-be
        s=[(0,lo),(w*.55,lo),(w*.86,lo+.005),(w*.95,lo+.05),(w*.985,lo+.13)]
        for t in(.25,.45,.62,.78,.9):z=lo+.13+(be-lo-.13)*t;s.append((w*(1-.012*math.cos(t*6.2)-.035*max(0,t-.6)),z))
        s.append((w*.962,be-.012));s.append((w*.935,be+.004))
        for t in(.06,.28,.5,.72,.90):x=w*.925+(tw-w*.925)*t;s.append((x+.035*math.sin(t*math.pi)*min(1,h*2.5),be+.006+(h-.03)*t if h>.05 else be+.004+h*.35*t))
        for a in(.25,.5,.75,1.):
            an=a*math.pi/2;s.append((tw*(.90+.10*math.cos(an)) if a<1 else tw*.88,to-.045*min(1,h*3)*(1-math.sin(an))))
        for t in(.62,.36,.14,0):s.append((tw*.88*t/.88*.95 if t else 0,to+.018*(1-t*t)))
        return s
    ys=sorted({round(v,3) for v in [-E_+.005*i*i*.55 for i in range(0,12)]+[E_-.005*i*i*.55 for i in range(0,12)]+[-1.8+i*.06 for i in range(61)]});ys=[y for i,y in enumerate(ys) if i==0 or y-ys[i-1]>.012]
    bm=bmesh.new();S=[section(y) for y in ys];n=len(S[0]);ring=[]
    for y,s in zip(ys,S):ring.append([bm.verts.new((x,y,z)) for x,z in s]+[bm.verts.new((-x,y,z)) for x,z in s[-2:0:-1]])
    m=len(ring[0]);ix=NM.index
    for i in range(len(ys)-1):
        for j in range(m):
            f=bm.faces.new((ring[i][j],ring[i+1][j],ring[i+1][(j+1)%m],ring[i][(j+1)%m]));f.smooth=True;c=f.calc_center_median();y=c.y;ax=abs(c.x);jj=j if j<n-1 else 2*(n-1)-1-j
            h=spline(to_,y)-spline(be_,y);slope=abs(spline(to_,y+.05)-spline(to_,y-.05))/.1;mi='Paint'
            if jj<4:mi='Trim'
            elif 12<=jj<=15 and h>.17 and not any(a<y<b for a,b in P['pillars']):mi='Glass'
            elif jj>=20 and h>.10 and slope>P.get('screen',.30) and (y<P['roof'][0] or y>P['roof'][1]):mi='Glass'
            if y<-1.95 and P['grille'][0]<c.z<P['grille'][1] and ax<P['grille'][2]:mi='Trim'
            if P.get('police') and mi=='Paint' and .52<c.z<.80 and 5<=jj<=9 and abs(y)<1.9 and (int((y+5)/.24)+(c.z>.64))%2:mi='PoliceBlue'
            f.material_index=ix(mi)
    for r,rev in((ring[0],0),(ring[-1],1)):
        f=bm.faces.new(r if rev else r[::-1]);f.material_index=ix('Paint' if rev else 'Trim')
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces);me=bpy.data.meshes.new(name);bm.to_mesh(me);bm.free()
    for k in NM:me.materials.append(M[k])
    o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);parts=[]
    def fin(bm,mt,smooth=True):
        q=bpy.data.meshes.new('p');bm.to_mesh(q);bm.free();p=bpy.data.objects.new('p',q);bpy.context.collection.objects.link(p)
        for k in NM:q.materials.append(M[k])
        for f in q.polygons:f.material_index=ix(mt);f.use_smooth=smooth
        parts.append(p);return p
    def ball(c,s,mt):
        b=bmesh.new();bmesh.ops.create_uvsphere(b,u_segments=20,v_segments=12,radius=1)
        for v in b.verts:v.co=tuple(c[i]+math.copysign(abs(v.co[i])**.7,v.co[i])*s[i] for i in range(3))
        return fin(b,mt)
    def cyl(x,y,z,r,w,mt,seg=40,cap=True):
        b=bmesh.new();bmesh.ops.create_cone(b,cap_ends=cap,segments=seg,radius1=r,radius2=r,depth=w)
        for v in b.verts:v.co=(v.co.z+x,v.co.x+y,v.co.y+z)
        return fin(b,mt,False)
    cuts=[]
    for y in(-1.33,1.33):
        for s in(-1,1):
            c=cyl(s*.86,y,.36,.392,.56,'Trim',48);parts.remove(c);cuts.append(c);d=o.modifiers.new('w','BOOLEAN');d.object=c;d.operation='DIFFERENCE';d.solver='EXACT';d.material_mode='INDEX'
    if P.get('tray'): # open tray behind the cab
        b=bmesh.new();bmesh.ops.create_cube(b,size=1)
        for v in b.verts:v.co=(v.co.x*1.42,1.39+v.co.y*1.28,.96+v.co.z*.62)
        c=fin(b,'Trim',False);parts.remove(c);cuts.append(c);d=o.modifiers.new('t','BOOLEAN');d.object=c;d.operation='DIFFERENCE';d.solver='EXACT';d.material_mode='INDEX'
    for y in P['doors']: # shut lines
        for s in(-1,1):
            b=bmesh.new();sec=[p for p in section(y)[4:12]];vs=[[b.verts.new((s*(x+.0025),y+d,z)) for d in(-.0045,.0045)] for x,z in sec]
            for p,q in zip(vs,vs[1:]):b.faces.new((p[0],p[1],q[1],q[0]))
            bmesh.ops.recalc_face_normals(b,faces=b.faces);fin(b,'Trim')
    W=lambda y,t=9:section(y)[t][0]
    for s in(-1,1):
        ball((s*(W(P['mirror'])+.095),P['mirror'],spline(be_,P['mirror'])+.075),(.085,.05,.058),'Paint');ball((s*(W(P['mirror'])+.02),P['mirror'],spline(be_,P['mirror'])+.04),(.07,.02,.015),'Trim')
        for y in P['handles']:ball((s*(W(y)+.006),y,spline(be_,y)-.10),(.014,.085,.014),'Paint')
        l=P['lamp'];ball((s*(l[2]+.17),-E_+.135,(l[0]+l[1])/2),(.19,.13,(l[1]-l[0])*.42),'HeadLight');l=P['tail'];ball((s*.50,E_-.035,.5+((l[0]+l[1])/2-.5)*.62),(.20,.055,(l[1]-l[0])*.26),'TailLight')
        ball((s*.45,E_-.10,.26),(.045,.07,.035),'Chrome')
    for y,z in((-E_-.012,P.get('platef',.42)),(E_+.012,P.get('plater',.55))):
        b=bmesh.new();bmesh.ops.create_cube(b,size=1)
        for v in b.verts:v.co=(v.co.x*.37,y+v.co.y*.012,z+v.co.z*.11)
        fin(b,'Plate',False)
    b=bmesh.new();bmesh.ops.create_cube(b,size=1)
    for v in b.verts:v.co=(v.co.x*1.2,v.co.y*3.6,.34+v.co.z*.2)
    fin(b,'Trim',False)
    if P.get('wing'):
        b=bmesh.new();rows=[]
        for i in range(21):
            x=-.78+i*.078;z=1.07+.03*math.cos(i/20*math.pi-math.pi/2);rows.append([b.verts.new((x,1.86+dy,z+dz)) for dy,dz in((-.13,0),(-.05,.026),(.10,.030),(.13,.018),(.0,-.004))])
        for p,q in zip(rows,rows[1:]):
            for i in range(5):b.faces.new((p[i],p[(i+1)%5],q[(i+1)%5],q[i]))
        b.faces.new(rows[0]);b.faces.new(rows[-1]);bmesh.ops.recalc_face_normals(b,faces=b.faces);fin(b,'Trim')
        for s in(-1,1):ball((s*.5,1.86,.99),(.014,.07,.09),'Trim')
    if P.get('police'):
        t=spline(to_,.15)+.02
        ball((0,.15,t+.05),(.10,.13,.045),'Trim');ball((.33,.15,t+.055),(.27,.12,.05),'LightRed');ball((-.33,.15,t+.055),(.27,.12,.05),'LightBlue')
        for s in(-1,1):
            cu=bpy.data.curves.new('t','FONT');cu.body='POLICE';cu.size=.24;cu.align_x='CENTER';cu.extrude=.002;q=bpy.data.objects.new('t',cu);bpy.context.collection.objects.link(q);q.location=(s*(W(.1,8)+.004),.15,.36);q.rotation_euler=(math.pi/2,0,s*math.pi/2);bpy.context.view_layer.update();me=bpy.data.meshes.new_from_object(q.evaluated_get(bpy.context.evaluated_depsgraph_get()));me.transform(q.matrix_world);me.materials.clear();p=bpy.data.objects.new('p',me);bpy.context.collection.objects.link(p)
            for k in NM:me.materials.append(M[k])
            for f in me.polygons:f.material_index=ix('PoliceBlue')
            bpy.data.objects.remove(q);parts.append(p)
    bpy.context.view_layer.objects.active=o
    for d in list(o.modifiers):bpy.ops.object.modifier_apply(modifier=d.name)
    for c in cuts:bpy.data.objects.remove(c)
    bpy.ops.object.select_all(action='DESELECT')
    for p in[o]+parts:p.select_set(True)
    bpy.context.view_layer.objects.active=o;bpy.ops.object.join();bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38));bpy.ops.object.material_slot_remove_unused();o.name=name
    bpy.ops.export_scene.gltf(filepath=OUT+name+'.glb',export_format='GLB',use_selection=True,export_yup=True);print('CAR',name,sum(len(p.vertices)-2 for p in o.data.polygons),[round(v,2) for v in o.dimensions]);o.select_set(False);return o
hatch=dict(w=[(-2.16,.84),(-1.6,.885),(0,.895),(1.5,.89),(2.16,.85)],lo=[(-2.16,.27),(-1.6,.20),(1.6,.20),(2.16,.30)],belt=[(-2.16,.66),(-1.6,.80),(-1.,.90),(.5,.94),(1.9,.98),(2.16,.94)],top=[(-2.16,.69),(-1.6,.85),(-1.02,.95),(-.3,1.37),(.25,1.455),(1.1,1.43),(1.55,1.34),(2.0,1.03),(2.16,.97)],topw=[(-2.16,.72),(-1.1,.76),(-.3,.64),(.3,.63),(1.3,.62),(2.0,.70),(2.16,.72)],roof=(-.25,1.45),pillars=[(.28,.38),(1.25,1.33)],doors=(-.86,.33,1.28),handles=(.12,1.08),mirror=-.72,lamp=(.56,.72,.44),grille=(.34,.52,.5),tail=(.70,.92,.48))
sedan=dict(hatch,top=[(-2.16,.69),(-1.6,.85),(-1.02,.95),(-.3,1.34),(.2,1.43),(.75,1.40),(1.15,1.24),(1.6,1.06),(1.95,1.04),(2.16,1.0)],belt=[(-2.16,.66),(-1.6,.80),(-1.,.90),(.5,.94),(1.5,.99),(2.16,.97)],roof=(-.25,.72),pillars=[(.24,.34)],doors=(-.86,.29,1.16),handles=(.08,.96),tail=(.74,.93,.40))
ute=dict(hatch,top=[(-2.16,.72),(-1.6,.88),(-1.02,.98),(-.35,1.37),(.05,1.45),(.42,1.44),(.58,1.36),(.70,1.03),(1.5,1.01),(2.16,1.0)],belt=[(-2.16,.68),(-1.6,.83),(-1.,.93),(.5,.98),(1.5,.985),(2.16,.97)],roof=(-.3,.5),pillars=[(.36,.60)],doors=(-.86,.40),handles=(.20,),tail=(.72,.93,.40),tray=1)
sport=dict(hatch,w=[(-2.16,.86),(-1.45,.925),(-.4,.89),(.5,.90),(1.35,.945),(2.16,.88)],lo=[(-2.16,.19),(-1.6,.155),(1.6,.16),(2.16,.30)],belt=[(-2.16,.52),(-1.7,.64),(-1.3,.735),(-.8,.75),(.3,.80),(1.3,.90),(2.16,.86)],top=[(-2.16,.54),(-1.7,.66),(-1.25,.755),(-.95,.82),(-.1,1.165),(.3,1.205),(.8,1.15),(1.5,.955),(1.9,.93),(2.16,.90)],topw=[(-2.16,.72),(-1.1,.74),(-.1,.58),(.4,.56),(1.2,.60),(2.16,.74)],roof=(-.1,.55),pillars=[(.46,.56)],doors=(-.80,.50),handles=(.30,),mirror=-.62,lamp=(.485,.60,.46),grille=(.22,.42,.62),tail=(.70,.80,.22),wing=1,platef=.33,plater=.48,round=.42,screen=.22)
import sys
if '--render' in sys.argv:pass
body('car_body',hatch);a=bpy.data.objects['car_body'];body('sedan_body',sedan);body('police_body',dict(sedan,police=1));body('sport_body',sport);body('ute_body',ute)
if '--render' in sys.argv:
    out=sys.argv[sys.argv.index('--render')+1]
    for i,n in enumerate(('car_body','sedan_body','police_body','sport_body')):
        o=bpy.data.objects[n];o.location=((i%2)*2.9-1.4,(i//2)*5.4-2.6,0);o.rotation_euler[2]=math.radians(0 if i<2 else 180)
        for x in(-.78,.78):
            for y in(-1.33,1.33):bpy.ops.mesh.primitive_cylinder_add(radius=.34,depth=.2,vertices=40,location=(o.location.x+x,o.location.y+y,.34),rotation=(0,math.pi/2,0));bpy.context.object.data.materials.append(M['Trim'])
    for n,c in(('car_body',(.05,.11,.28)),('sedan_body',(.7,.71,.73)),('police_body',(.85,.86,.87))):
        pass
    bpy.ops.mesh.primitive_plane_add(size=80);s=bpy.context.scene;w=bpy.data.worlds.new('w');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.55,.68,.85,1);l=bpy.data.lights.new('s','SUN');l.energy=3.5;l.angle=.02;q=bpy.data.objects.new('s',l);q.rotation_euler=(.8,.3,.5);s.collection.objects.link(q)
    c=bpy.data.cameras.new('c');c.lens=42;q=bpy.data.objects.new('c',c);s.collection.objects.link(q);q.location=(-8.2,-9.,4.);from mathutils import Vector;q.rotation_euler=(Vector((0,-.3,.5))-q.location).to_track_quat('-Z','Y').to_euler();s.camera=q;s.render.engine='BLENDER_EEVEE';s.render.resolution_x=1300;s.render.resolution_y=760;s.view_settings.view_transform='AgX';s.render.filepath=out;bpy.ops.render.render(write_still=True)
