"""Draws the tiling textures for the suburbs, plus the aerial picture used for distant ground.
blender -b --factory-startup -P scripts/make_south_textures.py"""
import bpy,os,pickle,math,sys
import numpy as np
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/';O=R+'godot/south/tex/';rng=np.random.default_rng(3)
def noise(n,beta=1.6,lo=1,hi=999,m=None):
    m=m or n;f=np.hypot(*np.meshgrid(np.fft.fftfreq(n)*n,np.fft.fftfreq(m)*m));a=np.where((f>=lo)&(f<=hi),np.maximum(f,1)**-beta,0);z=np.fft.ifft2(np.fft.fft2(rng.standard_normal((m,n)))*a).real;z-=z.mean();return z/(z.std()+1e-9)
IMPORT='[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/normal_map=%d\nmipmaps/generate=true\n'
def save(name,rgb,a=None,normal=False): # rgb: rows top to bottom, sRGB 0-1
    h,w=rgb.shape[:2];p=np.ones((h,w,4),np.float32);p[...,:3]=np.clip(rgb,0,1);p[...,3]=1 if a is None else a
    i=bpy.data.images.new(name,w,h,alpha=a is not None);i.colorspace_settings.name='Non-Color' if normal else 'sRGB';i.alpha_mode='CHANNEL_PACKED';i.pixels.foreach_set(p[::-1].ravel());i.filepath_raw=O+name+'.png';i.file_format='PNG';i.save();open(O+name+'.png.import','w').write(IMPORT%(1 if normal else 2))
def nrm(name,z,k):
    dx=(np.roll(z,-1,1)-np.roll(z,1,1))*k;dy=(np.roll(z,-1,0)-np.roll(z,1,0))*k;l=np.sqrt(dx*dx+dy*dy+1);save(name,np.dstack([-dx/l,dy/l,1/l])*.5+.5,normal=True)
c=lambda *v:np.array(v,float)
mix=lambda a,b,t:a*(1-t[...,None])+b*t[...,None]
N=1024
# --- ground covers
g1,g2,g3=noise(N,1.2),noise(N,.5,40),noise(N,1.8,2,12)
lawn=mix(np.ones((N,N,3))*c(.33,.42,.17),c(.47,.50,.25),np.clip(.35+.25*g1+.12*g3,0,1))*(1+.10*g2)[...,None];save('lawn',lawn);nrm('lawn_n',g2+.5*g1,.35)
dry=mix(np.ones((N,N,3))*c(.60,.53,.36),c(.45,.46,.24),np.clip(.42+.35*g3+.2*g1,0,1))*(1+.07*g2)[...,None];save('verge',dry)
s=noise(N,.9,20);save('sand',(np.ones((N,N,3))*c(.80,.73,.60))*(1+.035*s+.03*g1)[...,None]);nrm('sand_n',s+g1,.25)
litter=mix(np.ones((N,N,3))*c(.37,.30,.20),c(.28,.31,.15),np.clip(.4+.4*g1,0,1))*(1+.16*g2)[...,None];save('bush',litter)
a1=noise(N,.15,90);a2=noise(N,1.3,1,30);save('asphalt_s',(np.ones((N,N,3))*c(.285,.282,.30))*(1+.07*a1+.045*a2)[...,None]);nrm('asphalt_n',a1,.3)
# --- concrete paving slabs: 2 m = 1 tile
y,x=np.mgrid[0:N,0:N]/N;j=np.minimum(np.abs((x*1+.5)%1-.5),np.abs((y*1+.5)%1-.5));line=np.clip(1-j/.008,0,1);p1=noise(N,.6,20);p2=noise(N,1.6,1,20)
save('path',(np.ones((N,N,3))*c(.70,.685,.655))*((1+.03*p1+.035*p2)*(1-.35*line))[...,None]);nrm('path_n',-line*3+.25*p1,.6)
save('concrete',(np.ones((N,N,3))*c(.69,.68,.65))*(1+.03*p1+.06*p2)[...,None]);nrm('concrete_n',p1,.15)
# --- roof tiles: one texture = 3 m, 9 courses, 10 tiles each
v=(1-y)*9;cr=np.floor(v);t=v-cr;u=(x*10+(cr%2)*.5);tid=np.floor(u)%10;f=u-np.floor(u);prof=np.sin(f*math.pi)**.6;zz=(1-t)*.9+prof*.55;rn=rng.random((10,11))[cr.astype(int)%9,tid.astype(int)]
sh=(.80+.16*prof)*(1-.42*np.clip(1-t/.10,0,1))*(.90+.2*rn)*(1+.03*g2);save('rooftile',np.repeat(sh[...,None],3,2)*.93);nrm('rooftile_n',zz,2.6)
# --- house walls: 16 m wide (4 bays), 5.5 m tall (2 storeys). Alpha marks window glass.
W,H=2048,1024;Y,X=np.mgrid[0:H,0:W].astype(float);mx=X/W*16;my=(1-Y/H)*5.5
def brick(base,mortar,var):
    bh,bw=.086,.24;r=np.floor(my/(5.5/64));t=my/(5.5/64)-r;q=mx/(16/66)+(r%2)*.5;k=np.floor(q)%66;f=q-np.floor(q);m=np.maximum(np.clip(1-np.minimum(f,1-f)/.05,0,1),np.clip(1-np.minimum(t,1-t)/.13,0,1));rr=rng.random((64,66))[r.astype(int)%64,k.astype(int)];r2=rng.random((64,66))[r.astype(int)%64,k.astype(int)]
    col=np.ones((H,W,3))*base;col=col*(1+var*(rr-.5))[...,None];col[...,0]*=1+.1*(r2-.5);return mix(col,mortar,m*.85),-m
