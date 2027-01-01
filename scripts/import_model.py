"""Turns a Blender file (or glb, gltf, fbx, obj) into a game model. Use it through scripts/import_model.sh."""
import bpy,sys,os,json,re
from mathutils import Matrix,Vector
a=sys.argv[sys.argv.index('--')+1:];src=a[0];R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));M=os.path.join(R,'godot','models','')
o={'turn':0.0,'scale':1.0};i=1;car=False
while i<len(a):
    k=a[i].lstrip('-')
    if k=='car':car=True;i+=1;continue
    if k not in('at','turn','scale','name') or i+1>=len(a):sys.exit('IMPORT FAILED: unknown option '+a[i])
    o[k]=a[i+1] if k in('at','name') else float(a[i+1]);i+=2
ext=os.path.splitext(src)[1].lower()
if ext=='.blend':bpy.ops.wm.open_mainfile(filepath=src,use_scripts=False,load_ui=False)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    {'.glb':lambda:bpy.ops.import_scene.gltf(filepath=src),'.gltf':lambda:bpy.ops.import_scene.gltf(filepath=src),'.fbx':lambda:bpy.ops.import_scene.fbx(filepath=src),'.obj':lambda:bpy.ops.wm.obj_import(filepath=src)}[ext]()
if bpy.context.object and bpy.context.object.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
dg=bpy.context.evaluated_depsgraph_get();lo=Vector((1e9,)*3);hi=-lo;keep=[];tris=0
for b in bpy.context.view_layer.objects:
    use=b.type in('MESH','CURVE','SURFACE','FONT','META') and b.visible_get() and not b.hide_render and not(car and 'wheel' in b.name.lower())
    b.select_set(False)
    if not use:continue
    e=b.evaluated_get(dg);m=e.to_mesh()
    if not m or not m.polygons:continue
    keep.append(b);m.calc_loop_triangles();tris+=len(m.loop_triangles)
    for v in m.vertices:
        p=b.matrix_world@v.co;lo=Vector(map(min,lo,p));hi=Vector(map(max,hi,p))
if not keep:sys.exit('IMPORT FAILED: nothing visible to export in '+src)
size=hi-lo;s=o['scale']
if car:s*=4.5/max(size.y,.01)
mid=Vector(((lo.x+hi.x)/2,(lo.y+hi.y)/2,lo.z)) # stand it on the ground, centred
root=bpy.data.objects.new('ImportedModel',None);bpy.context.scene.collection.objects.link(root)
T=Matrix.Scale(s,4)@Matrix.Translation(-mid)
for b in keep:
    w=T@b.matrix_world;b.parent=None;b.constraints.clear();b.animation_data_clear();b.matrix_world=w
    try:b.select_set(True)
    except RuntimeError:pass
name=re.sub(r'[^a-z0-9_]+','_',(o.get('name') or os.path.splitext(os.path.basename(src))[0]).lower()).strip('_') or 'model'
bpy.ops.export_scene.gltf(filepath=M+name+'.glb',export_format='GLB',use_selection=True,export_apply=True,export_animations=False,export_cameras=False,export_lights=False)
P=M+'places.json';d=json.load(open(P)) if os.path.exists(P) else {}
e={'turn':o['turn']}
if car:
    for k in d:d[k].pop('car',None)
    e['car']=True
else:
    at=o.get('at','here')
    if at=='here':
        if not os.path.exists(M+'here.json'):sys.exit('IMPORT FAILED: stand where you want it in the game and press P first, or give --at LATITUDE,LONGITUDE')
        h=json.load(open(M+'here.json'));e['x'],e['z']=h['x'],h['z']
    else:
        la,ln=map(float,at.split(','));e['x']=(ln-115.857)*94512;e['z']=-(la+31.957)*110870
        if not(-2000<e['x']<5500 and -1250<e['z']<12500):sys.exit('IMPORT FAILED: that point is outside the map')
d[name]=e;json.dump(d,open(P,'w'),indent=1)
print('IMPORTED %s: %.1f x %.1f x %.1f m, %d triangles%s'%(name,*(size*s),tris,'  (over 300,000: expect it to slow the game)' if tris>300000 else ''))
