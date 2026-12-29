"""라디오에 처음부터 들어 있는 노래 네 곡과 라디오·광장 효과음. python3 tools/sound/radio.py
진짜 노래가 생기면 assets/radio/방송국폴더/ 에 mp3를 넣고 이 곡들은 지우면 된다."""
import os, re, numpy as np, subprocess
HERE=os.path.dirname(os.path.abspath(__file__)); src=open(os.path.join(HERE,'music.py'),encoding='utf-8').read()
ns={'__file__':os.path.join(HERE,'music.py')}; exec(src[:src.index('# 화성')],ns)   # 악기 만드는 부분만 빌린다
SR=ns['SR']; hz=ns['hz']; rng=np.random.default_rng(5)
ADIR=os.path.join(HERE,'../../assets/audio/'); RDIR=os.path.join(HERE,'../../assets/radio/')
for k in ('put','putst','reverb','lp','hp','bp','pluck','ep','pad','bass','bell','dum','tek','ka','shaker','clap','adsr','buf'): globals()[k]=ns[k]
def song(bpm,bars,tail=3.0): ns['BEAT']=60/bpm; ns['L']=int(SR*(bars*240/bpm+tail)); return ns['BEAT']
def out(st,name,mix,g=1.):   # 네 곡의 체감 크기를 -15 LUFS 안팎으로 맞춘다
    x=sum(mix); x=x/np.percentile(np.abs(x),99.7)*.62; x=np.tanh(x*1.15)*.86*g; n=int(2.5*SR); x[:,-n:]*=np.linspace(1,0,n)**1.5
    d=os.path.join(RDIR,st); os.makedirs(d,exist_ok=True); raw=(np.clip(x.T,-1,1)*32767).astype('<i2').tobytes()
    subprocess.run(['ffmpeg','-y','-loglevel','error','-f','s16le','-ar',str(SR),'-ac','2','-i','-','-c:a','libvorbis','-q:a','4',os.path.join(d,name+'.ogg')],input=raw,check=True)
    print(st,name,round(x.shape[1]/SR,1),'s')
def T(n): return np.arange(n)/SR
def kick(g=1.): n=int(.32*SR); t=T(n); return g*np.sin(2*np.pi*(48*t+9*(1-np.exp(-t*34))))*np.exp(-t*11)
def snare(b=1.): n=int(.22*SR); t=T(n); return .55*bp(rng.standard_normal(n),900,7500)*np.exp(-t*20*b)+.5*np.sin(2*np.pi*188*t)*np.exp(-t*26)
def lead(m,d,frm=None,vib=.012,cut=3400,rough=.0):      # 톱니 가락: 앞 음에서 미끄러져 오고 뒤로 갈수록 떤다
    n=int(SR*d); t=T(n); f=hz(m)*np.ones(n)
    if frm: f=hz(m)*2**(((frm-m)/12)*np.exp(-t*34))
    v=np.clip((t-.12)/.18,0,1)*vib; ph=np.cumsum(f*(1+v*np.sin(2*np.pi*6.2*t)))/SR
    y=sum(np.sin(2*np.pi*h*ph)/h**.92 for h in range(1,13)); y=lp(y,cut)+.25*bp(y,900,1700); return y*adsr(n,.02,.08,.8,.06)*.5
def meow(m,d):
    n=int(SR*d); t=T(n); u=t/d; f0=hz(m)*(1+.03*np.sin(np.pi*np.minimum(1,u*3))*0-.07*np.exp(-t*24)-.05*np.clip((u-.8)/.2,0,1)); f0*=1+.010*np.clip((t-.15)/.2,0,1)*np.sin(2*np.pi*5.8*t); ph=2*np.pi*np.cumsum(f0)/SR
    a=np.interp(u,[0,.25,.6,1],[420,900,980,480]); b=np.interp(u,[0,.25,.6,1],[2300,2000,1600,1000]); x=np.zeros(n)
    for h in range(1,14):
        fh=h*f0; g=np.exp(-((fh-a)/260)**2)+.5*np.exp(-((fh-b)/380)**2)+(.35 if h==1 else 0); x+=g/h**.3*np.sin(h*ph+h*h)*(fh<SR*.45)
    return x*np.interp(u,[0,.08,.6,.9,1],[0,1,.9,.45,0])*.5
