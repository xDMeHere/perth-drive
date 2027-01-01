"""blender -b "Perth Skyline - accurate.blend" -P scripts/render_views.py -- <out_dir> <samples> <scale%> <day|afternoon|night> <camera substring>[=file] ..."""
import bpy,sys,math
a=sys.argv[sys.argv.index('--')+1:];out,sm,sc,mode=a[0],int(a[1]),int(a[2]),a[3];S=bpy.context.scene
p=bpy.context.preferences.addons['cycles'].preferences;p.compute_device_type='METAL';p.get_devices()
for d in p.devices:d.use=d.type=='METAL'
S.cycles.device='GPU';S.cycles.samples=sm;S.render.resolution_percentage=sc
if mode=='night':
    bpy.data.node_groups['NIGHT'].nodes['NightValue'].outputs[0].default_value=.8
    bg=next(n for n in S.world.node_tree.nodes if n.type=='BACKGROUND')
    for l in list(bg.inputs[0].links):S.world.node_tree.links.remove(l)
    bg.inputs[0].default_value=(.012,.016,.03,1);bg.inputs[1].default_value=.35
if mode=='afternoon':
    k=S.world.node_tree.nodes['Sky'];k.sun_elevation=math.radians(30);k.sun_rotation=math.radians(285);S.view_settings.exposure=-.55
for q in a[4:]:
    k,_,f=q.partition('=');c=next(o for o in bpy.data.objects if o.type=='CAMERA' and k in o.name);S.camera=c
    for o in bpy.data.objects:
        if o.get('hide_in_ref'):o.visible_camera=not c.name.startswith('REF')
    S.render.resolution_x,S.render.resolution_y=c['res_x'],c['res_y'];S.render.filepath=out+'/'+(f or c.name)+'.png';bpy.ops.render.render(write_still=True)
