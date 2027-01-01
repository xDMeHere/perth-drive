"""Stage 2: every mapped building, then Microsoft's outlines traced from satellite pictures (src='ms'), and, only if INFILL is set, typical houses on front lots that are still empty (est=1).
blender -b --factory-startup -P scripts/south_lots.py   -> build_cache/south_lots.pkl"""
import json,math,os,pickle,random,re,time
import numpy as np
from collections import defaultdict,Counter
T0=time.time();R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
N=pickle.load(open(R+'build_cache/south_net.pkl','rb'));src=open(R+'scripts/south_net.py').read();exec(src[src.index('def raster('):src.index('HW,HH=')]);exec(src[src.index('def bil('):src.index('# ---------------- natural')])
LA,LO=-31.957,115.857;X0,Y0,X1,Y1=-2000.,-12500.,5500.,-1000.;xy=lambda p:((p[0]-LO)*94512,(p[1]-LA)*110870)
TER,DM=N['TER'],N['DM'];H2,W2=N['WAT'].shape;rnd=random.Random(5)
def area(p):return sum(p[i-1][0]*p[i][1]-p[i][0]*p[i-1][1] for i in range(len(p)))/2
def clean(g):
    q=[]
    for a in g:
        if not q or math.dist(a,q[-1])>.25:q.append(a)
    while len(q)>1 and math.dist(q[0],q[-1])<.25:q.pop()
    k=True
    while k and len(q)>3: # drop points on straight walls
        k=False
        for i in range(len(q)):
            a,b,c=q[i-1],q[i],q[(i+1)%len(q)];
            if abs((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))/max(math.dist(a,c),.01)<.12:q.pop(i);k=True;break
    return q if len(q)<3 or area(q)>0 else q[::-1]