# ── 98.1 통로 트로트: 쿵짝쿵짝, 색소폰 꺾기 ──
B=song(134,40); at=lambda bar,b=0.:(bar*4+b)*B
Am,Dm,E7,F,G,C=[(45,[57,60,64]),(50,[57,62,65]),(40,[56,59,64]),(41,[57,60,65]),(43,[55,59,62]),(48,[55,60,64])]
ch=[Am,Am,Dm,Am,E7,E7,Am,E7]+[Am,Am,Dm,Am,F,E7,Am,Am]+[C,G,Am,Am,Dm,Am,E7,E7]+[Am,Am,Dm,Am,F,E7,Am,Am]+[Dm,Am,E7,Am,F,E7,Am,Am]
b=buf(); m=buf(); dr=buf()
for i,(r,p) in enumerate(ch):
    for k in range(4):
        q=[0,None,7,None][k]
        if q is not None: put(b,bass(r+(q if r+q<52 else q-12),.8*B),at(i,k),.34)
        else:
            for j,x in enumerate(p): put(m,pluck(x+12,.32,.8,pos=.12),at(i,k)+j*.004,.10,-.3+.2*j); put(m,ep(x,.3,.8),at(i,k),.07,.3)
        put(dr,kick(),at(i,k),.36 if k%2==0 else 0); put(dr,snare(),at(i,k),.26 if k%2 else 0)
        put(dr,shaker(),at(i,k+.5),.10,.3)
    if i%8==7:
        for q in range(8): put(dr,snare(1.6),at(i,2+q*.25),.10+.02*q)
mel=[(0,76,1.5),(1.5,74,.5),(2,72,1),(3,71,1),(4,69,3),(7,69,.5),(7.5,71,.5),(8,74,1.5),(9.5,72,.5),(10,74,1),(11,77,1),(12,76,3.5),(16,76,1),(17,80,1),(18,83,1.5),(19.5,81,.5),(20,80,1),(21,77,1),(22,76,2),(24,72,.75),(24.75,74,.25),(25,76,1),(26,74,1),(27,71,1),(28,71,1),(29,68,1),(30,71,2)]
mel2=[(0,76,1.5),(1.5,74,.5),(2,72,1),(3,71,1),(4,69,3),(7,69,.5),(7.5,71,.5),(8,74,1.5),(9.5,72,.5),(10,74,1),(11,77,1),(12,81,3.5),(16,77,1),(17,76,.5),(17.5,77,.5),(18,81,1),(19,77,1),(20,76,1),(21,74,.5),(21.5,76,.5),(22,71,2),(24,69,5)]
mel3=[(0,79,2),(2,76,1),(3,79,1),(4,74,3),(7,74,.5),(7.5,76,.5),(8,72,1.5),(9.5,71,.5),(10,72,1),(11,76,1),(12,69,3),(15,69,.5),(15.5,71,.5),(16,74,1),(17,77,1),(18,81,2),(20,76,1),(21,72,1),(22,69,1.5),(24,71,1),(25,74,1),(26,77,1),(27,80,1),(28,76,3)]
mel4=[(0,77,1),(1,81,1),(2,86,2),(4,84,1),(5,81,1),(6,76,2),(8,80,1),(9,83,1),(10,86,1),(11,83,1),(12,84,1.5),(13.5,83,.5),(14,81,2),(16,81,1),(17,77,1),(18,81,1),(19,84,1),(20,83,1),(21,80,1),(22,76,2),(24,81,5)]
ld=buf()
for off,ml in ((0,mel),(8,mel2),(16,mel3),(24,mel2),(32,mel4)):
    pv=None
    for t0,n_,d_ in ml: put(ld,lead(n_-12 if off==16 else n_-0-12*(off==0),d_*B*.96,(n_ if pv is None else pv)-(12 if off in (0,16) else 0) if pv else None,.017),at(off,t0),.15,.05); pv=n_
out('98.1 통로 트로트','170킬로 사랑',[reverb(b,.5,.06),reverb(m,1.0,.16),reverb(dr,.6,.10),reverb(ld,2.2,.34)])
# ── 91.4 모래바람 FM: 사막 서프 기타 ──
B=song(160,40); prog=[(40,[52,59,64,68]),(41,[53,60,65,69]),(40,[52,59,64,68]),(41,[53,60,65,69]),(45,[57,60,64,69]),(43,[55,59,62,67]),(41,[53,57,60,65]),(40,[52,59,64,68])]
g=buf(); b=buf(); dr=buf(); rh=buf()
for i in range(40):
    r,p=prog[i%8]
    for k in range(8): put(b,bass(r-(0 if r<43 else 0)+(12 if k in (3,6) else 0),.42*B),at(i,k*.5),.26)
    for k in (0,1.5,3): 
        for j,x in enumerate(p): put(rh,pluck(x,.5,.85,pos=.1),at(i,k)+j*.008,.055,.45)
    for k in (0,2.5): put(dr,kick(),at(i,k),.42)
    for k in (1,1.5,3): put(dr,snare(),at(i,k),.30*(1 if k!=1.5 else .7))
    for k in range(8): put(dr,shaker(),at(i,k*.5),.14*(1 if k%2 else .6),.35)
    if i%8==7:
        for q in range(8): put(dr,dum(),at(i,2+q*.25),.22,-.5+q*.14)
