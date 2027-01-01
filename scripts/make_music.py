"""Writes the three radio stations and the small game sounds. All of it is computed here; nothing recorded or downloaded.
blender -b --factory-startup -P scripts/make_music.py   (Blender only for its numpy)"""
import numpy as np,os,wave
O=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'godot','sound','');SR=32000;rng=np.random.default_rng(7)
def save(n,x,loop):
    x=np.atleast_2d(x);x=x/np.abs(x).max()*.86;y=(np.tanh(x*1.15)*32000).astype('<i2')
    with wave.open(O+n+'.wav','wb') as w:w.setnchannels(len(y));w.setsampwidth(2);w.setframerate(SR);w.writeframes(y.T.tobytes())
    open(O+n+'.wav.import','w').write('[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\nedit/loop_mode=%d\ncompress/mode=2\n'%(2 if loop else 1))
hz=lambda m:440*2**((m-69)/12)
def env(n,a,d,s,r,hold):
    t=np.arange(n)/SR;e=np.minimum(t/a,1)*(s+(1-s)*np.exp(-np.maximum(t-a,0)/d));return e*np.where(t>hold,np.exp(-(t-hold)/r),1)
def saw(f,n,ph=0.,bright=.5,voices=3,spread=.006):
    t=np.arange(n)/SR;y=np.zeros(n)
    for v in range(voices):
        g=f*(1+spread*(v-(voices-1)/2));k=np.arange(1,min(int(SR*.45/g),26)+1)
        for h in k:y+=np.sin(2*np.pi*g*h*t+ph*h+v*1.7*h)/h*np.exp(-h*(1-bright)*.28)
    return y/voices
def pluck(f,n,d=.35,b=.6):t=np.arange(n)/SR;return sum(np.sin(2*np.pi*f*h*t)*b**(h-1)*np.exp(-t/d*h**.6) for h in range(1,9))
class Mix:
    def __init__(s,sec):s.n=int(sec*SR);s.x=np.zeros((2,s.n))
    def add(s,t,y,g=1.,pan=0.):
        i=int(t*SR)%s.n;ix=(i+np.arange(len(y)))%s.n;np.add.at(s.x[0],ix,y*g*np.sqrt((1-pan)/2*1.0+.0));np.add.at(s.x[1],ix,y*g*np.sqrt((1+pan)/2))
    def echo(s,x,d,f,k=4):
        y=x.copy()
        for i in range(1,k+1):y+=np.roll(x[::-1] if i%2 else x,int(d*i*SR),1)*f**i
        return y
def kick():t=np.arange(int(.32*SR))/SR;return np.sin(2*np.pi*(48*t+ 9*(1-np.exp(-t*38))))*np.exp(-t*11)
def snare(b=1.):
    t=np.arange(int(.24*SR))/SR;nz=rng.standard_normal(len(t));nz=nz-np.convolve(nz,np.ones(9)/9,'same')*.8;return nz*np.exp(-t*19)*.55*b+np.sin(2*np.pi*185*t)*np.exp(-t*26)*.6
