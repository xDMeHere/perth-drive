"""Synthesises every sound in the game (nothing recorded or downloaded). python3 scripts/make_sounds.py"""
import math,os,random,struct,wave
O=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'godot','sound','');SR=22050;random.seed(4)
def save(n,x,loop=False):
    m=max(map(abs,x)) or 1
    with wave.open(O+n+'.wav','wb') as w:w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(b''.join(struct.pack('<h',int(v/m*29000)) for v in x))
    open(O+n+'.wav.import','w').write('[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\nedit/loop_mode=%d\ncompress/mode=0\n'%(2 if loop else 1))
def noise_loop(n,lo,hi): # looping band-limited noise from sines on exact loop harmonics
    T=n/SR;k=[(random.randint(int(lo*T),int(hi*T)),random.random()*6.28) for _ in range(140)];return [sum(math.sin(math.tau*f*i/n+p) for f,p in k) for i in range(n)]
n=SR;f0=40 # engine: 1 s loop at 40 Hz firing base, pitched up with speed
nz=noise_loop(n,120,900);save('engine',[sum(a*math.sin(math.tau*f0*h*i/n+ph) for h,a,ph in((.5,.35,0),(1,1,0),(1.5,.35,1),(2,.75,.5),(3,.5,1.2),(4,.38,2),(5,.22,.3),(6,.18,1),(8,.10,2)))*(1+.18*math.sin(math.tau*10*i/n))+nz[i]*.012 for i in range(n)],True)
w=noise_loop(n,200,3000);save('wind',w,True)
n=int(SR*.8);a=noise_loop(n,700,1500);save('skid',[a[i]*.05+math.sin(math.tau*round(930*.8)*i/n+2.2*math.sin(math.tau*24*i/n)) *.55+math.sin(math.tau*round(1240*.8)*i/n)*.3 for i in range(n)],True)
n=int(SR*4);ph=0;x=[] # siren: wail 600-1400 Hz
for i in range(n):f=1000-400*math.cos(math.tau*i/n);ph+=math.tau*f/SR;x.append(math.sin(ph)+.35*math.sin(2*ph)+.2*math.sin(3*ph))
save('siren',x,True)
save('crash',[(random.uniform(-1,1)*math.exp(-i/SR*9)+.7*math.sin(math.tau*70*i/SR)*math.exp(-i/SR*12)+.25*math.sin(math.tau*1700*i/SR*(1+.1*math.sin(i/90)))*math.exp(-i/SR*16)) for i in range(int(SR*.9))])
save('thump',[math.sin(math.tau*(95-60*i/SR)*i/SR)*math.exp(-i/SR*16)+random.uniform(-.25,.25)*math.exp(-i/SR*35) for i in range(int(SR*.4))])
n=SR//2;save('horn',[sum(math.copysign(abs(math.sin(math.tau*f*i/SR))**.5,math.sin(math.tau*f*i/SR)) for f in(420,500)) for i in range(n)],True)
save('step',[random.uniform(-1,1)*math.exp(-i/SR*55)*(1-math.exp(-i/40)) for i in range(int(SR*.12))])
n=SR*3;lo_=noise_loop(n,300,2500);hi_=noise_loop(n,2500,7500);save('rain',[a*.5+b*.8 for a,b in zip(lo_,hi_)],True)
# birds and far-off traffic
n=SR*8;base=noise_loop(n,60,260);x=[b*.012 for b in base]
for _ in range(16):
    s=random.randint(0,n-SR);f=random.uniform(2100,3900);d=random.uniform(.06,.16);r=random.randint(2,5);g=random.uniform(.08,.25);sw=random.uniform(-900,900)
    for q in range(r):
        for i in range(int(d*SR)):t=i/SR;x[(s+int(q*d*1.6*SR)+i)%n]+=g*math.sin(math.pi*t/d)*math.sin(math.tau*(f+sw*t/d)*t)
save('ambient',x,True);print('SOUNDS ok')
