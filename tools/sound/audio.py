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
# 고양이: 울음은 음높이와 입 모양(포먼트 둘)이 함께 움직인다. 골골송은 들숨·날숨마다 25 Hz로 떨린다
def meow(n,d,p,F1,F2,rough=.02):
    T=t(d); u=T/d; f0=np.interp(u,[0,.22,.6,1],p)*(1+.012*np.sin(2*np.pi*6.5*T)); ph=2*np.pi*np.cumsum(f0)/SR
    a=np.interp(u,[0,.25,.55,1],F1); b=np.interp(u,[0,.25,.55,1],F2); x=np.zeros(len(T))
    for h in range(1,15):
        fh=h*f0; g=np.exp(-((fh-a)/230)**2)+.55*np.exp(-((fh-b)/360)**2)+.10*np.exp(-((fh-3600)/700)**2)
        x+=g/h**.35*np.sin(h*ph+h*h*.7)*(fh<SR*.45)
    x+=rough*filt(rng.standard_normal(len(T)),900,6000)*3
    save(n,x*np.interp(u,[0,.07,.55,.86,1],[0,1,.85,.35,0]),.7)
meow('meow1',.72,[520,760,700,430],[500,950,980,520],[2300,2000,1700,1000])
meow('meow2',.42,[610,820,800,690],[480,800,860,700],[2500,2300,2000,1700])
meow('meow3',.98,[470,640,690,360],[420,820,1050,450],[2200,2100,1600,900],.035)
d=3.6; T=t(d); br=np.interp(np.mod(T,1.2)/1.2,[0,.08,.44,.52,.60,.94,1],[0,1,.9,.05,.75,.65,0]); pl=np.mod(T*np.interp(np.mod(T,1.2),[0,.6,.61,1.2],[24,25,27,26]),1)
save('purr',(filt(noise(d),60,420)*np.exp(-pl*5.5)+.35*filt(noise(d),500,1800)*np.exp(-pl*9)+.6*np.sin(2*np.pi*52*T)*np.exp(-pl*4))*br*env(len(T),.15,.5),.75)
# 초대형 장비
d=9.0; T=t(d); x=filt(noise(d),500,7000)*np.interp(T,[0,1.2,7,9],[0,.8,.7,0])
for at,k in((.15,1.0),(3.1,.7),(5.6,.5)):
    q=T-at; m=q>0; x[m]+=k*3.2*filt(noise(d),35,190)[m]*np.exp(-q[m]*1.3)+k*1.2*filt(noise(d),200,1400)[m]*np.exp(-q[m]*5)
save('storm_in',np.tanh(x*.8))
d=9.5; T=t(d); g=np.interp(T,[0,.8,8,9.5],[0,1,1,0]); cl=np.exp(-np.mod(T*3.4,1)*14)+.7*np.exp(-np.mod(T*3.4-.16,1)*14)
h=sum(np.sin(2*np.pi*f*T)+.4*np.sin(4*np.pi*f*T) for f in(233,277,349))*np.interp(T,[0,.05,.9,1.3],[0,1,1,0])
save('mega_train',np.tanh((filt(noise(d),50,520)*1.3+filt(noise(d),700,3000)*cl*.9+filt(noise(d),2500,9000)*.25)*g+.33*h))
d=9.5; T=t(d); g=np.interp(T,[0,.9,1.0,8,9.5],[0,.25,1,.9,0]); f=np.interp(T,[0,1,9.5],[1400,120,85]); ph=2*np.pi*np.cumsum(f)/SR
save('beam',np.tanh((.9*np.sin(ph)+.5*np.sin(2.01*ph)+.3*np.sin(3.98*ph))*g*.7+(filt(noise(d),80,900)*1.1+filt(noise(d),1500,8000)*.5)*g*(T>.95)))
d=15.0; T=t(d); g=np.interp(T,[0,3,6,12.5,15],[0,.55,1,.95,0]); sw=.75+.25*np.sin(2*np.pi*.21*T)
save('tide',np.tanh((filt(noise(d),28,170)*2.0+filt(noise(d),170,900)*.8*sw+filt(noise(d),1200,7000)*.45*sw**2)*g))
# 도입 영상(17초): 낮은 울림이 차오르다 질주, 벽 앞의 정적, 마지막에 밝은 화음
d=17.6; T=t(d); x=np.zeros(len(T))
def add(at,y,k=1.0):
    i=int(at*SR); L=min(len(y),len(x)-i); x[i:i+L]+=k*y[:L]
for m,k in((26,1.0),(33,.6),(38,.42),(45,.22)):
    x+=k*np.sin(2*np.pi*N(m)*T+.6*np.sin(2*np.pi*.13*T))*np.interp(T,[0,1.5,3.4,9.2,9.5,12.5,14.0],[0,.45,.6,1.0,.35,.25,0])*.42
for i in range(24):   # 질주: 빨라지는 북
    u=i/23; at=3.7+5.6*(1-(1-u)**1.0)*(.35+.65*u**.75) if i else 3.7
    q=t(.35); add(at,np.sin(2*np.pi*(72*q-60*q**2))*np.exp(-q*11)+.25*filt(noise(.35),300,2500)*np.exp(-q*28),.35+.55*u)
q=t(5.9); add(3.5,(filt(noise(5.9),200,1500)*.7+filt(noise(5.9),1500,7000)*.35)*np.interp(q,[0,2.2,4.6,5.7,5.9],[0,.5,1,1.1,0])**1.6,.75)
f=np.interp(q,[0,5.7,5.9],[N(50),N(74),N(74)]); add(3.5,(np.sin(2*np.pi*np.cumsum(f)/SR)+.4*np.sin(4*np.pi*np.cumsum(f)/SR))*np.interp(q,[0,4.8,5.75,5.9],[0,.4,.8,0]),.30)
q=t(3.4); add(9.42,np.tanh(3*np.sin(2*np.pi*(44*q-3*q**2))*np.exp(-q*1.5))+.7*filt(noise(3.4),40,400)*np.exp(-q*2.2),1.15)
for m,at in((74,10.7),(69,11.3),(77,11.9)): add(at,tone(N(m),1.8,1.8,((1,1),(2.0,.2),(3.0,.1))),.16)
q=t(2.1); add(12.0,filt(noise(2.1),300,4000)*np.sin(np.pi*q/2.1)**3,.40)
for m in(50,57,62,66,69,74): add(14.05,sum(a*np.sin(2*np.pi*N(m)*h*t(3.4)) for h,a in((1,1),(2,.3),(3,.12)))*np.interp(t(3.4),[0,.25,2.2,3.4],[0,1,.7,0]),.13)
for i,m in enumerate((74,78,81,86)): add(14.1+i*.16,tone(N(m),1.4,3),.20)
add(16.0,filt(noise(1.0),500,5000)*np.interp(t(1.0),[0,.85,1],[0,1,0])**2,.45)
save('intro',np.tanh(x*.9),.9)
