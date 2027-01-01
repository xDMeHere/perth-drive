"""Rebuild the Perth skyline from OpenStreetMap + published heights + photo-derived silhouettes.
Run:  blender -b --factory-startup -P scripts/build_perth.py
1 Blender unit = 1 m. +X east, +Y north, +Z up. Origin = 31.957 S, 115.857 E (Elizabeth Quay / The Esplanade).
Writes "Perth Skyline - accurate.blend" (never touches the original "Perth Skyline.blend")."""
import bpy,json,math,random,re,os
import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt,tessellate_polygon
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
OUT=R+'Perth Skyline - accurate.blend'
random.seed(7);rng=np.random.default_rng(7)
LA,LO=-31.957,115.857
def ll(g):return [((p['lon']-LO)*94512,(p['lat']-LA)*110870) for p in g]
B=json.load(open(R+'references/osm_buildings.json'))['elements'];C=json.load(open(R+'references/osm_context.json'))['elements']
T=json.load(open(R+'references/terrain_20m.json'));TZ=np.array(T['z']).reshape(T['ny'],T['nx'])
# Street levels implied by photo rooflines minus published heights (raw elevation tiles read 5-12 m high near towers)
SPOT=[(-211,222,11),(12,300,12),(-583,518,22.5),(108,148,15),(330,190,16.5),(-420,350,12),(-460,370,13.5),(63,262,14),(-135,362,14),(228,212,16),(-60,315,14),(-490,475,17),(-676,360,16),(460,10,11),(155,80,9),(-200,130,6),(-605,243,5)]
_X=T['x0']+20*np.arange(T['nx']);_Y=T['y0']+20*np.arange(T['ny']);_gx,_gy=np.meshgrid(_X,_Y);_n=np.zeros_like(TZ);_w=np.full_like(TZ,.03)
for _x,_y,_z in SPOT:
    _d=TZ[int((_y-T['y0'])/20),int((_x-T['x0'])/20)];_k=np.exp(-((_gx-_x)**2+(_gy-_y)**2)/(2*65**2));_n+=_k*(_z-_d);_w+=_k
TZ=np.maximum(TZ+_n/_w,1.2)
_near=np.hypot(_gx+1214,_gy+458)<420;TZ=np.where(_near,np.minimum(TZ,54),TZ) # elevation tiles include ~10 m of tree canopy on the lookout ridge
def ground(x,y):
    u=min(max((x-T['x0'])/20,0),T['nx']-1.001);v=min(max((y-T['y0'])/20,0),T['ny']-1.001);i,j=int(u),int(v);u-=i;v-=j
    return (TZ[j,i]*(1-u)+TZ[j,i+1]*u)*(1-v)+(TZ[j+1,i]*(1-u)+TZ[j+1,i+1]*u)*v

# ---------- sourced corrections ----------
# heights (m): Wikipedia "List of tallest buildings in Perth" (from CTBUH / council figures), checked against photos
HEIGHT={1137999174:141,147068300:124.8,555930302:107,1225369481:117,148857977:112.7,555330836:103,147917375:102,1275235018:100,
        554203651:106,554216670:103,843411863:12,1122262507:12,48439640:48,147704624:22,563414526:99,1205382042:134,147649581:64}
NAMES={45126357:'QV1',469596532:'David Malcolm Justice Centre',121815237:'Exchange Tower (2 The Esplanade)',121659802:'St Martins Tower',
 146856851:'240 St Georges Terrace',1134731944:'One The Esplanade (Chevron)',47027179:'Allendale Square',48323363:'140 St Georges Terrace',
 500193628:'Mia Yellagonga T1 (Woodside)',1137999174:'Mia Yellagonga T3',1137999173:'Mia Yellagonga T2',553885281:'221 St Georges Tce (Forrest Centre)',554591835:'Governor Stirling Tower',
 1126935856:'EQ West - tower',1126935855:'EQ West - north tower',744236674:'Ritz-Carlton tower',744236673:'The Towers EQ (east)',554216670:'100 St Georges Terrace (Enex)',
 554203651:'Bankwest Place (Raine Square)',1225369481:'Concerto',148857977:'Vue Tower',555330836:'Elevation',147917375:'At238',1275235018:'NV Apartments',147068300:'The Switch',
 555930302:'The Westin',563414526:'Equus',48439640:'Council House',219386986:'Perth Convention Centre',147704624:'Bell Tower - base',147394398:'Parmelia House',147718313:'111 St Georges Terrace',147733461:'141 St Georges Terrace',
 1205382042:'Mia Yellagonga T1 - core',147699172:'Wesfarmers House',147649581:'28 The Esplanade',1566514457:'9 The Esplanade',147727242:'The Quadrant'}
# style, wall colour, glass colour – read from the daylight photos
STY={45126357:('punchW',(.50,.46,.40),(.035,.045,.055)),469596532:('curtain',(.30,.33,.36),(.13,.17,.21)),121815237:('curtain',(.06,.12,.17),(.012,.05,.085)),
 121659802:('punch',(.42,.37,.31),(.05,.05,.05)),146856851:('band',(.10,.15,.17),(.03,.075,.09)),1134731944:('curtain',(.42,.44,.44),(.17,.21,.22)),
 47027179:('punch',(.78,.76,.71),(.05,.06,.07)),48323363:('punch',(.55,.50,.44),(.06,.06,.07)),500193628:('curtain',(.05,.10,.13),(.012,.045,.065)),
 1205382042:('curtain',(.35,.36,.37),(.05,.09,.12)),1137999174:('curtain',(.25,.29,.32),(.08,.12,.15)),1137999173:('curtain',(.06,.12,.16),(.02,.07,.10)),
 553885281:('band',(.58,.53,.47),(.06,.08,.10)),554591835:('fins',(.68,.64,.57),(.035,.035,.04)),1126935856:('resi',(.10,.10,.115),(.045,.055,.07)),1126935855:('resi',(.12,.12,.13),(.05,.06,.07)),
 744236674:('resi',(.42,.36,.33),(.10,.09,.10)),744236673:('resi',(.44,.37,.32),(.11,.09,.09)),554216670:('curtain',(.15,.24,.31),(.05,.11,.16)),554203651:('curtain',(.18,.22,.26),(.06,.09,.12)),
 47027178:('curtain',(.07,.12,.19),(.018,.05,.10)),843048815:('band',(.44,.45,.45),(.05,.06,.075)),47027341:('curtain',(.03,.065,.05),(.008,.03,.022)),48439640:('punch',(.72,.74,.70),(.10,.16,.16)),
 147394398:('punch',(.52,.45,.37),(.08,.08,.08)),147392170:('fins',(.62,.66,.70),(.06,.12,.19)),147733461:('band',(.56,.40,.31),(.05,.07,.09)),147699172:('band',(.75,.74,.71),(.06,.07,.08)),
 147649581:('band',(.36,.34,.25),(.09,.08,.05)),219386986:('metal',(.13,.14,.155),(.05,.06,.07)),554216668:('curtain',(.45,.50,.46),(.10,.15,.13)),147727242:('fins',(.10,.16,.19),(.03,.08,.11)),555930302:('fins',(.45,.45,.45),(.05,.06,.07))}
SKIP={1133362752,47027178,1133362754,1133362753,843048815,1572358736,843048817,843048816,843170052,843048818,47027341,553885281,1274392791}
SKIP|={i for i in range(1135922309,1135922324)}|{1136370907,1136370908,1136370909,1162079677}|set(range(1161307646,1161307654))
BYID={}
for e in B+C:BYID.setdefault(e['id'],e)
def ring(i):
    g=ll(BYID[i]['geometry']);g=g[:-1] if g[0]==g[-1] else g;return clean(g)
