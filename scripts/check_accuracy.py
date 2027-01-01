"""Projects the model's landmarks through the photo-matched cameras and compares with pixel positions measured on the photos.
blender -b "Perth Skyline - accurate.blend" -P scripts/check_accuracy.py      (measured: left, right, roofline row; None = hidden/unclear)"""
import bpy,json,math,os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/';F=json.load(open(R+'references/camera_fits.json'))
M={'skyline_2024-01':(4.5,547,{'QV1':(318,402,340),'Brookfield Place (BHP)':(801,905,222),'108 St Georges Terrace':(1094,1145,270),'Allendale Square':(1270,1330,352),'Mia Yellagonga T3':(278,318,358),'EQ West - tower':(990,1063,None),
 'David Malcolm Justice Centre':(1521,1576,345),'One The Esplanade (Chevron)':(1365,1471,345),'Mia Yellagonga T1 (Woodside)':(169,260,365),'100 St Georges Terrace (Enex)':(1160,1232,402),'240 St Georges Terrace':(424,None,383),'Governor Stirling Tower':(541,594,398),'The Bell Tower':(None,None,424)}),
 'kingspark_2019':(59,378,{'QV1':(447,563,175),'240 St Georges Terrace':(623,725,239),'Central Park':(1150,1208,88),'Brookfield Place (BHP)':(1226,1350,67),'108 St Georges Terrace':(1352,1420,155),'Allendale Square':(1570,1632,261),'Exchange Tower (2 The Esplanade)':(1692,1753,262),'David Malcolm Justice Centre':(1634,None,261)}),
 'cbd_2025-07':(3.5,544,{'QV1':(318,397,305),'Central Park':(884,970,160),'108 St Georges Terrace':(1118,1178,203),'St Martins Tower':(1457,1512,304),'David Malcolm Justice Centre':(1607,1678,290),'EQ West - tower':(732,818,178),'140 St Georges Terrace':(1002,1072,332)})}
TOP={'108 St Georges Terrace':214,'QV1':163}  # exclude masts
tot=[];out=[]
for n,(zc,hz,obs) in M.items():
    f=F[n];ex=[];ey=[]
    for o,(l,r,t) in obs.items():
        ob=bpy.data.objects[o];vs=[v.co for v in ob.data.vertices];zb=min(v.z for v in vs)
        pts=[]
        for v in vs:
            if v.z<zb+20:continue # ignore podiums
            if o=='Central Park' and v.z>zb+300:continue
            dx,dy=v.x-f['x'],v.y-f['y'];a=(math.atan2(dx,dy)-f['az']+math.pi)%(2*math.pi)-math.pi;d=math.hypot(dx,dy)
            x=f['w']/2+f['f']*(math.tan(a) if f['proj']=='rect' else a);D=d*math.cos(a) if f['proj']=='rect' else d;pts.append((x,hz-f['f']*(v.z-zc)/D,v.z))
        if o in TOP:
            import statistics
            zt=max(v.z for v in vs)-(29 if o.startswith('108') else 25);pp=[p for p in pts if p[2]<=zt+.5]
        else:pp=pts
        a=(min(p[0] for p in pts),max(p[0] for p in pts),min(p[1] for p in pp));e=[None if m is None else round(q-m,1) for q,m in zip(a,(l,r,t))]
        ex+=[k for k in e[:2] if k is not None];ey+=[e[2]] if e[2] is not None else [];out.append('%-16s %-36s dLeft %6s dRight %6s dRoof %6s px'%(n,o,*e))
    rms=lambda q:(sum(k*k for k in q)/len(q))**.5
    out.append('== %s: horizontal RMS %.1f px, roofline RMS %.1f px (image width %d)\n'%(n,rms(ex),rms(ey),f['w']))
print('\n'.join(out));open(R+'references/accuracy_report.txt','w').write('\n'.join(out))
