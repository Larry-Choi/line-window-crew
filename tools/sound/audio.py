import numpy as np, wave
SR=32000; rng=np.random.default_rng(3); import os; out=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../assets/audio/')
def t(d): return np.arange(int(SR*d))/SR
def save(n,x,peak=.85):
    x=np.asarray(x,float); x=x/ (np.abs(x).max()+1e-9)*peak
    w=wave.open(out+n+'.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
def filt(x,lo,hi,loop=True):   # 주파수 대역만 남긴다(원형이라 반복해도 이음매가 없다)
    F=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR)
    g=1/(1+(lo/np.maximum(f,1))**4)/(1+(f/hi)**4); return np.fft.irfft(F*g,len(x))
def noise(d): return rng.standard_normal(int(SR*d))
def env(n,a,r): 
    e=np.ones(n); A=int(a*SR); R=int(r*SR); e[:A]=np.linspace(0,1,A); e[-R:]*=np.linspace(1,0,R)**2; return e
def lfo(d,k,depth,ph=0): return 1-depth/2+depth/2*np.sin(2*np.pi*k*t(d)/d+ph)
def tone(f,d,dec,harm=((1,1),(2,.35),(3,.12))):
    x=sum(a*np.sin(2*np.pi*f*h*t(d))*np.exp(-t(d)*dec*(.6+.4*h)) for h,a in harm); x[:80]*=np.linspace(0,1,80); return x
def seq(notes,gap,d,dec,harm=((1,1),(2,.35),(3,.12))):
    L=int(SR*(gap*(len(notes)-1)+d))+8; x=np.zeros(L)
    for i,f in enumerate(notes):
        y=tone(f,d,dec,harm); a=int(i*gap*SR); x[a:a+len(y)]+=y
    return x
N=lambda m:440*2**((m-69)/12)
# 반복음
D=1.5
save('wipe_cloth',filt(noise(D),350,2600)*lfo(D,6,.7))
sq=np.zeros(int(SR*D)); 
for f,a in((760,1),(1140,.5),(1530,.35),(2280,.2)):
    k=round(f*D); sq+=a*np.sin(2*np.pi*k*t(D)/D+ 2.2*np.sin(2*np.pi*9*t(D)/D)+1.1*np.sin(2*np.pi*4*t(D)/D))
save('wipe_rubber',sq*.16*lfo(D,8,.9)+filt(noise(D),900,5200)*.5*lfo(D,4,.5))
save('wipe_spray',filt(noise(D),1500,9000)+.6*filt(noise(D),300,900))
m=sum(a*np.sin(2*np.pi*round(f*D)*t(D)/D) for f,a in((92,1),(184,.7),(276,.5),(552,.25)))
save('wipe_motor',m*.35*lfo(D,18,.4)+filt(noise(D),700,4200)*.6*lfo(D,18,.5))
W=6.0; save('wind',filt(noise(W),70,480)*lfo(W,2,.7)+.35*filt(noise(W),500,1500)*lfo(W,3,.9,1))
save('cart',sum(a*np.sin(2*np.pi*round(f*D)*t(D)/D) for f,a in((110,1),(220,.5),(331,.4),(660,.18),(1322,.08)))*.6+filt(noise(D),200,1600)*.25)
save('winch',sum(a*np.sin(2*np.pi*round(f*D)*t(D)/D) for f,a in((74,1),(148,.6),(222,.5),(444,.2)))*lfo(D,12,.5)+filt(noise(D),800,3000)*.25*lfo(D,24,.9))
save('sand',filt(noise(D),1200,7000)*lfo(D,9,.35))
# 한 번 나는 소리
x=filt(noise(.12),120,900)*np.exp(-t(.12)*45); save('step',x)
save('tick',tone(1850,.05,90)+.4*tone(2770,.05,120))
save('click',tone(900,.06,70)+.5*filt(noise(.06),1500,6000)*np.exp(-t(.06)*90)*.5)
save('buy',seq([N(76),N(83)],.07,.35,9))
c=seq([N(88),N(93),N(95)],.045,.5,8,((1,1),(2.76,.4),(5.4,.15))); save('cash',c+np.pad(filt(noise(.12),2500,9000)*np.exp(-t(.12)*40)*.5,(0,len(c)-int(.12*SR))))
save('full',seq([N(64),N(60)],.13,.3,10))
h=sum(np.sin(2*np.pi*f*t(.55)*1.0)+.5*np.sin(2*np.pi*2*f*t(.55))+.3*np.sin(2*np.pi*3*f*t(.55)) for f in(311,392)); save('horn',np.tanh(h*.8)*env(int(SR*.55),.02,.16))
save('thud',np.sin(2*np.pi*(95*t(.28)-90*t(.28)**2))*np.exp(-t(.28)*14)+.5*filt(noise(.28),80,700)*np.exp(-t(.28)*25))
save('sector',seq([N(72),N(76),N(79),N(84)],.075,.7,5))
save('sparkle',seq([N(91),N(96),N(100),N(103)],.06,.6,7,((1,1),(3,.2))))
save('whoosh',filt(noise(.5),350,2600)*np.sin(np.pi*t(.5)/.5)**2)
save('hatch',filt(noise(.22),200,1800)*np.exp(-t(.22)*18)+.6*tone(190,.22,22))
save('rush',seq([N(67),N(72),N(76),N(79),N(84),N(88)],.06,.9,4.5))
save('pop',np.sin(2*np.pi*(420*t(.12)+2600*t(.12)**2))*np.exp(-t(.12)*30))
save('offer',seq([N(79),N(79),N(84)],.11,.4,9))
save('accept',seq([N(74),N(81)],.08,.35,9))
save('job',seq([N(72),N(72),N(79),N(84),N(88)],.09,1.0,4))
save('find',seq([N(84),N(88),N(91),N(96)],.09,.9,4.5,((1,1),(2,.2),(4,.1))))
save('open',seq([N(60),N(67),N(72),N(76)],.1,1.1,3.5))
save('phase',seq([N(74),N(81),N(86)],.16,1.4,2.6,((1,1),(2.005,.35),(3.01,.12))))
save('join',seq([N(67),N(74),N(79)],.08,.6,6))
save('leave',seq([N(79),N(74),N(67)],.08,.6,6))
save('ping',seq([N(86),N(91)],.10,.5,7))
# 물결포, 로봇
d=1.3; f0=90*2**(t(d)/d*2.2); save('charge',(np.sin(2*np.pi*np.cumsum(f0)/SR)+.4*np.sin(4*np.pi*np.cumsum(f0)/SR))*np.linspace(.15,1,len(t(d)))*env(len(t(d)),.05,.12)+.5*filt(noise(d),400,2400)*np.linspace(0,1,len(t(d)))**2*env(len(t(d)),.05,.12))
d=1.6; e=np.minimum(1,t(d)/.05)*np.exp(-t(d)*2.0); save('surge',filt(noise(d),120,1500)*e+.6*filt(noise(d),1800,8000)*np.minimum(1,t(d)/.25)*np.exp(-t(d)*2.6)+.9*np.sin(2*np.pi*(70*t(d)-18*t(d)**2))*np.exp(-t(d)*4))
save('robot',sum(a*np.sin(2*np.pi*round(f*D)*t(D)/D) for f,a in((168,1),(336,.45),(505,.3),(842,.18)))*.35*lfo(D,15,.35)+filt(noise(D),1400,7000)*.55*lfo(D,3,.5))
# 도시: 술, 가게 종, 고속철, 거리 소음(반복)
d=.95; g=np.zeros(int(SR*d))
for k,(at,f) in enumerate(((.02,190),(.20,230),(.38,275),(.56,330))):
    q=int(SR*.13); tt=np.arange(q)/SR; i=int(SR*at); g[i:i+q]+=np.sin(2*np.pi*(f*tt+900*tt**2))*np.sin(np.pi*tt/.13)**2
