"""Stage 3: 500 m tiles. blender -b --factory-startup -P scripts/south_chunks.py -- part parts
Writes build_cache/chunks/c_X_Y.bin (JSON header + raw arrays, Godot axes) for godot/tools/bake_south.gd."""
import json,math,os,sys,pickle,random,time
import numpy as np
from collections import defaultdict
from mathutils import Vector
from mathutils.kdtree import KDTree
from mathutils.geometry import tessellate_polygon
def lerp(a,b,t):return tuple(p+(q-p)*t for p,q in zip(a,b))
T0=time.time();part,parts=map(int,sys.argv[sys.argv.index('--')+1:][:2]);R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
src=open(R+'scripts/south_net.py').read();exec(src[src.index('def raster('):src.index('HW,HH=')]);exec(src[src.index('def bil('):src.index('# ---------------- natural')])
N=pickle.load(open(R+'build_cache/south_net.pkl','rb'));Q=pickle.load(open(R+'build_cache/south_lots.pkl','rb'));X0,Y0,X1,Y1=-2000.,-12500.,5500.,-1000.;CH=500.;NCX=15;NCY=23
P,ZR,BASE,ways,TER,RH,DM,PL=N['P'],N['Zr'],N['BASE'],N['ways'],N['TER'].astype(float),N['RH'].astype(float),N['DM'].astype(float),N['PL']
OUT=R+'build_cache/chunks/';os.makedirs(OUT,exist_ok=True)
gy,gx=np.gradient(TER,5.);nl=np.sqrt(gx*gx+gy*gy+1);TN=np.dstack([-gx/nl,-gy/nl,1/nl])
tz=lambda x,y:bil(TER,x,y,X0,Y0,5.);dm=lambda x,y:bil(DM,x,y,X0,Y0,5.);RANK={'motorway':6,'trunk':5,'primary':4,'secondary':3,'tertiary':2,'residential':1,'unclassified':1,'living_street':1,'busway':1}
ck=lambda x,y:(min(max(int((x-X0)//CH),0),NCX-1),min(max(int((y-Y0)//CH),0),NCY-1))
mine=lambda c:(c[0]*7+c[1])%parts==part
kd=KDTree(len(P));[kd.insert((*p,0),i) for i,p in enumerate(P)];kd.balance()
exec(open(R+'scripts/road_surface.py').read());SF=Surface(P,ZR,[(a,b,W['w']) for W in ways if W['cls']!='rail' for a,b in zip(W['n'],W['n'][1:])],extra=N['NORTH'])
wayof=defaultdict(set);nadj=defaultdict(set)
for wi,W in enumerate(ways):
    for n in W['n']:wayof[n].add(wi)
    for a,b in zip(W['n'],W['n'][1:]):nadj[a].add(b);nadj[b].add(a)
class Mesh:
    def __init__(s):s.v=[];s.n=[];s.u=[];s.c=[];s.f=[]
    def poly(s,pts,uv,col,nrm=None):
        o=len(s.v)
        if nrm is None:
            a,b,c=pts[0],pts[1],pts[2];ux,uy,uz=b[0]-a[0],b[1]-a[1],b[2]-a[2];vx,vy,vz=c[0]-a[0],c[1]-a[1],c[2]-a[2];q=(uy*vz-uz*vy,uz*vx-ux*vz,ux*vy-uy*vx);l=math.sqrt(q[0]**2+q[1]**2+q[2]**2) or 1;nrm=[(q[0]/l,q[1]/l,q[2]/l)]*len(pts)
        s.v+=pts;s.n+=nrm;s.u+=uv;s.c+=[col]*len(pts)
        for i in range(1,len(pts)-1):s.f+=[o,o+i+1,o+i] # clockwise = front in Godot
M=defaultdict(lambda:defaultdict(Mesh));CR=defaultdict(list);CS=defaultdict(list);TREE=defaultdict(list);LAMP=defaultdict(list);FAR=defaultdict(Mesh);FART=defaultdict(Mesh)
def tri(L,pts):
    for i in range(1,len(pts)-1):L+=[pts[0],pts[i+1],pts[i]]
# ---------------- roads
def segd(p,a,b):
    dx,dy=b[0]-a[0],b[1]-a[1];L=dx*dx+dy*dy or 1e-9;t=min(max(((p[0]-a[0])*dx+(p[1]-a[1])*dy)/L,0),1);return math.hypot(p[0]-a[0]-dx*t,p[1]-a[1]-dy*t)
def covered(x,y,z,own,m=.1): # is another carriageway here?
    for co,i,d in kd.find_range((x,y,0),16):
        if abs(ZR[i]-z)>2.5:continue
        for w in wayof[i]:
            if w not in own and ways[w]['cls']!='rail':
                n=ways[w]['n'];k=n.index(i)
                for a,b in((k-1,k),(k,k+1)):
                    if 0<=a and b<len(n) and segd((x,y),P[n[a]],P[n[b]])<ways[w]['w']+m:return True
    return False
def rz(x,y,z):
    return float(SF.at(x,y,z)[0])
big={n for n in nadj if len(nadj[n])>2 and sum(ways[w]['cls'] not in('service','rail') for w in wayof[n])>1}
WHITE=(1,1,1)
for wi,W in enumerate(ways):
    n=W['n'];w=W['w'];cl=W['cls'];L=[];own={wi}
    if not any(mine(ck(*P[i])) for i in(n[0],n[-1],n[len(n)//2])) and not any(mine(ck(*P[i])) for i in n):continue
    dz=.008*RANK.get(cl,0)+(.004 if cl!='service' else 0)
    _n=np.array([P[i] for i in n]);_t=np.array([P[n[min(k+1,len(n)-1)]] for k in range(len(n))])-np.array([P[n[max(k-1,0)]] for k in range(len(n))]);_l=np.maximum(np.hypot(*_t.T),1e-6);_s=np.c_[_t[:,1]/_l,-_t[:,0]/_l]
    _h=[SF.at(_n[:,0]+_s[:,0]*o,_n[:,1]+_s[:,1]*o,ZR[n]) if cl!='rail' else ZR[n] for o in(-w,0,w)]
    for k,i in enumerate(n):
        a=P[n[max(k-1,0)]];b=P[n[min(k+1,len(n)-1)]];d=math.dist(a,b) or 1;nx,ny=(b[1]-a[1])/d,-(b[0]-a[0])/d;x,y=P[i]
        L.append([(x+nx*o,y+ny*o,float(_h[j][k])+dz) for j,o in enumerate((-w,0,w))]+[(nx,ny)])
    base='rail' if cl=='rail' else 'asphalt' if cl in('service','living_street','residential','unclassified','busway') and W['lanes']<3 else 'road%d'%W['lanes'];v=0
    for k in range(len(n)-1):
        A_,B_=L[k],L[k+1];l=math.dist(A_[1][:2],B_[1][:2]);c=ck((A_[1][0]+B_[1][0])/2,(A_[1][1]+B_[1][1])/2);v2=v+l
        if mine(c):
            mat='asphalt' if base.startswith('road') and (n[k] in big or n[k+1] in big) else base
            sc=(lambda q:q/11) if mat.startswith('road') or mat=='rail' else (lambda q:q/5)
            U=(0,.5,1) if mat.startswith('road') or mat=='rail' else (0,w/5,2*w/5)
            up=Vector((B_[1][0]-A_[1][0],B_[1][1]-A_[1][1],B_[1][2]-A_[1][2]));nn=Vector((*A_[3],0)).cross(up).normalized();nn=tuple(nn if nn.z>0 else -nn)
            for s in(0,1):
                q=[A_[s+1],B_[s+1],B_[s],A_[s]];M[c][mat].poly(q,[(U[s+1],sc(v)),(U[s+1],sc(v2)),(U[s],sc(v2)),(U[s],sc(v))],WHITE,[nn]*4);tri(CR[c],[(p[0],p[1],p[2]-dz) for p in q])
            if cl!='rail':
                for sg,e in((-1,0),(1,2)):
                    a,b=A_[e],B_[e];na,nb=A_[3],B_[3]
                    if W['bridge']:
                        for off,zz,h in((0,-1.2,1.2),):M[c]['concrete'].poly([(a[0],a[1],a[2]-1.2),(b[0],b[1],b[2]-1.2),b,a][::sg],[(v/3,0),(v2/3,0),(v2/3,.4),(v/3,.4)][::sg],(.8,.79,.76))
                        m=lerp(a,b,.5) if False else ((a[0]+b[0])/2,(a[1]+b[1])/2)
                        if not any(covered(x,y,a[2],own,1.) for x,y in(a[:2],m,b[:2])):
                            a2,b2=(a[0]-na[0]*sg*.3,a[1]-na[1]*sg*.3,a[2]),(b[0]-nb[0]*sg*.3,b[1]-nb[1]*sg*.3,b[2]);t_=lambda p:(p[0],p[1],p[2]+1.05)
                            for q in([a,b,t_(b),t_(a)][::sg],[b2,a2,t_(a2),t_(b2)][::sg],[t_(a),t_(b),t_(b2),t_(a2)][::sg]):M[c]['concrete'].poly(q,[(v/3,0),(v2/3,0),(v2/3,.35),(v/3,.35)],(.9,.89,.86));tri(CS[c],q)
                    elif cl!='service' and not covered(a[0],a[1],a[2],own) and not covered(b[0],b[1],b[2],own):
                        K=[(0,-.05),(0,.11),(.2,.11),(.24,-.4)];pa=[(a[0]+na[0]*sg*o,a[1]+na[1]*sg*o,a[2]+h) for o,h in K];pb=[(b[0]+nb[0]*sg*o,b[1]+nb[1]*sg*o,b[2]+h) for o,h in K]
                        for j in range(3):M[c]['concrete'].poly([pa[j],pb[j],pb[j+1],pa[j+1]][::-sg],[(v/2,j*.1),(v2/2,j*.1),(v2/2,j*.1+.1),(v/2,j*.1+.1)][::-sg],(1,1,.97))
            if W['bridge']:
                q=[(p[0],p[1],p[2]-1.2) for p in(A_[0],B_[0],B_[2],A_[2])];M[c]['concrete'].poly(q,[(p[0]/3,p[1]/3) for p in q],(.6,.59,.57))
                if k%6==3:
                    x,y=P[n[k]];g=float(tz(x,y));zt=ZR[n[k]]-1.2
                    if zt-g>2.8 and dm(x,y)>1.2:
                        r=.7;C_=[(x+r*math.cos(t*math.pi/5),y+r*math.sin(t*math.pi/5)) for t in range(10)]
                        for j in range(10):
                            p,q=C_[j],C_[(j+1)%10];f=[(*p,min(g,-1)-1),(*q,min(g,-1)-1),(*q,zt),(*p,zt)];N1=[(math.cos(t*math.pi/5),math.sin(t*math.pi/5),0) for t in(j,j+1,j+1,j)];M[c]['concrete'].poly(f,[(j/3,0),((j+1)/3,0),((j+1)/3,2),(j/3,2)],(.8,.79,.76),N1);tri(CS[c],f)
            elif abs(ZR[n[k]]-float(tz(*P[n[k]])))>.45: # raised edge: close the side
                for sg,e in((-1,0),(1,2)):a,b=A_[e],B_[e];M[c]['concrete'].poly([(a[0],a[1],a[2]-3),(b[0],b[1],b[2]-3),b,a][::sg],[(v/3,0),(v2/3,0),(v2/3,1),(v/3,1)],(.7,.69,.66))
        # lamps and verge trees
        if cl not in('service','rail') and mine(c) and not W['bridge']:
            if int(v/42)!=int(v2/42):
                sg=1 if (wi%2) else -1;e=A_[2 if sg>0 else 0];x,y=e[0]+A_[3][0]*sg*1.,e[1]+A_[3][1]*sg*1.
                if not covered(x,y,e[2],own,.6) and not any(2.5<ZR[i]-e[2]<11 and d<max(ways[q]['w'] for q in wayof[i])+3.5 for co,i,d in kd.find_range((x,y,0),18)):LAMP[c].append((x,y,float(tz(x,y)),math.atan2(-A_[3][1]*sg,-A_[3][0]*sg),7. if w<5 else 9.5))
            if cl in('residential','living_street','tertiary','unclassified','secondary'):
                for sg in(1,-1):
                    r=random.Random(wi*1000+k*2+sg)
                    if r.random()<l/26:
                        e=A_[2 if sg>0 else 0];o=r.uniform(2.3,3.4);x,y=e[0]+A_[3][0]*sg*o,e[1]+A_[3][1]*sg*o;i,j=int((x-X0)/2.5),int((y-Y0)/2.5)
                        if 0<=i<Q['bld'].shape[1] and 0<=j<Q['bld'].shape[0] and not Q['bld'][j,i] and dm(x,y)>1.6:TREE[c].append((x,y,float(tz(x,y)),r.uniform(4.5,9.5),r.randrange(4)))
        v=v2
ends={n for W in ways if W['cls']!='rail' for n in(W['n'][0],W['n'][-1])}
for n in ends: # close the wedge where two road pieces meet at an angle
    x,y=P[n];c=ck(x,y)
    if not mine(c) or len(wayof[n])<2 and len(nadj[n])<2:continue
    r=max(ways[w]['w'] for w in wayof[n]);a_=np.arange(16)*math.pi/8;h_=SF.at(x+r*np.cos(a_),y+r*np.sin(a_),ZR[n])-.004;cp=[(x+r*math.cos(t),y+r*math.sin(t),float(h)) for t,h in zip(a_,h_)];m=(x,y,float(ZR[n])-.004)
    for j in range(16):q=[m,cp[j],cp[(j+1)%16]];M[c]['asphalt'].poly(q,[(p[0]/5,p[1]/5) for p in q],WHITE,[(0,0,1)]*3);tri(CR[c],q)
for n in big: # junction centre hides overlapping lane lines
    x,y=P[n];c=ck(x,y)
    if not mine(c) or any(ways[w]['bridge'] for w in wayof[n]):continue
    r=max(ways[w]['w'] for w in wayof[n])*.98;T_=[(x+r*math.cos(t*math.pi/8),y+r*math.sin(t*math.pi/8)) for t in range(16)];m=(x,y,rz(x,y,ZR[n])+.07);ring=[(a,b,rz(a,b,ZR[n])+.066) for a,b in T_]
    for j in range(16):q=[m,ring[j],ring[(j+1)%16]];M[c]['asphalt'].poly(q,[(p[0]/5,p[1]/5) for p in q],WHITE,[(0,0,1)]*3)
# dual carriageways crossing leave slivers of grass between their junction points: pave them
def hull(p):
    p=sorted(set(p));h=[]
    for s in(p,p[::-1]):
        k=len(h)
        for q in s:
            while len(h)-k>1 and (h[-1][0]-h[-2][0])*(q[1]-h[-2][1])-(h[-1][1]-h[-2][1])*(q[0]-h[-2][0])<=0:h.pop()
            h.append(q)
        h.pop()
    return h
_b=sorted(n for n in big if not any(ways[w]['bridge'] for w in wayof[n]));_g={n:n for n in _b}
def _top(n):
    while _g[n]!=n:n=_g[n]
    return n
_c=defaultdict(list)
for n in _b:_c[int(P[n][0]//24),int(P[n][1]//24)].append(n)
for n in _b:
    for i in(-1,0,1):
        for j in(-1,0,1):
            for m in _c.get((int(P[n][0]//24)+i,int(P[n][1]//24)+j),[]):
                if m<n and math.dist(P[n],P[m])<24 and abs(ZR[n]-ZR[m])<1:_g[_top(n)]=_top(m)
_c=defaultdict(list)
for n in _b:_c[_top(n)].append(n)
paved=0
for g_ in _c.values():
    h=hull([tuple(map(float,P[n])) for n in g_]) if len(g_)>2 else []
    if len(h)<3 or max(math.dist(a,b) for a in h for b in h)>46:continue
    m=(sum(p[0] for p in h)/len(h),sum(p[1] for p in h)/len(h));c=ck(*m);zm=sum(float(ZR[n]) for n in g_)/len(g_)
    if not mine(c):continue
    paved+=1
    for a,b in zip(h,h[1:]+h[:1]):
        k=max(1,math.ceil(max(math.dist(a,b),math.dist(a,m),math.dist(b,m))/4));pt=lambda i,j:(m[0]+((a[0]-m[0])*(i-j)+(b[0]-m[0])*j)/k,m[1]+((a[1]-m[1])*(i-j)+(b[1]-m[1])*j)/k)
        for i in range(1,k+1):
            for j in range(i):
                for t in([pt(i-1,j),pt(i,j),pt(i,j+1)],[pt(i-1,j),pt(i,j+1),pt(i-1,j+1)] if j<i-1 else None):
                    if t:
                        z_=[rz(*p,zm) for p in t];M[c]['asphalt'].poly([(*p,z+.064) for p,z in zip(t,z_)],[(p[0]/5,p[1]/5) for p in t],WHITE,[(0,0,1)]*3);tri(CR[c],[(*p,z-.004) for p,z in zip(t,z_)])
print('JUNCTIONS paved over',paved)
# ---------------- paths
for fi,F in enumerate(N['FOOT']):
    g=F['g'];w=F['w']
    if not any(mine(ck(*p)) for p in g):continue
    pts=[g[0]]
    for a,b in zip(g,g[1:]):
        k=max(1,math.ceil(math.dist(a,b)/2.5));pts+=[(a[0]+(b[0]-a[0])*t/k,a[1]+(b[1]-a[1])*t/k) for t in range(1,k+1)]
    a=np.array(pts);ok=(a[:,0]>X0)&(a[:,0]<X1)&(a[:,1]>Y0)&(a[:,1]<Y1);z=tz(a[:,0],a[:,1])+.07;on=dm(a[:,0],a[:,1])<.25
    if F['bridge']:
        s=np.r_[0,np.cumsum(np.hypot(*np.diff(a,axis=0).T))];lo=z[0]+(z[-1]-z[0])*s/max(s[-1],.1);need=3.2 if (z<.3).any() and not on.any() else 6. if on.any() else 0;top=max(z.max(),z.min()+need)
        z=np.minimum(np.maximum(lo,top),np.minimum(z[0]+s*.14,z[-1]+(s[-1]-s)*.14)) if need else lo;over=dm(a[:,0],a[:,1])<1.2
        if over.any(): # always 5 m clear of the road below; steep ends stand in for stairs
            need_=SF.at(a[over,0],a[over,1],tz(a[over,0],a[over,1]))+5.;z=np.maximum(z,(need_[None]-np.abs(s[:,None]-s[over][None])*.55).max(1))
        on[:]=False
    d=np.gradient(a,axis=0);l=np.hypot(d[:,0],d[:,1])+1e-9;nx,ny=d[:,1]/l*w,-d[:,0]/l*w
    for k in range(len(a)-1):
        if not ok[k] or not ok[k+1] or on[k] or on[k+1]:continue
        c=ck(*a[k])
        if not mine(c):continue
        zz=lambda i,s:float(z[i]) if F['bridge'] else float(tz(a[i,0]+nx[i]*s,a[i,1]+ny[i]*s))+.07
        q=[(a[k,0]+nx[k],a[k,1]+ny[k],zz(k,1)),(a[k+1,0]+nx[k+1],a[k+1,1]+ny[k+1],zz(k+1,1)),(a[k+1,0]-nx[k+1],a[k+1,1]-ny[k+1],zz(k+1,-1)),(a[k,0]-nx[k],a[k,1]-ny[k],zz(k,-1))]
        M[c]['path'].poly(q,[(p[0]/2,p[1]/2) for p in q],WHITE,[(0,0,1)]*4)
        if F['bridge']:
            tri(CR[c],q);M[c]['concrete'].poly([(p[0],p[1],p[2]-.4) for p in q[::-1]],[(p[0]/3,p[1]/3) for p in q],(.7,.7,.68))
            for a_,b_ in((q[0],q[1]),(q[2],q[3])):
                f=[(a_[0],a_[1],a_[2]-.4),(b_[0],b_[1],b_[2]-.4),(b_[0],b_[1],b_[2]+1.1),(a_[0],a_[1],a_[2]+1.1)];M[c]['rail_steel'].poly(f,[(0,0),(1,0),(1,1),(0,1)],(.5,.55,.6));M[c]['rail_steel'].poly(f[::-1],[(0,0),(1,0),(1,1),(0,1)],(.5,.55,.6));tri(CS[c],f)
# ---------------- buildings
WALLS=[('brick_red',(1,1,1)),('brick_red',(.9,.82,.78)),('brick_cream',(1,1,1)),('brick_cream',(.95,.9,.82)),('render',(.92,.9,.85)),('render',(.8,.78,.74)),('render',(.97,.96,.94)),('brick_cream',(.85,.78,.7))]
ROOFS=[(.50,.20,.12),(.42,.17,.11),(.30,.15,.11),(.22,.22,.23),(.33,.34,.35),(.18,.15,.14),(.45,.40,.34),(.55,.52,.46),(.48,.24,.15)]
def inside(p,x,y):
    k=False
    for i in range(len(p)):
        a,b=p[i-1],p[i]
        if (a[1]>y)!=(b[1]>y) and x<a[0]+(y-a[1])*(b[0]-a[0])/(b[1]-a[1]):k=not k
    return k
def rects(p):
    e=max(range(len(p)),key=lambda i:math.dist(p[i-1],p[i]));a,b=p[e-1],p[e];L=math.dist(a,b);ux,uy=(b[0]-a[0])/L,(b[1]-a[1])/L;loc=[(x*ux+y*uy,-x*uy+y*ux) for x,y in p];back=lambda x,y:(x*ux-y*uy,x*uy+y*ux)
    bad=0;tot=0
    for i in range(len(loc)):
        dx,dy=loc[i][0]-loc[i-1][0],loc[i][1]-loc[i-1][1];l=math.hypot(dx,dy);tot+=l;bad+=l if min(abs(dx),abs(dy))>.25*l else 0
    def cl(v):
        r=[]
        for q in sorted(v):
            if not r or q-r[-1]>.9:r.append(q)
        return r
    X=cl(q[0] for q in loc);Y=cl(q[1] for q in loc)
    if bad>.3*tot or len(X)>11 or len(Y)>11 or len(X)<2 or len(Y)<2:return None,back
    C=[[inside(loc,(X[i]+X[i+1])/2,(Y[j]+Y[j+1])/2) for i in range(len(X)-1)] for j in range(len(Y)-1)];left={(i,j) for j in range(len(Y)-1) for i in range(len(X)-1) if C[j][i]};out=[]
    while left and len(out)<5:
        best=None
        for j0 in range(len(Y)-1):
            for i0 in range(len(X)-1):
                if not C[j0][i0]:continue
                mi=len(X)-1
                for j1 in range(j0,len(Y)-1):
                    i1=i0
                    while i1<mi and C[j1][i1]:i1+=1
                    mi=i1
                    if mi<=i0:break
                    new=sum((X[i+1]-X[i])*(Y[j+1]-Y[j]) for i in range(i0,mi) for j in range(j0,j1+1) if(i,j) in left);al=(X[mi]-X[i0])*(Y[j1+1]-Y[j0]);sc=new+.25*al
                    if new>.5 and (best is None or sc>best[0]):best=(sc,i0,mi,j0,j1+1)
        if not best:break
        _,a0,a1,b0,b1=best;out.append((X[a0],X[a1],Y[b0],Y[b1]));left-={(i,j) for i in range(a0,a1) for j in range(b0,b1)}
    return out,back
KIND={'band':(3.8,9),'resi':(3.15,4.2),'punch':(3.7,3.2),'metal':(8,3),'shop':(4.2,4)}
def hip(c,x0,x1,y0,y1,z,back,col,bump):
    o=.55;x0-=o;x1+=o;y0-=o;y1+=o;w,l=y1-y0,x1-x0;h=min(w,l)/2*.44+bump;f=lambda x,y,q:(*back(x,y),q);m=M[c]
    if l>=w:r0,r1=(x0+w/2,(y0+y1)/2),(x1-w/2,(y0+y1)/2)
    else:r0,r1=((x0+x1)/2,y0+l/2),((x0+x1)/2,y1-l/2)
    A_,B_,C_,D_=f(x0,y0,z),f(x1,y0,z),f(x1,y1,z),f(x0,y1,z);p,q=f(*r0,z+h),f(*r1,z+h);S=[[A_,B_,q,p],[C_,D_,p,q],[B_,C_,q],[D_,A_,p]] if l>=w else [[D_,A_,p,q],[B_,C_,q,p],[A_,B_,p],[C_,D_,q]]
    for s in S:
        a,b=Vector(s[0]),Vector(s[1]);d=(b-a).normalized();nn=d.cross(Vector(s[2])-a).normalized();up=nn.cross(d);m['rooftile'].poly(s,[((Vector(t)-a).dot(d)/3,(Vector(t)-a).dot(up)/3) for t in s],col)
    for a,b in((A_,B_),(B_,C_),(C_,D_),(D_,A_)):m['plain'].poly([(a[0],a[1],a[2]-.17),(b[0],b[1],b[2]-.17),b,a],[(0,0)]*4,(.86,.85,.82))
    m['plain'].poly([(t[0],t[1],t[2]-.17) for t in(D_,C_,B_,A_)],[(0,0)]*4,(.8,.79,.76))
local=[i for i in range(len(P)) if any(ways[w]['cls'] in('residential','living_street','tertiary','unclassified','secondary') for w in wayof[i])];kl=KDTree(len(local));[kl.insert((*P[i],0),i) for i in local];kl.balance();LR=defaultdict(list)
stat=defaultdict(int)
for b in Q['B']:
    p=b['p'];cx=sum(q[0] for q in p)/len(p);cy=sum(q[1] for q in p)/len(p);c=ck(cx,cy)
    if not mine(c):continue
    r=random.Random(b['seed']);z0,zl=b['z'],b['zl'];zt=z0+b['h'];st=b['st'];m=M[c];n=len(p);roofc=r.choice(ROOFS);wm,wc=r.choice(WALLS);flat=True
    if st=='house':
        two=b['h']>4;off=r.randrange(4);run=0
        for i in range(n):
            a,d=p[i-1],p[i];l=math.dist(a,d);k=max(1,round(l/4));u0=(off+run)/4;u1=u0+(k/4 if l>1.6 else .02);run+=k
            m[wm].poly([(*a,z0),(*d,z0),(*d,zt),(*a,zt)],[(u0,0),(u1,0),(u1,1 if two else .5),(u0,1 if two else .5)],wc);m[wm+'_plain'].poly([(*a,zl),(*d,zl),(*d,z0),(*a,z0)],[(0,0),(l/4,0),(l/4,(z0-zl)/2.8),(0,(z0-zl)/2.8)],wc)
        rs,back=rects(p)
        if rs:
            flat=False
            for k,q in enumerate(rs):hip(c,*q,zt,back,roofc,0)
    elif st=='shed':
        for i in range(n):a,d=p[i-1],p[i];m['render_plain'].poly([(*a,zl),(*d,zl),(*d,zt),(*a,zt)],[(0,0),(1,0),(1,1),(0,1)],wc)
    else:
        fh,bw=KIND[st];s=0;o=(r.randrange(8),r.randrange(8));tint=r.choice([(.62,.58,.52),(.7,.68,.64),(.5,.47,.43),(.55,.4,.32),(.74,.73,.7),(.45,.46,.48)])
        for i in range(n):
            a,d=p[i-1],p[i];l=math.dist(a,d)
            if st=='shop':
                m['facade_shop'].poly([(*a,z0),(*d,z0),(*d,z0+3.6),(*a,z0+3.6)],[(s/32,0),((s+l)/32,0),((s+l)/32,1),(s/32,1)],tint);m['render_plain'].poly([(*a,z0+3.6),(*d,z0+3.6),(*d,zt),(*a,zt)],[(0,0),(l/4,0),(l/4,.5),(0,.5)],tint)
            else:m['facade_'+st].poly([(*a,z0),(*d,z0),(*d,zt),(*a,zt)],[((s/bw+o[0])/8,o[1]/8),(((s+l)/bw+o[0])/8,o[1]/8),(((s+l)/bw+o[0])/8,((zt-z0)/fh+o[1])/8),((s/bw+o[0])/8,((zt-z0)/fh+o[1])/8)],tint)
            m['render_plain'].poly([(*a,zl),(*d,zl),(*d,z0),(*a,z0)],[(0,0),(l/4,0),(l/4,.2),(0,.2)],tint);s+=l
            if b['h']>4: # parapet
                nx,ny=(d[1]-a[1])/l*.25,-(d[0]-a[0])/l*.25;a2,d2=(a[0]-nx,a[1]-ny),(d[0]-nx,d[1]-ny)
                for q in([(*a,zt),(*d,zt),(*d,zt+.7),(*a,zt+.7)],[(*d2,zt),(*a2,zt),(*a2,zt+.7),(*d2,zt+.7)],[(*a,zt+.7),(*d,zt+.7),(*d2,zt+.7),(*a2,zt+.7)]):m['render_plain'].poly(q,[(0,0),(l/4,0),(l/4,.1),(0,.1)],tint)
    for i in range(n):a,d=p[i-1],p[i];tri(CS[c],[(*a,zl),(*d,zl),(*d,zt),(*a,zt)])
    tt=[t if area_ok else t[::-1] for t in tessellate_polygon([[Vector((x,y,0)) for x,y in p]]) for area_ok in [((p[t[1]][0]-p[t[0]][0])*(p[t[2]][1]-p[t[0]][1])-(p[t[1]][1]-p[t[0]][1])*(p[t[2]][0]-p[t[0]][0]))>0]]
    for t in tt:
        q=[(*p[i],zt) for i in t];tri(CS[c],q)
        if flat:m['roof'].poly(q,[(x/8,y/8) for x,y,_ in q],tuple(.5+.3*x for x in wc))
    # far version: coloured box
    tall=b['h']>9;ff=(FART if tall else FAR)[c];wcol={'brick_red':(.28,.15,.11),'brick_cream':(.42,.34,.25)}.get(wm,(.52,.49,.45)) if st in('house','shed') else (.5,.48,.45)
    if b['A']>70:
        for i in range(n):a,d=p[i-1],p[i];ff.poly([(*a,zl),(*d,zl),(*d,zt),(*a,zt)],[(0,0)]*4,wcol)
        if not flat and rs:
            for x0,x1,y0,y1 in rs[:2]:
                w_=min(x1-x0,y1-y0)/2;zz=zt+w_*.44;A_,B_,C_,D_=[(*back(x,y),zt) for x,y in((x0,y0),(x1,y0),(x1,y1),(x0,y1))]
                u_,v_=((x0+w_,(y0+y1)/2),(x1-w_,(y0+y1)/2)) if x1-x0>=y1-y0 else (((x0+x1)/2,y0+w_),((x0+x1)/2,y1-w_));u_=(*back(*u_),zz);v_=(*back(*v_),zz)
                for s in([A_,B_,v_,u_],[C_,D_,u_,v_],[B_,C_,v_],[D_,A_,u_]) if x1-x0>=y1-y0 else ([D_,A_,u_,v_],[B_,C_,v_,u_],[A_,B_,u_],[C_,D_,v_]):ff.poly(s,[(0,0)]*len(s),tuple(.6*x for x in roofc))
        else:
            for t in tt:ff.poly([(*p[i],zt) for i in t],[(0,0)]*3,(.42,.41,.40))
    stat[st]+=1
    if st=='house' and b['A']>80:
        co,i,d=kl.find((cx,cy,0)) # driveway to the nearest street
        if d<34:
            W=next(ways[w] for w in wayof[i] if ways[w]['cls'] in('residential','living_street','tertiary','unclassified','secondary'));e=min(range(n),key=lambda k:math.dist(((p[k-1][0]+p[k][0])/2,(p[k-1][1]+p[k][1])/2),P[i])+(6 if math.dist(p[k-1],p[k])<3 else 0));a=((p[e-1][0]+p[e][0])/2,(p[e-1][1]+p[e][1])/2);k=ways[next(iter(wayof[i]))]['n'];l=math.dist(a,P[i])
            dx,dy=(P[i][0]-a[0])/l,(P[i][1]-a[1])/l;l=min(l-W['w']*.9,26);st_=max(2,int(l/2));pr=None
            if l>1.5:
                for s in range(st_+1):
                    x,y=a[0]+dx*l*s/st_,a[1]+dy*l*s/st_;q=[(x-dy*1.5,y+dx*1.5),(x+dy*1.5,y-dx*1.5)];q=[(*t,float(tz(*t))+.05) for t in q]
                    if pr:f=[pr[1],q[1],q[0],pr[0]];m['path'].poly(f,[(t[0]/2,t[1]/2) for t in f],(.92,.88,.84) if b['seed']%3 else (.75,.55,.45),[(0,0,1)]*4)
                    pr=q
        for k in range(r.choice((2,3,3,4,5))):
            t=r.uniform(0,6.28);o=math.sqrt(b['A'])*.5+r.uniform(2.5,7);x,y=cx+math.cos(t)*o,cy+math.sin(t)*o;i,j=int((x-X0)/2.5),int((y-Y0)/2.5)
            if 0<=i<Q['bld'].shape[1] and 0<=j<Q['bld'].shape[0] and not Q['bld'][j,i] and dm(x,y)>2 and tz(x,y)>.8:TREE[c].append((x,y,float(tz(x,y)),r.uniform(1.2,2.4) if r.random()<.45 else r.uniform(3.5,8.5),r.randrange(4)))
# ---------------- back and side fences of the estimated lots
FC=[(.62,.60,.52),(.42,.43,.42),(.35,.38,.33),(.70,.67,.60)]
for li,(cx,cy,ux,uy,nx,ny,fw,dp) in enumerate(Q['LOT']):
    c=ck(cx,cy)
    if not mine(c):continue
    w_=fw/2+1.3;b_=dp/2+5.5;f_=-dp/2+3;col=FC[(li//7)%4];pt=lambda a,b:(cx+ux*a+nx*b,cy+uy*a+ny*b)
    for a,b in((pt(-w_,f_),pt(-w_,b_)),(pt(-w_,b_),pt(w_,b_))):
        k=max(1,round(math.dist(a,b)/4));q=[lerp(a,b,i/k) for i in range(k+1)]
        for p0,p1 in zip(q,q[1:]):
            m_=lerp(p0,p1,.5);ij=[(int((x-X0)/2.5),int((y-Y0)/2.5)) for x,y in(p0,m_,p1)]
            if any(not(0<=i<Q['bld'].shape[1] and 0<=j<Q['bld'].shape[0]) or Q['bld'][j,i] for i,j in ij) or min(dm(*p0),dm(*m_),dm(*p1))<4 or min(tz(*p0),tz(*p1))<.9:continue
            f=[(*p0,float(tz(*p0))-.1),(*p1,float(tz(*p1))-.1),(*p1,float(tz(*p1))+1.75),(*p0,float(tz(*p0))+1.75)];M[c]['fence'].poly(f,[(0,0),(4,0),(4,1),(0,1)],col);M[c]['fence'].poly(f[::-1],[(0,1),(4,1),(4,0),(0,0)],col);tri(CS[c],f)
# ---------------- terrain, ground cover, park trees
OSMT=defaultdict(list)
for k,i,t,g in N['nodes_land']:
    if t.get('natural')=='tree':x,y=(g[0][0]-115.857)*94512,(g[0][1]+31.957)*110870;OSMT[ck(x,y)].append((x,y))
bbox=lambda q:(min(min(p[0] for p in o) for o in q[0]),min(min(p[1] for p in o) for o in q[0]),max(max(p[0] for p in o) for o in q[0]),max(max(p[1] for p in o) for o in q[0])) if q[0] else (1e9,1e9,-1e9,-1e9)
BX={k:[(bbox(q),q) for q in v] for k,v in PL.items()}
yup=np.array([[1,0,0],[0,0,1],[0,-1,0]],float)
def write(c):
    x0,y0=X0+c[0]*CH,Y0+c[1]*CH;i0,j0=c[0]*100,c[1]*100;H=TER[j0:j0+101,i0:i0+101]
    if H.max()<-.3 and c not in M:return 0
    here=lambda k:[q for b,q in BX.get(k,[]) if b[2]>x0-3 and b[0]<x0+CH+3 and b[3]>y0-3 and b[1]<y0+CH+3]
    st_=CH/255;rs=lambda k:raster(here(k),x0-st_/2,y0-st_/2,st_,256,256);mk=np.dstack([rs('grass'),rs('paved'),rs('sand'),rs('wood')]).astype(np.uint8)*255
    w=rs('water')
    r=random.Random(c[0]*100+c[1]);T_=TREE[c]
    for x,y in OSMT[c]:
        if dm(x,y)>.3:T_.append((x,y,float(tz(x,y)),r.uniform(5,12),r.randrange(4)))
    for ch,dens in((3,1/75.),(0,1/900.)): # bush and parkland
        jj,ii=np.nonzero(mk[...,ch]);k=int(len(jj)*st_*st_*dens)
        for _ in range(k):
            q=r.randrange(len(jj));x,y=x0+(ii[q]+r.random()-.5)*st_,y0+(jj[q]+r.random()-.5)*st_;a,b=int((x-X0)/2.5),int((y-Y0)/2.5)
            if 0<=a<Q['bld'].shape[1] and 0<=b<Q['bld'].shape[0] and not Q['bld'][b,a] and dm(x,y)>2.2 and tz(x,y)>.7 and x0<x<x0+CH and y0<y<y0+CH:T_.append((x,y,float(tz(x,y)),r.uniform(5,14) if ch==3 or r.random()<.9 else 2,r.randrange(4)))
    for q in here('pool'):
        for o in q[0]:
            if ck(*o[0])==c and len(o)>3:
                o=o[:-1];z=max(float(tz(*t)) for t in o)+.05
                for t in tessellate_polygon([[Vector((*t,0)) for t in o]]):
                    f=[(*o[k],z) for k in t];f=f if (f[1][0]-f[0][0])*(f[2][1]-f[0][1])-(f[1][1]-f[0][1])*(f[2][0]-f[0][0])>0 else f[::-1];M[c]['pool'].poly(f,[(0,0)]*3,WHITE)
    gx_,gy_=np.meshgrid(np.arange(101)*5.,np.arange(101)*5.);tv=np.dstack([x0+gx_,y0+gy_,H]).reshape(-1,3);tn=TN[j0:j0+101,i0:i0+101].reshape(-1,3);I=np.arange(101*101).reshape(101,101);a,b,d,e=I[:-1,:-1].ravel(),I[:-1,1:].ravel(),I[1:,1:].ravel(),I[1:,:-1].ravel()
    keep=np.maximum.reduce([tv[q,2] for q in(a,b,d,e)])>-1.6;tf=np.stack([a,d,b,a,e,d],1)[keep].ravel()
    f5=np.ix_(range(0,101,5),range(0,101,5));fv=tv.reshape(101,101,3)[f5].copy();fv[...,2]-=.5;fn=tn.reshape(101,101,3)[f5];I=np.arange(441).reshape(21,21);a,b,d,e=I[:-1,:-1].ravel(),I[:-1,1:].ravel(),I[1:,1:].ravel(),I[1:,:-1].ravel()
    hd=dict(x=c[0],y=c[1],origin=[x0+CH/2,0,-(y0+CH/2)],surf=[],arr={});buf=[];pos=0;org=np.array(hd['origin'])
    def put(a):
        nonlocal pos
        b=a.tobytes();q=[pos,len(b)];buf.append(b);pos+=len(b);return q
    G3=lambda a:((np.asarray(a,float).reshape(-1,3)@yup.T)-org).astype('<f4')
    def surf(name,mat,v,n,u,cc,f):
        hd['surf'].append(dict(node=name,mat=mat,v=put(G3(v)),n=put((np.asarray(n,float).reshape(-1,3)@yup.T).astype('<f4')),u=put((np.asarray(u,float)*[1,-1]).astype('<f4')),c=put(np.concatenate([np.asarray(cc,float),np.ones((len(cc),1))],1).astype('<f4')) if cc is not None else None,f=put(np.asarray(f,'<i4'))))
    if len(tf):surf('ground','ground',tv,tn,np.dstack([gx_/CH,gy_/CH]).reshape(-1,2),None,tf)
    surf('far_ground','far',fv.reshape(-1,3),fn.reshape(-1,3),np.dstack([(fv[...,0]-X0)/(X1-X0),(fv[...,1]-Y0)/(Y1-Y0)]).reshape(-1,2),None,np.stack([a,d,b,a,e,d],1).ravel())
    for m,g in sorted(M[c].items()):
        if g.f:surf(('road_' if m in('asphalt','path','rail') or m.startswith('road') and m!='roof' and m!='rooftile' else 'bld_')+m,m,g.v,g.n,g.u,g.c,g.f)
    for nm,g in(('far_low',FAR[c]),('far_tall',FART[c])):
        if g.f:surf(nm,'far_building',g.v,g.n,g.u,g.c,g.f)
    hd['arr']['height']=put(H[::-1].astype('<f4').copy()) # rows run north to south = +Z
    hd['arr']['mask']=put(mk[::-1].copy())
    if CR[c]:hd['arr']['road_col']=put(G3(CR[c]))
    if CS[c]:hd['arr']['solid_col']=put(G3(CS[c]))
    if T_:t=np.array(T_);hd['arr']['trees']=put(np.concatenate([G3(t[:,:3]),t[:,3:5]],1).astype('<f4'))
    if LAMP[c]:t=np.array(LAMP[c]);hd['arr']['lamps']=put(np.concatenate([G3(t[:,:3]),t[:,3:5]],1).astype('<f4'))
    h=json.dumps(hd).encode();h+=b' '*((4-len(h)%4)%4);open(OUT+'c_%d_%d.bin'%c,'wb').write(len(h).to_bytes(4,'little')+h+b''.join(buf));return sum(s['f'][1]//12 for s in hd['surf'])
tot=0;cnt=0;tr=0
for i in range(NCX):
    for j in range(NCY):
        if mine((i,j)):
            t=write((i,j));tot+=t;cnt+=t>0;tr+=len(TREE[(i,j)])
print('CHUNKS part',part,'tiles',cnt,'triangles',tot,'trees',tr,dict(stat),'%.0fs'%(time.time()-T0))
