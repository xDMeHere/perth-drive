"""Game-ready Perth: chunked meshes, baked textures, connected roads with real ramps, low-poly trees, collision, metadata.
Run:  blender -b "Perth Skyline - accurate.blend" -P scripts/build_game_map.py
Reads the accurate .blend, never saves over it. Writes "Perth Skyline - game map.blend" and game/export/*."""
import bpy,json,math,os,random,heapq,time
import numpy as np
from collections import defaultdict
from mathutils import Vector
from mathutils.kdtree import KDTree
from mathutils.geometry import delaunay_2d_cdt
T0=time.time()
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
SRC=open(R+'scripts/build_perth.py').read()
exec(SRC.split('# ---------- scene & materials')[0])               # data loading, ground(), HEIGHT, STY, ring(), clean()...
exec('class _S:pass\n'+SRC[SRC.index('# ---------- masks (5 m)'):SRC.index('# ---------- buildings ----------')])  # raster(), WM, PM, river, isl, lakes, parks
OUT=R+'game/export/';TEX=R+'game/textures/'
PB=(-1500.,-1000.,2000.,1250.)      # playable rectangle (m)
SOUTH=(-2000.,-12500.,5500.,-1000.) # built by build_south.py
exec(open(R+'scripts/road_surface.py').read());exec(open(R+'scripts/road_curve.py').read()) # bend(): smooth curves through the surveyed points
CH=500.                              # chunk size (m)
rnd=random.Random(11)
def inpb(x,y,m=0):return PB[0]-m<=x<=PB[2]+m and PB[1]-m<=y<=PB[3]+m
def chunk(x,y):return '%d_%d'%(int((min(max(x,PB[0]),PB[2]-1)-PB[0])//CH),int((min(max(y,PB[1]),PB[3]-1)-PB[1])//CH))
def lerp(a,b,t):return tuple(p+(q-p)*t for p,q in zip(a,b))

# ================= roads: one connected network =================
DEFW={'motorway':14,'trunk':13,'primary':11,'secondary':10,'tertiary':9,'residential':7,'unclassified':7,'pedestrian':6}
RANK={'pedestrian':0,'residential':1,'unclassified':1,'tertiary':2,'secondary':3,'primary':4,'trunk':5,'motorway':6}
STEP=6.;P=[];Zr=[];adj=defaultdict(list);key={};ways=[]
def node(k,x,y):
    if k not in key:key[k]=len(P);P.append((x,y));Zr.append(ground(x,y)+.25)
    return key[k]
for e in C:
    t=e['tags'];hw=t.get('highway')
    if not hw or 'geometry' not in e or t.get('tunnel') or t.get('area')=='yes':continue
    cl=hw.replace('_link','')
    if cl not in DEFW:continue
    try:ln=int(t.get('lanes','0').split(';')[0])
    except ValueError:ln=0
    if not ln:ln=1 if hw.endswith('_link') else 2
    w=(max(ln*3.4+.8,4.6) if 'lanes' in t or hw.endswith('_link') else DEFW[cl])/2
    g=ll(e['geometry']);ids=e['nodes'];run=[];runs=[]
    def push(k,x,y):
        global run
        if inpb(x,y):
            n=node(k,x,y)
            if not run or run[-1]!=n:run.append(n)
        else:
            if len(run)>1:runs.append(run)
            run=[]
    push(ids[0],*g[0])
    for i in range(1,len(g)):
        n=max(1,math.ceil(math.dist(g[i-1],g[i])/STEP))
        for k in range(1,n):push((e['id'],i,k),*bend(g,i,k/n))
        push(ids[i],*g[i])
    if len(run)>1:runs.append(run)
    for r in runs:ways.append(dict(n=r,w=w,lanes=max(1,min(ln,4)),cls=cl,hw=hw,bridge=t.get('bridge','no')!='no',layer=int(t.get('layer','1' if t.get('bridge','no')!='no' else '0')),oneway=t.get('oneway')=='yes' or cl=='motorway',name=t.get('name','')))
for W_ in ways:
    for a,b in zip(W_['n'],W_['n'][1:]):
        d=math.dist(P[a],P[b]);adj[a].append((b,d));adj[b].append((a,d))
_k=KDTree(len(P));[_k.insert((*p,0),i) for i,p in enumerate(P)];_k.balance();_BR={n for W_ in ways if W_['bridge'] for n in W_['n'][1:-1]}
NEAR=[[] if i in _BR else [j for c,j,d in _k.find_range((*P[i],0),9) if j!=i and j not in _BR] for i in range(len(P))] # neighbouring lanes at grade share a level
for _ in range(15):Zr=[.35*Zr[i]+.65*sum(Zr[j] for j in NEAR[i])/len(NEAR[i]) if NEAR[i] else Zr[i] for i in range(len(P))]
for _ in range(25): # smooth survey noise along the network
    Zr=[.4*Zr[i]+.6*sum(Zr[j]/max(d,.3) for j,d in adj[i])/sum(1/max(d,.3) for j,d in adj[i]) if adj[i] else Zr[i] for i in range(len(P))]
Zr=[max(z,1.75) for z in Zr];BASE=list(Zr)
# grade separation
cell=defaultdict(list)
for wi,W_ in enumerate(ways):
    for a,b in zip(W_['n'],W_['n'][1:]):
        m=lerp(P[a],P[b],.5);cell[(int(m[0]//12),int(m[1]//12))].append((wi,a,b))
def cross(p,q,r,s):
    d=(q[0]-p[0])*(s[1]-r[1])-(q[1]-p[1])*(s[0]-r[0])
    if abs(d)<1e-9:return False
    t=((r[0]-p[0])*(s[1]-r[1])-(r[1]-p[1])*(s[0]-r[0]))/d;u=((r[0]-p[0])*(q[1]-p[1])-(r[1]-p[1])*(q[0]-p[0]))/d
    return 0<=t<=1 and 0<=u<=1
XING=[]
for wi,W_ in enumerate(ways):
    if not W_['bridge']:continue
    for a,b in zip(W_['n'],W_['n'][1:]):
        m=lerp(P[a],P[b],.5);cx,cy=int(m[0]//12),int(m[1]//12)
        for i in(-1,0,1):
            for j in(-1,0,1):
                for wj,c,d in cell[(cx+i,cy+j)]:
                    if wj!=wi and ways[wj]['layer']<W_['layer'] and not{a,b}&{c,d} and cross(P[a],P[b],P[c],P[d]):XING.append((a,b,c,d,wi,ways[wj]['w']))
GR=.075
LOWR={} # nodes on a road that passes under something (within 85 m along it): never lifted by a neighbour
_h=[(0.,n) for q in XING for n in q[2:4]];heapq.heapify(_h)
while _h:
    d0,i=heapq.heappop(_h)
    if i in LOWR:continue
    LOWR[i]=d0
    for j,d in adj[i]:
        if d0+d<85 and j not in LOWR:heapq.heappush(_h,(d0+d,j))
def propagate(): # ramps: the rise above natural ground fades by GR per metre, so natural hills are left alone
    D_=[z-b for z,b in zip(Zr,BASE)];h=[(-d,i) for i,d in enumerate(D_) if d>0];heapq.heapify(h)
    while h:
        d0,i=heapq.heappop(h);d0=-d0
        if d0<D_[i]-1e-6:continue
        for j,d in adj[i]+[(j,math.dist(P[i],P[j])) for j in NEAR[i] if j not in LOWR]: # side-by-side lanes rise together, no ledges
            if D_[j]<d0-GR*d-1e-6:D_[j]=d0-GR*d;heapq.heappush(h,(-D_[j],j))
    for i,d in enumerate(D_):Zr[i]=BASE[i]+d
for W_ in ways:
    if W_['bridge']:
        for n in W_['n']:
            if at(WM,*P[n]):Zr[n]=max(Zr[n],7.8)
propagate()
for _ in range(3):
    for a,b,c,d,wi,wl in XING:
        need=max(Zr[c],Zr[d])+6.2;m=lerp(P[a],P[b],.5)
        for n in ways[wi]['n']:
            if math.dist(P[n],m)<wl+4:Zr[n]=max(Zr[n],need)
    propagate()
# round off every crest, dip and ramp end, then lift again wherever that cost headroom
_e=[(a,b,math.dist(P[a],P[b]),SIG.get(W_['cls'],13.)) for W_ in ways for a,b in zip(W_['n'],W_['n'][1:])];_ea,_eb=(np.array([q[k] for q in _e]) for k in(0,1));_ed,_es=(np.array([q[k] for q in _e]) for k in(2,3))
_na=np.array([i for i,l in enumerate(NEAR) for j in l if j>i and not(i in LOWR)^(j in LOWR)],int);_nb=np.array([j for i,l in enumerate(NEAR) for j in l if j>i and not(i in LOWR)^(j in LOWR)],int)
for _r in range(16):
    SM=settle(Zr,_ea,_eb,_ed,_es,_na,_nb);short=0
    if _r==15:break
    for a,b,c,d,wi,wl in XING:
        m=lerp(P[a],P[b],.5);need=max(SM[c],SM[d])+5.9
        for n in ways[wi]['n']:
            if math.dist(P[n],m)<wl+3 and SM[n]<need:short=max(short,need-SM[n]);Zr[n]=max(Zr[n],BASE[n]+(Zr[n]-BASE[n])+min(need-SM[n],.8)/max(1,sum(1 for q in ways[wi]['n'] if math.dist(P[q],m)<wl+3))**.5)
    print('SMOOTH pass',_r,'short of headroom by %.2f'%short)
    if short<.15:break
    propagate()
Zr=[float(z) for z in SM]
WN=np.full(len(P),0.);ONB=np.zeros(len(P),bool);GND=np.zeros(len(P),bool)
for W_ in ways:
    for n in W_['n']:WN[n]=max(WN[n],W_['w'])
    for n in(W_['n'][1:-1] if W_['bridge'] else W_['n']):(ONB if W_['bridge'] else GND)[n]=True
kd=KDTree(len(P));[kd.insert((*p,0),i) for i,p in enumerate(P)];kd.balance()
_seg=[(a,b,W_['w'],W_['bridge']) for W_ in ways for a,b in zip(W_['n'],W_['n'][1:])];SF=Surface(P,Zr,_seg);Zr=[float(z) for z in SF.at([p[0] for p in P],[p[1] for p in P],Zr)];SF=Surface(P,Zr,_seg)
def field(x,y,z0):return float(SF.at(x,y,z0)[0]) # one shared road height here, so overlapping carriageways meet without ledges; levels 2.5 m apart stay separate
def terr(x,y): # terrain shaped to the ground-level roads
    g=ground(x,y);best=None;lo=None;ws=wz=0.
    for co,i,d in kd.find_range((x,y,0),40):
        if not GND[i]:continue
        s=d-WN[i]
        if s<8:q=1/max(s,.4)**3/max(d,1);ws+=q;wz+=q*Zr[i]
        if s<2 and (lo is None or Zr[i]<lo):lo=Zr[i]
        if best is None or s<best[0]:best=(s,Zr[i])
    if lo is not None:return max(min(lo if wz/ws-lo>.5 else wz/ws,field(x,y,lo))-.13,.9)
    if ws:return max(wz/ws-.13,.9) # never cover the lower of two stacked roads
    if best and best[0]<26:t=(best[0]-8)/18;t=t*t*(3-2*t);return max((best[1]-.16)*(1-t)+g*t,.9)
    return g

# ================= scene reset (keep source meshes in memory) =================
SRCOBJ=[]
dg=bpy.context.evaluated_depsgraph_get()
for o in list(bpy.data.objects):
    if o.users_collection and o.users_collection[0].name[:2] in('01','02','03') or o.name=='Elizabeth Quay Bridge':
        me=bpy.data.meshes.new_from_object(o.evaluated_get(dg)) if o.type=='FONT' else o.data
        if o.type in('MESH','FONT'):SRCOBJ.append((o.name,o.users_collection[0].name[:2],me,o.matrix_world.copy(),float(o.get('height_m',0) or 0)))
TREES=[tuple(v.co) for o in bpy.data.objects if o.name.startswith('Tree scatter') for v in o.data.vertices]
LANDOLD=bpy.data.objects['Land'].data;SCARP=[bpy.data.objects[n].data for n in('Outer land','Darling Scarp (horizon)')]
S=bpy.context.scene
for c in list(bpy.data.collections):bpy.data.collections.remove(c)
for n in('VISUAL','COLLISION','BACKDROP','MARKERS'):c=bpy.data.collections.new(n);S.collection.children.link(c)

# ================= textures =================
srgb=lambda a:np.where(a<=.0031308,a*12.92,1.055*np.power(np.clip(a,0,1),1/2.4)-.055)
def img(name,a,data=False):
    h,w=a.shape[:2];q=np.ones((h,w,4),np.float32);q[...,:3]=a if data else srgb(a)
    i=bpy.data.images.new(name,w,h);i.colorspace_settings.name='Non-Color' if data else 'sRGB';i.pixels.foreach_set(q.ravel());i.filepath_raw=TEX+name+'.png';i.file_format='PNG';i.save()
    i=bpy.data.images.load(TEX+name+'.png',check_existing=False);i.name=name;i.colorspace_settings.name='Non-Color' if data else 'sRGB';return i
KIND={'curtain':(3.9,1.6,.16,.05,.55,.07),'band':(3.8,9,.45,.02,.4,.10),'punch':(3.7,3.2,.38,.36,.2,.12),'punchW':(3.95,7,.34,.09,.2,.12),'fins':(3.8,3.4,.12,.30,.3,.10),'resi':(3.15,4.2,.24,.12,.35,.10),'metal':(8,3,.03,.03,0,.45),'house':(3.2,4,.50,.45,.1,.2),'shop':(4.2,4,.2,.06,.3,.1)}
nr=np.random.default_rng(3);N=8;PX=64;MASK={};ORM={};CELL={}
for k,(fh,bw,sp,pi,mt,ro) in KIND.items():
    yy,xx=np.mgrid[0:N*PX,0:N*PX];fu=(xx%PX+.5)/PX;fv=(yy%PX+.5)/PX
    if k=='shop':fv=(yy+.5)/(N*PX);win=(fu>pi)&(fv>.06)&(fv<.78)   # one storey tall
    else:win=(fu>pi)&(fv>sp)
    if k=='metal':win=np.zeros_like(win)
    c=nr.random((N,N));c=c.repeat(PX,0).repeat(PX,1);MASK[k]=win;CELL[k]=c
    ORM[k]=img('orm_'+k,np.dstack([np.ones_like(fu),np.where(win,max(ro,.12),.65),np.where(win,mt*.7,0)]),True)
    lit=(c>(.76 if k in('resi','house') else .62)) if k!='shop' else np.ones_like(win)
    col_=np.array([1,.68,.36] if k in('resi','house') else [1,.86,.62]);img('night_'+k,(win&lit)[...,None]*col_*(.55+.45*c[...,None]))
def facetex(name,k,wall,glass):
    c=CELL[k][...,None];gl=np.array(glass)*(1-.3*c)+np.array(wall)*.25*c;ns=.94+.12*nr.random((N*PX,N*PX,1));return img(name,np.where(MASK[k][...,None],gl,np.array(wall)*ns))
def material(name,base=None,orm=None,rough=.8,metal=0.,color=(1,1,1),tint=True,emit=None):
    m=bpy.data.materials.new(name)
    if not m.node_tree:m.use_nodes=True
    t=m.node_tree;p=next(n for n in t.nodes if n.type=='BSDF_PRINCIPLED');p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal;p.inputs['Base Color'].default_value=(*color,1)
    if base:
        i=t.nodes.new('ShaderNodeTexImage');i.image=base;s=i.outputs[0]
        if tint:
            a=t.nodes.new('ShaderNodeVertexColor');a.layer_name='Color';x=t.nodes.new('ShaderNodeMix');x.data_type='RGBA';x.blend_type='MULTIPLY';x.inputs[0].default_value=1;t.links.new(s,x.inputs[6]);t.links.new(a.outputs[0],x.inputs[7]);s=x.outputs[2]
        t.links.new(s,p.inputs['Base Color'])
    elif tint:a=t.nodes.new('ShaderNodeVertexColor');a.layer_name='Color';t.links.new(a.outputs[0],p.inputs['Base Color'])
    if orm:
        i=t.nodes.new('ShaderNodeTexImage');i.image=orm;q=t.nodes.new('ShaderNodeSeparateColor');t.links.new(i.outputs[0],q.inputs[0]);t.links.new(q.outputs[1],p.inputs['Roughness']);t.links.new(q.outputs[2],p.inputs['Metallic'])
    if emit:p.inputs['Emission Color'].default_value=(*emit,1);p.inputs['Emission Strength'].default_value=1
    m.use_backface_culling=False;return m
def noise(n,s):
    a=np.zeros((n,n))
    for k in s:
        q=nr.random((k,k));xi=np.arange(n)*k/n;i=xi.astype(int);f=xi-i;f=f*f*(3-2*f);j=(i+1)%k;a+=(q[np.ix_(i,i)]*np.outer(1-f,1-f)+q[np.ix_(i,j)]*np.outer(1-f,f)+q[np.ix_(j,i)]*np.outer(f,1-f)+q[np.ix_(j,j)]*np.outer(f,f))
    return a/len(s)
M={}
for k in KIND:M['F_'+k]=material('Facade_'+k,facetex('facade_'+k,k,(1,1,1),(.10,.13,.16)),ORM[k])
n1=noise(512,(8,32,128,256))[...,None]
M['grass']=material('Grass',img('grass',np.array([.075,.115,.03])*(.55+.9*n1)),rough=.95,tint=False)
pv=np.array([.30,.285,.26])*(.8+.4*n1);g_=(np.mgrid[0:512,0:512]%64<2).any(0);pv[g_]*=.72
M['paving']=material('Paving',img('paving',pv),rough=.9,tint=False)
M['urban']=material('Urban',color=(.3,.29,.27),tint=False);M['plain']=material('Plain',rough=.7);M['roof']=material('Roof',img('roof',np.ones((256,256,1))*(.75+.5*noise(256,(8,64,128))[...,None])),rough=.9)
M['steel']=material('Steel',rough=.35,metal=.6);M['leaf']=material('Foliage',rough=.95);M['lamp']=material('LampHead',color=(1,.8,.5),tint=False,emit=(1,.7,.4))
M['sign']=material('Sign_red',color=(.8,.04,.03),tint=False,emit=(.9,.05,.03));M['signw']=material('Sign_white',color=(.9,.9,.9),tint=False,emit=(.6,.62,.65));M['signb']=material('Sign_blue',color=(.02,.12,.55),tint=False,emit=(.02,.12,.55))
M['water']=material('Water',rough=.08,metal=0.,color=(.02,.07,.10),tint=False)
for l in(1,2,3,4):
    a=np.array([.075,.075,.08])*(.75+.5*noise(512,(32,128,256))[...,None]);x=(np.arange(512)+.5)/512;y=(np.arange(512)+.5)/512;wd=l*3.4+.8;lw=.07/wd
    for e_ in(.35/wd,1-.35/wd):a[:,np.abs(x-e_)<lw]=.55
    for q in range(1,l):a[np.ix_(y<.27,np.abs(x-(.4+q*3.4)/wd)<lw)]=.6
    M['road%d'%l]=material('Road_%dlane'%l,img('road_%dlane'%l,a),rough=.9,tint=False)
M['asph']=material('Asphalt',img('asphalt',np.array([.075,.075,.08])*(.75+.5*noise(512,(32,128,256))[...,None])),rough=.9,tint=False)
LM={}
def lmat(k,w,g):
    q=(k,tuple(round(c,3) for c in w),tuple(round(c,3) for c in g))
    if q not in LM:n='landmark_%02d_%s'%(len(LM),k);LM[q]='L%d'%len(LM);M[LM[q]]=material('L_'+n,facetex(n,*q),ORM[k],tint=False)
    return LM[q]

# ================= accumulators =================
class Acc:
    def __init__(s):s.V=[];s.F=[];s.uv=[];s.c=[]
A=defaultdict(Acc);COLV=defaultdict(lambda:([],[]))
def add(grp,ck,mat,pts,uv=None,c=(1,1,1),col=True):
    a=A[(grp,ck,mat)];o=len(a.V);a.V+=pts;a.F.append(tuple(range(o,o+len(pts))));a.uv+=uv or [(p[0]/8,p[1]/8) for p in pts];a.c+=[c]*len(pts)
    if col and grp!='Backdrop':solid(ck,pts)
def solid(ck,pts,kind='Buildings'):v,f=COLV[(kind,ck)];o=len(v);v+=pts;f.append(tuple(range(o,o+len(pts))))
def boxz(grp,ck,mat,p,z0,z1,c=(1,1,1),col=True):
    n=len(p)
    for i in range(n):
        j=(i+1)%n;add(grp,ck,mat,[(*p[i],z0),(*p[j],z0),(*p[j],z1),(*p[i],z1)],None,c,col)
    add(grp,ck,mat,[(x,y,z1) for x,y in p],None,c,col)

# ================= buildings =================
rseg=defaultdict(list)
for W_ in ways:
    for a,b in zip(W_['n'],W_['n'][1:]):
        m=lerp(P[a],P[b],.5);rseg[(int(m[0]//25),int(m[1]//25))].append((P[a],P[b],W_['w'],max(Zr[a],Zr[b]),W_['hw']))
def openings(p,q,zb,zt):
    L=math.dist(p,q);r=[]
    if L<.5:return r
    seen=set()
    for i in range(int(min(p[0],q[0])//25)-1,int(max(p[0],q[0])//25)+2):
        for j in range(int(min(p[1],q[1])//25)-1,int(max(p[1],q[1])//25)+2):
            for a,b,w,z,hw in rseg.get((i,j),()):
                if z+5.4<zb or z>zt or (a,b) in seen or not cross(p,q,a,b):continue
                seen.add((a,b));d=(q[0]-p[0])*(b[1]-a[1])-(q[1]-p[1])*(b[0]-a[0]);t=((a[0]-p[0])*(b[1]-a[1])-(a[1]-p[1])*(b[0]-a[0]))/d;sn=max(abs(d)/(L*math.dist(a,b)),.35);h=(w+.8)/sn/L;r.append((max(0,t-h),min(1,t+h),z+5.4))
    return r
OPEN=0;shopn=0;OFF=(0,0)
AWN=[(.05,.07,.10),(.28,.05,.04),(.05,.16,.10),(.42,.40,.36),(.12,.12,.13),(.10,.17,.30),(.50,.47,.40)];nawn=0;AWX=defaultdict(int)
def awning(ck,b0,b1,s,e): # street verandah over the footpath, as on most Perth shop fronts
    global nawn
    p,q=lerp(b0,b1,s),lerp(b0,b1,e);L=math.dist(p[:2],q[:2])
    if L<5 or int(abs(p[0]*3.1+p[1]*1.7))%10>6:return
    nx,ny=(q[1]-p[1])/L,-(q[0]-p[0])/L;d=2.5;c_=((p[0]+q[0])/2,(p[1]+q[1])/2);m=(c_[0]+nx*2,c_[1]+ny*2)
    near=[(dd,WN[i],Zr[i]) for co,i,dd in kd.find_range((*m,0),18)]
    if not near or any(dd<w+.9 for dd,w,_z in near):AWX['road']+=1;return # only along streets, never over the traffic
    z=min(near)[2]+3.5
    if z<min(p[2],q[2])+1.5 or z>max(p[2],q[2])+7:AWX['height']+=1;return
    nawn+=1;c=AWN[int(abs(p[0]*1.3+p[1]*2.9))%len(AWN)];A_,B_=(p[0],p[1],z+.25),(q[0],q[1],z+.25);C_,D_=(q[0]+nx*d,q[1]+ny*d,z),(p[0]+nx*d,p[1]+ny*d,z);dn=lambda v,h:(v[0],v[1],v[2]-h)
    for f in([A_,D_,C_,B_],[dn(D_,.02),dn(A_,.3),dn(B_,.3),dn(C_,.02)],[dn(D_,.4),dn(C_,.4),C_,D_],[dn(A_,.3),dn(D_,.4),D_,A_],[dn(C_,.4),dn(B_,.3),B_,C_]):add('Buildings',ck,'plain',f,None,c if f[0]==dn(D_,.4) else (.55,.55,.53),False)
def wall(grp,ck,mat,k,pts,uv,c,zg):
    """pts: b0,b1,t1,t0 ; uv metres"""
    global OPEN,shopn
    fh,bw=KIND[k][:2];b0,b1,t1,t0=pts;ops=openings(b0[:2],b1[:2],b0[2],max(t0[2],t1[2])) if grp!='Backdrop' else []
    cuts=sorted({0.,1.}|{x for o in ops for x in o[:2]})
    for s,e in zip(cuts,cuts[1:]):
        if e-s<1e-4:continue
        lo=max([o[2] for o in ops if o[0]<=(s+e)/2<=o[1]],default=None)
        B0,B1,T1,T0=lerp(b0,b1,s),lerp(b0,b1,e),lerp(t0,t1,e),lerp(t0,t1,s);U0,U1=lerp(uv[0],uv[1],s),lerp(uv[0],uv[1],e);V1,V0=lerp(uv[3],uv[2],e),lerp(uv[3],uv[2],s)
        if lo is not None:
            OPEN+=1
            if min(T0[2],T1[2])<=lo+.3:continue
            f0=(lo-B0[2])/(T0[2]-B0[2]);f1=(lo-B1[2])/(T1[2]-B1[2]);B0,U0=lerp(B0,T0,f0),lerp(U0,V0,f0);B1,U1=lerp(B1,T1,f1),lerp(U1,V1,f1)
        elif grp!='Backdrop' and not zg:B0=(B0[0],B0[1],B0[2]-4);B1=(B1[0],B1[1],B1[2]-4);U0=(U0[0],U0[1]-4);U1=(U1[0],U1[1]-4)
        if lo is None and grp!='Backdrop' and k not in('house','metal') and U0[1]<1 and min(V0[1],V1[1])>7.5:
            shopn+=1;awning(ck,b0,b1,s,e);f0=(4.2-U0[1])/(V0[1]-U0[1]);f1=(4.2-U1[1])/(V1[1]-U1[1]);m0,m1=lerp(B0,T0,f0),lerp(B1,T1,f1)
            add(grp,ck,'F_shop',[B0,B1,m1,m0],[(a[0]/32,a[1]/4.2) for a in(U0,U1,(U1[0],4.2),(U0[0],4.2))],tuple(.35+.5*x for x in c) if c!=(1,1,1) else (.5,.5,.5));B0,B1,U0,U1=m0,m1,(U0[0],4.2),(U1[0],4.2)
        add(grp,ck,mat,[B0,B1,T1,T0],[(a[0]/(N*bw)+OFF[0]/N,a[1]/(N*fh)+OFF[1]/N) for a in(U0,U1,V1,V0)],c)
# Surveys often hold a building and its parts as separate shapes with the same walls. Where two walls share a place, only the larger is kept.
_W=[];REM={}
for name,cl,me,mw,hm in SRCOBJ:
    for f in me.polygons:
        if len(f.vertices)!=4 or not me.materials or not me.materials[f.material_index].name.startswith('Facade'):continue
        p=[tuple(mw@me.vertices[i].co) for i in f.vertices];L=math.dist(p[0][:2],p[1][:2])
        if L<1 or abs(p[0][2]-p[1][2])>.3 or abs(p[2][2]-p[3][2])>.3 or math.dist(p[0][:2],p[3][:2])>.1 or p[3][2]-p[0][2]<1:continue
        _W.append((L*(p[3][2]-p[0][2]),name,f.index,p[0],p[1],p[0][2],p[3][2],L))
_W.sort(key=lambda w:-w[0]);_G=defaultdict(list);ncut=0
for _i,w in enumerate(_W):
    ar,name,fi,a,b,z0,z1,L=w;ux,uy=(b[0]-a[0])/L,(b[1]-a[1])/L;cells={(int((a[0]+ux*t)//20),int((a[1]+uy*t)//20)) for t in list(np.arange(0,L,8))+[L]};left=[(0,1,0,1)];seen=set()
    for c in cells:
        for dx in(-1,0,1):
            for dy in(-1,0,1):
                for j in _G.get((c[0]+dx,c[1]+dy),()):
                    if j in seen:continue
                    seen.add(j);_,n2,f2,a2,b2,y0,y1,L2=_W[j]
                    if ((b2[0]-a2[0])*ux+(b2[1]-a2[1])*uy)/L2<.9995:continue
                    d=[(q[0]-a[0])*-uy+(q[1]-a[1])*ux for q in(a2,b2)]
                    if max(abs(d[0]),abs(d[1]))>.35:continue
                    s0=((a2[0]-a[0])*ux+(a2[1]-a[1])*uy)/L;s1=((b2[0]-a[0])*ux+(b2[1]-a[1])*uy)/L;t0=(y0-z0)/(z1-z0) if y0>z0+.5 else 0;t1=(y1-z0)/(z1-z0);new=[]
                    for r in left:
                        A0,A1,B0_,B1_=max(r[0],s0),min(r[1],s1),max(r[2],t0),min(r[3],t1)
                        if A1-A0<1e-3 or B1_-B0_<1e-3:new.append(r);continue
                        new+=[q for q in((r[0],A0,r[2],r[3]),(A1,r[1],r[2],r[3]),(A0,A1,r[2],B0_),(A0,A1,B1_,r[3])) if (q[1]-q[0])*L>.05 and (q[3]-q[2])*(z1-z0)>.05]
                    left=new
    if left!=[(0,1,0,1)]:REM[(name,fi)]=left;ncut+=1
    for c in cells:_G[c].append(_i)
LMK=[]
# Map data rarely gives wall colours, so these come from the materials Perth is built of.
PAL=[(.36,.15,.09),(.42,.20,.12),(.30,.13,.09),(.52,.42,.29),(.60,.52,.38),(.58,.55,.49),(.66,.64,.59),(.42,.41,.38),(.34,.33,.31),(.50,.47,.42),(.22,.22,.22),(.47,.36,.25)] # brick, cream brick, limestone, render, concrete
def perth(w,cx,cy,h):
    m=sum(w)/3;k=int(abs(cx)*1.9+abs(cy)*3.3);q=PAL[k%len(PAL)] if h<17 else PAL[4+k%(len(PAL)-4)]
    return tuple(.25*a+.75*b for a,b in zip((m,)*3,q))
for name,cl,me,mw,hm in SRCOBJ:
    if name.startswith(('Jarrah','State War Memorial')) and 'obelisk' not in name:continue
    uvl=me.uv_layers['Facade'].data if me.uv_layers.get('Facade') else None;wa=me.attributes.get('Wall');ga=me.attributes.get('Glass')
    V=[tuple(mw@v.co) for v in me.vertices];par=list(range(len(V)))
    def find(a):
        while par[a]!=a:par[a]=par[par[a]];a=par[a]
        return a
    for f in me.polygons:
        r0=find(f.vertices[0])
        for v in f.vertices[1:]:par[find(v)]=r0
    acc=defaultdict(lambda:[0,0,0,-99,999])
    for i,v in enumerate(V):a=acc[find(i)];a[0]+=v[0];a[1]+=v[1];a[2]+=1;a[3]=max(a[3],v[2]);a[4]=min(a[4],v[2])
    if cl!='03':cx=sum(v[0] for v in V)/len(V);cy=sum(v[1] for v in V)/len(V)
    if cl=='01' or hm>=100:LMK.append((name,round(cx,1),round(cy,1),round(max(v[2] for v in V),1),hm))
    for f in me.polygons:
        if cl=='03':a=acc[find(f.vertices[0])];cx,cy=a[0]/a[2],a[1]/a[2]
        OFF=(int(abs(cx)*7.3)%N,int(abs(cy)*5.1)%N);ip=inpb(cx,cy,60);grp='Buildings' if ip else 'Backdrop'
        if not ip and SOUTH[0]<cx<SOUTH[2] and cy<SOUTH[3]:continue
        ck=chunk(cx,cy) if ip else 'far'
        mn=me.materials[f.material_index].name if me.materials else '';pts=[V[i] for i in f.vertices]
        nz=(Vector(pts[1])-Vector(pts[0])).cross(Vector(pts[2])-Vector(pts[0])).normalized().z
        w=tuple(wa.data[f.index].color[:3]) if wa else (.5,.5,.5);g=tuple(ga.data[f.index].color[:3]) if ga else (.06,.07,.08)
        if cl!='01':w=perth(w,cx,cy,acc[find(f.vertices[0])][3]-acc[find(f.vertices[0])][4])
        if mn.startswith('Facade'):
            k=mn.split()[1]
            if abs(nz)>.5 or len(pts)==3:add(grp,ck,'roof',pts,None,tuple(x*.45+y*.55 for x,y in zip(w,(.30,.29,.28))))
            else:
                uv=[tuple(uvl[i].uv) for i in f.loop_indices];land=cl=='01'
                if not land and len(uv)==4: # whole floors, so the top row of windows is never cut by the roof
                    top=max(q[1] for q in uv);fh_=KIND[k][0]
                    if top>2:uv=[(q[0],q[1]*max(1,round((top-.5)/fh_))*fh_/(top-.5)) for q in uv]
                for s0,s1,t0,t1 in REM.get((name,f.index),((0,1,0,1),)):
                    cut_=lambda q,s,t:lerp(lerp(q[0],q[1],s),lerp(q[3],q[2],s),t)
                    wall(grp,ck,lmat(k,w,g) if land else 'F_'+k,k,[cut_(pts,s0,t0),cut_(pts,s1,t0),cut_(pts,s1,t1),cut_(pts,s0,t1)],[cut_(uv,s0,t0),cut_(uv,s1,t0),cut_(uv,s1,t1),cut_(uv,s0,t1)],(1,1,1) if land else w,t0>.001)
        else:
            m_,c={'Steel frame':('steel',(.36,.38,.40)),'White concrete':('plain',(.72,.70,.66)),'Dark plant':('plain',(.05,.05,.055)),'Concrete':('plain',(.45,.43,.39)),'Bell Tower copper':('steel',(.24,.32,.22)),'Bell Tower glass':('steel',(.03,.15,.12)),
              'Red sign':('sign',None),'White sign':('signw',None),'Blue sign':('signb',None),'PCEC roof':('plain',(.55,.56,.57)),'GST parapet':('plain',(.62,.58,.51)),'141 crown':('plain',(.55,.39,.30))}.get(mn,('plain',(.4,.4,.4)))
            add(grp,ck,m_,pts,None,c or (1,1,1),not m_.startswith('sign'))

# ================= roads =================
def ribbon(W_,extra=0,dz=0):
    n=W_['n'];L=[];R_=[]
    for k,i in enumerate(n):
        a=P[n[max(k-1,0)]];b=P[n[min(k+1,len(n)-1)]];d=math.dist(a,b) or 1;w=W_['w']+extra;nx,ny=(b[1]-a[1])/d*w,-(b[0]-a[0])/d*w;x,y=P[i];z=Zr[i];L.append((x-nx,y-ny,field(x-nx,y-ny,z)+dz));R_.append((x+nx,y+ny,field(x+nx,y+ny,z)+dz))
    return L,R_
wayof=defaultdict(set)
for wi,W_ in enumerate(ways):
    for n in W_['n']:wayof[n].add(wi)
def clear(x,y,z,own,m=1.): # no other carriageway here at this level
    for co,i,d in kd.find_range((x,y,0),18):
        if abs(Zr[i]-z)>2.5 or not wayof[i]-own:continue
        if d<WN[i]+m:return False
        for w in wayof[i]-own: # between the points of the road as well
            n=ways[w]['n'];k=n.index(i)
            for a,b in((k-1,k),(k,k+1)):
                if 0<=a and b<len(n):
                    (ax,ay),(bx,by)=P[n[a]][:2],P[n[b]][:2];dx,dy=bx-ax,by-ay;t=((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy or 1e-9) # beside it, not past its end: the same road often carries on as another piece
                    if 0<t<1 and math.hypot(x-ax-dx*t,y-ay-dy*t)<min(WN[n[a]],WN[n[b]])+m:return False
    return True
npar=0
for wi,W_ in enumerate(ways):
    rk=RANK[W_['cls']];Lf,Rt=ribbon(W_,0,.008*rk);d=0;mat='road%d'%W_['lanes'] if W_['cls']!='pedestrian' else 'paving'
    own={wi}
    for k in range(len(Lf)-1):
        s=math.dist(Lf[k][:2],Lf[k+1][:2])/2+math.dist(Rt[k][:2],Rt[k+1][:2])/2;ck=chunk(*Lf[k][:2]);q=[Rt[k],Rt[k+1],Lf[k+1],Lf[k]]
        add('Roads',ck,mat,q,[(1,d/11),(1,(d+s)/11),(0,(d+s)/11),(0,d/11)] if mat!='paving' else None,col=False);solid(ck,[(p[0],p[1],p[2]-.008*rk) for p in q],'Roads');d+=s
        if W_['bridge']:
            for S_,sg in((Lf,-1),(Rt,1)):
                a,b=S_[k],S_[k+1];e=[(a[0],a[1],a[2]-1.3),(b[0],b[1],b[2]-1.3),b,a];add('Roads',ck,'plain',e,None,(.42,.41,.38))
                m=lerp(a,b,.5)
                if all(clear(*p,own,1.2) for p in(a,m,b)): # parapet, open where another carriageway joins
                    npar+=1;c=lerp(P[W_['n'][k]],P[W_['n'][k+1]],.5);v=Vector((m[0]-c[0],m[1]-c[1])).normalized()*.3
                    a2,b2=(a[0]-v.x,a[1]-v.y,a[2]),(b[0]-v.x,b[1]-v.y,b[2]);u=lambda p,h:(p[0],p[1],p[2]+h)
                    for q in([a,b,u(b,1.1),u(a,1.1)],[b2,a2,u(a2,1.1),u(b2,1.1)],[u(a,1.1),u(b,1.1),u(b2,1.1),u(a2,1.1)]):add('Roads',ck,'plain',q,None,(.5,.49,.46))
            un=[(p[0],p[1],p[2]-1.3) for p in(Lf[k],Lf[k+1],Rt[k+1],Rt[k])];add('Roads',ck,'plain',un,None,(.35,.34,.32))
            if k%5==2:
                x,y=P[W_['n'][k]];z=Zr[W_['n'][k]]-1.3;gz_=-3 if at(WM,x,y) else terr(x,y)-1
                if z-gz_>3 and all(d>WN[i]+1.6 for co,i,d in kd.find_range((x,y,0),14) if Zr[i]<z-2.5):boxz('Roads',ck,'plain',[(x-.8,y-.8),(x+.8,y-.8),(x+.8,y+.8),(x-.8,y+.8)],gz_,z,(.45,.44,.41))
    if W_['cls'] not in('motorway','trunk','pedestrian') and not W_['hw'].endswith('_link') and not W_['bridge']:
        K0,K1=ribbon(W_,0,.012*rk),ribbon(W_,.32,.06) # kerb
        for k in range(len(Lf)-1):
            for e_,sg in((0,-1),(1,1)):
                a,b,c_,d_=K0[e_][k],K0[e_][k+1],K1[e_][k+1],K1[e_][k]
                if clear(d_[0],d_[1],d_[2],own,.15) and clear(c_[0],c_[1],c_[2],own,.15):add('Roads',chunk(*a[:2]),'plain',[a,d_,c_,b] if sg<0 else [d_,a,b,c_],None,(.50,.49,.46),False)
        Lf,Rt=ribbon(W_,2.6,-.05)
        for k in range(len(Lf)-1):add('Roads',chunk(*Lf[k][:2]),'paving',[Rt[k],Rt[k+1],Lf[k+1],Lf[k]],None,col=False)
_ends={n for W_ in ways for n in(W_['n'][0],W_['n'][-1])}
for n in _ends: # close the wedge where two road pieces meet at an angle
    if len(wayof[n])<2 and len(adj[n])<2:continue
    r=WN[n];x,y=P[n];cp=[(x+r*math.cos(a*math.pi/8),y+r*math.sin(a*math.pi/8),field(x+r*math.cos(a*math.pi/8),y+r*math.sin(a*math.pi/8),Zr[n])-.004) for a in range(16)];cc=(x,y,Zr[n]-.004)
    for a in range(16):q=[cc,cp[a],cp[(a+1)%16]];solid(chunk(x,y),q,'Roads');add('Roads',chunk(x,y),'asph',q,None,col=False)
for n,ws in wayof.items(): # junction caps hide overlapping lane lines
    if len(adj[n])>=3 and all(ways[w]['cls']!='pedestrian' for w in ws):
        r=WN[n]*1.02;x,y=P[n];sl=.0;add('Roads',chunk(x,y),'asph',[(x+r*math.cos(a*math.pi/6),y+r*math.sin(a*math.pi/6),field(x+r*math.cos(a*math.pi/6),y+r*math.sin(a*math.pi/6),Zr[n])+.075) for a in range(12)],None,col=False)
# jetties
for e in C:
    if e['tags'].get('man_made')=='pier' and 'geometry' in e:
        p=ll(e['geometry'])
        if not inpb(*p[0]):continue
        if p[0]==p[-1] and len(p)>4:
            q=clean(p);ck=chunk(*q[0])
            for i in range(len(q)):add('Roads',ck,'plain',[(*q[i-1],.3),(*q[i],.3),(*q[i],1.45),(*q[i-1],1.45)],None,(.33,.27,.2))
            from mathutils.geometry import tessellate_polygon
            for t in tessellate_polygon([[Vector((x,y,0)) for x,y in q]]):add('Roads',ck,'plain',[(*q[i],1.45) for i in t],None,(.40,.33,.25))
        else:
            for a,b in zip(p,p[1:]):
                d=math.dist(a,b)
                if d>.5:nx,ny=(b[1]-a[1])/d*1.5,-(b[0]-a[0])/d*1.5;boxz('Roads',chunk(*a),'plain',[(a[0]+nx,a[1]+ny),(b[0]+nx,b[1]+ny),(b[0]-nx,b[1]-ny),(a[0]-nx,a[1]-ny)],.3,1.45,(.40,.33,.25))
# walkable ramps up to the Elizabeth Quay Bridge deck (deck top 4.2 m)
RAMP=[]
# walls near the bridge, so ramps avoid buildings
_walls=[(v[q[0]][:2],v[q[1]][:2]) for (kind,ck),(v,f) in COLV.items() if kind=='Buildings' for q in f if len(q)==4 and -260<v[q[0]][0]<30 and -350<v[q[0]][1]<-150 and min(v[i][2] for i in q)<2] # the bridge itself is all above 2 m
for (ex,ey),base in(((-172,-243),180),((-70,-243),0)):
    ok=[]
    for L_ in(34,30,26,22):
        for t in(0,20,-20,40,-40,60,-60,80,-80,100,-100):
            d=(math.cos(math.radians(base+t)),math.sin(math.radians(base+t)))
            if at(WM,ex+d[0]*L_,ey+d[1]*L_) or at(WM,ex+d[0]*(L_+4),ey+d[1]*(L_+4)):continue
            if any(cross((ex-d[1]*o,ey+d[0]*o),(ex-d[1]*o+d[0]*(L_+5),ey+d[0]*o+d[1]*(L_+5)),p,q) for o in(-3.2,0,3.2) for p,q in _walls):continue
            ok.append(d);break
        if ok:break
    if ok:
        d=ok[0];x,y=ex+d[0]*L_,ey+d[1]*L_;z=terr(x,y)+.05;nx,ny=-d[1]*2.5,d[0]*2.5;ex2,ey2=ex-d[0]*2,ey-d[1]*2
        add('Roads',chunk(x,y),'paving',[(ex2+nx,ey2+ny,4.21),(x+nx,y+ny,z),(x-nx,y-ny,z),(ex2-nx,ey2-ny,4.21)]);RAMP.append((round(x),round(y)))
    else:RAMP.append('no land within 34 m of %s,%s'%(ex,ey))

# ================= terrain (10 m grid, exact shoreline) =================
V2=[];E2=[]
def addr(r):
    r=clean([(min(max(x,PB[0]-20),PB[2]+20),min(max(y,PB[1]-20),PB[3]+20)) for x,y in r],.8)
    if len(r)<3:return
    o=len(V2);V2.extend(r);E2.extend((o+i,o+(i+1)%len(r)) for i in range(len(r)))
addr([(x,PB[1]) for x in np.arange(PB[0],PB[2],8)]+[(PB[2],y) for y in np.arange(PB[1],PB[3],8)]+[(x,PB[3]) for x in np.arange(PB[2],PB[0],-8)]+[(PB[0],y) for y in np.arange(PB[3],PB[1],-8)])
for r in river+isl+lakes:addr(r)
for x in np.arange(PB[0]+5,PB[2],10):
    for y in np.arange(PB[1]+5,PB[3],10):V2.append((x+.07,y+.03))
_seen=set()
for W_ in ways: # ground points along both road edges, so the ground meets the kerb
    if W_['bridge']:continue
    L_,R_=ribbon(W_,.6)
    for k in range(0,len(L_),2):
        for q in(L_[k],R_[k]):
            c=(round(q[0]/2.5),round(q[1]/2.5))
            if c not in _seen and inpb(q[0],q[1],-1):_seen.add(c);V2.append((q[0],q[1]))
cv,_,cf,*_=delaunay_2d_cdt([Vector(v) for v in V2],E2,[],0,.01)
i0=SRC.index('def pip(');exec(SRC[i0:SRC.index('cv=np.array',i0)])
cv=np.array([tuple(v) for v in cv]);cf=[tuple(f) for f in cf if len(f)==3];fc=np.array([cv[list(f)].mean(0) for f in cf])
ok=(~((pip(river,fc)&~pip(isl,fc))|pip(lakes,fc)))&(fc[:,0]>PB[0])&(fc[:,0]<PB[2])&(fc[:,1]>PB[1])&(fc[:,1]<PB[3])
F=[f for f,k in zip(cf,ok) if k];fc=fc[ok];prk=pip([r for r in parks if len(r)>3],fc)|((fc[:,0]>-1500)&(fc[:,0]<-330)&(fc[:,1]>-900)&(fc[:,1]<20))
used={i for f in F for i in f};TZV={i:terr(*cv[i]) for i in used}
# the ground must stay under every road surface: push it down wherever a triangle would poke through
_bin=defaultdict(list)
for _i,f in enumerate(F):
    q=cv[list(f)]
    for _a in range(int(q[:,0].min()//10),int(q[:,0].max()//10)+1):
        for _b in range(int(q[:,1].min()//10),int(q[:,1].max()//10)+1):_bin[_a,_b].append(_i)
_smp=[]
for W_ in ways:
    if W_['bridge']:continue
    A_,B_=ribbon(W_,.3)
    for k in range(len(A_)-1):
        for u in(0,.5):
            a,b=lerp(A_[k],A_[k+1],u),lerp(B_[k],B_[k+1],u);_smp+=[lerp(a,b,v) for v in(0,.2,.4,.6,.8,1)]
for _p in range(4):
    poke=0;low={}
    for x,y,z in _smp:
        for _i in _bin.get((int(x//10),int(y//10)),()):
            a,b,c=F[_i];(x0,y0),(x1,y1),(x2,y2)=cv[a],cv[b],cv[c];d=(y1-y2)*(x0-x2)+(x2-x1)*(y0-y2)
            if abs(d)<1e-9:continue
            l0=((y1-y2)*(x-x2)+(x2-x1)*(y-y2))/d;l1=((y2-y0)*(x-x2)+(x0-x2)*(y-y2))/d;l2=1-l0-l1
            if min(l0,l1,l2)<-1e-6:continue
            e=l0*TZV[a]+l1*TZV[b]+l2*TZV[c]-(z-.06)
            if e>0:
                poke+=1
                for v in(a,b,c):low[v]=max(low.get(v,0),e)
            break
    for v,e in low.items():TZV[v]-=e+.01
    print('GROUND over road at',poke,'of',len(_smp),'points, worst %.2f'%max(low.values(),default=0))
    if not poke:break
tm=defaultdict(lambda:([],[],{}))
def tface(ck,mat,ids):
    v,f,ix=tm[(ck,mat)];q=[]
    for i in ids:
        if i not in ix:ix[i]=len(v);v.append((*cv[i],TZV[i]))
        q.append(ix[i])
    f.append(tuple(q))
ed=set()
for f,c,g in zip(F,fc,prk):
    ck=chunk(*c);tface(ck,'grass' if g else 'urban',f);solid(ck,[(*cv[i],TZV[i]) for i in f],'Terrain');ed|={(f[0],f[1]),(f[1],f[2]),(f[2],f[0])}
for a,b in ed:
    if (b,a) not in ed:
        q=[(*cv[a],TZV[a]),(*cv[a],-4),(*cv[b],-4),(*cv[b],TZV[b])];add('Terrain',chunk(*cv[a]),'plain',q,None,(.40,.38,.34),False);solid(chunk(*cv[a]),q,'Terrain')

# ================= trees and lamps =================
def ico(s):
    t=(1+5**.5)/2;v=[(-1,t,0),(1,t,0),(-1,-t,0),(1,-t,0),(0,-1,t),(0,1,t),(0,-1,-t),(0,1,-t),(t,0,-1),(t,0,1),(-t,0,-1),(-t,0,1)];l=math.hypot(1,t);return [tuple(c/l*s for c in p) for p in v]
IF=[(0,11,5),(0,5,1),(0,1,7),(0,7,10),(0,10,11),(1,5,9),(5,11,4),(11,10,2),(10,7,6),(7,1,8),(3,9,4),(3,4,2),(3,2,6),(3,6,8),(3,8,9),(4,9,5),(2,4,11),(6,2,10),(8,6,7),(9,8,1)];IV=ico(1)
CORNER={i for i,a in enumerate(adj) if len({j for j,d in a})>2} if isinstance(adj,list) else {i for i,a in adj.items() if len({j for j,d in a})>2} # junctions: keep trees off the inside of the turn
TREEPOS=[]
LEAF=[(.055,.095,.022),(.085,.12,.03),(.07,.085,.03),(.05,.08,.03)];nt=nb=0
leafm=defaultdict(lambda:([],[],[]))
def blob(k,c,rx,rz,colr):
    v,f,cc=leafm[k];o=len(v);v+=[(c[0]+x*rx*rnd.uniform(.85,1.12),c[1]+y*rx*rnd.uniform(.85,1.12),c[2]+z*rz) for x,y,z in IV];f+=[tuple(o+i for i in t) for t in IF];cc+=[tuple(a*(.75+.35*(z+1)/2) for a in colr) for x,y,z in IV]
for x,y,_ in TREES:
    h=rnd.uniform(5.5,12);c=rnd.choice(LEAF)
    if inpb(x,y,-3):
        if any(d<WN[i]+(5 if i in CORNER else 1.8) for co,i,d in kd.find_range((x,y,0),14)):continue
        z=terr(x,y);ck=chunk(x,y);nt+=1
        TREEPOS.append((x,y,z,h))
        r=h*.028;t=[(x-r,y-r),(x+r,y-r),(x+r,y+r),(x-r,y+r)]
        for i in range(4):solid(ck,[(*t[i],z-.4),(*t[(i+1)%4],z-.4),(*t[(i+1)%4],z+3),(*t[i],z+3)],'Trees')
    elif -2300<y<2200 and -2600<x<3200 and not(SOUTH[0]<x<SOUTH[2] and y<SOUTH[3]) and rnd.random()<.35:nb+=1;blob('far',(x,y,ground(x,y)+h*.55),h*.5,h*.42,c)
LAMPS=[]
for wi,W_ in enumerate(ways):
    if W_['cls'] in('residential','pedestrian','unclassified'):continue
    Lf,_R=ribbon(W_,1.1)
    for k in range(3,len(Lf)-1,7):
        x,y,z=Lf[k]
        if not clear(x,y,z,{wi},.8) or (W_['bridge']):continue
        if any(2.5<Zr[i]-z<11 and d<WN[i]+3.5 for co,i,d in kd.find_range((x,y,0),18)):continue # it would stick up through the bridge above
        ck=chunk(x,y);c=P[W_['n'][k]];d=Vector((c[0]-x,c[1]-y)).normalized();r=.09;boxz('Props',ck,'steel',[(x-r,y-r),(x+r,y-r),(x+r,y+r),(x-r,y+r)],z-.4,z+8.5,(.3,.31,.32));h=(x+d.x*1.5,y+d.y*1.5)
        add('Props',ck,'steel',[(x,y,z+8.4),(h[0],h[1],z+8.6),(h[0],h[1],z+8.7),(x,y,z+8.5)],None,(.3,.31,.32),False);boxz('Props',ck,'lamp',[(h[0]-.3,h[1]-.15),(h[0]+.3,h[1]-.15),(h[0]+.3,h[1]+.15),(h[0]-.3,h[1]+.15)],z+8.5,z+8.65,(1,1,1),False);LAMPS.append((h[0],h[1],z+8.4))

# ================= write meshes =================
def mk(name,coll,v,f,mat=None,uv=None,c=None,smooth=False):
    me=bpy.data.meshes.new(name);me.from_pydata(v,[],f)
    if mat:me.materials.append(mat)
    if uv is not None:me.uv_layers.new(name='UVMap').data.foreach_set('uv',np.asarray(uv,np.float32).ravel())
    if c is not None:a=me.color_attributes.new('Color','FLOAT_COLOR','POINT');a.data.foreach_set('color',np.asarray([(*q,1) for q in c],np.float32).ravel());me.color_attributes.active_color=a
    if smooth:me.polygons.foreach_set('use_smooth',[True]*len(f))
    me.update();o=bpy.data.objects.new(name,me);bpy.data.collections[coll].objects.link(o);return o
for (grp,ck,m),a in A.items():mk('%s_%s_%s'%(grp,ck,M[m].name),'BACKDROP' if grp=='Backdrop' else 'VISUAL',a.V,a.F,M[m],a.uv,a.c)
for (ck,m),(v,f,_) in tm.items():mk('Terrain_%s_%s'%(ck,m),'VISUAL',v,f,M[m],[(v[i][0]/8,v[i][1]/8) for q in f for i in q],None,True)
for ck,(v,f,c) in leafm.items():mk('Trees_%s_Foliage'%ck,'BACKDROP' if ck=='far' else 'VISUAL',v,f,M['leaf'],None,c,True)
for (kind,ck),(v,f) in COLV.items():mk('COL_%s_%s'%(kind,ck),'COLLISION',v,f)
_b=[(-1500,1250),(2000,1250),(2000,-1000),(5500,-1000),(5500,-12500),(-2000,-12500),(-2000,-1000),(-1500,-1000)];mk('COL_WorldBounds','COLLISION',[(x,y,z) for z in(-10,250) for x,y in _b],[(i,8+i,8+(i+1)%8,(i+1)%8) for i in range(8)])
mk('Water','BACKDROP',[(-30000,-30000,0),(30000,-30000,0),(30000,30000,0),(-30000,30000,0)],[(0,1,2,3)],M['water'],[(-3000,-3000),(3000,-3000),(3000,3000),(-3000,3000)])
co=[(v.co.x,v.co.y,-14. if SOUTH[0]+15<v.co.x<SOUTH[2]-15 and SOUTH[1]+15<v.co.y<SOUTH[3]-15 else v.co.z) for v in LANDOLD.vertices];ff=[tuple(p.vertices) for p in LANDOLD.polygons if not inpb(p.center.x,p.center.y,-18)];ix={};v=[]
def rm(i):
    if i not in ix:ix[i]=len(v);v.append((co[i][0],co[i][1],co[i][2]-(.5 if co[i][2]>0 else 0)))
    return ix[i]
ff=[tuple(rm(i) for i in f) for f in ff];mk('Backdrop_Land','BACKDROP',v,ff,M['plain'],[(0,0)]*sum(map(len,ff)),[(.16,.17,.10)]*len(v))
v=[];f=[]
for me in SCARP:o=len(v);v+=[tuple(q.co) for q in me.vertices];f+=[tuple(o+i for i in p.vertices) for p in me.polygons]
v+=[(-30000,3600,5.8),(40000,3600,5.8),(40000,60000,5.8),(-30000,60000,5.8)];o=len(v)-4;f.append((o,o+1,o+2,o+3));mk('Backdrop_Horizon','BACKDROP',v,f,M['plain'],[(0,0)]*sum(map(len,f)),[(.12,.14,.09)]*len(v))
# ================= metadata =================
yup=lambda x,y,z:[round(x,2),round(z,2),round(-y,2)]
def spawn(n,x,y,look,foot=False,road=None):
    if road: # on the named road, keeping left, facing along it
        c=[(math.dist(P[i],(x,y)),i,k,W_) for W_ in ways if W_['name']==road and not W_['bridge'] for k,i in enumerate(W_['n'][:-1])];d,i,k,W_=min(c,key=lambda q:q[0])
        a,b=P[i],P[W_['n'][k+1]];ux,uy=(b[0]-a[0])/math.dist(a,b),(b[1]-a[1])/math.dist(a,b)
        if not W_['oneway'] and ux*(look[0]-x)+uy*(look[1]-y)<0:ux,uy=-ux,-uy
        o=0 if W_['oneway'] else W_['w']/2;x,y=a[0]-uy*o,a[1]+ux*o;z=Zr[i]+.35;look=(x+ux*50,y+uy*50)
    elif not foot:
        co,i,d=min(((co,i,d) for co,i,d in kd.find_n((x,y,0),60) if GND[i] and not ONB[i]),key=lambda q:q[2]);x,y=P[i];z=Zr[i]+.3
    else:z=terr(x,y)+.3
    yaw=math.degrees(math.atan2(look[0]-x,look[1]-y));e=bpy.data.objects.new('SPAWN_'+n.replace(' ','_'),None);bpy.data.collections['MARKERS'].objects.link(e);e.location=(x,y,z);e.empty_display_size=4
    return dict(name=n,position=yup(x,y,z),compass_heading_deg=round(yaw%360,1))
SP=[spawn('St Georges Terrace',-60,255,(300,120),road='St Georges Terrace'),spawn('Elizabeth Quay',60,-90,(-170,-160)),spawn('Kings Park lookout',-1150,-418,(-200,200),True),spawn('Riverside Drive',620,-330,(0,-100),road='Riverside Drive'),spawn('Narrows Bridge north',-930,-430,(-960,-700)),spawn('Hay Street',300,330,(-300,520),road='Hay Street'),spawn('Northbridge',60,960,(-100,300))]
un=sorted({n for W_ in ways for n in W_['n']});ri={n:i for i,n in enumerate(un)}
json.dump(dict(name='Perth CBD',units='metres',axes='glTF: +X east, +Y up, -Z north',origin=dict(lat=LA,lon=LO),playable_bounds=dict(min=[PB[0],-10,-PB[3]],max=[PB[2],200,-PB[1]]),water_level=0,chunk_size=CH,spawns=SP,
  landmarks=[dict(name=n,position=yup(x,y,z),height_m=h) for n,x,y,z,h in LMK],lamps=[yup(*l) for l in LAMPS],trees=[yup(x,y,z)+[round(h,1)] for x,y,z,h in TREEPOS],
  roads=dict(note='nodes are road surface points; ways run along traffic direction when oneway',nodes=[yup(*P[n],Zr[n]) for n in un],ways=[dict(name=W_['name'],cls=W_['hw'],width=round(W_['w']*2,1),lanes=W_['lanes'],oneway=W_['oneway'],bridge=W_['bridge'],nodes=[ri[n] for n in W_['n']]) for W_ in ways]),
  attribution='Map data (c) OpenStreetMap contributors, ODbL'),open(OUT+'map.json','w'),separators=(',',':'))
for b in(bpy.data.objects,bpy.data.meshes,bpy.data.materials,bpy.data.images,bpy.data.node_groups,bpy.data.curves):
    for d in list(b):
        if d.users==0:b.remove(d)
bpy.context.view_layer.update()
bpy.ops.wm.save_as_mainfile(filepath=R+'Perth Skyline - game map.blend',compress=True,copy=False)
def export(coll,name,mats=True):
    for o in bpy.data.objects:o.select_set(False)
    for o in bpy.data.collections[coll].objects:o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT+name,export_format='GLB',use_selection=True,export_yup=True,export_apply=False,export_materials='EXPORT' if mats else 'NONE',export_vertex_color='MATERIAL',export_normals=mats,export_texcoords=mats,export_animations=False,export_cameras=False,export_lights=False)
export('VISUAL','perth_visual.glb');export('BACKDROP','perth_backdrop.glb');export('COLLISION','perth_collision.glb',False)
tri=lambda c:sum(len(p.vertices)-2 for o in bpy.data.collections[c].objects if o.type=='MESH' for p in o.data.polygons)
_top=defaultdict(float)
for W_ in ways:
    for n in W_['n']:_top[(W_['name'] or W_['hw'],round(P[n][0],-2),round(P[n][1],-2))]=max(_top[(W_['name'] or W_['hw'],round(P[n][0],-2),round(P[n][1],-2))],round(Zr[n]-BASE[n],1))
print('GAME raises',sorted(_top.items(),key=lambda q:-q[1])[:10])
print('GAME objects',{c:(len(bpy.data.collections[c].objects),tri(c)) for c in('VISUAL','COLLISION','BACKDROP')},'materials',len(bpy.data.materials))
import pickle,re;num=lambda t,k:(lambda m:float(m[0]) if m else None)(re.match(r'[\d.]+',t.get(k,'')));os.makedirs(R+'build_cache',exist_ok=True);pickle.dump(dict(river=river,isl=isl,lakes=lakes,road_points=[P[n] for W_ in ways if W_['cls'] not in('motorway',) for n in W_['n']],named=[(ring(e) if False else ll(e['geometry'])[:-1],float(terr(*ll(e['geometry'])[0])),num(e['tags'],'height') or 3.6*(num(e['tags'],'building:levels') or 2),e['tags']['name']) for e in B if e.get('geometry') and 'name' in e.get('tags',{}) and 'building' in e['tags'] and len(e['geometry'])>3 and inpb(*ll(e['geometry'])[0])],parks=[p for p in parks if len(p)>3],buildings=[ll(e['geometry']) for e in C if e['type']=='way' and 'building' in e.get('tags',{}) and len(e.get('geometry',()))>3]),open(R+'build_cache/city_masks.pkl','wb'))
print('GAME ways',len(ways),'nodes',len(P),'crossings',len(XING),'max raise %.1f'%max(a-b for a,b in zip(Zr,BASE)),'raised>1m',sum(a-b>1 for a,b in zip(Zr,BASE)),'openings',OPEN,'shopfronts',shopn,'awnings',nawn,'shared walls',ncut,dict(AWX),'parapets',npar,'trees',nt,nb,'lamps',len(LAMPS),'ramps',RAMP,'secs %.0f'%(time.time()-T0))