def wall(name,col,z):
    gr=noise(W,1.4,1,200,H);col=col*(1+.025*gr)[...,None];save(name+'_plain',col);nrm(name+'_plain_n',z,1.2);col=col.copy();z=z.copy();A=np.zeros((H,W));px=W/16
    def box(x0,x1,y0,y1):return slice(int((1-y1/5.5)*H),int((1-y0/5.5)*H)),slice(int(x0*px),int(x1*px))
    def fill(b,cc,zz=None,al=None):
        col[b]=cc
        if zz is not None:z[b]=zz
        if al is not None:A[b]=al
    def window(x0,x1,y0,y1,pan,frame):
        col[box(x0-.12,x1+.12,y0-.12,y0)]=c(.74,.71,.66);z[box(x0-.12,x1+.12,y0-.12,y0)]=1.5;fill(box(x0,x1,y0,y1),frame,-1,0);w=(x1-x0)/pan
        for i in range(pan):
            b=box(x0+i*w+.055,x0+(i+1)*w-.055,y0+.06,y1-.06);hh,ww=col[b].shape[:2];g=np.linspace(0,1,hh)[:,None]*np.ones((1,ww));cur=(.5+.5*np.sin(np.linspace(0,ww/5,ww)))[None]*np.ones((hh,1));cv=i%2==1
            col[b]=mix(mix(np.ones((hh,ww,3))*c(.16,.20,.24),c(.33,.40,.46),1-g),c(.62,.60,.56)*(.75+.25*cur[...,None]),np.full((hh,ww),.55 if cv else .1));A[b]=1;z[b]=-2
        b=box(x0,x1,y1-.10,y1);col[b]*=.55
    white,dark=c(.88,.88,.86),c(.20,.20,.21)
    for s0,h in((0,2.75),(2.75,2.75)):
        fr=white if name!='render' else dark
        if s0==0:
            window(.7,3.3,.75,2.15,3,fr) # wide living room window
            b=box(4.9,6.0,0,2.15);fill(b,white*.95,-1);fill(box(5.0,5.9,.04,2.08),c(.36,.20,.13) if name!='render' else c(.22,.25,.28),-1.6);window(6.35,6.85,.35,2.1,1,fr);col[box(4.6,7.0,0,.1)]=c(.6,.58,.55)
            window(9.1,10.7,.95,2.1,2,fr);window(13.,13.9,1.35,2.1,1,fr)
        else:
            window(1.,3.,s0+.85,s0+2.15,2,fr);window(5.,6.9,s0+.85,s0+2.15,2,fr);window(9.2,10.6,s0+1.,s0+2.1,2,fr);window(13.,14.8,s0+.85,s0+2.15,2,fr);b=box(0,16,2.68,2.84);col[b]=col[b]*.82+.1;z[b]=1
    col*=(1-.28*np.clip(1-np.abs(my-2.62)/.16,0,1)*(my<2.7))[...,None]*(1-.18*np.clip(1-my/.35,0,1))[...,None] # eaves shade, damp base
    save(name,col,1-A*.999);nrm(name+'_n',z,1.2)
