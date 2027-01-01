"""Real names of buildings, each on the wall nearest a street. Writes godot/map/signs.json as [x, y, z, heading, name, wall length].
blender -b --factory-startup -P scripts/make_signs.py   Run after build_south.sh."""
import json,math,os,pickle
from mathutils.kdtree import KDTree
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
N=pickle.load(open(R+'build_cache/south_net.pkl','rb'));Q=pickle.load(open(R+'build_cache/south_lots.pkl','rb'));C=pickle.load(open(R+'build_cache/city_masks.pkl','rb'))
pts=[N['P'][i] for w in N['ways'] if w['cls'] not in('service','rail','motorway') for i in w['n']]+C['road_points'];kd=KDTree(len(pts));[kd.insert((*p,0),i) for i,p in enumerate(pts)];kd.balance();out=[]
def put(p,z,h,name):
    if sum(p[i-1][0]*p[i][1]-p[i][0]*p[i-1][1] for i in range(len(p)))<0:p=p[::-1]
    best=None
    for i in range(len(p)):
        a,b=p[i-1],p[i];L=math.dist(a,b)
        if L<3:continue
        nx,ny=(b[1]-a[1])/L,-(b[0]-a[0])/L;m=((a[0]+b[0])/2,(a[1]+b[1])/2);co,_,d=kd.find((m[0]+nx*3,m[1]+ny*3,0))
        face=((co[0]-m[0])*nx+(co[1]-m[1])*ny)/max(d,1) # does it look at the street?
        s=d-min(L,20)*.5+(30 if face<.3 else 0)
        if best is None or s<best[0]:best=(s,m,nx,ny,L,d)
    if best and best[5]<70:
        s,m,nx,ny,L,d=best;up=min(5.0,h-.6) if h>5.5 else max(h-.45,2.2)
        out.append([round(m[0]+nx*.3,2),round(z+up,2),round(-(m[1]+ny*.3),2),round(math.atan2(nx,-ny),3),name[:34],round(L,1)])
for p,z,h,n in C['named']:put(p,z,h,n)
city=len(out)
for b in Q['B']:
    if b.get('name') and not b.get('est'):put(b['p'],b['z'],b['h'],b['name'])
json.dump(out,open(R+'godot/map/signs.json','w'),separators=(',',':'),ensure_ascii=False);print('SIGNS city',city,'suburbs',len(out)-city)