ra=[(0,64,2),(2,65,1),(3,68,1),(4,69,2),(6,68,1),(7,65,1),(8,64,1.5),(9.5,62,.5),(10,64,2),(12,65,1),(13,69,1),(14,72,1),(15,71,1),(16,72,2),(18,71,1),(19,69,1),(20,71,2),(22,67,1),(23,62,1),(24,69,1),(25,67,.5),(25.5,65,.5),(26,65,2),(28,64,3.5)]
rb=[(0,76,1),(1,77,.5),(1.5,76,.5),(2,74,1),(3,72,1),(4,72,1.5),(5.5,74,.5),(6,77,2),(8,76,1),(9,74,.5),(9.5,72,.5),(10,71,1),(11,68,1),(12,69,3),(16,76,1.5),(17.5,77,.5),(18,81,2),(20,79,1),(21,77,1),(22,74,2),(24,77,1),(25,76,1),(26,72,1),(27,69,1),(28,68,1),(29,71,1),(30,76,2)]
for off,ml,o in ((4,ra,0),(12,rb,-12),(20,ra,0),(28,rb,0)):
    for t0,n_,d_ in ml:
        q=0.
        while q<d_*B-.02: put(g,pluck(n_+o,.42,.92,False,.08)*(1 if q==0 else .72),at(off,t0)+q,.17,-.12); q+=B/4 if d_>1 else B/2   # 트레몰로 피킹
for bar in (0,1,2,3,36,37,38):
    for k,n_ in enumerate((52,59,64,68,71,68,64,59) if bar%2==0 else (53,60,65,69,72,69,65,60)): put(g,pluck(n_,.8,.9,False,.1),at(bar,k*.5),.15,-.1)
for j,n_ in enumerate((40,52,59,64,68,76)): put(g,pluck(n_,3.,.8),at(39)+j*.03,.16)
out('91.4 모래바람 FM','모래 위의 서핑',[reverb(b,.5,.05),reverb(rh,1.,.2),reverb(dr,.7,.12),reverb(g,2.6,.42)])
# ── 107.9 냥이 방송: 보사노바, 노래는 고양이 ──
B=song(128,34); prog=[(48,[55,59,64,67]),(48,[55,59,64,69]),(50,[57,60,65,69]),(43,[53,59,62,69]),(52,[55,59,62,67]),(45,[55,60,61,67]),(50,[57,60,65,69]),(43,[53,59,64,68])]
br=[(41,[57,60,64,67]),(46,[56,60,62,67]),(52,[55,59,62,67]),(45,[55,61,64,70]),(50,[57,60,65,69]),(50,[57,60,65,71]),(43,[53,59,62,69]),(43,[53,59,63,68])]
ch=prog+prog+br+prog+[(48,[55,59,64,67]),(48,[55,59,64,74])]
b=buf(); g=buf(); dr=buf(); v=buf(); e=buf()
for i,(r,p) in enumerate(ch):
    for k,o,d_ in ((0,0,1.4),(1.5,0,.5),(2,7 if r<46 else -5,1.4),(3.5,7 if r<46 else -5,.5)): put(b,bass(r-12+(12 if r<45 else 0),d_*B) if o==0 else bass(r-12+(12 if r<45 else 0)+o,d_*B),at(i,k),.26)
    for k in ((0,1,2.5,3.5) if i%2==0 else (.5,1.5,2.5,3)):
        for j,x in enumerate(p): put(g,pluck(x,.9,.35),at(i,k)+j*.006,.085,-.25)
    for k in ((0,1.5,3) if i%2==0 else (1,2.5)): put(dr,tek(1.25),at(i,k),.16,.3)
    for k in range(8): put(dr,shaker(),at(i,k*.5),.12*(1 if k%2==0 else .65),-.35)
    for k in (0,2): put(dr,kick(.7),at(i,k),.20)
