"""Stage 1 of the map south of the city (Mill Point to Willetton): terrain, one connected road network, house lots.
blender -b --factory-startup -P scripts/south_net.py -- <folder with terrarium tiles t_x_y.png, only needed once>
Reads references/south/*.json and game/export (for the join with the city). Writes build_cache/south.pkl."""
import bpy,json,math,os,sys,heapq,pickle,random,re,time
import numpy as np
from collections import defaultdict
from mathutils.kdtree import KDTree
T0=time.time();say=lambda *a:print('SOUTH %.0fs'%(time.time()-T0),*a,flush=True)
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/';D=R+'references/south/'
exec(open(R+'scripts/road_surface.py').read());exec(open(R+'scripts/road_curve.py').read())
LA,LO=-31.957,115.857;X0,Y0,X1,Y1=-2000.,-12500.,5500.,-1000.;G=5.;NX=int((X1-X0)/G)+1;NY=int((Y1-Y0)/G)+1
xy=lambda p:((p[0]-LO)*94512,(p[1]-LA)*110870)
def lerp(a,b,t):return tuple(p+(q-p)*t for p,q in zip(a,b))
def gauss(Z,s):
    r=int(3*s+.5);k=np.exp(-np.arange(-r,r+1)**2/(2*s*s));k/=k.sum()
    for ax in(0,1):
        P=np.pad(Z,[(r,r) if a==ax else (0,0) for a in(0,1)],'edge');Z=sum(w*(P[i:i+Z.shape[0]] if ax==0 else P[:,i:i+Z.shape[1]]) for i,w in enumerate(k))
    return Z
def bil(Z,x,y,x0,y0,s):
    u=np.clip((np.asarray(x)-x0)/s,0,Z.shape[1]-1.001);v=np.clip((np.asarray(y)-y0)/s,0,Z.shape[0]-1.001);i=u.astype(int);j=v.astype(int);u=u-i;v=v-j
    return (Z[j,i]*(1-u)+Z[j,i+1]*u)*(1-v)+(Z[j+1,i]*(1-u)+Z[j+1,i+1]*u)*v
# ---------------- natural ground, 20 m
if not os.path.exists(D+'terrain_20m.npy'):
    tiles=sys.argv[sys.argv.index('--')+1]
    def tile(x,y):
        i=bpy.data.images.load(f'{tiles}/t_{x}_{y}.png');i.colorspace_settings.name='Non-Color';a=np.empty(256*256*4,np.float32);i.pixels.foreach_get(a);return np.round(a.reshape(256,256,4)[::-1]*255)
    a=np.vstack([np.hstack([tile(x,y) for x in range(13462,13469)]) for y in range(9727,9736)]);H=a[...,0]*256.+a[...,1]+a[...,2]/256-32768
    gx=np.arange(X0-400,X1+401,20);gy=np.arange(Y0-400,Y1+401,20);X,Y=np.meshgrid(gx,gy);n=2**14
    u=((X/94512+LO+180)/360*n-13462)*256;v=((1-np.arcsinh(np.tan(np.radians(Y/110870+LA)))/np.pi)/2*n-9727)*256
    Z=bil(H,u,v,0,0,1);P=np.pad(Z,2,'edge');Z=np.percentile(np.stack([P[i:i+Z.shape[0],j:j+Z.shape[1]] for i in range(5) for j in range(5)]),30,axis=0) # below trees and roofs
    np.save(D+'terrain_20m.npy',np.clip(gauss(Z,1.6),.6,None).astype(np.float32))
NAT=np.load(D+'terrain_20m.npy').astype(float);ground=lambda x,y:bil(NAT,x,y,X0-400,Y0-400,20.)
say('ground',NAT.min(),NAT.max())
# ---------------- polygons
land=json.load(open(D+'land.json'))
def stitch(segs):
    segs=[list(map(xy,s)) for s in segs if len(s)>1];out=[]
    while segs:
        c=segs.pop(0)
        while math.dist(c[0],c[-1])>.5:
            for k,s in enumerate(segs):
                if math.dist(s[0],c[-1])<.5:c+=s[1:];segs.pop(k);break
                if math.dist(s[-1],c[-1])<.5:c+=s[::-1][1:];segs.pop(k);break
            else:break
        out.append(c)
    return [c for c in out if len(c)>3]
