# Shared by build_game_map.py and build_south.py, which must place identical points where they meet.
def bend(g,i,t):
    """Point t of the way from g[i-1] to g[i], on a smooth curve through the surveyed points. Sharp corners stay sharp."""
    a,b=g[i-1],g[i]
    def tangent(p,q,r): # at q
        l1=math.dist(p,q);l2=math.dist(q,r)
        if l1<.5 or l2<.5:return None
        u=((q[0]-p[0])/l1,(q[1]-p[1])/l1);v=((r[0]-q[0])/l2,(r[1]-q[1])/l2)
        if u[0]*v[0]+u[1]*v[1]<.64:return None # more than 50 degrees
        m=(u[0]+v[0],u[1]+v[1]);k=math.hypot(*m);return (m[0]/k,m[1]/k)
    L=math.dist(a,b);d=((b[0]-a[0])/(L or 1),(b[1]-a[1])/(L or 1))
    ta=(tangent(g[i-2],a,b) if i>1 else None) or d;tb=(tangent(a,b,g[i+1]) if i+1<len(g) else None) or d
    L=min(L,120.);h1=2*t**3-3*t*t+1;h2=t**3-2*t*t+t;h3=-2*t**3+3*t*t;h4=t**3-t*t
    x=h1*a[0]+h2*L*ta[0]+h3*b[0]+h4*L*tb[0];y=h1*a[1]+h2*L*ta[1]+h3*b[1]+h4*L*tb[1]
    lx,ly=a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t;e=math.hypot(x-lx,y-ly);k=min(1.,2.5/e) if e else 1. # never more than 2.5 m from the survey line
    return (lx+(x-lx)*k,ly+(y-ly)*k)