va=[(0,79,1.5),(1.5,76,.5),(2,74,1),(3,76,1),(4,71,3),(8,77,1.5),(9.5,74,.5),(10,72,1),(11,74,1),(12,69,3),(16,71,1),(17,74,1),(18,79,1.5),(19.5,78,.5),(20,76,1.5),(21.5,73,.5),(22,69,2),(24,77,1),(25,76,.5),(25.5,74,.5),(26,72,1),(27,69,1),(28,71,3)]
vb=[(0,81,1.5),(1.5,79,.5),(2,76,1),(3,72,1),(4,74,1),(5,75,.5),(5.5,74,.5),(6,70,2),(8,79,1.5),(9.5,78,.5),(10,74,1),(11,71,1),(12,73,3),(16,77,1),(17,81,1),(18,84,2),(20,83,1),(21,81,1),(22,77,2),(24,74,1),(25,77,1),(26,81,1),(27,79,1),(28,77,1),(29,75,1),(30,74,1.5)]
for off,ml in ((0,va),(16,vb),(24,va)):
    for t0,n_,d_ in ml: put(v,meow(n_-(0 if off else 0),max(.26,d_*B*.92)),at(off,t0)+.01,.30,.05)
for t0,n_,d_ in va: put(e,bell(n_,1.6),at(8,t0),.13,.3); put(e,ep(n_-12,d_*B+.3,.7),at(8,t0),.13,.2)
for q,n_ in ((0,72),(1,76),(2,79),(3,84)): put(v,meow(n_,.5),at(32,q),.28,-.4+.27*q)
put(v,meow(76,1.6),at(33,.5),.30)
out('107.9 냥이 방송','고양이는 언제나 옳다',[reverb(b,.5,.06),reverb(g,1.3,.2),reverb(dr,.7,.12),reverb(v,1.6,.24),reverb(e,2.4,.35)],.74)
# ── 88.8 심야 작업등: 느린 밤 ──
B=song(74,20); prog=[(38,[53,57,60,64]),(43,[53,57,59,64]),(36,[52,55,59,62]),(45,[52,55,60,64]),(41,[52,57,60,64]),(40,[50,55,59,62]),(38,[53,57,60,65]),(45,[49,55,58,64])]
b=buf(); e=buf(); dr=buf(); pd=buf(); l=buf()
for i in range(20):
    r,p=prog[i%8] if i<18 else ((38,[53,57,60,64]) if i==18 else (38,[53,57,62,64]))
    putst(pd,pad(p,4*B,620),max(0,at(i)-.2),.05); put(b,bass(r,1.7*B),at(i),.30); put(b,bass(r,.4*B),at(i,2.5),.20)
    if i<19:
        for k,g_ in ((0,1),(1.66,.6),(2.66,.7)):
            for j,x in enumerate(p): put(e,ep(x+(12 if j==0 else 0),2.4,.5),at(i,k)+j*.014,.075*g_,(j-1.5)*.2)
        put(dr,kick(),at(i),.38); put(dr,kick(.7),at(i,2.66),.30)
        for k in (1,3): put(dr,lp(snare(),2600),at(i,k),.34)
        for k in range(8): put(dr,ka(),at(i,k*.5+(.08 if k%2 else 0)),.09*(1 if k%2==0 else .5),.25)
nm=[(0,76,2),(2.5,74,.5),(3,72,1),(4,71,3),(8,72,1),(9,74,.5),(9.5,76,1.5),(12,72,1.5),(13.5,69,2),(16,76,1),(17,77,1),(18,81,2),(20,79,1.5),(21.5,76,.5),(22,74,2),(24,77,1),(25,76,1),(26,72,1),(27,69,1),(28,70,1),(29,73,1),(30,76,2)]
for off in (2,10):
    for t0,n_,d_ in nm: put(l,lead(n_-(12 if off==2 else 0),d_*B*.98,None,.006,1500),at(off,t0),.12,.1); put(l,bell(n_+(0 if off==2 else 12),2.2),at(off,t0+.02),.035,-.3)