PL=defaultdict(list)
GROUP={('natural','water'):'water',('natural','wood'):'wood',('natural','scrub'):'wood',('natural','heath'):'wood',('natural','wetland'):'wood',('natural','beach'):'sand',('natural','sand'):'sand',('natural','bare_rock'):'sand',
 ('leisure','park'):'grass',('leisure','pitch'):'grass',('leisure','golf_course'):'grass',('leisure','garden'):'grass',('landuse','grass'):'grass',('landuse','recreation_ground'):'grass',('landuse','cemetery'):'grass',('landuse','conservation'):'wood',('landuse','forest'):'wood',('leisure','nature_reserve'):'wood',
 ('amenity','parking'):'paved',('landuse','retail'):'paved',('landuse','commercial'):'noinfill',('landuse','industrial'):'noinfill',('amenity','school'):'noinfill',('amenity','university'):'noinfill',('amenity','college'):'noinfill',('landuse','brownfield'):'noinfill',('landuse','construction'):'noinfill',('landuse','railway'):'noinfill',('amenity','hospital'):'noinfill',('landuse','education'):'noinfill',('leisure','sports_centre'):'noinfill',('leisure','stadium'):'noinfill',('leisure','swimming_pool'):'pool',('leisure','playground'):'sand',('landuse','basin'):'grass'}
for k,i,t,g in land:
    gr=next((GROUP[q] for q in t.items() if q in GROUP),None)
    if not gr or k=='n' or t.get('tunnel'):continue
    if k=='w':
        if len(g)>3 and g[0]==g[-1]:PL[gr].append(([list(map(xy,g))],[]))
    else:PL[gr].append((stitch([s for r,s in g if r!='inner']),stitch([s for r,s in g if r=='inner'])))
_c=pickle.load(open(R+'build_cache/city_masks.pkl','rb'));PL['water'].append((_c['river'],_c['isl'])) # the Swan River itself, from the city's data
def raster(polys,x0,y0,s,w,h):
    M=np.zeros((h,w),bool)
    for outs,ins in polys:
        Q=np.zeros((h,w),bool) if ins else M
        for ps,val in((outs,True),(ins,False)):
            for p in ps:
                a=np.array(p);j0=max(int((a[:,1].min()-y0)/s-.5),0);j1=min(int((a[:,1].max()-y0)/s)+1,h)
                if a[:,0].max()<x0 or a[:,0].min()>x0+w*s:continue
                x1,y1=a[:,0],a[:,1];x2,y2=np.roll(x1,-1),np.roll(y1,-1)
                for j in range(j0,j1):
                    y=y0+(j+.5)*s;k=(y1>y)!=(y2>y)
                    if not k.any():continue
                    q=np.sort(x1[k]+(y-y1[k])*(x2[k]-x1[k])/(y2[k]-y1[k]));q=np.clip((q-x0)/s+.5,0,w).astype(int)
                    for a_,b_ in zip(q[::2],q[1::2]):Q[j,a_:b_]=val
        if ins:M|=Q
    return M
HW,HH=(NX-1)*2,(NY-1)*2;WAT=raster(PL['water'],X0,Y0,2.5,HW,HH) # 2.5 m
say('water',WAT.mean())
wet=lambda x,y:bool(WAT[min(max(int((y-Y0)/2.5),0),HH-1),min(max(int((x-X0)/2.5),0),HW-1)])
# ---------------- road network
DEFW={'motorway':14,'trunk':13,'primary':11,'secondary':10,'tertiary':9,'residential':7,'unclassified':7,'living_street':6,'service':4.4,'busway':7,'pedestrian':5,'rail':3.4}
RANK={'rail':0,'service':0,'pedestrian':0,'living_street':1,'residential':1,'unclassified':1,'busway':1,'tertiary':2,'secondary':3,'primary':4,'trunk':5,'motorway':6}
STEP=6.;P=[];key={};ways=[];cmap=json.load(open(R+'game/export/map.json'));CN=cmap['roads']['nodes']
cbd={(round(p[0],1),round(-p[2],1)):(i,p[1]) for i,p in enumerate(CN) if -p[2]<-960};FIX={}
cbdz=lambda x,y:next((cbd[q] for q in((round(x+a,1),round(y+b,1)) for a in(0,-.1,.1) for b in(0,-.1,.1)) if q in cbd),None)
def node(k,x,y):
    if k not in key:key[k]=len(P);P.append((x,y))
    return key[k]