def area(p):return sum(p[i-1][0]*p[i][1]-p[i][0]*p[i-1][1] for i in range(len(p)))/2
def clean(p,eps=.05):
    q=[]
    for a in p:
        if not q or math.hypot(a[0]-q[-1][0],a[1]-q[-1][1])>eps:q.append(a)
    while len(q)>1 and math.hypot(q[0][0]-q[-1][0],q[0][1]-q[-1][1])<=eps:q.pop()
    return q if area(q)>0 else q[::-1]
def stitch(ms):
    segs=[ll(m['geometry']) for m in ms if m.get('geometry')];out=[]
    while segs:
        c=segs.pop(0)
        while math.dist(c[0],c[-1])>.5:
            for k,s in enumerate(segs):
                if math.dist(s[0],c[-1])<.5:c+=s[1:];segs.pop(k);break
                if math.dist(s[-1],c[-1])<.5:c+=s[::-1][1:];segs.pop(k);break
            else:break
        out.append(c)
    return out

# ---------- scene & materials ----------
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene;S.name='Perth Skyline';S.unit_settings.system='METRIC'
COL={}
def col(n):
    if n not in COL:COL[n]=bpy.data.collections.new(n);S.collection.children.link(COL[n])
    return COL[n]
for n in('01 Landmarks','02 Towers','03 City fabric','04 Terrain and river','05 Roads and bridges','06 Trees','07 Cameras and light'):col(n)
night=bpy.data.node_groups.new('NIGHT','ShaderNodeTree');night.interface.new_socket('Night',in_out='OUTPUT',socket_type='NodeSocketFloat')
nv=night.nodes.new('ShaderNodeValue');nv.name='NightValue';nv.outputs[0].default_value=0;go=night.nodes.new('NodeGroupOutput');night.links.new(nv.outputs[0],go.inputs[0])
class G:
    def __init__(s,name):
        s.m=bpy.data.materials.new(name)
        if not s.m.node_tree:s.m.use_nodes=True
        s.t=s.m.node_tree;s.p=next(n for n in s.t.nodes if n.type=='BSDF_PRINCIPLED')
    def n(s,k,**kw):
        x=s.t.nodes.new('ShaderNode'+k)
        for a,b in kw.items():setattr(x,a,b)
        return x
    def l(s,a,b):s.t.links.new(a,b)
    def math(s,op,a,b=None,c=None):
        x=s.n('Math',operation=op)
        for i,v in enumerate((a,b,c)):
            if v is None:continue
            if isinstance(v,(int,float)):x.inputs[i].default_value=v
            else:s.l(v,x.inputs[i])
        return x.outputs[0]
    def mix(s,f,a,b):
        x=s.n('Mix',data_type='RGBA')
        for i,v in((0,f),(6,a),(7,b)):
            if isinstance(v,tuple):x.inputs[i].default_value=(*v,1)
            elif isinstance(v,(int,float)):x.inputs[i].default_value=v
            else:s.l(v,x.inputs[i])
        return x.outputs[2]
#            floor h, bay w, spandrel frac, pier frac, glass metal, rough
KIND={'curtain':(3.9,1.6,.16,.05,.55,.07),'band':(3.8,9,.45,.02,.4,.10),'punch':(3.7,3.2,.38,.36,.2,.12),'punchW':(3.95,7,.34,.09,.2,.12),
      'fins':(3.8,3.4,.12,.30,.3,.10),'resi':(3.15,4.2,.24,.12,.35,.10),'metal':(8,3,.03,.03,0,.45),'house':(3.2,4,.50,.45,.1,.2)}
def facade(kind):
    fh,bw,sp,pi,me,ro=KIND[kind];g=G('Facade '+kind);uv=g.n('UVMap',uv_map='Facade');x=g.n('SeparateXYZ');g.l(uv.outputs[0],x.inputs[0])
    u=g.math('DIVIDE',x.outputs[0],bw);v=g.math('DIVIDE',x.outputs[1],fh)
    win=g.math('MULTIPLY',g.math('GREATER_THAN',g.math('FRACT',u),pi),g.math('GREATER_THAN',g.math('FRACT',v),sp))
    geo=g.n('NewGeometry');z=g.n('SeparateXYZ');g.l(geo.outputs['Normal'],z.inputs[0]);wall=g.math('LESS_THAN',g.math('ABSOLUTE',z.outputs[2]),.5)
    if kind=='metal':win=g.math('MULTIPLY',win,0.)
    win=g.math('MULTIPLY',win,wall)
    cw=g.n('Attribute',attribute_name='Wall');cg=g.n('Attribute',attribute_name='Glass')
    cell=g.n('CombineXYZ');g.l(g.math('FLOOR',u),cell.inputs[0]);g.l(g.math('FLOOR',v),cell.inputs[1])
    oi=g.n('ObjectInfo');g.l(g.math('MULTIPLY',oi.outputs['Random'],99.),cell.inputs[2])
    wn=g.n('TexWhiteNoise');g.l(cell.outputs[0],wn.inputs[0])
    var=g.mix(g.math('MULTIPLY',wn.outputs[0],.35),cg.outputs[0],cw.outputs[0])
    roof=g.mix(wall,g.mix(.55,cw.outputs[0],(.30,.29,.28)),cw.outputs[0])
    g.l(g.mix(win,roof,var),g.p.inputs['Base Color']);g.l(g.math('MULTIPLY',win,me),g.p.inputs['Metallic'])
    g.l(g.math('MULTIPLY_ADD',win,ro-.6,.6),g.p.inputs['Roughness'])
    # night windows: whole-floor tenancy pattern x per-window pattern
    f2=g.n('CombineXYZ');g.l(g.math('FLOOR',g.math('DIVIDE',u,7)),f2.inputs[0]);g.l(g.math('FLOOR',v),f2.inputs[1]);g.l(g.math('MULTIPLY',oi.outputs['Random'],57.),f2.inputs[2])
    wf=g.n('TexWhiteNoise');g.l(f2.outputs[0],wf.inputs[0]);res=kind in('resi','house')
    lit=g.math('MULTIPLY',g.math('GREATER_THAN',wn.outputs[0],.80 if res else .30),g.math('GREATER_THAN',wf.outputs[0],.2 if res else .52))
    ng=g.n('Group');ng.node_tree=night
    g.l(g.math('MULTIPLY',g.math('MULTIPLY',lit,win),ng.outputs[0]),g.p.inputs['Emission Strength'])
    g.p.inputs['Emission Color'].default_value=(1,.66,.33,1) if res else (1,.84,.60,1)
    return g.m
MAT={k:facade(k) for k in KIND}
def plain(n,c,rough=.6,metal=0,emit=0):
    g=G(n);g.p.inputs['Base Color'].default_value=(*c,1);g.p.inputs['Roughness'].default_value=rough;g.p.inputs['Metallic'].default_value=metal
    if emit:
        ng=g.n('Group');ng.node_tree=night;g.l(g.math('MULTIPLY_ADD',ng.outputs[0],emit,.25),g.p.inputs['Emission Strength']);g.p.inputs['Emission Color'].default_value=(*c,1)
    return g.m
STEEL=plain('Steel frame',(.36,.38,.40),.35,.6);WHITE=plain('White concrete',(.80,.78,.74),.5);DARK=plain('Dark plant',(.05,.05,.055),.5);CONC=plain('Concrete',(.48,.46,.42),.7)
COPPER=plain('Bell Tower copper',(.24,.30,.22),.4,.5);TGLASS=plain('Bell Tower glass',(.03,.13,.11),.08,.6);REDS=plain('Red sign',(.9,.05,.03),.5,0,6);WHS=plain('White sign',(.85,.87,.9),.5,0,5);BLUES=plain('Blue sign',(.02,.12,.55),.5,0,6)
ASPH=plain('Asphalt',(.085,.085,.09),.85)

