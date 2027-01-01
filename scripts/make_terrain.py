"""Regenerates references/terrain_20m.json. Needs numpy, scipy, pillow and a folder of AWS Terrain Tiles:
https://s3.amazonaws.com/elevation-tiles-prod/terrarium/14/{13463..13466}/{9727..9730}.png saved as t_{x}_{y}.png
usage: python make_terrain.py <tiles_dir>"""
import json,os,sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
R=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'references','')
a=np.vstack([np.hstack([np.asarray(Image.open(f'{sys.argv[1]}/t_{x}_{y}.png').convert('RGB')).astype(float) for x in range(13463,13467)]) for y in range(9727,9731)])
H=a[...,0]*256+a[...,1]+a[...,2]/256-32768
gx=np.arange(-2900,3400,20.);gy=np.arange(-3700,1700,20.);X,Y=np.meshgrid(gx,gy);n=2**14
u=((X/94512+115.857+180)/360*n-13463)*256;v=((1-np.arcsinh(np.tan(np.radians(Y/110870-31.957)))/np.pi)/2*n-9727)*256
Z=nd.map_coordinates(H,[v,u],order=1,mode='nearest')
cbd=np.clip(nd.gaussian_filter(nd.percentile_filter(Z,12,size=11),3),.5,None)   # strong filter: removes towers
west=nd.gaussian_filter(nd.percentile_filter(Z,35,size=5),1.2)                   # light filter: keeps Kings Park scarp
w=np.clip((-780-X)/200,0,1);out=np.clip(w*west+(1-w)*cbd,1.2,None)
json.dump(dict(x0=gx[0],y0=gy[0],step=20,nx=len(gx),ny=len(gy),z=np.round(out,1).ravel().tolist()),open(R+'terrain_20m.json','w'))
