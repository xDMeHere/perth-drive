"""Joins the city's and the suburbs' road networks, with extra points on straight roads removed.
python3-in-Blender: blender -b --factory-startup -P scripts/south_roads.py  -> godot/map/network.json"""
import json,math,os,pickle
import numpy as np
from collections import Counter
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
m=json.load(open(R+'game/export/map.json'));S=pickle.load(open(R+'build_cache/south_net.pkl','rb'));P,Z,FIX=S['P'],S['Zr'],S['FIX'];nodes=m['roads']['nodes'];ways=m['roads']['ways'];base=len(nodes)
W=[w for w in S['ways'] if w['cls']!='rail'];use=Counter(n for w in W for n in set(w['n']));keep={n for w in W for n in(w['n'][0],w['n'][-1])}|{n for n,c in use.items() if c>1}|set(FIX)
p3=lambda i:(P[i][0],P[i][1],float(Z[i]))
def thin(n,far):
    out=[n[0]];a=0
    while a<len(n)-1:
        b=a+1
        while b<len(n)-1 and n[b] not in keep:
            c=b+1;A,B=p3(n[a]),p3(n[c]);L=math.dist(A,B)
            if L>far:break
            d=[(B[k]-A[k])/(L or 1) for k in range(3)];ok=True
            for q in n[a+1:c]:
                Q=p3(q);t=sum((Q[k]-A[k])*d[k] for k in range(3))
                if math.dist(Q,[A[k]+d[k]*t for k in range(3)])>.06:ok=False;break
            if not ok:break
            b=c
        out.append(n[b]);a=b
    return out
ix={i:q[0] for i,q in FIX.items()}
def nid(i):
    if i not in ix:ix[i]=len(nodes);nodes.append([round(P[i][0],2),round(float(Z[i]),2),round(-P[i][1],2)])
    return ix[i]
for w in W:
    n=thin(w['n'],12 if w['oneway'] else 26);ways.append(dict(name=w['name'],cls=w['cls'],width=round(w['w']*2,1),lanes=w['lanes'],oneway=w['oneway'],bridge=w['bridge'],limit=w['limit'],nodes=[nid(i) for i in n]))
def spawn(name,road,x,y,heading): # on the named road nearest (x,y), keeping left
    best=min(((math.dist((nodes[i][0],-nodes[i][2]),(x,y)),w,k) for w in ways if w['name']==road for k,i in enumerate(w['nodes'][:-1]) if w['cls']!='pedestrian'),key=lambda q:q[0]);d,w,k=best;a,b=nodes[w['nodes'][k]],nodes[w['nodes'][k+1]];u=(b[0]-a[0],-(b[2]-a[2]));l=math.hypot(*u);u=(u[0]/l,u[1]/l);h=math.radians(heading)
    if not w['oneway'] and u[0]*math.sin(h)+u[1]*math.cos(h)<0:u=(-u[0],-u[1])
    o=0 if w['oneway'] else w['width']/4;print('SPAWN',name,round(d),'m from target');return dict(name=name,position=[round(a[0]-u[1]*o,2),round(a[1]+.35,2),round(a[2]-u[0]*o,2)],compass_heading_deg=round(math.degrees(math.atan2(*u))%360,1))
m['spawns']+=[spawn('South Perth, Mill Point Road','Mill Point Road',-300,-1900,0),spawn('Canning Highway, Como','Canning Highway',300,-4300,20),spawn('Canning Bridge','Canning Highway',-250,-5900,270),spawn('Kwinana Freeway, Como','Kwinana Freeway',-100,-4500,0),spawn('Curtin, Kent Street','Kent Street',3200,-4600,40),spawn('Shelley, Riverton Drive','Riverton Drive East',3300,-7600,90),spawn('Willetton, Burrendah Boulevard','Burrendah Boulevard',2800,-10500,0),spawn('Willetton, Karel Avenue','Karel Avenue',1900,-10900,0)]
sb=[(q[2]['name'],)+((q[3][0][0]-115.857)*94512,(q[3][0][1]+31.957)*110870) for q in S['nodes_land'] if q[2].get('place')=='suburb' and 'name' in q[2]]
m['suburbs']=[[n,round(x),round(-y)] for n,x,y in sb]+[['Perth',100,-300],['West Perth',-1100,-500],['Northbridge',100,-1000],['East Perth',1500,0]]
L=sum(math.dist(nodes[a],nodes[b]) for w in ways for a,b in zip(w['nodes'],w['nodes'][1:]))/1000
json.dump(m,open(R+'godot/map/network.json','w'),separators=(',',':'));print('NETWORK nodes',len(nodes),'of which city',base,'ways',len(ways),'km %.0f'%L)