hiss=hp(rng.standard_normal(ns['L']),3000)*.0035; hs=np.stack([hiss,hiss[::-1]])
out('88.8 심야 작업등','야간 수당',[reverb(pd,3.4,.4),reverb(b,.6,.08),reverb(e,2.2,.3),reverb(dr,.8,.12),reverb(l,3.0,.42),hs])
# ── 효과음 ──
def save(n,x,g=.85):
    import wave
    x=np.asarray(x); x=x/(np.abs(x).max()+1e-9)*g; w=wave.open(ADIR+n+'.wav','wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050 if n in ('fw_boom','fw_up','fw_crack') else SR)
    if n in ('fw_boom','fw_up','fw_crack'): x=lp(x,9500)[::2]
    w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
ns['L']=SR*4
n=int(.75*SR); t=T(n); w=np.interp(t,[0,.05,.55,.75],[0,1,.8,0]); f=np.interp(t,[0,.3,.5,.75],[2400,700,1800,1000]); save('static',(bp(rng.standard_normal(n),700,6000)*(.5+.5*(rng.random(n//400+1).repeat(400)[:n]>.4))+.35*np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-t*2))*w,.5)
j=np.zeros(int(2.6*SR))
for i,m_ in enumerate((67,72,76,79,84)): y=bell(m_,1.8); q=int(i*.11*SR); j[q:q+len(y)]+=y[:len(j)-q]
save('jingle',j,.6)
n=int(3.2*SR); t=T(n); save('fw_boom',np.tanh(4*np.sin(2*np.pi*(38*t+7*(1-np.exp(-t*20))))*np.exp(-t*3.4))+1.1*lp(rng.standard_normal(n),420)*np.exp(-t*2.6)*3+.6*bp(rng.standard_normal(n),500,4000)*np.exp(-t*14))
n=int(1.4*SR); t=T(n); f=np.interp(t,[0,1.4],[700,2300]); save('fw_up',(np.sin(2*np.pi*np.cumsum(f*(1+.02*np.sin(2*np.pi*17*t)))/SR)*.5+bp(rng.standard_normal(n),800,5000)*.6)*np.interp(t,[0,.1,1.0,1.4],[0,1,.6,0]),.5)
n=int(1.8*SR); x=np.zeros(n)
for _ in range(150): q=int(rng.random()**.8*(n-900)); x[q:q+800]+=hp(rng.standard_normal(800),2500)*np.exp(-np.arange(800)/90)*rng.uniform(.3,1)*(1-q/n)
save('fw_crack',x,.6)
def tone(f,d,h=(1,.5,.33,.25,.2,.16)): n=int(SR*d); t=T(n); return sum(a*np.sin(2*np.pi*f*(i+1)*t) for i,a in enumerate(h))*np.interp(t,[0,.015,d-.04,d],[0,1,.85,0])
sil=lambda d: np.zeros(int(SR*d))
save('honk0',np.concatenate([tone(740,.09,(1,.2)),sil(.05),tone(740,.12,(1,.2))]),.6)
n=int(.55*SR); t=T(n); f=np.interp(t,[0,.08,.4,.55],[150,310,260,120]); save('honk1',np.tanh(3*sum(np.sin(2*np.pi*h*np.cumsum(f)/SR)/h for h in range(1,12)))*np.interp(t,[0,.02,.4,.55],[0,1,.8,0])*(.8+.2*np.sin(2*np.pi*38*t)),.7)
n=int(1.7*SR); t=T(n); f=np.interp(t,[0,.25,.9,1.7],[118,176,168,112]); ph=np.cumsum(f)/SR; x=sum(np.sin(2*np.pi*h*ph)/h**.6*np.exp(-((h*f-np.interp(t,[0,.4,1.7],[300,720,480]))/330)**2) for h in range(1,16)); save('honk2',(x+.06*bp(rng.standard_normal(n),300,1500))*np.interp(t,[0,.12,1.2,1.7],[0,1,.85,0]),.8)
save('honk3',np.concatenate([meow(76,.28),sil(.04),meow(81,.55)]),.7)
n=int(2.6*SR); t=T(n); save('honk4',np.tanh(1.6*sum(np.sin(2*np.pi*f*t+q)+.5*np.sin(4*np.pi*f*t)+.3*np.sin(6*np.pi*f*t) for q,f in enumerate((82,103,123))))*np.interp(t,[0,.2,2.1,2.6],[0,1,.95,0]),.9)
fa=[(60,.12),(64,.12),(67,.12),(72,.26),(67,.12),(72,.60)]; save('honk5',np.concatenate([sum(tone(hz(m_+o),d_)*k for o,k in ((0,1),(4 if m_!=64 else 3,.5),(7,.4))) for m_,d_ in fa]),.8)
n=int(.9*SR); x=np.zeros(n)
for q in (.0,.11,.20,.33): k=int(q*SR); y=tek(.6); x[k:k+len(y)]+=y
y=bell(88,.45); k=int(.42*SR); x[k:k+len(y)]+=y[:n-k]*1.2; save('gacha',x,.7)
n=int(.9*SR); t=T(n); x=np.zeros(n)
for q,f in ((0,1900),(.03,2650)): m_=t>=q; x[m_]+=np.sin(2*np.pi*f*(t[m_]-q))*np.exp(-(t[m_]-q)*9)
k=int(.34*SR); u=t[:n-k]; x[k:]+=1.4*np.sin(2*np.pi*(420*u+500*u*u*4))*np.exp(-u*16)+.5*lp(rng.standard_normal(n-k),1800)*np.exp(-u*12); save('plop',x,.7)
