# 배경음악 합성. 80 BPM, 24마디(72초) 반복. 모든 트랙이 길이가 같아 겹쳐 틀 수 있다.
import numpy as np, subprocess, os
from scipy.signal import lfilter, butter, sosfilt, fftconvolve
SR=44100; BPM=80; BEAT=60/BPM; BARS=24; L=int(round(SR*BEAT*4*BARS)); rng=np.random.default_rng(11)
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../assets/music/'); os.makedirs(OUT,exist_ok=True)
hz=lambda m:440*2**((m-69)/12)
def buf(): return np.zeros((2,L))
def put(b,x,t,g=1.0,pan=0.0):           # 끝을 넘으면 처음으로 이어 붙인다 → 반복 이음매가 없다
    i=int(round(t*SR))%L; n=len(x); a=np.cos((pan+1)*np.pi/4)*1.414*g; c=np.sin((pan+1)*np.pi/4)*1.414*g
    idx=(i+np.arange(n))%L
    np.add.at(b[0],idx,x*a); np.add.at(b[1],idx,x*c)
def lp(x,f,o=2): return sosfilt(butter(o,min(f,SR*.45),'low',fs=SR,output='sos'),x)
def hp(x,f,o=2): return sosfilt(butter(o,f,'high',fs=SR,output='sos'),x)
def bp(x,a,b): return hp(lp(x,b),a)
def reverb(b,d=2.6,mix=.3,tone=5200,pre=.02):
    n=int(SR*d*1.6); t=np.arange(n)/SR; out=b*(1-mix*.35)
    for ch in range(2):
        ir=rng.standard_normal(n)*np.exp(-t*6.9/d); ir=lp(ir,tone); ir=hp(ir,180); ir[:int(SR*.004)]*=np.linspace(0,1,int(SR*.004))
        ir=np.concatenate([np.zeros(int(SR*pre)),ir]); ir/=np.sqrt((ir**2).sum())
        src=b[ch]*.75+b[1-ch]*.25; H=np.fft.rfft(ir,L); out[ch]+=np.fft.irfft(np.fft.rfft(src)*H,L)*mix   # 원형 합성곱
    return out
def adsr(n,a,d,s,r):
    e=np.full(n,s); A=int(a*SR); D=int(d*SR); R=min(int(r*SR),n)
    A=min(A,n); e[:A]=np.linspace(0,1,A)**.8; m=min(n,A+D); e[A:m]=np.linspace(1,s,D)[:m-A]; e[-R:]*=np.linspace(1,0,R)**1.6; return e
def pluck(m,d,bright=.5,body=True,pos=.18):        # 카르플루스-스트롱: 우드·카눈 같은 뜯는 줄
    f=hz(m); n=int(SR*d); P=SR/f; Pi=int(P-.5); fr=P-.5-Pi
    ex=rng.uniform(-1,1,Pi+1); ex=lfilter([1-(.62-.5*bright)],[1,-(.62-.5*bright)],ex)
    k=max(1,int(Pi*pos)); ex=ex-np.roll(ex,k); x=np.zeros(n); x[:len(ex)]=ex
    g=.5**(1/(f*(.55+1.4*(1-(m-40)/60))*1.0)); g=min(g,.9995)
    # y[t]=x[t]+g*(b0*y[t-Pi]+b1*y[t-Pi-1]) 소수 지연 + 평균
    a=np.zeros(Pi+3); a[0]=1; w=[(1-fr)*.5,.5*(1-fr)+.5*fr,.5*fr]
    for i,q in enumerate(w): a[Pi+i]-=g*q
    y=lfilter([1.0],a,x)
    if body: y=y+.55*bp(y,180,420)+.3*bp(y,900,1600)
    y*=np.minimum(1,np.arange(n)/40); y[-int(.05*SR):]*=np.linspace(1,0,int(.05*SR)); return y/ (np.abs(y).max()+1e-9)
def ep(m,d,v=.6):                                   # 부드러운 전기 피아노(FM)
    n=int(SR*d); t=np.arange(n)/SR; f=hz(m)
    y=np.sin(2*np.pi*f*t+ (1.4*v)*np.exp(-t*3.2)*np.sin(2*np.pi*f*t)+.35*np.exp(-t*9)*np.sin(2*np.pi*f*14*t))
    y+=.35*np.sin(2*np.pi*f*1.003*t); y*=np.exp(-t*1.15)*(1+.10*np.sin(2*np.pi*4.6*t)); y[:220]*=np.linspace(0,1,220); r=int(.12*SR); y[-r:]*=np.linspace(1,0,r); return y*.6