num=lambda s:float(re.match(r'[\d.]+',s)[0]) if s and re.match(r'[\d.]+',s) else None
comm=raster(N['PL'].get('noinfill',[])+N['PL'].get('paved',[]),X0,Y0,5,W2//2,H2//2)
B=[];seen=set()
MS=json.load(open(R+'references/south/ms_buildings.json')) # [outline, height]; heights only separate one storey from two, they are far too low for tall buildings
def inside(p,x,y):
    c=False
    for i in range(len(p)):
        a,b=p[i-1],p[i]
        if (a[1]>y)!=(b[1]>y) and x<(b[0]-a[0])*(y-a[1])/(b[1]-a[1])+a[0]:c=not c
    return c
MG=defaultdict(list)
for mi,(q,h) in enumerate(MS):MG[int(sum(a[0] for a in q)/len(q)//50),int(sum(a[1] for a in q)/len(q)//50)].append(mi)
def msh(p,cx,cy): # measured height of the traced building here
    for i in(-1,0,1):
        for j in(-1,0,1):
            for m in MG.get((int(cx//50)+i,int(cy//50)+j),()):
                if MS[m][1] and inside(MS[m][0],cx,cy):return MS[m][1]
    return 0
for i,t,g in json.load(open(R+'references/south/buildings.json')):
    p=clean(list(map(xy,g)))
    if len(p)<3:continue
    cx=sum(q[0] for q in p)/len(p);cy=sum(q[1] for q in p)/len(p)
    if not(X0+3<cx<X1-3 and Y0+3<cy<Y1-3) or (round(cx),round(cy)) in seen:continue
    seen.add((round(cx),round(cy)));A=area(p);k=t['building'];lv=num(t.get('building:levels'));h=num(t.get('height'));r=random.Random(i)
    if k in('construction','ruins') or A<6:continue
    small=k in('shed','garage','garages','carport','roof','service','toilets','hut','greenhouse') or A<38
    com=bool(comm[min(int((cy-Y0)/5),H2//2-1),min(int((cx-X0)/5),W2//2-1)])
    if k in('house','detached','semidetached_house','terrace','bungalow') or (k in('yes','residential') and A<620 and not com and (lv or 1)<=2 and (h or 0)<9):st='house'
    elif small:st='shed'
    elif k in('apartments','dormitory','hotel') or (lv or 0)>=4:st='resi'
    elif k in('office','commercial','government','hospital'):st='band'
    elif k in('school','university','college','church','kindergarten','public','civic'):st='punch'
    elif k in('industrial','warehouse','hangar'):st='metal'
    elif k=='residential' or (k=='yes' and not com and A<1500):st='resi'
    else:st='shop'
    if st=='house':mh=0 if lv else msh(p,cx,cy);lv=lv or (1+(mh>5.7) if mh else 2 if r.random()<.1 and A>110 else 1);h=2.75 if lv<2 else 5.6
    elif st=='shed':h=h or 2.4
    else:lv=lv or {'resi':3,'band':2,'punch':2}.get(st,1);h=h or max(lv*3.2+.8,5 if st in('metal','shop') else 4)
    B.append(dict(p=p,h=min(h,90),st=st,seed=i,est=0,name=t.get('name',''),A=A))
real=len(B)
# ---- empty lots
occ=np.zeros((H2,W2),bool)
def stamp(p,grow=1):
    a=np.array(p);i0=max(int((a[:,0].min()-X0)/2.5)-3,0);j0=max(int((a[:,1].min()-Y0)/2.5)-3,0);i1=min(int((a[:,0].max()-X0)/2.5)+4,W2);j1=min(int((a[:,1].max()-Y0)/2.5)+4,H2)
    m=raster([([p],[])],X0+i0*2.5,Y0+j0*2.5,2.5,i1-i0,j1-j0);q=m.copy();q[1:]|=m[:-1];q[:-1]|=m[1:];m=q.copy();q[:,1:]|=m[:,:-1];q[:,:-1]|=m[:,1:];occ[j0:j1,i0:i1]|=q
grow=occ
def cells(p,M_,ox=0,oy=0): # share of an outline that lies on marked ground
    a=np.array(p);i0=max(int((a[:,0].min()-X0)/2.5)-1,0);j0=max(int((a[:,1].min()-Y0)/2.5)-1,0);i1=min(int((a[:,0].max()-X0)/2.5)+2,W2);j1=min(int((a[:,1].max()-Y0)/2.5)+2,H2)
    m=raster([([p],[])],X0+i0*2.5,Y0+j0*2.5,2.5,i1-i0,j1-j0);return m,(slice(j0,j1),slice(i0,i1))
core=np.zeros((H2,W2),bool)
for b in B:
    m,w=cells(b['p'],core);core[w]|=m
jj=(np.arange(H2)+.5)/2;ii=(np.arange(W2)+.5)/2;dmap=bil(DM.astype(np.float64).clip(0,99),*np.meshgrid(ii*5,jj*5),0,0,5.)
skip=Counter();traced=0
for mi,(g,mh) in enumerate(MS):
    p=clean([tuple(q) for q in g])
    if len(p)<3:continue
    cx=sum(q[0] for q in p)/len(p);cy=sum(q[1] for q in p)/len(p);A=area(p)
    if A<12 or not(X0+12<cx<X1-12 and Y0+12<cy<Y1-12):skip['edge or tiny']+=1;continue
    m,w=cells(p,core);n=max(m.sum(),1)
    if (m&core[w]).sum()/n>.2:skip['already mapped']+=1;continue
    if (m&(dmap[w]<.8)).sum()/n>.06 or (m&N['WAT'][w]).sum()/n>.2:skip['on a road or water']+=1;continue
    core[w]|=m;com=bool(comm[min(int((cy-Y0)/5),H2//2-1),min(int((cx-X0)/5),W2//2-1)]);r=random.Random(mi+7*10**10);small=A<45
    st='shed' if small else 'house' if not com and A<1300 else 'metal' if com and A>1800 else 'shop' if com and A<900 else 'punch' if com else 'resi'
    two=mh>5.7;h={'shed':2.4,'house':5.6 if two else 2.75,'shop':max(5,min(mh*1.2,9)),'metal':max(7,min(mh*1.2,12)),'punch':7.6 if two else 4,'resi':7.1 if two else 4}[st]
    B.append(dict(p=p,h=h,st=st,seed=mi+7*10**10,est=0,src='ms',name='',A=A));traced+=1
print('LOTS traced',traced,dict(skip))
for b in B:stamp(b['p'])
free=occ.copy();jj=(np.arange(H2)+.5)/2;ii=(np.arange(W2)+.5)/2;road=bil(DM.astype(np.float64).clip(0,99),*np.meshgrid(ii*5,jj*5),0,0,5.)<4.2
occ|=road|N['WAT']
for k in('grass','wood','paved','noinfill','sand','pool'):occ|=raster(N['PL'].get(k,[]),X0,Y0,2.5,W2,H2)
for f in N['FOOT']:
    for a,b in zip(f['g'],f['g'][1:]):
        for t in np.arange(0,1,2/max(math.dist(a,b),2)):
            j=int((a[1]+(b[1]-a[1])*t-Y0)/2.5);i=int((a[0]+(b[0]-a[0])*t-X0)/2.5)
            if 0<=i<W2 and 0<=j<H2:occ[j,i]=True
u=np.linspace(-.5,.5,7);UG,VG=np.meshgrid(u,u);UG=UG.ravel();VG=VG.ravel()
INFILL=() # (0,) would put typical houses on the 1,243 front lots that no source shows a building on
P=N['P'];LOT=[]
# back and side fences for the real houses, square to the nearest street
from mathutils.kdtree import KDTree
SG=[(P[a],P[b]) for W in N['ways'] if W['cls'] in('residential','living_street','tertiary','unclassified') for a,b in zip(W['n'],W['n'][1:]) if math.dist(P[a],P[b])>.5];kd=KDTree(len(SG));[kd.insert(((a[0]+b[0])/2,(a[1]+b[1])/2,0),i) for i,(a,b) in enumerate(SG)];kd.balance()
for b in B:
    if b['st']!='house' or not 90<b['A']<520 or b.get('src')!='ms':continue
    p=b['p'];cx=sum(q[0] for q in p)/len(p);cy=sum(q[1] for q in p)/len(p);best=None
    for co,i,d in kd.find_n((cx,cy,0),6):
        a,c=SG[i];l=math.dist(a,c);ux,uy=(c[0]-a[0])/l,(c[1]-a[1])/l;t=min(max((cx-a[0])*ux+(cy-a[1])*uy,0),l);d=math.dist((cx,cy),(a[0]+ux*t,a[1]+uy*t))
        if best is None or d<best[0]:best=(d,ux,uy,(cx-a[0]-ux*t),(cy-a[1]-uy*t))
    if not best or not 8<best[0]<48:continue
    d,ux,uy,nx,ny=best;nx,ny=(-uy,ux) if -uy*nx+ux*ny>0 else (uy,-ux);U=[(q[0]-cx)*ux+(q[1]-cy)*uy for q in p];V=[(q[0]-cx)*nx+(q[1]-cy)*ny for q in p];mu,mv=(min(U)+max(U))/2,(min(V)+max(V))/2
    LOT.append((cx+ux*mu+nx*mv,cy+uy*mu+ny*mv,ux,uy,nx,ny,max(U)-min(U),max(V)-min(V)))
for row,wi,W in [(r,i,w) for r in INFILL for i,w in enumerate(N['ways'])]: # street front first, then the houses behind
    if W['cls'] not in('residential','living_street','tertiary','unclassified') or W['bridge']:continue
    n=W['n'];s=0;L=[0]
    for a,b in zip(n,n[1:]):L.append(L[-1]+math.dist(P[a],P[b]))
    for side in(1,-1):
        d=6.
        while d<L[-1]-4:
            k=max(i for i,l in enumerate(L) if l<=d);k=min(k,len(n)-2);a,b=P[n[k]],P[n[k+1]];l=max(L[k+1]-L[k],.01);t=(d-L[k])/l;ux,uy=(b[0]-a[0])/l,(b[1]-a[1])/l;nx,ny=-uy*side,ux*side
            fw=rnd.uniform(13.5,17);dp=rnd.uniform(13,18);o=W['w']+rnd.uniform(6.5,8.5)+dp/2+row*rnd.uniform(20,23);cx=a[0]+ux*l*t+nx*o;cy=a[1]+uy*l*t+ny*o
            x=cx+ux*UG*(fw+1.5)+nx*VG*(dp+2);y=cy+uy*UG*(fw+1.5)+ny*VG*(dp+2);i=((x-X0)/2.5).astype(int);j=((y-Y0)/2.5).astype(int)
            if i.min()<1 or j.min()<1 or i.max()>=W2 or j.max()>=H2 or occ[j,i].any():d+=3.;continue
            c=rnd.choice((0,1,1,2));q=rnd.choice((-1,1));e=rnd.uniform(.25,.42)*dp;f=rnd.uniform(.38,.5)*fw
            loc=[(-fw/2,-dp/2),(fw/2,-dp/2),(fw/2,dp/2),(-fw/2,dp/2)] if c==0 else [(-fw/2,-dp/2+e),(-fw/2+fw-f,-dp/2+e),(fw/2-f,-dp/2),(fw/2,-dp/2),(fw/2,dp/2),(-fw/2,dp/2)] if c==1 else [(-fw/2,-dp/2),(-fw/2+f,-dp/2),(-fw/2+f,-dp/2+e),(fw/2,-dp/2+e),(fw/2,dp/2),(fw/2-f*.8,dp/2),(fw/2-f*.8,dp/2-e*.7),(-fw/2,dp/2-e*.7)]
            p=clean([(cx+ux*q*v+nx*w,cy+uy*q*v+ny*w) for v,w in loc]);stamp(p,1);LOT.append((cx,cy,ux,uy,nx,ny,fw,dp));lv=2 if rnd.random()<.18 else 1
            B.append(dict(p=p,h=2.75 if lv<2 else 5.6,st='house',seed=10**11+len(B),est=1,name='',A=area(p)));d+=fw+rnd.uniform(2.5,4)
# the two sources sometimes disagree by a metre or two: move buildings that touch a public street just clear of it
RG=defaultdict(list);nudged=0;left=0
for W in N['ways']:
    if W['cls'] in('rail','service') or W['bridge']:continue
    for i,j in zip(W['n'],W['n'][1:]):
        a,c=P[i],P[j];k=max(1,int(math.dist(a,c)//10)+1)
        for q in {(int((a[0]+(c[0]-a[0])*t/k)//20),int((a[1]+(c[1]-a[1])*t/k)//20)) for t in range(k+1)}:RG[q].append((a,c,W['w']))
def onstreet(p):
    best=(.3,0,0)
    for i in range(len(p)):
        a,c=p[i-1],p[i];k=max(1,int(math.dist(a,c)//1.5))
        for t in range(k):
            x,y=a[0]+(c[0]-a[0])*t/k,a[1]+(c[1]-a[1])*t/k
            for dx in(-1,0,1):
                for dy in(-1,0,1):
                    for A_,C_,w in RG.get((int(x//20)+dx,int(y//20)+dy),()):
                        L=math.dist(A_,C_) or 1e-6;t_=min(max(((x-A_[0])*(C_[0]-A_[0])+(y-A_[1])*(C_[1]-A_[1]))/L/L,0),1);f=(A_[0]+(C_[0]-A_[0])*t_,A_[1]+(C_[1]-A_[1])*t_);d=math.dist((x,y),f)-w
                        if d<best[0]:best=(d,f[0],f[1])
    return best
for b in B:
    if b['A']>1500:continue
    p0=b['p'];p=p0
    for _ in range(6):
        d,fx,fy=onstreet(p)
        if d>=.3:break
        cx=sum(q[0] for q in p)/len(p);cy=sum(q[1] for q in p)/len(p);l=math.dist((cx,cy),(fx,fy)) or 1;m=min(.5-d,2.);p=[(q[0]+(cx-fx)/l*m,q[1]+(cy-fy)/l*m) for q in p]
    if p is not p0:
        if onstreet(p)[0]>=0 and math.dist(p[0],p0[0])<5:b['p']=p;nudged+=1
        else:left+=1
print('LOTS moved off streets',nudged,'could not move',left)
for b in B:
    a=np.array(b['p']);z=bil(TER.astype(float),a[:,0],a[:,1],X0,Y0,5.);b['z']=float(max(z.max(),.9))+.12;b['zl']=float(z.min())-.8
pickle.dump(dict(B=B,occ=occ,bld=free,LOT=LOT),open(R+'build_cache/south_lots.pkl','wb'));print('LOTS mapped',real,'traced',traced,'estimated',len(B)-real-traced,Counter(b['st'] for b in B),'%.0fs'%(time.time()-T0))
W=[b for b in B if -11900<b['p'][0][1]<-9400 and 1700<b['p'][0][0]<4100];print('LOTS Willetton area: mapped',sum(not b['est'] and 'src' not in b for b in W),'traced',sum('src' in b for b in W),'estimated',sum(b['est'] for b in W))