src=json.load(open(D+'roads.json'));FOOT=[]
src+=[[i,{'highway':'rail','bridge':t.get('bridge','no'),'layer':t.get('layer','0'),'oneway':'yes'},[('r',i,round(p[0],6),round(p[1],6)) for p in g],g] for k,i,t,g in land if k=='w' and t.get('railway')=='rail' and not t.get('tunnel')]
for i,t,nd,g in src:
    hw=t['highway'];cl=hw.replace('_link','');g=list(map(xy,g));br=t.get('bridge','no')!='no'
    if t.get('tunnel','no')!='no' or t.get('area')=='yes':continue
    if cl in('footway','cycleway','path','track'):FOOT.append(dict(g=g,w=1.3 if cl=='cycleway' else .9,bridge=br,cross=t.get('footway')=='crossing'));continue
    if cl not in DEFW:continue
    try:ln=int(t.get('lanes','0').split(';')[0])
    except ValueError:ln=0
    if not ln:ln=1 if hw.endswith('_link') else 2
    w=(max(ln*3.4+.8,4.6) if ('lanes' in t and cl not in('service','rail')) or hw.endswith('_link') else DEFW[cl])/2
    run=[];runs=[];last=None
    def push(k,x,y):
        global run
        ok=X0<=x<=X1 and Y0<=y<Y1
        if ok or (Y1<=y<Y1+14 and cbdz(x,y) and -1500<=x<=2000):
            n=node(k,x,y)
            if not ok:FIX[n]=cbdz(x,y)
            if run and run[-1]!=n and not(run[-1] in FIX and n in FIX):run.append(n)
            elif not run or run[-1]!=n:
                if len(run)>1:runs.append(run)
                run=[n]
        else:
            if len(run)>1:runs.append(run)
            run=[]
    push(nd[0] if not isinstance(nd[0],list) else tuple(nd[0]),*g[0])
    for j in range(1,len(g)):
        ang=lambda q:abs(math.remainder(math.atan2(g[q+1][1]-g[q][1],g[q+1][0]-g[q][0])-math.atan2(g[q][1]-g[q-1][1],g[q][0]-g[q-1][0]),math.tau)) if 0<q<len(g)-1 else 0
        n=max(1,math.ceil(math.dist(g[j-1],g[j])/(STEP if max(g[j-1][1],g[j][1])>-1030 or cl=='rail' or .11>max(ang(j-1),ang(j)) else 2.4))) # closer points on bends
        for k in range(1,n):push((i,j,k),*bend(g,j,k/n))
        push(nd[j] if not isinstance(nd[j],list) else tuple(nd[j]),*g[j])
    if len(run)>1:runs.append(run)
    try:lay=int(t.get('layer','1' if br else '0'))
    except ValueError:lay=int(br)
    for q in runs:ways.append(dict(n=q,w=w,lanes=max(1,min(ln,4)),cls=cl,hw=hw,bridge=br,layer=lay,oneway=t.get('oneway')=='yes' or cl=='motorway' or t.get('junction')=='roundabout',name=t.get('name',''),limit=int(re.sub(r'\D','',t.get('maxspeed','')) or 0)))
N_=len(P);PA=np.array(P);adj=defaultdict(list);ea=[];eb=[];ed=[]
for W in ways:
    for a,b in zip(W['n'],W['n'][1:]):
        d=math.dist(P[a],P[b]);adj[a].append((b,d));adj[b].append((a,d));ea+=[a,b];eb+=[b,a];ed+=[d,d]