def pad(ms,d,cut=900,det=.0035):
    n=int(SR*(d+1.8)); t=np.arange(n)/SR; o=np.zeros((2,n))
    for m in ms:
        f=hz(m)
        for ch in range(2):
            for k,dt in enumerate((-1,.1,1.05)):
                ph=rng.uniform(0,1); p=(f*(1+dt*det*(1.0 if ch else -1.0))*t+ph+.0009*f*np.sin(2*np.pi*.23*t+ch)/1.0*.2)%1
                o[ch]+=(2*p-1)*.33
    for ch in range(2): o[ch]=lp(lp(o[ch],cut),cut*1.6)
    e=adsr(n,1.3,.5,.85,1.8); return o*e
def putst(b,x,t,g=1.0):
    i=int(round(t*SR)); idx=(i+np.arange(x.shape[1]))%L
    for ch in range(2): np.add.at(b[ch],idx,x[ch]*g)
def bass(m,d):
    n=int(SR*d); t=np.arange(n)/SR; f=hz(m); y=np.sin(2*np.pi*f*t)+.32*np.sin(4*np.pi*f*t)+.12*np.sin(6*np.pi*f*t)
    return np.tanh(y*1.1)*adsr(n,.012,.25,.62,.10)
def bell(m,d=3.5):
    n=int(SR*d); t=np.arange(n)/SR; f=hz(m); y=sum(a*np.sin(2*np.pi*f*r*t+i)*np.exp(-t*k) for i,(r,a,k) in enumerate(((1,1,1.3),(2.005,.42,2.0),(3.01,.20,3.1),(5.43,.10,6)))); y[:60]*=np.linspace(0,1,60); return y*.5
def ney(m,d,vib=1.0):                               # 숨 섞인 피리
    n=int(SR*d); t=np.arange(n)/SR; f=hz(m); v=np.minimum(1,np.maximum(0,(t-.25)/.5))*vib
    ph=2*np.pi*np.cumsum(f*(1+.0065*v*np.sin(2*np.pi*4.9*t)-.018*np.exp(-t*16)))/SR
    y=np.sin(ph)+.30*np.sin(2*ph+.4)+.13*np.sin(3*ph)+.05*np.sin(4*ph)
    br=bp(rng.standard_normal(n),f*.9,f*3.2); y+=br*.34*(1+.6*np.exp(-t*9)); return y*adsr(n,.07,.1,.86,.16)
def dum(): n=int(SR*.5); t=np.arange(n)/SR; return (np.sin(2*np.pi*(74*t+16*(1-np.exp(-t*26))/26*6))*np.exp(-t*8.5)+.25*bp(rng.standard_normal(n),120,900)*np.exp(-t*55))
def tek(b=1.): n=int(SR*.16); t=np.arange(n)/SR; return bp(rng.standard_normal(n),1500*b,6200)*np.exp(-t*48)*.8+.45*np.sin(2*np.pi*520*b*t)*np.exp(-t*60)
def ka(): n=int(SR*.10); t=np.arange(n)/SR; return bp(rng.standard_normal(n),2400,8200)*np.exp(-t*70)*.6
def shaker(): n=int(SR*.09); t=np.arange(n)/SR; e=np.minimum(1,t/.018)*np.exp(-np.maximum(0,t-.018)*52); return hp(rng.standard_normal(n),5200)*e*.4
def clap():
    n=int(SR*.22); t=np.arange(n)/SR; x=bp(rng.standard_normal(n),900,4600); e=np.exp(-t*26)
    for q in (.011,.023): e+=np.where(t>=q,np.exp(-(t-q)*60),0)*.8
    return x*e*.5
B=lambda bar,beat=0.: (bar*4+beat)*BEAT
# 화성: D 프리지안 도미넌트와 도리안을 오간다(4마디 × 6). 사막 냄새는 남기고 밝게.
CH=[ # (베이스, 패드 화음, 아르페지오 음)
 (38,[50,57,62,66,69],[62,66,69,74]), (43,[50,55,59,62,71],[62,67,71,74]), (36,[52,55,60,64,67],[60,64,67,72]), (38,[50,57,62,66,69],[62,66,69,74]),
 (34,[50,53,58,62,65],[62,65,70,74]), (36,[52,55,60,64,67],[60,64,67,72]), (38,[50,57,62,66,69],[62,66,69,74]), (38,[51,55,58,63,67],[63,67,70,75]),
 (43,[50,55,58,62,67],[62,67,70,74]), (36,[52,55,60,64,67],[60,64,67,72]), (41,[53,57,60,65,69],[65,69,72,77]), (34,[50,53,58,62,65],[62,65,70,74]),
 (43,[50,55,58,62,67],[62,67,70,74]), (45,[52,57,60,64,69],[64,69,72,76]), (34,[50,53,58,62,65],[62,65,70,74]), (45,[49,52,57,61,67],[61,64,67,73]),
 (38,[50,57,62,66,69],[62,66,69,74]), (43,[50,55,59,62,71],[62,67,71,74]), (36,[52,55,60,64,67],[60,64,67,72]), (38,[50,57,62,66,69],[62,66,69,74]),
 (34,[50,53,58,62,65],[62,65,70,74]), (36,[52,55,60,64,67],[60,64,67,72]), (39,[51,55,58,63,67],[63,67,70,75]), (38,[50,57,62,66,69],[62,66,69,74])]
