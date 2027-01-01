"""Smooth rigged people with interchangeable clothes. godot/people/{man,woman}.glb. All bones point up, so a pose is a plain rotation.
blender -b --factory-startup -P scripts/build_people.py   Faces -Y here, +Z in Godot."""
import bpy,bmesh,math,os,sys
from mathutils import Vector as V
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/';OUT=R+'godot/people/'
def make(name,F):
    bpy.ops.wm.read_factory_settings(use_empty=True);M={}
    for n,c,r in(('Skin',(.60,.38,.27),.55),('Top',(.2,.3,.5),.85),('Bottom',(.06,.08,.13),.85),('Shoe',(.05,.05,.05),.6),('Hair',(.05,.03,.02),.6),('EyeWhite',(.85,.85,.83),.2),('EyeDark',(.03,.02,.015),.1),('Lips',(.45,.20,.17),.5),('Vest',(.62,.85,.02),.7),('Band',(.75,.77,.8),.3),('Belt',(.02,.02,.02),.5),('Cap',(.015,.025,.07),.7)):
        x=bpy.data.materials.new(n);x.use_nodes=True;b=x.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*c,1);b.inputs['Roughness'].default_value=r;M[n]=x
    sh=.155 if F else .183;hp=.090 if F else .088 # shoulder and hip joint half widths
    J=dict(hips=(0,0,.95),spine=(0,0,1.06),chest=(0,0,1.24),neck=(0,.012,1.47),head=(0,-.005,1.555))
    for s,t in((1,'_l'),(-1,'_r')):J.update({'upper_arm'+t:(s*sh,.005,1.395),'fore_arm'+t:(s*(sh+.055),.012,1.155),'hand'+t:(s*(sh+.085),-.012,.915),'thigh'+t:(s*hp,0,.93),'shin'+t:(s*(hp+.008),-.008,.50),'foot'+t:(s*(hp+.010),.018,.085)})
    PAR=dict(spine='hips',chest='spine',neck='chest',head='neck');
    for t in('_l','_r'):PAR.update({'upper_arm'+t:'chest','fore_arm'+t:'upper_arm'+t,'hand'+t:'fore_arm'+t,'thigh'+t:'hips','shin'+t:'thigh'+t,'foot'+t:'shin'+t})
    ar=bpy.data.armatures.new('Rig');rig=bpy.data.objects.new('Rig',ar);bpy.context.collection.objects.link(rig);bpy.context.view_layer.objects.active=rig;bpy.ops.object.mode_set(mode='EDIT')
    for n,p in J.items():b=ar.edit_bones.new(n);b.head=p;b.tail=V(p)+V((0,0,.08));b.roll=0
    for n,p in PAR.items():ar.edit_bones[n].parent=ar.edit_bones[p]
    bpy.ops.object.mode_set(mode='OBJECT')
    meshes={}
    class Part:
        def __init__(s,n):s.v=[];s.f=[];s.m=[];s.w=[];s.mats=[];meshes[n]=s
        def mi(s,m):
            if m not in s.mats:s.mats.append(m)
            return s.mats.index(m)
        def loft(s,st,mat,k=18,caps=(1,1)):
            """st: [(centre, rx, ry, weights, squareness, tilt)] rings in the plane facing along the path"""
            o=len(s.v);P=[V(q[0]) for q in st]
            for i,(c,rx,ry,w,*e) in enumerate(st):
                sq=e[0] if e else 1.;d=(P[min(i+1,len(P)-1)]-P[max(i-1,0)]).normalized();x=V((1,0,0));x=(x-d*x.dot(d)).normalized();y=d.cross(x)
                for j in range(k):
                    a=j/k*math.tau;ca,sa=math.cos(a),math.sin(a);p=P[i]+x*(rx*math.copysign(abs(ca)**sq,ca))+y*(ry*math.copysign(abs(sa)**sq,sa));s.v.append(p);s.w.append(w)
            for i in range(len(st)-1):
                for j in range(k):s.f.append((o+i*k+j,o+i*k+(j+1)%k,o+i*k+k+(j+1)%k,o+i*k+k+j));s.m.append(s.mi(mat))
            for en,i in((0,0),(1,len(st)-1)):
                if caps[en]:
                    c=len(s.v);s.v.append(P[i]);s.w.append(st[i][3])
                    for j in range(k):q=(o+i*k+j,o+i*k+(j+1)%k,c);s.f.append(q if en else q[::-1]);s.m.append(s.mi(mat))
        def ball(s,c,r,mat,w,u=14,h=10,cut=None,rot=0):
            o=len(s.v);ix={}
            def P(i,j):
                j%=u
                if i in(0,h):j=0
                if(i,j) not in ix:
                    a=math.pi*i/h;b=math.tau*j/u;x,y,z=r[0]*math.sin(a)*math.cos(b),r[1]*math.sin(a)*math.sin(b),r[2]*math.cos(a);y,z=y*math.cos(rot)-z*math.sin(rot),y*math.sin(rot)+z*math.cos(rot);ix[i,j]=len(s.v);s.v.append(V(c)+V((x,y,z)));s.w.append(w)
                return ix[i,j]
            for i in range(h):
                for j in range(u):
                    if cut and not cut(V((math.sin(math.pi*(i+.5)/h)*math.cos(math.tau*(j+.5)/u),math.sin(math.pi*(i+.5)/h)*math.sin(math.tau*(j+.5)/u),math.cos(math.pi*(i+.5)/h)))):continue
                    q=[P(i,j),P(i+1,j),P(i+1,j+1),P(i,j+1)];q=[a for n,a in enumerate(q) if a not in q[:n]]
                    if len(q)>2:s.f.append(tuple(q));s.m.append(s.mi(mat))
    mix=lambda a,b,t:{a:1-t,b:t} if 0<t<1 else {b if t>=1 else a:1.}
    sm=lambda x:max(0,min(1,x))**2*(3-2*max(0,min(1,x)))
    def spine(z):
        for a,b,z0 in(('chest','spine',1.17),('spine','hips',1.02)):
            if z>z0+.06:return {a:1.}
            if z>z0-.06:return mix(b,a,sm((z-z0+.06)/.12))
        return {'hips':1.}
    # torso sections: z, half width, half depth, y offset
    T=[(.855,.150,.100,.005),(.90,.170,.118,.008),(.96,.172,.122,.010),(1.02,.158,.110,.004),(1.08,.140,.098,0),(1.14,.135,.095,-.002),(1.20,.143,.102,-.006),(1.26,.155,.115,-.014),(1.32,.160,.116,-.014),(1.37,.163,.103,-.004),(1.41,.160,.088,.004),(1.445,.128,.072,.010),(1.468,.085,.062,.012)] if F else [(.855,.142,.100,.005),(.90,.160,.112,.006),(.96,.163,.115,.004),(1.02,.160,.112,0),(1.08,.160,.110,-.002),(1.14,.165,.111,-.004),(1.20,.175,.116,-.006),(1.26,.185,.121,-.008),(1.32,.192,.120,-.006),(1.37,.194,.108,0),(1.41,.186,.092,.005),(1.445,.145,.074,.010),(1.468,.095,.066,.012)]
    def torso(p,z0,z1,g,mat,flare=0):
        q=[t for t in T if z0<=t[0]<=z1];p.loft([((0,t[3],t[0]),t[1]+g+flare*max(0,1.-(t[0]-z0)/.1),t[2]+g+flare*max(0,1.-(t[0]-z0)/.1),spine(t[0]),.86) for t in q],mat,26)
    def bust(p,g,mat):
        if F:
            for s in(1,-1):p.ball((s*.066,-.080,1.272),(.074+g,.046+g,.070+g),mat,{'chest':1.})
    def arm(p,s,t,a0,a1,g,mat,end=1):
        A,B,C=V(J['upper_arm'+t]),V(J['fore_arm'+t]),V(J['hand'+t]);k=.9 if F else 1.;st=[]
        for i in range(17):
            u=i/16*2;
            if not a0<=u<=a1:continue
            c=A.lerp(B,u) if u<1 else B.lerp(C,u-1);r=[(.0,.050),(.12,.058),(.35,.052),(.6,.047),(.9,.040),(1.05,.041),(1.3,.043),(1.6,.035),(2.,.026)]
            for (x0,r0),(x1,r1) in zip(r,r[1:]):
                if x0<=u<=x1:rr=r0+(r1-r0)*(u-x0)/(x1-x0)
            w=mix('chest','upper_arm'+t,.45+u*4) if u<.14 else mix('upper_arm'+t,'fore_arm'+t,sm((u-.86)/.28)) if u<1.86 else mix('fore_arm'+t,'hand'+t,sm((u-1.86)/.2));st.append((c,rr*k+g,rr*k*1.05+g,w))
        if a0==0:p.ball(A+V((-s*.006,0,.002)),(.057*k+g,.056*k+g,.055*k+g),mat,{'upper_arm'+t:.75,'chest':.25})
        p.loft(st,mat,14,(0,end))
    def leg(p,s,t,a1,g,mat,wide=0):
        A,B,C=V(J['thigh'+t]),V(J['shin'+t]),V(J['foot'+t]);st=[]
        for i in range(21):
            u=-.06+i/20*2.04
            if u>a1:break
            c=A.lerp(B,u) if u<1 else B.lerp(C,u-1);r=[(-.1,.080),(.08,.090),(.3,.083),(.7,.066),(.95,.056),(1.05,.055),(1.3,.057),(1.6,.044),(2.,.036)];k=1.04 if F and u<.5 else 1.
            for (x0,r0),(x1,r1) in zip(r,r[1:]):
                if x0<=u<=x1:rr=r0+(r1-r0)*(u-x0)/(x1-x0)
            if u>1.2:c=c+V((0,.012*math.sin(min((u-1.2)/.5,1)*math.pi),0))
            w=mix('hips','thigh'+t,.35+(u+.06)*3) if u<.16 else mix('thigh'+t,'shin'+t,sm((u-.86)/.28)) if u<1.9 else {'shin'+t:1.};q=wide*max(0,u-.2);st.append((c,rr*k+g+q,rr*k*1.06+g+q,w))
        p.loft(st,mat,16)
    b=Part('Body');torso(b,1.37,1.47,-.002,'Skin')
    b.loft([((0,.012,1.43),.062,.060,{'chest':1.}),((0,.010,1.47),.053,.055,{'chest':.5,'neck':.5}),((0,.006,1.51),.049,.053,{'neck':1.}),((0,.0,1.55),.050,.056,{'neck':.5,'head':.5})],'Skin',16)
    hw={'head':1.};H=[(1.512,.026,.026,-.052),(1.522,.040,.046,-.040),(1.540,.052,.068,-.022),(1.560,.059,.079,-.014),(1.585,.065,.086,-.010),(1.61,.069,.091,-.008),(1.635,.072,.094,-.006),(1.66,.0735,.096,-.003),(1.685,.0725,.096,.0),(1.71,.068,.090,.003),(1.73,.058,.078,.005),(1.745,.043,.058,.006),(1.755,.022,.032,.007)];k=.95 if F else 1.
    b.loft([((0,y,z),a*k,c*k,hw,.93) for z,a,c,y in H],'Skin',24)
    b.loft([((0,-.098*k,1.652),.008,.006,hw),((0,-.106*k,1.63),.010,.010,hw),((0,-.113*k,1.612),.0145,.014,hw),((0,-.104*k,1.602),.012,.010,hw)],'Skin',10)
    b.ball((0,-.090*k,1.573),(.021,.010,.0055),'Lips',hw,12,6)
    for s in(1,-1):
        b.ball((s*.072*k,.008,1.628),(.008,.019,.030),'Skin',hw,10,8);b.ball((s*.029,-.0845*k,1.645),(.0135,.011,.0085),'EyeWhite',hw,12,8);b.ball((s*.029,-.0925*k,1.645),(.0062,.005,.0066),'EyeDark',hw,10,6);b.ball((s*.030,-.089*k,1.664),(.019,.009,.0035),'Hair',hw,10,6)
    for s,t in((1,'_l'),(-1,'_r')):
        arm(b,s,t,.3,2,0,'Skin');h=V(J['hand'+t]);w={'hand'+t:1.};b.loft([(h+V((0,0,.012)),.026,.022,w),(h+V((s*.002,-.002,-.03)),.021,.038,w,.85),(h+V((s*.003,-.004,-.075)),.018,.043,w,.8),(h+V((0,-.006,-.115)),.014,.039,w,.8),(h+V((-s*.006,-.008,-.155)),.011,.032,w,.8),(h+V((-s*.012,-.010,-.178)),.007,.020,w)],'Skin',12);b.loft([(h+V((0,-.030,-.025)),.011,.012,w),(h+V((-s*.006,-.052,-.060)),.011,.011,w),(h+V((-s*.012,-.060,-.095)),.007,.008,w)],'Skin',8)
        leg(b,s,t,2,-.002,'Skin')
        f=V(J['foot'+t]);w={'foot'+t:1.};b.loft([((f.x,y,z),a,c,w,.8) for y,z,a,c in((.075,.045,.020,.030),(.062,.050,.034,.046),(.02,.055,.039,.052),(-.03,.050,.041,.047),(-.08,.040,.045,.037),(-.125,.034,.043,.030),(-.16,.030,.033,.024),(-.18,.028,.016,.014))],'Shoe',14)
    for nm,sl in(('TopShort',.62),('TopLong',1.97)):
        p=Part(nm);torso(p,.90,1.45,.011,'Top',.008);bust(p,.008,'Top')
        for s,t in((1,'_l'),(-1,'_r')):arm(p,s,t,0,sl,.010,'Top',1)
    for nm,e,wd in(('Pants',1.99,.006),('Shorts',.86,.022)):
        p=Part(nm);torso(p,.855,1.03,.004,'Bottom');p.ball((0,.004,.865),(.115,.095,.055),'Bottom',{'hips':1.})
        for s,t in((1,'_l'),(-1,'_r')):leg(p,s,t,e,.007,'Bottom',wd)
    if F:
        p=Part('Skirt');p.loft([((0,.006,z),a,c,w,.9) for z,a,c,w in((1.04,.158,.114,{'hips':1}),(.96,.180,.130,{'hips':1}),(.85,.190,.142,{'hips':1}),(.72,.200,.155,{'hips':.5,'thigh_l':.25,'thigh_r':.25}),(.58,.212,.168,{'hips':.3,'thigh_l':.35,'thigh_r':.35}))],'Bottom',26,(1,0))
    cap=lambda lim:(lambda d:d.z>.05+lim*(-d.y) if d.y<0 else d.z>-.55)
    p=Part('HairShort');p.ball((0,.004,1.668),(.085*k,.112*k,.102*k),'Hair',hw,26,18,cap(.40))
    p=Part('HairLong');p.ball((0,.006,1.668),(.087*k,.114*k,.104*k),'Hair',hw,26,18,cap(.40));p.loft([((0,.050,1.67),.078,.055,hw),((0,.062,1.60),.083,.050,hw),((0,.070,1.53),.082,.042,{'head':.6,'chest':.4}),((0,.080,1.46),.076,.032,{'chest':1.}),((0,.088,1.41),.058,.018,{'chest':1.})],'Hair',18)
    p=Part('HairTail');p.ball((0,.004,1.668),(.085*k,.112*k,.102*k),'Hair',hw,26,18,cap(.38));p.loft([((0,.095,1.69),.018,.018,hw),((0,.130,1.68),.026,.024,hw),((0,.150,1.62),.030,.026,hw),((0,.145,1.54),.024,.020,hw),((0,.135,1.49),.008,.008,hw)],'Hair',12)
    p=Part('Cap');p.ball((0,.004,1.69),(.083,.106,.082),'Cap',hw,26,14,lambda d:d.z>-.05);p.loft([((0,-.08,1.687),.070,.006,hw),((0,-.125,1.680),.064,.005,hw),((0,-.160,1.670),.038,.004,hw)],'Cap',16)
    p=Part('Vest');torso(p,1.02,1.41,.026,'Vest');bust(p,.022,'Vest')
    for z in(1.08,1.26):
        t=min(T,key=lambda q:abs(q[0]-z));p.loft([((0,t[3],z-.022),t[1]+.030,t[2]+(.032 if not F or z<1.2 else .05),spine(z),.86),((0,t[3],z+.022),t[1]+.030,t[2]+(.032 if not F or z<1.2 else .05),spine(z),.86)],'Band',26,(0,0))
    p=Part('Belt');p.loft([((0,.005,1.0),.176,.130,{'hips':1.},.86),((0,.004,1.045),.174,.128,{'hips':1.},.86)],'Belt',26,(1,1))
    for x,y,sz in((-.185,.0,(.028,.05,.085)),(.185,-.01,(.025,.035,.045)),(.10,-.125,(.03,.02,.035)),(-.09,-.125,(.03,.02,.04))):p.ball((x,y,.985),sz,'Belt',{'hips':1.},8,6)
    for n,q in meshes.items():
        me=bpy.data.meshes.new(n);me.from_pydata(q.v,[],q.f)
        for m in q.mats:me.materials.append(M[m])
        me.polygons.foreach_set('material_index',q.m);me.polygons.foreach_set('use_smooth',[True]*len(q.f));o=bpy.data.objects.new(n,me);bpy.context.collection.objects.link(o);bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free()
        g={b:o.vertex_groups.new(name=b) for b in J}
        for i,w in enumerate(q.w):
            for b_,x in w.items():g[b_].add([i],x,'REPLACE')
        if n in('TopShort','TopLong','Pants','Shorts'): # fuse the overlapping pieces into one smooth skin
            from mathutils.kdtree import KDTree
            kd=KDTree(len(q.v));[kd.insert(v,i) for i,v in enumerate(q.v)];kd.balance();bpy.context.view_layer.objects.active=o;bpy.ops.object.select_all(action='DESELECT');o.select_set(True)
            d=o.modifiers.new('r','REMESH');d.mode='VOXEL';d.voxel_size=.0095;d=o.modifiers.new('s','SMOOTH');d.factor=.5;d.iterations=9 if 'Top' in n or n=='Vest' else 5;d=o.modifiers.new('d','DECIMATE');d.ratio=.16
            for d in list(o.modifiers):bpy.ops.object.modifier_apply(modifier=d.name)
            for g_ in list(o.vertex_groups):o.vertex_groups.remove(g_)
            g={b:o.vertex_groups.new(name=b) for b in J};o.data.polygons.foreach_set('use_smooth',[True]*len(o.data.polygons))
            for v in o.data.vertices:
                W_={};near=kd.find_n(v.co,5)
                for c_,i,dd in near:
                    for b_,x in q.w[i].items():W_[b_]=W_.get(b_,0)+x/(dd+.004)
                t_=sum(W_.values())
                for b_,x in W_.items():g[b_].add([v.index],x/t_,'REPLACE')
        o.parent=rig;d=o.modifiers.new('a','ARMATURE');d.object=rig
    bpy.ops.export_scene.gltf(filepath=OUT+name+'.glb',export_format='GLB',export_yup=True,export_animations=False,export_skins=True);print('PERSON',name,{n:sum(len(f)-2 for f in q.f) for n,q in meshes.items()});return rig