save('glug',g+.10*filt(noise(d),300,1500)*env(len(g),.05,.2))
d=1.3; save('bell',sum(a*np.sin(2*np.pi*f*t(d))*np.exp(-t(d)*k) for f,a,k in((1318,1,3.2),(2637,.45,5),(3951,.22,8),(1976,.30,4)))*np.minimum(1,t(d)/.002))
d=3.4; e=np.exp(-((t(d)-1.5)/.62)**2); save('train',filt(noise(d),90,900)*e+.55*filt(noise(d),1200,5200)*e**2+.35*np.sin(2*np.pi*np.cumsum(230-70/(1+np.exp(-(t(d)-1.5)*6)))/SR)*e)
D=8.0; n=int(SR*D); x=np.zeros(n)
for v in range(46):   # 멀리서 웅성거리는 말소리: 모음 모양 띠를 가진 짧은 음절들
    f0=rng.uniform(95,230); F=rng.choice([500,650,800,1000]); at=rng.uniform(0,D)
    for s in range(rng.integers(3,8)):
        L=int(SR*rng.uniform(.09,.20)); tt=np.arange(L)/SR; y=np.zeros(L)
        for h in range(1,14): y+=np.exp(-((h*f0-F)/260)**2)*np.sin(2*np.pi*h*f0*(1+.03*np.sin(tt*9))*tt+h)
        i=int(SR*at); idx=(i+np.arange(L))%n; np.add.at(x,idx,y*np.sin(np.pi*np.arange(L)/L)*rng.uniform(.3,1)); at+=rng.uniform(.13,.30)
save('city',x/np.abs(x).max()+.30*filt(noise(D),120,900)/3,.6)
# 제트팩 분사(반복)와 비행선 프로펠러(반복)
D=1.5; save('jet',filt(noise(D),60,700)*lfo(D,24,.25)+.55*filt(noise(D),700,5200)*lfo(D,36,.3)+.25*sum(np.sin(2*np.pi*round(f*D)*t(D)/D) for f in(58,87,116)))
save('prop',sum(a*np.sin(2*np.pi*round(f*D)*t(D)/D) for f,a in((52,1),(104,.7),(156,.45),(208,.3),(312,.15)))*lfo(D,20,.45)*.6+.25*filt(noise(D),200,1400)*lfo(D,20,.6))