SW=.045
def sw(b8): return b8*.5*BEAT+(SW*BEAT if b8%2 else 0)
hum=lambda s=.006: rng.normal(0,s)
stems={}
# 1) 바닥: 패드 + 베이스 (항상 깔린다)
b=buf()
for i,(r,p,a) in enumerate(CH): putst(b,pad(p[:4],4*BEAT,780),B(i)-.25,.052)
stems['pad']=reverb(b,3.4,.42)
b=buf()
for i,(r,p,a) in enumerate(CH):
    for bt,d,o,g in ((0,1.4,0,1),(1.5,.45,0,.7),(2.5,.9,7 if (r+7-38)%12 in (0,1,4,5,7,8,10) else 0,.75),(3.5,.4,12,.55)): put(b,bass(r+o,d*BEAT),B(i,bt)+hum(),.20*g)
stems['bass']=reverb(b,.6,.08)
# 2) 낮 가락: 우드 뜯기 + 피리
b=buf(); arp=[0,2,1,3,2,1,3,2]
for i,(r,p,a) in enumerate(CH):
    for k in range(8):
        if (i%4==3 and k>5) or rng.random()<.10: continue
        put(b,pluck(a[arp[(k+i)%8]]-12,1.5,.45),B(i)+sw(k)+hum(),.115*(1 if k%4==0 else .72)*rng.uniform(.88,1.08),-.32)
    if i%2==0: put(b,pluck(a[0]-24,2.2,.35),B(i)+hum(),.13,-.1)
MEL=[(0,0,78,1.5),(0,1.5,79,.5),(0,2,81,1.5),(0,3.5,79,.5),(1,0,79,1),(1,1,74,2.5),(2,.5,76,.5),(2,1,79,1),(2,2,76,.75),(2,2.75,75,.25),(2,3,74,1),(3,0,74,2.5),
 (4,0,77,1.5),(4,1.5,74,.5),(4,2,82,1.5),(4,3.5,81,.5),(5,0,79,2),(5,2,76,1),(5,3,79,1),(6,0,78,3),(7,.5,75,.5),(7,1,79,.75),(7,1.75,78,.25),(7,2,75,.5),(7,2.5,74,1.5),
 (16,0,81,1),(16,1,78,.5),(16,1.5,79,.5),(16,2,81,2),(17,0,83,1.5),(17,1.5,81,.5),(17,2,79,2),(18,0,76,.5),(18,.5,79,.5),(18,1,84,1.5),(18,2.5,83,.5),(18,3,79,1),(19,0,78,3),
 (20,0,77,1),(20,1,82,1),(20,2,84,1.5),(20,3.5,82,.5),(21,0,79,1.5),(21,1.5,76,.5),(21,2,72,2),(22,0,75,1),(22,1,79,.5),(22,1.5,78,.5),(22,2,75,1),(22,3,72,1),(23,0,74,3)]
f=buf()
for bar,bt,m,d in MEL: put(f,ney(m-12,d*BEAT*1.02+.10),B(bar,bt)+hum(.008),.060,.28)
stems['day']=reverb(b,1.6,.22)+reverb(f,2.8,.45)
# 3) 저녁 가락: 전기 피아노 + 카눈 트레몰로
b=buf()
for i,(r,p,a) in enumerate(CH):
    for bt,g in ((0,1),(1.5,.6),(2.75,.7)):
        for j,m in enumerate(p[1:5]): put(b,ep(m,2.0,.55),B(i,bt)+j*.012+hum(),.040*g,(j-1.5)*.22)
    if i%4 in (1,3):
        for q in range(10): put(b,pluck(a[3 if q%2==0 else 2],.8,.75,pos=.1),B(i,2)+q*BEAT/6+hum(.004),.050*(.45+.06*q),.42)
    for k in ((0,3,6) if i%2 else (1,4,7)): put(b,pluck(a[(k+i)%4],1.3,.7,pos=.1),B(i)+sw(k)+hum(),.060,.36)