b,z=brick(c(.56,.29,.21),c(.66,.62,.57),.34);wall('brick_red',b,z)
b,z=brick(c(.78,.68,.53),c(.74,.71,.65),.20);wall('brick_cream',b,z)
wall('render',np.ones((H,W,3))*c(.90,.89,.87),.12*noise(W,.5,60,999,H))
# --- steel sheet fence: 1 m wide, 1.75 m tall
f_=np.mgrid[0:128,0:128][1]/128;z=np.clip(np.sin(f_*math.tau*5)*2.2,-1,1);save('fence',np.ones((128,128,3))*(.9+.06*z)[...,None]);nrm('fence_n',z,1.)
# --- railway: 3.4 m wide, 11 m long
h,w=1024,512;y,x=np.mgrid[0:h,0:w].astype(float);xm=x/w*3.4;ym=y/h*11.;b=noise(w,.3,30,999,h);col=np.ones((h,w,3))*c(.47,.43,.39)*(1+.2*b)[...,None]
sl=(ym%.6875<.24)&(np.abs(xm-1.7)<1.25);col[sl]=c(.63,.61,.58)*(1+.04*b[sl])[:,None]
for e in(1.7-.533,1.7+.533):k=np.abs(xm-e)<.045;col[k]=c(.55,.50,.47);col[np.abs(xm-e)<.02]=c(.80,.80,.80)
save('rail',col);nrm('rail_n',b+sl*2.,.5)
# --- leaves: 2x2 atlas of leafy sprays (gum, broadleaf, peppermint, fine)
n=1024;col=np.ones((n,n,3))*c(.25,.32,.13);A=np.zeros((n,n));yy,xx=np.mgrid[0:n,0:n].astype(float)
def leaf(cx,cy,ang,L,wd,cc,bx):
    r=int(L/2+3);x0,x1=max(int(cx)-r,bx[0]),min(int(cx)+r,bx[0]+512);y0,y1=max(int(cy)-r,bx[1]),min(int(cy)+r,bx[1]+512)
    if x0>=x1 or y0>=y1:return
    X_,Y_=xx[y0:y1,x0:x1]-cx,yy[y0:y1,x0:x1]-cy;u=X_*math.cos(ang)+Y_*math.sin(ang);v=-X_*math.sin(ang)+Y_*math.cos(ang);q=np.clip(1-(2*u/L)**2,0,1);k=(np.abs(v)<wd/2*q**.8)&(np.abs(u)<L/2);s=np.where(np.abs(v)<1.1,1.18,.86+.28*(v>0));col[y0:y1,x0:x1][k]=(cc*s[...,None])[k];A[y0:y1,x0:x1][k]=1
S=[((0,0),150,(70,12),(.40,.43,.28),.5),((512,0),170,(64,36),(.31,.38,.19),1.),((0,512),230,(74,8),(.35,.40,.25),.3),((512,512),330,(30,11),(.35,.39,.22),1.)]
for (bx,by),cnt,(L,wd),cc,sp in S:
    tw=[(math.radians(a),rng.uniform(150,235)) for a in np.linspace(0,360,11)[:-1]+rng.uniform(-14,14,10)]
    for a,l in tw:
        for t in np.linspace(.05,1,60):
            px_,py_=int(bx+256+math.cos(a)*l*t),int(by+256+math.sin(a)*l*t);col[py_-1:py_+2,px_-1:px_+2]=c(.36,.28,.19);A[py_-1:py_+2,px_-1:px_+2]=1
    for i in range(cnt):
        a,l=tw[i%10];t=rng.uniform(.12,1.);g=c(*cc)*rng.uniform(.72,1.22);g[0]*=rng.uniform(.9,1.15);d=a+rng.choice([-1,1])*rng.uniform(.3,1.1)*sp;q=l*t;leaf(bx+256+math.cos(a)*q+math.cos(d)*L*.45,by+256+math.sin(a)*q+math.sin(d)*L*.45,d,L*rng.uniform(.75,1.15),wd*rng.uniform(.8,1.2),g,(bx,by))
save('leaves',col,A)
bk=noise(512,1.,2,200,1024);str_=noise(512,1.4,1,120,1024);save('bark',(np.ones((1024,512,3))*c(.60,.54,.47))*(1+.10*bk+.10*np.roll(str_,7,0))[...,None]);nrm('bark_n',bk,.9)
# --- aerial picture for far ground: 7.5 x 11.5 km at 5 m
if os.path.exists(R+'build_cache/south_net.pkl'):
    D=pickle.load(open(R+'build_cache/south_net.pkl','rb'));LT=pickle.load(open(R+'build_cache/south_lots.pkl','rb'));src=open(R+'scripts/south_net.py').read();exec(src[src.index('def raster('):src.index('HW,HH=')]);w,h=1500,2300;rs=lambda k:raster(D['PL'].get(k,[]),-2000,-12500,5,w,h)
    n1=noise(w,1.,1,999,h);im=np.ones((h,w,3))*c(.45,.43,.28);im=mix(im,c(.33,.37,.18),np.clip(.45+.3*n1,0,1))
    for k,q in(('grass',c(.36,.42,.19)),('wood',c(.22,.27,.13)),('paved',c(.45,.45,.45)),('sand',c(.77,.71,.58))):im[rs(k)]=q
    im*=(1+.06*noise(w,.4,60,999,h))[...,None];bl=LT['bld'][::2,::2][:h,:w];im[bl]=im[bl]*.5+c(.42,.33,.28)*.5;dm=D['DM'][:h,:w];im=mix(im,c(.36,.36,.37),np.clip(1-(dm+1)/4,0,1)*.85);save('far_map',im[::-1])
print('TEXTURES ok',len(os.listdir(O)))