if '--render' in sys.argv:
    out=sys.argv[sys.argv.index('--render')+1]
for name,F in(('man',0),('woman',1)):
    rig=make(name,F)
    if '--render' in sys.argv:
        show={'man':('Body','TopShort','Pants','HairShort'),'woman':('Body','TopLong','Skirt','HairLong')}[name]
        src=[o for o in bpy.data.objects if o.type=='MESH']
        for o in src:o.hide_render=o.name not in show
        if name=='man':
            for n in('Body','TopShort','Pants','Cap','Vest','Belt'):o=bpy.data.objects[n].copy();bpy.context.collection.objects.link(o);o.hide_render=False;o.parent=None;o.location.x=.9;o.modifiers.clear()
        s=bpy.context.scene;bpy.ops.mesh.primitive_plane_add(size=30);w=bpy.data.worlds.new('w');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.6,.7,.85,1);l=bpy.data.lights.new('s','SUN');l.energy=3;q=bpy.data.objects.new('s',l);q.rotation_euler=(.9,.2,-.5);s.collection.objects.link(q);c=bpy.data.cameras.new('c');c.lens=50;q=bpy.data.objects.new('c',c);s.collection.objects.link(q);q.location=(-1.2,-3.6,1.5) if name=='man' else (-1.2,-3.6,1.4);q.rotation_euler=(V((.35 if name=='man' else 0,0,.95))-q.location).to_track_quat('-Z','Y').to_euler();s.camera=q;s.render.engine='BLENDER_EEVEE';s.render.resolution_x=700;s.render.resolution_y=760;s.view_settings.view_transform='AgX';s.render.filepath=out+name+'.png';bpy.ops.render.render(write_still=True)