def mesh_obj(name,V,F,mats,coll,mi=None,uv=None,wall=None,glass=None,smooth=False):
    me=bpy.data.meshes.new(name);me.from_pydata(V,[],F)
    for m in mats:me.materials.append(m)
    if mi is not None:me.polygons.foreach_set('material_index',mi)
    if uv is not None:me.uv_layers.new(name='Facade').data.foreach_set('uv',np.asarray(uv,dtype=np.float32).ravel())
    for n,d in(('Wall',wall),('Glass',glass)):
        if d is not None:
            a=me.attributes.new(n,'FLOAT_COLOR','FACE');a.data.foreach_set('color',np.asarray([(*c,1) for c in d],dtype=np.float32).ravel())
    if smooth:me.polygons.foreach_set('use_smooth',[True]*len(F))
    me.validate();me.update();o=bpy.data.objects.new(name,me);col(coll).objects.link(o);return o
class Geo:
    """Accumulates prisms with facade UVs in metres."""
    def __init__(s):s.V=[];s.F=[];s.uv=[];s.mi=[];s.w=[];s.g=[];s.mats=[]
    def m(s,mat):
        if mat not in s.mats:s.mats.append(mat)
        return s.mats.index(mat)
    def face(s,idx,uv,mat,w,g):s.F.append(idx);s.uv+=uv;s.mi.append(s.m(mat));s.w.append(w);s.g.append(g)
    def prism(s,p,z0,z1,mat,w=(.5,.5,.5),g=(.06,.07,.08),top=None,p1=None,cap=True,vbase=None):
        """p: CCW ring; z1 scalar or per-vertex list; p1 optional upper ring"""
        n=len(p);o=len(s.V);zt=z1 if hasattr(z1,'__len__') else [z1]*n;q=p1 or p;vb=z0 if vbase is None else vbase
        s.V+=[(x,y,z0) for x,y in p]+[(x,y,z) for (x,y),z in zip(q,zt)];d=0
        for i in range(n):
            j=(i+1)%n;L=math.dist(p[i],p[j]);s.face((o+i,o+j,o+n+j,o+n+i),[(d,z0-vb),(d+L,z0-vb),(d+L,zt[j]-vb),(d,zt[i]-vb)],mat,w,g);d+=L
        if cap:
            for t in tessellate_polygon([[Vector((x,y,0)) for x,y in q]]):
                a,b,c=t
                if (q[b][0]-q[a][0])*(q[c][1]-q[a][1])-(q[b][1]-q[a][1])*(q[c][0]-q[a][0])<0:b,c=c,b
                s.face((o+n+a,o+n+b,o+n+c),[(0,0)]*3,top or mat,w,g)
    def beam(s,a,b,r,mat,c=(.5,.5,.5)):
        a,b=Vector(a),Vector(b);d=(b-a).normalized();u=d.cross(Vector((0,0,1)) if abs(d.z)<.95 else Vector((1,0,0))).normalized()*r;v=d.cross(u).normalized()*r;o=len(s.V)
        for e in(a,b):s.V+=[tuple(e+k) for k in(u+v,v-u,-u-v,u-v)]
        for f in((0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)):s.face(tuple(o+i for i in f),[(0,0)]*4,mat,c,c)
    def obj(s,name,coll):return mesh_obj(name,s.V,s.F,s.mats,coll,s.mi,s.uv,s.w,s.g)
def scale(p,k,c=None):
    c=c or (sum(x for x,_ in p)/len(p),sum(y for _,y in p)/len(p));return [(c[0]+(x-c[0])*k,c[1]+(y-c[1])*k) for x,y in p]
def cen(p):
    xs=[a for a,_ in p];ys=[b for _,b in p];return ((min(xs)+max(xs))/2,(min(ys)+max(ys))/2)
def circ(c,r,n=20):return [(c[0]+r*math.cos(2*math.pi*i/n),c[1]+r*math.sin(2*math.pi*i/n)) for i in range(n)]
def base(p):return min(ground(x,y) for x,y in p+[cen(p)])-1.5
def gz(p):c=cen(p);return ground(*c)
def st(i):k,w,g=STY[i];return MAT[k],w,g

# ---------- masks (5 m) ----------
MX0,MY0,MS=-3000,-3800,5;MW,MH=1300,1120
def raster(polys):
    M=np.zeros((MH,MW),bool)
    for p in polys:
        a=np.array(p);j0=max(int((a[:,1].min()-MY0)/MS),0);j1=min(int((a[:,1].max()-MY0)/MS)+1,MH)
        for j in range(j0,j1):
            y=MY0+(j+.5)*MS;x1,y1=a[:,0],a[:,1];x2,y2=np.roll(x1,-1),np.roll(y1,-1);k=(y1>y)!=(y2>y)
            xs=np.sort(x1[k]+(y-y1[k])*(x2[k]-x1[k])/(y2[k]-y1[k]))
            for q in range(0,len(xs)-1,2):M[j,max(int((xs[q]-MX0)/MS+.5),0):max(int((xs[q+1]-MX0)/MS+.5),0)]^=True
    return M
def at(M,x,y):
    i,j=int((x-MX0)/MS),int((y-MY0)/MS);return bool(M[j,i]) if 0<=i<MW and 0<=j<MH else False
pw=BYID_rel=next(e for e in C if e['type']=='relation' and e['id']==36845)
river=stitch([m for m in pw['members'] if m['role']=='outer'])+[ll(next(e for e in C if e['id']==i)['geometry']) for i in(4845151,5079878)]
isl=stitch([m for m in pw['members'] if m['role']=='inner'])
lakes=[ll(e['geometry']) for e in C if e['type']=='way' and e['tags'].get('natural')=='water' and e['id'] not in(4845151,5079878) and len(e['geometry'])>9]
WM=np.zeros((MH,MW),bool)
for r in river:WM|=raster([r])
WM&=~raster(isl)
parkE=[e for e in C if e['tags'].get('leisure') in('park','garden')]
parks=[ll(e['geometry']) for e in parkE if e['type']=='way']+[r for e in parkE if e['type']=='relation' for r in stitch([m for m in e['members'] if m['role']=='outer'])]
PM=np.zeros((MH,MW),bool)
for r in parks:
    if len(r)>3:PM|=raster([r])

# ---------- buildings ----------
def num(t,k):
    m=re.match(r'[\d.]+',t.get(k,''));return float(m[0]) if m else None
items=[]
seen=set()
for e in B+[e for e in C if 'building' in e['tags']]:
    if e['id'] in seen or e['id'] in SKIP:continue
    seen.add(e['id'])
    if e['type']=='way':rs=[ll(e['geometry'])]
    elif e['tags'].get('type')=='building':continue
    else:rs=stitch([m for m in e['members'] if m['role']=='outer'])
    for r in rs:
        r=clean(r)
        if len(r)>=3 and abs(area(r))>25:items.append((e['id'],e['tags'],r))
parts=[(i,cen(r),abs(area(r))) for i,t,r in items if 'building:part' in t]
def inside(p,x,y):
    c=False
    for i in range(len(p)):
        (x1,y1),(x2,y2)=p[i-1],p[i]
        if (y1>y)!=(y2>y) and x<x1+(y-y1)*(x2-x1)/(y2-y1):c=not c
    return c
LOOK=[];fab=Geo();BPOLY=[];stats=[]
PAL=[(.45,.40,.33),(.52,.49,.43),(.33,.28,.23),(.36,.20,.13),(.42,.42,.40),(.22,.23,.24),(.60,.58,.54),(.36,.31,.25)]
def crown(g,p,z,h,big):
    k=.42 if big else .35;g.prism(scale(p,k),z-.5,z+h,CONC)
