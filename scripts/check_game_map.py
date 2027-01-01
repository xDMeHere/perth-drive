"""Drives every road and drops every spawn onto the exported collision GLB.  blender -b --factory-startup -P scripts/check_game_map.py"""
import bpy,json,math,os,struct
from collections import Counter,defaultdict
from mathutils import Vector
from mathutils.bvhtree import BVHTree
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/game/export/'
D=json.load(open(R+'map.json'));bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=R+'perth_collision.glb')
V=[];F=[];own=[]
for o in bpy.data.objects:
    if o.type!='MESH':continue
    k=len(V);V+=[o.matrix_world@v.co for v in o.data.vertices];F+=[tuple(k+i for i in p.vertices) for p in o.data.polygons];own+=[o.name]*len(o.data.polygons)
T=BVHTree.FromPolygons(V,F);Z=lambda p:Vector((p[0],-p[2],p[1]));N=[Z(p) for p in D['roads']['nodes']]
r=Counter();bad=defaultdict(list)
for w in D['roads']['ways']:
    n=w['nodes']
    for a,b in zip(n,n[1:]):
        A,B=N[a],N[b];L=(B-A).length;
        if L<.05:continue
        r['segments']+=1;r['metres']+=L;m=(A+B)/2;h=T.ray_cast(m+Vector((0,0,2.2)),Vector((0,0,-1)),50)
        if h[0] is None:bad['hole'].append((w['name'],m));continue
        dz=h[0].z-m.z
        if abs(dz)>.45:bad['surface off by >0.45 m'].append((w['name'],m,round(dz,1),own[h[2]]))
        g=abs(B.z-A.z)/max((B.xy-A.xy).length,.1)
        if g>.12:bad['grade >12%'].append((w['name'],m,round(g,2)))
        d=(B-A).normalized();s=Vector((-d.y,d.x,0)).normalized()
        if w['cls']!='pedestrian':
            for off in(0,w['width']*.25,-w['width']*.25):
                h=T.ray_cast(A+s*off+Vector((0,0,1.1)),d,L)
                if h[0] is not None:bad['lane blocked'].append((w['name'],m,own[h[2]]));break
            h=T.ray_cast(m+Vector((0,0,.6)),Vector((0,0,1)),4)
            if h[0] is not None:bad['clearance <4 m'].append((w['name'],m,round(h[3]+.6,1),own[h[2]]))
for s in D['spawns']:
    p=Z(s['position']);h=T.ray_cast(p+Vector((0,0,1)),Vector((0,0,-1)),20);up=T.ray_cast(p+Vector((0,0,1)),Vector((0,0,1)),60)
    near=min(((T.ray_cast(p+Vector((0,0,1.2)),Vector((math.cos(a*math.pi/8),math.sin(a*math.pi/8),0)),50)[3] or 50) for a in range(16)))
    print('CHECK spawn %-22s drop %.2f m, open sky %s, nearest obstacle %.1f m'%(s['name'],h[3]-1 if h[0] else -99,up[0] is None,near))
print('CHECK roads: %d segments, %.1f km'%(r['segments'],r['metres']/1000))
for k,l in bad.items():
    print('CHECK %s: %d (%.2f%%)'%(k,len(l),100*len(l)/r['segments']));
    for n,c in Counter((q[0] or '?')+' | '+(str(q[-1]).rsplit('_',2)[0] if isinstance(q[-1],str) else '') for q in l).most_common(9):e=next(q for q in l if (q[0] or '?')==n.split(' | ')[0]);print('CHECK     %4d %s  e.g. (%.0f,%.0f,%.1f) %s'%(c,n,*e[1],e[2] if len(e)>3 else ''))
hi=sorted(((N[i].z,w['name'],w['cls'],round(N[i].x),round(N[i].y)) for w in D['roads']['ways'] if w['bridge'] for i in w['nodes']),reverse=True)[::12][:14];print('CHECK highest bridges',hi)
for f in('perth_visual','perth_backdrop'):
    b=open(R+f+'.glb','rb').read();j=json.loads(b[20:20+struct.unpack('<I',b[12:16])[0]]);P=[p for m in j['meshes'] for p in m['primitives']];print('CHECK',f,'draws',len(P),'colour attrs',sum('COLOR_0' in p['attributes'] for p in P),'materials',len(j['materials']),'textured',sum('baseColorTexture' in m.get('pbrMetallicRoughness',{}) for m in j['materials']),'images',len(j.get('images',[])))