ea=np.array(ea);eb=np.array(eb);ew=1/np.maximum(np.array(ed),.3);say('ways',len(ways),'nodes',N_,'joined to city',len(FIX))
kd=KDTree(N_);[kd.insert((*p,0),i) for i,p in enumerate(P)];kd.balance()
BR={n for W in ways if W['bridge'] for n in W['n'][1:-1]};NEAR=[[] if i in BR else [j for c,j,d in kd.find_range((*P[i],0),9) if j!=i and j not in BR] for i in range(N_)]
Zr=ground(PA[:,0],PA[:,1])+.25;fx=np.array(list(FIX),int);fz=np.array([FIX[i][1] for i in FIX])
na=np.array([i for i,l in enumerate(NEAR) for _ in l],int);nb=np.array([j for l in NEAR for j in l],int);nc=np.bincount(na,minlength=N_)
for _ in range(15):m=np.bincount(na,Zr[nb],N_);Zr=np.where(nc>0,.35*Zr+.65*m/np.maximum(nc,1),Zr)
sw=np.bincount(ea,ew,N_)
for _ in range(40):
    Zr[fx]=fz;m=np.bincount(ea,Zr[eb]*ew,N_);Zr=np.where(sw>0,.4*Zr+.6*m/np.maximum(sw,1e-9),Zr)
