"""Ground picture for the in-game map: water, parks, woods, sand and buildings at 5 m per pixel. Writes godot/map/paper.png.
blender -b --factory-startup -P scripts/make_paper_map.py   Run after build_south.sh."""
import bpy,json,math,os,pickle
import numpy as np
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
s=open(R+'scripts/south_net.py').read();exec(s[s.index('def raster('):s.index('HW,HH=')])
N=pickle.load(open(R+'build_cache/south_net.pkl','rb'));Q=pickle.load(open(R+'build_cache/south_lots.pkl','rb'));C=pickle.load(open(R+'build_cache/city_masks.pkl','rb'))
g=2.5;W,H=3000,5500;X0,Y0=-2000.,-12500. # 2.5 m, row 0 = south
im=np.empty((H,W,3));im[:]=(.925,.915,.89)
def lay(polys,c):im[raster(polys,X0,Y0,g,W,H)]=c
PL=N['PL']
for k,c in(('paved',(.89,.885,.875)),('grass',(.78,.88,.70)),('wood',(.66,.80,.60)),('sand',(.95,.90,.76))):lay(PL.get(k,[]),c)
lay([([p],[]) for p in C['parks']],(.78,.88,.70))
lay([([b['p']],[]) for b in Q['B']]+[([p],[]) for p in C['buildings']],(.82,.80,.77))
w=np.zeros((H,W),bool);w[:N['WAT'].shape[0]]=N['WAT'];c=raster([(C['river'],C['isl']),(C['lakes'],[])],X0,Y0,g,W,H);c[:4600]=False;w|=c
w[4600:,:200]=w[4600:,-1400:]=False;im[w]=(.63,.80,.92)
out=(np.arange(H)[:,None]>=4600)&((np.arange(W)[None]<200)|(np.arange(W)[None]>=1600));im[np.broadcast_to(out,(H,W))]=(.80,.82,.83) # beyond the city map
im=(im[::2,::2]+im[1::2,::2]+im[::2,1::2]+im[1::2,1::2])/4;h,w_=im.shape[:2]
i=bpy.data.images.new('paper',w_,h);i.colorspace_settings.name='sRGB';i.pixels.foreach_set(np.dstack([im,np.ones((h,w_))]).astype(np.float32).ravel());i.filepath_raw=R+'godot/map/paper.png';i.file_format='PNG';i.save();print('PAPER',w_,h)