for i,t,p in items:
    A=abs(area(p));lv=num(t,'building:levels');b=t.get('building','')
    res=b in('residential','apartments','house','hotel','terrace','dormitory','detached') or t.get('building:part') in('residential','apartments')
    h=HEIGHT.get(i) or num(t,'height') or (lv*3.05+3 if lv and res else lv*3.4+2 if lv else None)
    src='published' if i in HEIGHT else 'osm height' if num(t,'height') else 'osm levels' if lv else 'assumed'
    if h is None:h=5 if b in('house','detached') or A<220 else random.choice((6,7.5,9,11))
    if 'building:part' not in t and i not in HEIGHT and i not in STY and any(a<A*1.05 and j!=i and inside(p,*c) for j,c,a in parts):h=min(h,14)  # outline becomes a podium
    ml=num(t,'min_height') or 0
    BPOLY.append(p);zb=base(p);z=gz(p)
    if i in STY:mat,w,gl=st(i)
    else:
        rr=random.Random(i);w=rr.choice(PAL if h<30 else [q for k,q in enumerate(PAL) if k!=3]);w=tuple(max(.04,c+rr.uniform(-.06,.06)) for c in w);gl=rr.choice([(.05,.07,.09),(.04,.09,.12),(.07,.07,.07)])
        mat=MAT['house' if h<9 else 'resi' if res else rr.choice(['band','punch','fins','curtain'])]
    if i in(1137999174,147704624,219386986,146856851):continue
    dk=math.hypot(cen(p)[0]+1214,cen(p)[1]+458)
    if dk<260 and src=='assumed':h=min(h,5);LOOK.append((i,t.get('name'),round(dk),round(z+h,1)))
    if i in(51138420,51138412): # stand 20-60 m in front of the solved lookout camera; render_views.py hides them for the REF view only
        g=Geo();g.prism(p,zb,z+(4 if i==51138420 else 1.5),CONC,vbase=z);o=g.obj(t['name'],'02 Towers');o['hide_in_ref']=1;continue
    if h>=45 or i in NAMES:
        big=A>900;full=h
        if i==121815237: # tower only: photos show the mapped outline's west ~15 m is podium
            g=Geo();g.prism(p,zb,z+14,mat,w,gl,vbase=z);p=clean([(192,80),(183,57),(170,61),(133,75.3),(142,98.6)])
        else:g=Geo()
        if i==1126935856:p=scale(p,1.12) # balconies / facade line, from 2025 photo width
        ph={47027179:6,121659802:4,121815237:4,554591835:5,147733461:5,1134731944:4,45126357:0}.get(i,3.5 if h>50 and i not in(1205382042,563414526,469596532,500193628,744236674,744236673) else 0)
        h-=ph # published heights include roof plant
        g.prism(p,zb+ml,z+h,mat,w,gl,vbase=z)
        if i==45126357: # QV1: concrete crown band, roof plant, mast
            g.prism(scale(p,1.006),z+154,z+163,CONC);g.prism(scale(p,.985),z+163,z+163.2,CONC);c=cen(p);g.beam((c[0],c[1],z+163),(c[0],c[1],z+167),1.2,STEEL);g.beam((c[0],c[1],z+166),(c[0],c[1],z+188),.45,STEEL)
        elif i==47027179:crown(g,p,z+h,6,True) # Allendale / ANZ sign box
        elif i==469596532: # DMJC: louvre bands mid-height and crown
            for a,q in((68,76),(138,146)):g.prism(scale(p,1.004),z+a,z+q,DARK if a<100 else CONC)
        elif i==121659802:g.prism(scale(p,1.004),z+129,z+136,CONC);crown(g,p,z+h,4,True)
        elif i==121815237: # stepped sides
            g.prism(scale(p,.6),z+h-.5,z+h+4,STEEL)
        elif i==500193628:g.prism(scale(p,1.01),z+122,z+h+1.5,WHITE,cap=False)
        elif i==554591835: # deep blank parapet
            g.prism(scale(p,1.005),z+96,z+105,plain('GST parapet',(.68,.64,.57)));crown(g,p,z+h,5,True)
        elif i==147733461:g.prism(scale(p,.6),z+h-.5,z+h+5,plain('141 crown',(.60,.43,.33)))
        elif i==147392170: # pyramid roof
            c=cen(p);g.prism(p,z+h,z+h+13,WHITE,p1=scale(p,.22,c));
        elif i==1134731944:g.prism(scale(p,.5),z+h-.5,z+h+4,WHITE)
        elif i==563414526: # Equus: tapered top and mast
            g.prism(p,z+99,z+111,CONC,p1=scale(p,.45));c=cen(p);g.beam((*c,z+110),(*c,z+130),.4,WHITE)
        elif i in(744236674,744236673):g.prism(scale(p,1.004),z+h-3,z+h+.5,STEEL)
        elif h>50 and i not in(1205382042,):crown(g,p,z+h,3.5,big)
        n=NAMES.get(i) or t.get('name') or ('%s %s'%(t.get('addr:street',''),t.get('addr:housenumber',''))).strip() or 'Tower %d'%i
        o=g.obj(n,'01 Landmarks' if i in STY else '02 Towers');o['osm_id']=str(i);o['height_m']=full;o['height_source']=src;stats.append((n,full,src))
    else:fab.prism(p,zb,z+h,mat,w,gl,vbase=z)

# Perth Hub: no OSM footprint – 24 m square at published coordinates (approximate)
c=(-347,896);p=[(c[0]-12,c[1]-12),(c[0]+12,c[1]-12),(c[0]+12,c[1]+12),(c[0]-12,c[1]+12)];z=gz(p);g=Geo();g.prism(p,z-1,z+103,MAT['resi'],(.6,.6,.58),(.06,.07,.09),vbase=z);o=g.obj('Perth Hub (approx footprint)','02 Towers');o['height_m']=103;o['height_source']='published, footprint estimated'
fab.obj('City fabric','03 City fabric')

# ---- Central Park: stepped shaft, white corner tubes, V-braces, pyramidal lattice crown and spire (252.9 m)
g=Geo();m,w,gl=st(843048815);z=gz(ring(843048815));lev={843048815:226,1572358736:205,843048817:177,843048816:141,843170052:102,843048818:66}
for i,h in lev.items():
    p=ring(i);g.prism(p,z-2,z+h,m,w,gl,vbase=z);g.prism(scale(p,1.004),z+h-3,z+h,WHITE)
top=ring(843048815);sq=[(-143,342),(-114,355),(-128,384),(-157,371)];c=(-135.5,361.5)
g.prism(scale(top,1.006),z+216,z+226,WHITE);bx=ring(1133362753);g.prism(bx,z+225,z+235,STEEL)
g.prism(scale(bx,1.02),z+235,z+241,WHITE,p1=scale(bx,.12))
for q in sq:g.beam((*q,z+225),(c[0]+(q[0]-c[0])*.3,c[1]+(q[1]-c[1])*.3,z+240),.55,WHITE);g.beam((*q,z),(*q,z+226),.8,WHITE)
g.beam((*c,z+238),(*c,z+247),.9,STEEL);g.beam((*c,z+246),(*c,z+252.9),.35,STEEL)
def lerp(a,b,t):return tuple(a[k]+(b[k]-a[k])*t for k in range(len(a)))
for a,b,z1,z0 in((sq[0],sq[3],177,205),(sq[1],sq[2],141,177),(sq[0],sq[1],177,205),(sq[0],sq[1],102,141)): # V braces at the steps
    mid=lerp(a,b,.5);o=(mid[0]-c[0],mid[1]-c[1]);k=1.03
    f=lambda q:(c[0]+(q[0]-c[0])*k,c[1]+(q[1]-c[1])*k)
    g.beam((*f(a),z+z0),(*f(mid),z+z1),.6,WHITE);g.beam((*f(b),z+z0),(*f(mid),z+z1),.6,WHITE)
pp=scale(sq,1.012)
for k in(0,1,3):
    a,b=pp[k],pp[(k+1)%4];g.prism(clean([lerp(a,b,.28),lerp(a,b,.72),lerp(lerp(a,b,.72),c,.05),lerp(lerp(a,b,.28),c,.05)]),z+218.5,z+223.5,REDS)
o=g.obj('Central Park','01 Landmarks');o['height_m']=252.9;o['height_source']='published'