stems['dusk']=reverb(b,2.4,.34)
# 4) 밤 가락: 종 + 먼 피아노
b=buf(); e2=buf()
NB=[(0,0,81),(0,2,78),(1,1,74),(2,0,76),(2,2.5,79),(3,1,78),(4,0,77),(4,2,82),(5,1,79),(6,0,74),(6,2,81),(7,1,79),(8,0,82),(8,2,79),(9,1,76),(10,0,81),(10,2,77),(11,1,74),(12,0,79),(12,2,74),(13,1,76),(14,0,82),(14,2,77),(15,1,79),(15,3,73),(16,0,74),(16,2,78),(17,1,83),(18,0,79),(18,2,76),(19,1,81),(20,0,77),(20,2.5,74),(21,1,72),(22,0,75),(22,2,79),(23,1,78)]
for bar,bt,m in NB: put(b,bell(m,4.2),B(bar,bt)+hum(.012),.050,rng.uniform(-.5,.5)); put(b,bell(m+12,2.4),B(bar,bt+.75)+hum(.01),.013,rng.uniform(-.6,.6))
for i,(r,p,a) in enumerate(CH):
    put(e2,ep(r+12,3.4,.35),B(i)+hum(),.075,-.15)
    for j,m in enumerate(p[1:4]): put(e2,ep(m,3.0,.30),B(i,1)+j*.09+hum(),.036,.1*j)
stems['night']=reverb(b,4.2,.55,6500)+reverb(e2,3.0,.40,3600)
# 5) 장단: 다르부카 말푸프/막숨 섞기 + 셰이커
b=buf()
for i in range(BARS):
    pat=[(0,'d',1),(.5,'t',.7),(1.5,'t',.75),(2,'d',.85),(3,'t',.8)] if i%4!=3 else [(0,'d',1),(.5,'t',.7),(1.5,'t',.75),(2,'d',.85),(2.5,'t',.5),(3,'t',.85),(3.25,'k',.6),(3.5,'k',.7),(3.75,'k',.8)]
    for bt,k,g in pat: put(b,{'d':dum,'t':tek,'k':ka}[k](),B(i,bt)+hum(.004),{'d':.30,'t':.115,'k':.09}[k]*g,{'d':0,'t':.18,'k':-.2}[k])
    for q in (.75,1.25,2.75): put(b,ka(),B(i,q)+hum(.004),.035,-.25)
    for k in range(8): put(b,shaker(),B(i)+sw(k)+hum(.004),.050*(1 if k%2 else .6),-.4)
stems['beat']=reverb(b,.9,.14)
# 6) 러시: 박수, 빠른 우드, 낮은 북
b=buf()
for i,(r,p,a) in enumerate(CH):
    for bt in (1,3): put(b,clap(),B(i,bt),.20,.05)
    for q in range(16): put(b,shaker(),B(i,q*.25)+hum(.002),.060*(1 if q%4==2 else .55),.4)
    for bt in (0,.75,1.5,2.5,3.25): put(b,dum(),B(i,bt),.20)
    for q in range(16):
        if q%4!=3: put(b,pluck(a[(q*3+i)%4]+(12 if q%8==6 else 0),.35,.85,pos=.1),B(i,q*.25)+hum(.003),.070*(1 if q%4==0 else .7),-.35+.7*(q%2))
    for k in range(8): put(b,bass(r+(12 if k%2 else 0),.36*BEAT),B(i,k*.5),.11)
stems['rush']=reverb(b,1.0,.14)
# 7) 폭풍: 낮은 드론과 긴장음
b=buf()
for i in range(0,BARS,2):
    putst(b,pad([26,38,39] if i%4==0 else [26,38,45],8*BEAT,420),B(i)-.3,.10)
    for q in range(8): put(b,dum(),B(i,q),.16*(1 if q%4==0 else .5))
stems['storm']=reverb(b,3.0,.35,2600)
ref=stems['pad']+stems['bass']+stems['day']+stems['beat']; g=.80/np.abs(ref).max()
for k,x in stems.items():
    x=np.stack([hp(np.concatenate([x[c],x[c]]),28)[L:] for c in range(2)])*g
    pk=np.abs(x).max(); rms=20*np.log10(np.sqrt((x**2).mean())+1e-9)
    if pk>.98: x=np.tanh(x/pk*1.1)*.95
    seam=np.abs(x[:,0]-x[:,-1]).max()
    print('%-6s peak %.2f rms %.1f dB seam %.4f'%(k,pk,rms,seam))
    raw=(np.clip(x,-1,1).T*32767).astype('<i2').tobytes()
    subprocess.run(['ffmpeg','-v','error','-y','-f','s16le','-ar',str(SR),'-ac','2','-i','-','-c:a','libvorbis','-q:a','4',OUT+k+'.ogg'],input=raw,check=True)
print('len',L/SR)