def hat(d=.04):t=np.arange(int(d*4*SR))/SR;nz=rng.standard_normal(len(t));return np.diff(np.diff(nz,prepend=0),prepend=0)*np.exp(-t/d)*.16
def crackle(n):y=np.zeros(n);i=rng.integers(0,n,n//5200);y[i]=rng.uniform(-1,1,len(i));return np.convolve(y,np.exp(-np.arange(60)/9),'same')
def song(name,bpm,bars,chords,style,seed):
    global rng;rng=np.random.default_rng(seed);b=60/bpm;L=bars*4*b;pad,mel,bass,dr=[Mix(L) for _ in range(4)];K,S=kick(),snare(.8 if style=='lofi' else 1.)
    scale=chords['scale'];motif=[int(v) for v in rng.integers(0,5,8)];sw=.085*b if style=='lofi' else 0
    for bar in range(bars):
        part=bar//8%4;root,notes=chords['seq'][bar%len(chords['seq'])];t0=bar*4*b;n=int(4.3*b*SR);full=part!=0 or bars<=16;quiet=part==3 and bar%8<4
        for i,m in enumerate(notes):
            if style=='lofi':
                for q in(0,2.5*b):y=pluck(hz(m),int(2.4*b*SR),.9,.28)*(1+.15*np.sin(2*np.pi*4.5*np.arange(int(2.4*b*SR))/SR));pad.add(t0+q+i*.012,y,.20,(i-1.5)*.25)
            elif style=='synth':pad.add(t0,saw(hz(m),n,i,.18)*env(n,.35,2,.8,.5,3.7*b),.17,(i-1.5)*.4)
            elif i<3 and not quiet:
                for q in range(8):
                    if part==2 or q in(0,1,3,4,6,7):m_=int(.46*b*SR);y=np.tanh((saw(hz(root+12),m_,0,.55,2)+saw(hz(root+19),m_,1,.55,2))*2.2)*env(m_,.004,.2,.45,.05,.34*b);pad.add(t0+q*b/2,y,.075,-.5+i*.5)
        if style=='synth':
            for q in range(8):m_=int(.5*b*SR);bass.add(t0+q*b/2,saw(hz(root-12 if q%2==0 else root),m_,0,.3,2)*env(m_,.005,.12,.5,.05,.36*b),.42)
            if full:
                for q in range(16):y=pluck(hz(notes[[0,1,2,3,2,1,3,2][(q+bar)%8]]+12),int(.5*SR),.16,.55);mel.add(t0+q*b/4,y,.095,.5*np.sin(q*.8))
        elif style=='lofi':
            for q,d in((0,1.4),(1.75,.7),(2.5,1.2)):m_=int(d*b*SR);t=np.arange(m_)/SR;bass.add(t0+q*b,(np.sin(2*np.pi*hz(root-12)*t)+.25*np.sin(4*np.pi*hz(root-12)*t))*env(m_,.01,.5,.6,.06,d*b*.8),.5)
        else:
            for q in range(8):m_=int(.5*b*SR);bass.add(t0+q*b/2,np.tanh(saw(hz(root-12+(12 if q==7 else 0)),m_,0,.4,1)*1.8)*env(m_,.004,.2,.6,.05,.4*b),.34)
        if full and not quiet: # tune: one motif, turned round in later parts
            line=motif if part in(1,2) else motif[::-1]
            for k in range(8):
                v=line[k];step=(bar%4)*8+k
                if (k*5+bar*3+part)%8 in(1,4) or style=='lofi' and k%2 and (bar+k)%3:continue
                m=scale[v%len(scale)]+(12 if part==2 else 0);near=min(notes,key=lambda q:abs((q-m+6)%12-6));m=m if k%4 else m+((near-m+6)%12-6);d=.95*b if k%4==3 else .48*b;m_=int((d+.3)*SR)
                if style=='lofi':y=pluck(hz(m),m_,.5,.34);g=.16
                elif style=='synth':t=np.arange(m_)/SR;y=saw(hz(m),m_,0,.42,3,.004)*env(m_,.02,.4,.7,.14,d)*(1+.0*t);g=.15
                else:y=np.tanh(saw(hz(m),m_,0,.6,2,.005)*2.6)*env(m_,.008,.4,.75,.1,d);g=.115
                mel.add(t0+k*b/2+(sw if k%2 else 0),y,g,.15)
        for q in range(4):
            on=t0+q*b
            if style=='synth':
                if full and not quiet:dr.add(on,K,.85)
                if q%2 and full:dr.add(on,S,.42)
                dr.add(on+b/2,hat(.05),.5,.3);dr.add(on+b/4,hat(.02),.25,-.3);dr.add(on+b*.75,hat(.02),.25,-.3)
            elif style=='lofi':
                if q in(0,2):dr.add(on+(b/2 if q==2 and bar%2 else 0),K,.75)
                if q%2:dr.add(on+.012,S,.34)
                dr.add(on,hat(.03),.3,.2);dr.add(on+b/2+sw,hat(.03),.22,.2)
            else:
                if not quiet:
                    for h in((0,) if q%2==0 else ()):dr.add(on,K,.95)
                    if q==2 and bar%2:dr.add(on+b/2,K,.8)
                    if q%2:dr.add(on,S,.62)
                dr.add(on,hat(.05),.5,.25);dr.add(on+b/2,hat(.05),.4,.25)
                if bar%8==7 and q==3:
                    for h in range(4):dr.add(on+h*b/4,S,.35+.08*h)
    duck=1.
    if style=='synth':p=(np.arange(pad.n)/SR%b)/b;duck=.45+.55*np.minimum(p*2.2,1)
    x=pad.echo(pad.x,b*.75,.25,2)*duck+mel.echo(mel.x,b*.75,.34)+bass.x*duck+dr.x
    if style=='lofi':
        k=np.hanning(13);k/=k.sum();x=np.array([np.convolve(c,k,'same') for c in x]);x+=crackle(x.shape[1])*.05
    save(name,x,True);print('MUSIC',name,'%.1f s'%L)
m=lambda r,*i:(r,[r+12+k for k in i])
song('music_synth',104,32,dict(seq=[m(45,0,3,7,10),m(41,0,4,7,11),m(48,-5,0,4,7),m(43,-1,4,7,12)],scale=[69,72,74,76,79]),'synth',3)
song('music_lofi',78,24,dict(seq=[m(50,0,3,7,10),m(43,0,4,10,14),m(48,-1,4,7,11),m(45,0,3,7,10)],scale=[72,74,76,79,81]),'lofi',11)
song('music_drive',138,32,dict(seq=[m(40,0,3,7),m(40,0,3,7),m(43,0,4,7),m(38,0,4,7),m(40,0,3,7),m(40,0,3,7),m(48,-5,0,4),m(47,-5,0,4)],scale=[64,67,69,71,74]),'drive',21)
t=np.arange(int(.35*SR))/SR;save('ping',np.sin(2*np.pi*1318*t)*np.exp(-t*13)+.5*np.sin(2*np.pi*1976*t)*np.exp(-t*16),False)
t=np.arange(int(.7*SR))/SR;y=np.zeros(len(t))
for d,f in((0,1568),(.07,2093),(.14,2637)):k=t>=d;y[k]+=np.sin(2*np.pi*f*(t[k]-d))*np.exp(-(t[k]-d)*9)+.3*np.sin(2*np.pi*f*2.76*(t[k]-d))*np.exp(-(t[k]-d)*20)
save('cash',y,False)