# ---- Brookfield Place T1 (BHP): glass shaft 204 m, exposed frame to 234 m, braced ends
g=Geo();p=ring(47027178);z=gz(p);m,w,gl=st(47027178);g.prism(p,z-2,z+204,m,w,gl,vbase=z)
for i in(1135922313,1135922314):g.prism(ring(i),z+203.5,z+208,DARK)
front=[(-252,224.5),(-220,212.5),(-211.5,209.5),(-180,197.5)];back=[(-243.5,247.5),(-217.5,245),(-191.5,236),(-170.5,220)]
nrm=(front[0][0]-front[3][0],front[0][1]-front[3][1]);L=math.hypot(*nrm);out=(-(-nrm[1])/L*-1,-nrm[0]/L*-1) # outward (south-west) unit
out=(nrm[1]/L,-nrm[0]/L);out=out if out[1]<0 else (-out[0],-out[1]);inn=(-out[0],-out[1])
front=[(x+out[0]*1.2,y+out[1]*1.2) for x,y in front]
for q in front:g.beam((*q,z),(*q,z+234),1.15,STEEL)
for a,b in((0,1),(2,3)):
    for h in(207,216,225,233.4):g.beam((*front[a],z+h),(*front[b],z+h),.75,STEEL)
    for e in(a,b): # raked struts back to the roof
        q=front[e];r=(q[0]+inn[0]*20,q[1]+inn[1]*20);g.beam((*q,z+233.5),(*r,z+204),.95,STEEL)
        for h in(216,225):
            k=(234-h)/30;g.beam((*q,z+h),(q[0]+inn[0]*20*k,q[1]+inn[1]*20*k,z+h),.5,STEEL)
for h in range(17,204,16): # tenancy break lines every four floors
    for a,b in((0,1),(2,3)):g.beam((*front[a],z+h),(*front[b],z+h),.32,STEEL)
nw=(front[0][0]+inn[0]*25+(-1.5),front[0][1]+inn[1]*25);se=(front[3][0]+inn[0]*24+1.5,front[3][1]+inn[1]*24)
for q,r in((front[0],nw),(front[3],se)): # K-bracing on the end walls
    g.beam((*r,z),(*r,z+204),1.,STEEL);s=(204-12)/12
    for k in range(12):
        za=z+12+k*s;mid=lerp(q,r,1.);g.beam((*q,za),(*r,za+s/2),.75,STEEL);g.beam((*r,za+s/2),(*q,za+s),.75,STEEL);g.beam((*q,za),(*r,za),.45,STEEL)
a,b=lerp(front[2],front[3],.06),lerp(front[2],front[3],.94);sg=clean([a,b,(b[0]+inn[0],b[1]+inn[1]),(a[0]+inn[0],a[1]+inn[1])]);g.prism(sg,z+217.5,z+225.5,DARK)
a,b=lerp(front[2],front[3],.28),lerp(front[2],front[3],.72);a=(a[0]+out[0]*.5,a[1]+out[1]*.5);b=(b[0]+out[0]*.5,b[1]+out[1]*.5)
# BHP letters
cu=bpy.data.curves.new('BHP','FONT');cu.body='BHP';cu.size=8;cu.align_x='CENTER';cu.extrude=.25;cu.materials.append(REDS);to=bpy.data.objects.new('Sign BHP',cu);col('01 Landmarks').objects.link(to)
to.location=((a[0]+b[0])/2+out[0]*.9,(a[1]+b[1])/2+out[1]*.9,z+218.7);to.rotation_euler=(math.pi/2,0,math.atan2(b[1]-a[1],b[0]-a[0]))
o=g.obj('Brookfield Place (BHP)','01 Landmarks');o['height_m']=234.4;o['height_source']='published'

def sign(txt,at_,dirv,size,mat): # dirv = outward normal (x,y)
    cu=bpy.data.curves.new('Sign '+txt,'FONT');cu.body=txt;cu.size=size;cu.align_x='CENTER';cu.extrude=.2;cu.materials.append(mat);o=bpy.data.objects.new('Sign '+txt,cu);col('01 Landmarks').objects.link(o);o.location=at_;o.rotation_euler=(math.pi/2,0,math.atan2(dirv[1],dirv[0])+math.pi/2);return o
sign('RioTinto',(-129.2,346.8,gz(ring(843048815))+219),(.43,-.9),5.2,WHS);sign('Chevron',(112,-25.5,ground(110,-10)+119),(-.36,-.93),5,BLUES)
# ---- 108 St Georges Terrace: green glass, single raked glass roof rising ENE to a 214 m peak, white edges, mast
g=Geo();p=ring(47027341);z=gz(p);m,w,gl=st(47027341);d=(math.sin(math.radians(65)),math.cos(math.radians(65)));s=[x*d[0]+y*d[1] for x,y in p];lo,hi=min(s),max(s)
zt=[z+214-42*(hi-k)/(hi-lo) for k in s];g.prism(p,z-2,zt,m,w,gl,vbase=z,top=TGLASS)
k=s.index(hi);pk=p[k];cc=cen(p)
from mathutils.geometry import convex_hull_2d
hl=clean([p[i] for i in convex_hull_2d([Vector(q) for q in p])]);zr=lambda q:z+214-42*(hi-(q[0]*d[0]+q[1]*d[1]))/(hi-lo)
def runto(q):return (q[0]*d[0]+q[1]*d[1]-lo)/(hi-lo)
for a_,b_ in zip(hl,hl[1:]+hl[:1]):
    if runto(a_)>.35 or runto(b_)>.35:g.beam((*a_,zr(a_)+.3),(*b_,zr(b_)+.3),.7,WHITE)
for q in hl: # white concrete spine either side of the peak corner
    if runto(q)>.86:
        for t in(0,.08,.16):e=lerp(q,cc,t*.2);g.beam((*e,z),(*e,zr(e)),1.1,WHITE)
for t in np.arange(.1,1,.1): # stepped terraces in the raking roof
    pt=[lerp(a_,b_,(t-runto(a_))/(runto(b_)-runto(a_))) for a_,b_ in zip(hl,hl[1:]+hl[:1]) if (runto(a_)-t)*(runto(b_)-t)<0]
    if len(pt)==2:g.beam((*pt[0],zr(pt[0])),(*pt[1],zr(pt[1])),.8,TGLASS)
mx=lerp(pk,cc,.12);g.beam((*mx,z+208),(*mx,z+226),.7,WHITE);g.beam((*mx,z+224),(*mx,z+243),.28,STEEL)
o=g.obj('108 St Georges Terrace','01 Landmarks');o['height_m']=214;o['height_source']='published; mast from photo'

# ---- 221 St Georges Tce (chamfered, dark reveal)
g=Geo();p=ring(553885281);z=gz(p);m,w,gl=st(553885281);g.prism(p,z-2,z+105,m,w,gl,vbase=z);g.prism(scale(p,1.004),z+99,z+105.5,CONC);g.prism(scale(p,.45),z+105,z+110,CONC);g.obj('221 St Georges Tce (Forrest Centre)','01 Landmarks')['height_m']=110

# ---- 240 St Georges Tce: stepped roof with projecting visor
g=Geo();p=ring(146856851);z=gz(p);m,w,gl=st(146856851);g.prism(p,z-2,z+111,m,w,gl,vbase=z);q=[(-519,460),(-476,444),(-468,466),(-511,482)];q=clean(q);g.prism(q,z+110,z+122,DARK);g.prism(scale(q,1.04),z+123.5,z+126,WHITE)
for a in q:g.beam((*a,z+122),(*a,z+124),.5,STEEL)
g.prism(clean([(-474,464),(-452,470),(-455,480),(-500,497),(-506,484)]),z+110,z+119,CONC);o=g.obj('240 St Georges Terrace','01 Landmarks');o['height_m']=126;o['height_source']='photo-derived (published 137 does not fit photos)'