Zr=np.maximum(Zr,1.75);Zr[fx]=fz;BASE=Zr.copy();Zr=list(Zr);BASE=list(BASE)
cell=defaultdict(list)
for wi,W in enumerate(ways):
    for a,b in zip(W['n'],W['n'][1:]):m=lerp(P[a],P[b],.5);cell[(int(m[0]//12),int(m[1]//12))].append((wi,a,b))
def cross(p,q,r,s):
    d=(q[0]-p[0])*(s[1]-r[1])-(q[1]-p[1])*(s[0]-r[0])
    if abs(d)<1e-9:return False
    t=((r[0]-p[0])*(s[1]-r[1])-(r[1]-p[1])*(s[0]-r[0]))/d;u=((r[0]-p[0])*(q[1]-p[1])-(r[1]-p[1])*(q[0]-p[0]))/d
    return 0<=t<=1 and 0<=u<=1
XING=[]
for wi,W in enumerate(ways):
    if not W['bridge']:continue
    for a,b in zip(W['n'],W['n'][1:]):
        m=lerp(P[a],P[b],.5);cx,cy=int(m[0]//12),int(m[1]//12)
        for i in(-1,0,1):
            for j in(-1,0,1):
                for wj,c,d in cell.get((cx+i,cy+j),()):
                    if wj!=wi and ways[wj]['layer']<W['layer'] and not{a,b}&{c,d} and cross(P[a],P[b],P[c],P[d]):XING.append((a,b,c,d,wi,ways[wj]['w']))
GR=.07;LOWR={};h=[(0.,n) for q in XING for n in q[2:4]];heapq.heapify(h)
while h:
    d0,i=heapq.heappop(h)
    if i in LOWR:continue
    LOWR[i]=d0
    for j,d in adj[i]:
        if d0+d<85 and j not in LOWR:heapq.heappush(h,(d0+d,j))
def propagate():
    D_=[z-b for z,b in zip(Zr,BASE)];h=[(-d,i) for i,d in enumerate(D_) if d>.01];heapq.heapify(h)
    while h:
        d0,i=heapq.heappop(h);d0=-d0
        if d0<D_[i]-1e-6:continue
        for j,d in adj[i]+[(j,math.dist(P[i],P[j])) for j in NEAR[i] if j not in LOWR]:
            if j not in FIX and D_[j]<d0-GR*d-1e-6:D_[j]=d0-GR*d;heapq.heappush(h,(-D_[j],j))
    for i,d in enumerate(D_):Zr[i]=BASE[i]+d
for W in ways:
    if W['bridge']:
        for n in W['n']:
            if wet(*P[n]) and n not in FIX:Zr[n]=max(Zr[n],7.8 if W['cls'] in('motorway','trunk','primary','rail') else 3.)
propagate()
for _ in range(3):
    for a,b,c,d,wi,wl in XING:
        need=max(Zr[c],Zr[d])+6.;m=lerp(P[a],P[b],.5)
        for n in ways[wi]['n']:
            if math.dist(P[n],m)<wl+4:Zr[n]=max(Zr[n],need)
    propagate()
say('crossings',len(XING),'max raise %.1f'%max(a-b for a,b in zip(Zr,BASE)))
_e=[(a,b,math.dist(P[a],P[b]),SIG.get(W['cls'],13.)) for W in ways for a,b in zip(W['n'],W['n'][1:])];_ea,_eb=(np.array([q[k] for q in _e]) for k in(0,1));_ed,_es=(np.array([q[k] for q in _e]) for k in(2,3))
_p=[(i,j) for i,l in enumerate(NEAR) for j in l if j>i and not(i in LOWR)^(j in LOWR)];_na=np.array([q[0] for q in _p],int);_nb=np.array([q[1] for q in _p],int)
for _r in range(16): # round off every crest, dip and ramp end, then lift again wherever that cost headroom
    SM=settle(Zr,_ea,_eb,_ed,_es,_na,_nb,list(FIX));short=0
    if _r==15:break
    for a,b,c,d,wi,wl in XING:
        m=lerp(P[a],P[b],.5);need=max(SM[c],SM[d])+5.7;q=[n for n in ways[wi]['n'] if math.dist(P[n],m)<wl+3]
        for n in q:
            if SM[n]<need and n not in FIX:short=max(short,need-SM[n]);Zr[n]+=min(need-SM[n],.8)/max(1,len(q))**.5
    say('smooth pass',_r,'short of headroom by %.2f'%short)
    if short<.15:break
    propagate()
_seg=[(a,b,W['w']) for W in ways if W['cls']!='rail' for a,b in zip(W['n'],W['n'][1:])];_rs=[(a,b,W['w']) for W in ways if W['cls']=='rail' for a,b in zip(W['n'],W['n'][1:])]
NORTH=[(x,-z,y,6.*5.) for x,y,z in CN if -1000<=-z<-975] # the city's side of the join
_x,_y=PA.T;SF=Surface(P,SM,_seg,extra=NORTH);ZR=SF.at(_x,_y,SM);ZR[fx]=fz
if _rs:_r=np.array(sorted({n for q in _rs for n in q[:2]}));ZR[_r]=SM[_r]
SF=Surface(P,ZR,_seg,extra=NORTH)
# ---------------- terrain raster shaped to the roads (5 m)
GX,GY=np.meshgrid(X0+G*np.arange(NX),Y0+G*np.arange(NY));SW=np.zeros((NY,NX));SZ=SW.copy();LO_=np.full((NY,NX),1e9);DM=np.full((NY,NX),1e9);NZ=SW.copy()
for W in ways:
    if W['bridge']:continue
    for a,b in zip(W['n'],W['n'][1:]):
        (ax,ay),(bx,by)=P[a],P[b];w=W['w'];m=w+26
        i0=max(int((min(ax,bx)-m-X0)/G),0);i1=min(int((max(ax,bx)+m-X0)/G)+2,NX);j0=max(int((min(ay,by)-m-Y0)/G),0);j1=min(int((max(ay,by)+m-Y0)/G)+2,NY)
        if i0>=i1 or j0>=j1:continue
        gx=GX[j0:j1,i0:i1];gy=GY[j0:j1,i0:i1];dx,dy=bx-ax,by-ay;L=dx*dx+dy*dy or 1e-9;t=np.clip(((gx-ax)*dx+(gy-ay)*dy)/L,0,1);s=np.maximum(np.hypot(gx-ax-dx*t,gy-ay-dy*t)-w,0);z=ZR[a]*(1-t)+ZR[b]*t
        q=math.sqrt(L)/(s+.8)**3;S_=slice(j0,j1),slice(i0,i1);SW[S_]+=q;SZ[S_]+=q*z;LO_[S_]=np.where(s<4,np.minimum(LO_[S_],z),LO_[S_]);k=s<DM[S_];NZ[S_]=np.where(k,z,NZ[S_]);DM[S_]=np.where(k,s,DM[S_])
RH=np.where(SW>0,SZ/np.maximum(SW,1e-12),0);RH=np.where((LO_<1e8)&(RH-LO_>.5),LO_,RH) # shared road surface height
_k=(DM<9)&(LO_<1e8);RH[_k]=np.where(np.abs(RH[_k]-LO_[_k])<1.5,SF.at(GX[_k],GY[_k],LO_[_k]),RH[_k])
g=ground(GX,GY);t=np.clip((DM-4)/22,0,1);t=t*t*(3-2*t);TER=np.where(DM<1e8,(RH-.12)*(1-t)+(g)*t,g)
# the ground must stay under every road surface
_q=[]
for W in ways:
    if W['cls']=='rail':continue # bridges count too: many are hardly higher than the ground beside them
    a=PA[W['n']];t=np.gradient(a,axis=0);l=np.maximum(np.hypot(*t.T),1e-6);s=np.c_[t[:,1]/l,-t[:,0]/l];zc=ZR[W['n']]
    for o in(-1.04,-.5,0,.5,1.04):b=a+s*(W['w']*o);b=np.r_[b,(b[1:]+b[:-1])/2];_q.append(np.c_[b,np.r_[zc,(zc[1:]+zc[:-1])/2]])
_q=np.concatenate(_q);_z=SF.at(_q[:,0],_q[:,1],_q[:,2])
def under():
    for _ in range(9):
        u=np.clip((_q[:,0]-X0)/G,0,NX-1.001);v=np.clip((_q[:,1]-Y0)/G,0,NY-1.001);i=u.astype(int);j=v.astype(int);u=u-i;v=v-j;A_,B_,C_,D_=TER[j,i],TER[j,i+1],TER[j+1,i],TER[j+1,i+1];e=np.maximum(np.where(u>v,A_+(B_-A_)*u+(D_-B_)*v,A_+(C_-A_)*v+(D_-C_)*u),np.where(u+v<1,A_+(B_-A_)*u+(C_-A_)*v,D_+(C_-D_)*(1-u)+(B_-D_)*(1-v)))-(_z-.05);k=e>0 # whichever way the square is split
        say('ground over road at',int(k.sum()),'of',len(k),'points, worst %.2f'%e.max())
        if not k.any():break
        L_=np.zeros_like(TER)
        for a,b in((0,0),(1,0),(0,1),(1,1)):np.maximum.at(L_,(j[k]+b,i[k]+a),e[k]+.01)
        TER[:]=TER-L_
# shoreline: the surveyed edge becomes the smooth zero contour
c=WAT.astype(np.float32);k=3;c=np.pad(c,k,'edge');c=sum(c[i:i+HH,j:j+HW] for i in range(2*k+1) for j in range(2*k+1))/(2*k+1)**2
c=np.pad(c,((1,1),(1,1)),'edge');c=(c[:-1,:-1]+c[1:,:-1]+c[:-1,1:]+c[1:,1:])[::2,::2]/4;s=(.5-c)*2
TER=np.where(s>=.999,TER,np.where(s>0,np.minimum(TER,np.where(DM<5,1e9,.25+2.2*s)),np.where(DM<1.5,TER,3.*s-.05)))
# meet the city ground at the north edge
b=open(R+'game/export/perth_collision.glb','rb').read();jl=int.from_bytes(b[12:16],'little');j=json.loads(b[20:20+jl]);bo=28+jl;ed_={}
for n in j['nodes']:
    if 'Terrain' in n['name']:
        for p in j['meshes'][n['mesh']]['primitives']:
            A=j['accessors'][p['attributes']['POSITION']];v=j['bufferViews'][A['bufferView']];a=np.frombuffer(b,np.float32,A['count']*3,bo+v.get('byteOffset',0)+A.get('byteOffset',0)).reshape(-1,3)
            for x,y,z in a[np.abs(a[:,2]-1000)<.02]:ed_[round(float(x),1)]=max(ed_.get(round(float(x),1),-9),float(y))
ex=np.array(sorted(ed_));ez=np.array([ed_[x] for x in ex]);col=(GX[0]>=-1500)&(GX[0]<=2000)&(len(ex)>0);edge=np.interp(GX[0],ex,ez);diff=np.where(col,edge-TER[-1],0)
gap=np.array([np.min(np.abs(ex-x)) for x in GX[0]]);diff=np.where(gap>25,np.where(col,-4-TER[-1],0),diff) # open water in the city map there
for r in range(24):TER[NY-1-r]+=diff*(1-r/24)**2*np.where(DM[NY-1-r]<3,0 if r else 1,1)
under()
SEAM=[(float(x),float(z)) for x,z in zip(ex,ez)]
say('terrain',TER.min(),TER.max(),'seam diff',np.abs(diff).max())
pickle.dump(dict(P=P,Zr=ZR,BASE=np.array(BASE),ways=ways,NORTH=NORTH,FOOT=FOOT,PL=dict(PL),TER=TER.astype(np.float32),RH=RH.astype(np.float32),DM=DM.astype(np.float32),WAT=WAT,XING=XING,FIX=FIX,SEAM=SEAM,nodes_land=[q for q in land if q[0]=='n']),open(R+'build_cache/south_net.pkl','wb'))
say('saved')
