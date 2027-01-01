"""Solve the reference photos' camera positions from known tower footprints (needs numpy+scipy)."""
import json,os,numpy as np
from scipy.optimize import least_squares
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
E={e['id']:e for e in json.load(open(R+'references/osm_buildings.json'))['elements']}
def fp(i):return np.array([((p['lon']-115.857)*94512,(p['lat']+31.957)*110870) for p in E[i]['geometry']])
QV1,CP,BP,B108,AL,EX,MY1,MY3,EQ,DM,S240=45126357,843048815,47027178,47027341,47027179,121815237,500193628,1137999174,1126935856,469596532,146856851
# image px (left,right), in display px; None = occluded
V={'skyline_2024-01':dict(w=1920,h=823,s=1,proj='rect',x0=(-150,-1500,0.1,3000),
     obs={MY3:(278,318),QV1:(318,402),BP:(801,905),EQ:(990,1063),B108:(1094,1145),AL:(1270,1330)}),
   'kingspark_2019':dict(w=2576,h=619,s=1.4907,proj='cyl',x0=(-1300,-450,0.9,1500),
     obs={QV1:(447,563),S240:(623,725),BP:(1226,1350),B108:(1352,1420),CP:(1150,1208),AL:(1570,1632),EX:(1692,1753)}),
   'cbd_2025-07':dict(w=2576,h=930,s=1.4907,proj='cyl',x0=(450,-1450,-0.15,1900),
     obs={QV1:(318,397),CP:(884,970),B108:(1118,1178),121659802:(1457,1512),DM:(1607,1678),EQ:(732,818),BP:(None,857)})}
def proj(p,v,xy):
  a=np.arctan2(xy[:,0]-p[0],xy[:,1]-p[1])-p[2];a=(a+np.pi)%(2*np.pi)-np.pi
  return v['w']/2+p[3]*(np.tan(np.clip(a,-1.4,1.4)) if v['proj']=='rect' else a)
def res(p,v):
  r=[]
  for i,(l,h) in v['obs'].items():
    x=proj(p,v,fp(i))
    if l is not None:r.append(x.min()-l)
    if h is not None:r.append(x.max()-h)
  return np.array(r)
if __name__=='__main__':
  out={}
  for n,v in V.items():
    best=min((least_squares(res,(v['x0'][0]+dx,v['x0'][1]+dy,v['x0'][2],v['x0'][3]),args=(v,),x_scale=(100,100,.1,500),loss='soft_l1',f_scale=4,bounds=([-2000,-2500,-1,600],[1500,-100 if n[0]=="k" else -1100,2,6000])) for dx in(-300,0,300) for dy in(-300,0,300)),key=lambda q:q.cost)
    p=best.x;r=res(p,v);out[n]=dict(x=p[0],y=p[1],az=p[2],f=p[3],proj=v['proj'],w=v['w'],h=v['h'])
    print(n,'lat %.5f lon %.5f az %.1f f %.0f hfov %.1f'%(p[1]/110870-31.957,p[0]/94512+115.857,np.degrees(p[2]),p[3],np.degrees(v['w']/p[3] if v['proj']=='cyl' else 2*np.arctan(v['w']/2/p[3]))),'rms %.1fpx'%np.sqrt((r**2).mean()),np.round(r,1))
  json.dump(out,open(R+'references/camera_fits.json','w'),indent=1)