# ---- Mia Yellagonga T3: waisted "hourglass" cylinder, 141 m
g=Geo();p=ring(1137999174);z=gz(p);c=cen(p);m,w,gl=st(1137999174);R0=sum(math.dist(c,a) for a in p)/len(p);pr=None;N=24
for k in range(13):
    t=k/12;r=R0*(1.10-.20*math.sin(math.pi*min(1,t*1.12))+(.06*t));ringk=circ(c,r,40)
    if pr:g.prism(pr[0],z+pr[1],z+136*t,m,w,gl,p1=ringk,cap=k==12,vbase=z)
    pr=(ringk,136*t)
g.prism(circ(c,R0*.98,40),z+136,z+141,DARK);g.prism(circ(c,R0*1.12,40),z+137.5,z+139,WHITE);g.obj('Mia Yellagonga T3','01 Landmarks')['height_m']=141

# ---- Bell Tower: glass spire (82.5 m) between copper sails
g=Geo();c=(118,-216);z=ground(*c)+1;g.prism(circ(c,13,24),z-2,z+7,MAT['curtain'],(.3,.3,.3),(.05,.1,.1));sp=circ(c,6.2,6);g.prism(sp,z+6,z+40,TGLASS,p1=circ(c,4.0,6));g.prism(circ(c,4.0,6),z+40,z+82.5,TGLASS,p1=circ(c,.25,6))
for sgn,a0 in((1,.3),(-1,.3+math.pi)):
    for q in range(7): # sail shells: vertical strips, taller towards the spire
        a=a0+(q-3)*.33;b=a+.33;h=30-abs(q-3)*5.5
        P=lambda an,r:(c[0]+r*math.cos(an),c[1]+r*math.sin(an));g.prism(clean([P(a,14),P(b,14),P(b,13.4),P(a,13.4)]),z,z+h,COPPER,p1=clean([P(a,8),P(b,8),P(b,7.4),P(a,7.4)]))
g.obj('The Bell Tower','01 Landmarks')['height_m']=82.5

# ---- Convention Centre: low, long, gently arched metal roof
g=Geo();p=ring(219386986);z=gz(p);xs=[a for a,_ in p];x0,x1=min(xs),max(xs);m,w,gl=st(219386986);zt=[z+14+8.8*math.sin(math.pi*(.12+.76*(x-x0)/(x1-x0))) for x,_ in p];g.prism(p,z-2,zt,m,w,gl,top=plain('PCEC roof',(.62,.63,.64),.35,.4));g.obj('Perth Convention Centre','01 Landmarks')

# ---- Elizabeth Quay Bridge arches + Spanda
def arch(g,a,b,h,lean,r,mat,n=26):
    P=[]
    for k in range(n+1):
        t=k/n;s=4*t*(1-t);P.append((a[0]+(b[0]-a[0])*t+lean[0]*s,a[1]+(b[1]-a[1])*t+lean[1]*s,2.5+h*(1-(2*t-1)**2)))
    for q,s in zip(P,P[1:]):g.beam(q,s,r,mat)
    return P
g=Geo();dk=[(-172,-243),(-150,-262),(-122,-270),(-94,-262),(-70,-243)]
A1=arch(g,(-166,-250),(-121,-266),20,(2,-7),.8,WHITE);A2=arch(g,(-121,-266),(-76,-250),20,(-2,7),.8,WHITE)
for a,b in zip(dk,dk[1:]):
    n=Vector((b[1]-a[1],a[0]-b[0])).normalized()*2.5;g.prism(clean([(a[0]+n[0],a[1]+n[1]),(b[0]+n[0],b[1]+n[1]),(b[0]-n[0],b[1]-n[1]),(a[0]-n[0],a[1]-n[1])]),3.2,4.2,CONC)
for P in(A1,A2):
    for k in range(4,24,3):
        q=P[k];d=min(((dx,dy) for a,b in zip(dk,dk[1:]) for t in(0,.25,.5,.75,1) for dx,dy in[lerp(a,b,t)]),key=lambda e:math.dist(e,q[:2]));g.beam(q,(*d,4),.09,STEEL)
g.obj('Elizabeth Quay Bridge','05 Roads and bridges')
g=Geo();c=(18,-58);z=ground(*c)
for k,(rw,h) in enumerate(((9,29),(7,24),(5,19),(3.4,14))):
    P=[(c[0]+rw*math.sin(a)*1.0,c[1]+k*1.2,z+h/2-h/2*math.cos(a)) for a in np.linspace(0,2*math.pi,33)]
    for a,b in zip(P,P[1:]):g.beam(a,b,.32,WHITE)
g.obj('Spanda sculpture','01 Landmarks')
# State War Memorial obelisk, Kings Park
g=Geo();c=cen(ring(51138412));z=ground(*c)+1.5;g.prism(circ(c,1.6,4),z-1,z+16,CONC,p1=circ(c,1.1,4));g.prism(circ(c,1.1,4),z+16,z+18,CONC,p1=circ(c,.05,4));g.obj('State War Memorial obelisk','01 Landmarks')['hide_in_ref']=1

# ---------- terrain ----------
BB=(-5200,-6200,5200,3600);DOM=[(BB[0],BB[1]),(BB[2],BB[1]),(BB[2],BB[3]),(BB[0],BB[3])]
def clipwalk(r): # drop vertices outside a slightly larger window by clamping
    return [(min(max(x,BB[0]-50),BB[2]+50),min(max(y,BB[1]-50),BB[3]+50)) for x,y in r]
V2=[];E2=[]
def addring(r):
    r=clean(clipwalk(r),1.);o=len(V2);V2.extend(r);E2.extend((o+i,o+(i+1)%len(r)) for i in range(len(r)))
addring(DOM)
for r in river+isl+lakes:addring(r)
for x in np.arange(-2880,3380,30):
    for y in np.arange(-3680,1680,30):V2.append((x+.1,y+.1))
for x in np.arange(-5100,5150,150):
    for y in np.arange(-6100,3550,150):
        if not(-2880<x<3380 and -3680<y<1680):V2.append((x+.1,y+.1))
cv,ce,cf,*_=delaunay_2d_cdt([Vector(v) for v in V2],E2,[],0,.01)
def pip(polys,P):
    r=np.zeros(len(P),bool)
    for p in polys:
        a=np.array(p);x1,y1=a[:,0],a[:,1];x2,y2=np.roll(x1,-1),np.roll(y1,-1);k=np.flatnonzero((P[:,0]>=x1.min())&(P[:,0]<=x1.max())&(P[:,1]>=y1.min())&(P[:,1]<=y1.max()))
        if not len(k):continue
        ins=np.zeros(len(k),bool)
        for i in range(len(a)):
            if y1[i]==y2[i]:continue
            c=((y1[i]>P[k,1])!=(y2[i]>P[k,1]))&(P[k,0]<x1[i]+(P[k,1]-y1[i])*(x2[i]-x1[i])/(y2[i]-y1[i]));ins^=c
        r[k]|=ins
    return r
cv=np.array([tuple(v) for v in cv]);cf=[f for f in cf if len(f)==3];FC=np.array([cv[list(f)].mean(0) for f in cf])
wat=(pip(river,FC)&~pip(isl,FC))|pip(lakes,FC);out_=(FC[:,0]<BB[0])|(FC[:,0]>BB[2])|(FC[:,1]<BB[1])|(FC[:,1]>BB[3]);land=~wat&~out_
F=[f for f,k in zip(cf,land) if k];fc=FC[land]
Z=np.array([ground(x,y) for x,y in cv]);Vt=[(x,y,z) for (x,y),z in zip(cv,Z)]
cnt={}
for f in F:
    for a,b in zip(f,f[1:]+f[:1]) if isinstance(f,list) else zip(f,tuple(f[1:])+tuple(f[:1])):cnt[(a,b)]=1
