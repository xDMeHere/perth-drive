# Shared by build_game_map.py and the south_*.py scripts: smooth road heights.
import numpy as np
SIG={'motorway':45.,'trunk':32.,'primary':26.,'secondary':24.,'tertiary':18.,'rail':60.} # metres of smoothing along the road; others 13
def settle(T,ea,eb,ed,es,na,nb,fixed=(),passes=2):
    """Smooths heights along the network (edges ea-eb of length ed, smoothing es metres) while neighbouring lanes (na-nb) keep one level."""
    n=len(T);T=np.asarray(T,float).copy();h=np.maximum(ed,.3);m=np.bincount(ea,h/2,n)+np.bincount(eb,h/2,n)+1e-3;k=es*es/2/passes/h;kn=1.5*np.minimum(m[na],m[nb])
    A=np.r_[ea,na];B=np.r_[eb,nb];K=np.r_[k,kn]
    M=m.copy();M[list(fixed)]=1e9
    L=lambda x:(lambda f:np.bincount(A,f,n)-np.bincount(B,f,n))(K*(x[A]-x[B]))
    D=M+np.bincount(A,K,n)+np.bincount(B,K,n)
    for _ in range(passes):
        b=M*T;x=T.copy();r=b-M*x-L(x);z=r/D;p=z.copy();rz=r@z
        for it in range(600): # conjugate gradient
            q=M*p+L(p);a=rz/(p@q+1e-30);x+=a*p;r-=a*q
            if np.abs(r/D).max()<2e-4:break
            z=r/D;t=r@z;p=z+t/rz*p;rz=t
        T=x
    return T
RAD=14.
class Surface:
    """One smooth height for all roads near a point: a local plane fitted to the road centre lines around it. Levels 2.5 m apart stay separate."""
    def __init__(s,P,Z,segs,step=2.5,extra=None):
        P=np.asarray(P,float);Z=np.asarray(Z,float);a=np.array([q[0] for q in segs]);b=np.array([q[1] for q in segs]);g=np.array([q[2] for q in segs],float)
        d=np.hypot(*(P[b]-P[a]).T);c=np.maximum(1,np.ceil(d/step)).astype(int);i=np.repeat(np.arange(len(a)),c);t=(np.arange(len(i))-np.repeat(np.cumsum(c)-c,c)+.5)/c[i]
        x=P[a[i]]*(1-t[:,None])+P[b[i]]*t[:,None];z=Z[a[i]]*(1-t)+Z[b[i]]*t;w=(d/c)[i]*g[i]
        if extra is not None and len(extra):e=np.asarray(extra,float);x=np.r_[x,e[:,:2]];z=np.r_[z,e[:,2]];w=np.r_[w,e[:,3]]
        s.o=x.min(0)-RAD*2;s.nx=int((x[:,0].max()-s.o[0])/RAD)+4;ny=int((x[:,1].max()-s.o[1])/RAD)+4
        k=s.cell(x);o=np.argsort(k,kind='stable');s.x,s.z,s.w=x[o],z[o],w[o];s.st=np.searchsorted(k[o],np.arange(s.nx*ny+1));s.nc=s.nx*ny
    def cell(s,x):q=((x-s.o)/RAD).astype(int);return q[:,1]*s.nx+q[:,0]
    def at(s,x,y,z0):
        x=np.atleast_1d(np.asarray(x,float));y=np.atleast_1d(np.asarray(y,float));z0=np.broadcast_to(np.asarray(z0,float),x.shape).copy();out=z0.copy()
        for c0 in range(0,len(x),40000):out[c0:c0+40000]=s._at(np.c_[x,y][c0:c0+40000],z0[c0:c0+40000])
        return out
    def _at(s,q,z0):
        n=len(q);M=np.zeros((9,n));inside=(q>s.o+RAD).all(1);kc=np.where(inside,s.cell(np.maximum(q,s.o)),0)
        for dy in(-1,0,1):
            for dx in(-1,0,1):
                k=kc+dy*s.nx+dx;ok=inside&(k>=0)&(k<s.nc);k=np.where(ok,k,0);a=s.st[k];c=np.where(ok,s.st[k+1]-a,0);tot=c.sum()
                if not tot:continue
                i=np.repeat(np.arange(n),c);j=np.arange(tot)-np.repeat(np.cumsum(c)-c,c)+a[i];u=s.x[j]-q[i];r=(u*u).sum(1)/RAD**2;v=s.z[j]-z0[i];l=(v/2.5)**2
                f=(r<1)&(l<1);i,j,u,r,v,l=i[f],j[f],u[f],r[f],v[f],l[f];w=s.w[j]*(1-r)**3*(1-l)**2;X,Y=u.T
                for m,val in enumerate((w,w*X,w*Y,w*X*X,w*X*Y,w*Y*Y,w*v,w*X*v,w*Y*v)):M[m]+=np.bincount(i,val,n)
        W,a,b,c,d,e,f,g,h=M;ok=W>1e-3;W=np.where(ok,W,1.);a,b=a/W,b/W;f=f/W;cx=c/W-a*a+3.;cy=e/W-b*b+3.;cxy=d/W-a*b;gx=g/W-a*f;gy=h/W-b*f;D=cx*cy-cxy*cxy
        sx=(gx*cy-gy*cxy)/D;sy=(gy*cx-gx*cxy)/D
        return np.where(ok,z0+f-sx*a-sy*b,z0)