lakeV=pip([[(x,y) for x,y in r] for r in lakes],cv)
Fw=[];n0=len(Vt);low={}
for a,b in list(cnt): # quay / bank skirt down into the water
    if (b,a) not in cnt:
        for q in(a,b):
            if q not in low:low[q]=len(Vt);Vt.append((cv[q][0],cv[q][1],-3))
        Fw.append((a,low[a],low[b],b))
prk=pip([r for r in parks if len(r)>3],fc)
prk|=(fc[:,0]>-1500)&(fc[:,0]<-330)&(fc[:,1]>-900)&(fc[:,1]<20) # landscaped Narrows Interchange / foreshore verges
GRASS=G('Park grass');nz=GRASS.n('TexNoise');nz.inputs['Scale'].default_value=.03;geo=GRASS.n('NewGeometry');GRASS.l(geo.outputs['Position'],nz.inputs['Vector']);GRASS.l(GRASS.mix(nz.outputs[0],(.055,.085,.022),(.12,.13,.045)),GRASS.p.inputs['Base Color']);GRASS.p.inputs['Roughness'].default_value=.9
URB=G('Urban ground');nz=URB.n('TexNoise');nz.inputs['Scale'].default_value=.02;geo=URB.n('NewGeometry');URB.l(geo.outputs['Position'],nz.inputs['Vector']);URB.l(URB.mix(nz.outputs[0],(.10,.105,.075),(.25,.23,.20)),URB.p.inputs['Base Color']);URB.p.inputs['Roughness'].default_value=.9
o=mesh_obj('Land',Vt,[tuple(f) for f in F]+Fw,[URB.m,GRASS.m,CONC],'04 Terrain and river',[1 if k else 0 for k in prk]+[2]*len(Fw))
W=G('Swan River');W.p.inputs['Base Color'].default_value=(.018,.045,.062,1);W.p.inputs['Roughness'].default_value=.06;W.p.inputs['IOR'].default_value=1.333
geo=W.n('NewGeometry');mp=W.n('Mapping');mp.inputs['Scale'].default_value=(.35,1.,1);mp.inputs['Rotation'].default_value=(0,0,.35);W.l(geo.outputs['Position'],mp.inputs[0])
n1=W.n('TexNoise');n1.inputs['Scale'].default_value=.42;n1.inputs['Detail'].default_value=5;W.l(mp.outputs[0],n1.inputs['Vector']);n2=W.n('TexNoise');n2.inputs['Scale'].default_value=.05;W.l(mp.outputs[0],n2.inputs['Vector'])
bp=W.n('Bump');bp.name='WaterBump';bp.inputs['Strength'].default_value=.5;bp.inputs['Distance'].default_value=.5;W.l(W.math('ADD',n1.outputs[0],n2.outputs[0]),bp.inputs['Height']);W.l(bp.outputs[0],W.p.inputs['Normal'])
mesh_obj('Swan River',[(-30000,-30000,0),(30000,-30000,0),(30000,30000,0),(-30000,30000,0)],[(0,1,2,3)],[W.m],'04 Terrain and river')
# outer land beyond the detailed area (north / east / west / south) and the Darling Scarp on the eastern horizon
v=[];f=[]
for x0,y0,x1,y1 in((-30000,3600,40000,40000),(5200,-30000,40000,3600),(-30000,-30000,-9000,3600),(-9000,-30000,5200,-9500)):
    o_=len(v);v+=[(x0,y0,6),(x1,y0,6),(x1,y1,6),(x0,y1,6)];f.append((o_,o_+1,o_+2,o_+3))
mesh_obj('Outer land',v,f,[plain('Outer suburbs',(.13,.14,.10),.95)],'04 Terrain and river')
v=[];f=[];ys=np.arange(-30000,40001,1000)
for k,y in enumerate(ys):
    h=240+45*math.sin(y*.0007)+30*math.sin(y*.0019+1);v+=[(22000,y,0),(25000,y,h),(34000,y,h*.95)]
    if k:a=3*k;f+=[(a-3,a,a+1,a-2),(a-2,a+1,a+2,a-1)]
mesh_obj('Darling Scarp (horizon)',v,f,[plain('Scarp',(.07,.09,.08),1)],'04 Terrain and river')

# ---------- roads, bridges, jetties ----------
WID={'motorway':14,'trunk':13,'primary':11,'secondary':10,'tertiary':9,'residential':7,'unclassified':7,'pedestrian':6,'motorway_link':7};rd=Geo();br=Geo();RP=[]
for e in C:
    t=e['tags'];hw=t.get('highway')
    if hw not in WID or 'geometry' not in e or t.get('tunnel') or t.get('area')=='yes':continue
    p=ll(e['geometry']);wd=WID[hw]/2;q=[p[0]]
    for a,b in zip(p,p[1:]):
        n=max(1,int(math.dist(a,b)/25));q+=[lerp(a,b,k/n) for k in range(1,n+1)]
    bridge=t.get('bridge') and t.get('bridge')!='no';z0=ground(*q[0])+.6;z1=ground(*q[-1])+.6;L=len(q)-1
    overw=bridge and any(at(WM,*a) for a in q);G_=br if bridge else rd;lft=[];rgt=[]
    for k,a in enumerate(q):
        A=q[max(k-1,0)];Bq=q[min(k+1,L)];d=math.dist(A,Bq) or 1;nx,ny=(Bq[1]-A[1])/d*wd,-(Bq[0]-A[0])/d*wd
        zz=ground(*a)+.45 if not bridge else max(z0+(z1-z0)*k/max(L,1),ground(*a)+.5,(7.5+2.0*math.sin(math.pi*k/max(L,1))) if overw else ground(*a)+4.5)
        lft.append((a[0]-nx,a[1]-ny,zz));rgt.append((a[0]+nx,a[1]+ny,zz))
        if hw!='pedestrian' and not bridge and k%1==0:RP.append((a,(nx/wd,ny/wd),wd,hw))
    o_=len(G_.V);th=1.6 if bridge else 0
    for a,b in zip(lft,rgt):G_.V+=[a,b]+([(a[0],a[1],a[2]-th),(b[0],b[1],b[2]-th)] if bridge else [])
    s=4 if bridge else 2
    for k in range(L):
        i=o_+k*s;j=i+s;G_.face((i,i+1,j+1,j),[(0,0)]*4,ASPH,(1,1,1),(1,1,1))
        if bridge:
            for fa in((i,j,j+2,i+2),(i+1,i+3,j+3,j+1),(i+2,j+2,j+3,i+3)):G_.face(fa,[(0,0)]*4,CONC,(1,1,1),(1,1,1))
            if overw and k%2==0 and at(WM,*q[k]):x,y=q[k];G_.prism([(x-wd*.6,y-1),(x+wd*.6,y-1),(x+wd*.6,y+1),(x-wd*.6,y+1)],-3,lft[k][2]-th,CONC)
for e in C:
    if e['tags'].get('man_made')=='pier' and 'geometry' in e:
        p=ll(e['geometry'])
        if p[0]==p[-1] and len(p)>4:br.prism(clean(p),.4,1.5,CONC)
        else:
            for a,b in zip(p,p[1:]):
                d=math.dist(a,b)
                if d>.5:n=((b[1]-a[1])/d*1.5,-(b[0]-a[0])/d*1.5);br.prism(clean([(a[0]+n[0],a[1]+n[1]),(b[0]+n[0],b[1]+n[1]),(b[0]-n[0],b[1]-n[1]),(a[0]-n[0],a[1]-n[1])]),.6,1.4,CONC)
rd.obj('Roads','05 Roads and bridges');br.obj('Bridges and jetties','05 Roads and bridges')

LAMP=G('Street lamp');LAMP.p.inputs['Base Color'].default_value=(.08,.08,.08,1);ng=LAMP.n('Group');ng.node_tree=night;LAMP.l(LAMP.math('MULTIPLY',ng.outputs[0],45.),LAMP.p.inputs['Emission Strength']);LAMP.p.inputs['Emission Color'].default_value=(1,.55,.2,1)
lv_=[];lf=[]
for k,(a,n,wd,hw) in enumerate(RP):
    if k%2 or not(-1500<a[0]<2600 and -900<a[1]<450) or hw=='residential' or at(WM,a[0]+n[0]*(wd+1),a[1]+n[1]*(wd+1)):continue
    x,y=a[0]+n[0]*(wd+1),a[1]+n[1]*(wd+1);z=ground(x,y)+8;o_=len(lv_);q=.35;lv_+=[(x+q,y,z),(x,y+q,z),(x-q,y,z),(x,y-q,z),(x,y,z+q),(x,y,z-q)]
    lf+=[tuple(o_+c for c in f) for f in((0,1,4),(1,2,4),(2,3,4),(3,0,4),(1,0,5),(2,1,5),(3,2,5),(0,3,5))]
mesh_obj('Street lamps',lv_,lf,[LAMP.m],'05 Roads and bridges')
# ---------- trees ----------
BM=raster([p for p in BPOLY[:0]])
for p in BPOLY:BM|=raster([p])
RM=np.zeros((MH,MW),bool)
for a,n,wd,_ in RP:
    for dx in(-5,0,5):
        for dy in(-5,0,5):
            i,j=int((a[0]+dx-MX0)/MS),int((a[1]+dy-MY0)/MS)
            if 0<=i<MW and 0<=j<MH:RM[j,i]=True
FIT=json.load(open(R+'references/camera_fits.json'));kp=FIT['kingspark_2019'];pts=[]
free=PM&~WM&~BM&~RM;jj,ii=np.nonzero(free);dens=np.where((ii*MS+MX0)<-700,.16,.085);pick=rng.random(len(ii))<dens
for i,j in zip(ii[pick],jj[pick]):pts.append((MX0+(i+rng.random())*MS,MY0+(j+rng.random())*MS))
for a,n,wd,hw in RP:
    for s in(-1,1):
        if rng.random()<.5:x,y=a[0]+n[0]*(wd+4)*s,a[1]+n[1]*(wd+4)*s;(not at(BM,x,y) and not at(WM,x,y)) and pts.append((x,y))
fwd=(math.sin(kp['az']),math.cos(kp['az']));pts2=[]
for x,y in pts:
    dx,dy=x-kp['x'],y-kp['y'];d=math.hypot(dx,dy)
    if d<230 and dx*fwd[0]+dy*fwd[1]>-20:continue # keep the lookout's cleared sightline
    if at(WM,x,y) or at(WM,x+6,y) or at(WM,x-6,y) or at(WM,x,y-6):continue
    pts2.append((x,y))
LEAF=[]
for k,c in enumerate(((.045,.075,.018),(.075,.10,.025),(.06,.07,.03))):
    g=G('Foliage %d'%k);oi=g.n('ObjectInfo');n=g.n('TexNoise');n.inputs['Scale'].default_value=2.5;g.l(g.mix(n.outputs[0],tuple(a*.5 for a in c),tuple(a*1.5 for a in c)),g.p.inputs['Base Color']);g.p.inputs['Roughness'].default_value=.95;LEAF.append(g.m)
import bmesh
for k in range(9):
    sel=pts2[k::9];h=(6,8,10,7,12,9,14,8,11)[k];bm=bmesh.new()
    for q in range(3+k%3):
        r=bmesh.ops.create_icosphere(bm,subdivisions=2,radius=1);c=Vector((random.uniform(-.35,.35),random.uniform(-.35,.35),random.uniform(.5,.85)))*h
        for v in r['verts']:v.co=Vector((v.co.x*h*.36,v.co.y*h*.36,v.co.z*h*.28))*random.uniform(.82,1.12)+c
    r=bmesh.ops.create_cone(bm,segments=6,radius1=h*.035,radius2=h*.02,depth=h*.6)
    for v in r['verts']:v.co.z+=h*.3
    me=bpy.data.meshes.new('Tree %d'%k);bm.to_mesh(me);bm.free();me.materials.append(LEAF[k%3]);t=bpy.data.objects.new('Tree %d'%k,me)
    inst=mesh_obj('Tree scatter %d'%k,[(x,y,ground(x,y)-.2) for x,y in sel],[],[],'06 Trees');col('06 Trees').objects.link(t);t.parent=inst;inst.instance_type='VERTS';inst.show_instancer_for_render=False

# ---------- cameras & light ----------
def cam(n,x,y,z,az,lens=None,shift=0,pitch=0,cyl=None,res=None):
    c=bpy.data.cameras.new(n);o=bpy.data.objects.new(n,c);col('07 Cameras and light').objects.link(o);o.location=(x,y,z);o.rotation_euler=(math.pi/2+pitch,0,-az);c.clip_end=80000;c.clip_start=1
    if lens:c.lens=lens
    c.shift_y=shift
    if cyl:
        c.type='PANO';c.panorama_type='CENTRAL_CYLINDRICAL';c.central_cylindrical_range_u_min,c.central_cylindrical_range_u_max,c.central_cylindrical_range_v_min,c.central_cylindrical_range_v_max=cyl;c.central_cylindrical_radius=1
    if res:o['res_x'],o['res_y']=res
    return o
f=FIT['skyline_2024-01'];day=cam('REF South Perth ferry 2024-01',f['x'],f['y'],4.5,f['az'],f['f']/1920*36,(549-411.5)/1920,res=(1920,823))
f=kp;hz=378;cam('REF Kings Park 2019 (cylindrical)',f['x'],f['y'],59,f['az'],cyl=(-1288/f['f'],1288/f['f'],-(619-hz)/f['f'],hz/f['f']),res=(2576,619))
f=FIT['cbd_2025-07'];cam('REF South Perth foreshore 2025-07 (cylindrical)',f['x'],f['y'],3.5,f['az'],cyl=(-1288/f['f'],1288/f['f'],-(930-546)/f['f'],546/f['f']),res=(2576,930))
cam('HERO South Perth wide',-150,-1330,6,math.radians(9),36,.09,res=(1920,1080))
cam('HERO Kings Park',kp['x']+85*math.sin(kp['az']),kp['y']+85*math.cos(kp['az']),62,math.radians(60),25,-.01,res=(1920,1080))
cam('AERIAL from south',-350,-1900,620,math.radians(9),30,0,math.radians(-11),res=(1920,1080))
S.camera=day
w=bpy.data.worlds.new('Perth sky');S.world=w
if not w.node_tree:w.use_nodes=True
t=w.node_tree;bg=next(n for n in t.nodes if n.type=='BACKGROUND');sky=t.nodes.new('ShaderNodeTexSky');sky.name='Sky';sky.sky_type='MULTIPLE_SCATTERING';sky.sun_elevation=math.radians(9);sky.sun_rotation=math.radians(252);sky.sun_disc=True;sky.sun_intensity=.6;sky.air_density=1.;sky.aerosol_density=.35
t.links.new(sky.outputs[0],bg.inputs[0]);bg.inputs[1].default_value=.095
S.render.engine='CYCLES';S.cycles.samples=96;S.cycles.use_denoising=True;S.cycles.device='GPU';S.view_settings.view_transform='AgX';S.view_settings.look='AgX - Medium High Contrast';S.render.resolution_x,S.render.resolution_y=1920,823
tx=bpy.data.texts.new('README');tx.write('1 unit = 1 m, +Y north, origin 31.957S 115.857E. Built by scripts/build_perth.py; see HANDOFF.md.\nMap data (c) OpenStreetMap contributors, ODbL.\nNight lights: node group NIGHT > NightValue (0 day, about 0.4 night).')
bpy.ops.wm.save_as_mainfile(filepath=OUT,compress=True)
print('near lookout',LOOK)
print('BUILT objects',len(bpy.data.objects),'tris~',sum(len(m.polygons) for m in bpy.data.meshes),'trees',len(pts2),'roads',len(RP))
for s in sorted(stats,key=lambda s:-s[1])[:60]:print('%-45s %6.1f %s'%s)
