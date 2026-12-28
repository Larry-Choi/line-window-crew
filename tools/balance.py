import math,sys
TOOLS=[(.35,25,0),(.55,50,30),(.9,110,180),(1.5,400,1200),(2.4,2000,9000),(4.0,12000,80000)]
CABLE=[15,40,100,220,500]; CABLEC=[300,2500,30000,400000]
MX=[200,3000,50000,1.5e6]
ROB=[(400,1),(4500,8),(55000,60),(7e5,450),(9e6,4000),(1.2e8,38000),(1.5e9,350000)]
def run(P,active=.75,log=False):
    S=dict(tool=0,gond=0,cable=0,mx=dict(c=0,w=0,s=0,l=0,e=0),rob=[0]*7,ref=0,kiln=0,caps=0,boots=0,cart=0,brush=0,hop=0,med=0,perk_r=0,perk_combo=0,perk_l=0)
    money=0;hand=0;clean=0;t=0;ev=[];nextcon=60
    def rates(S):
        m=S['mx']; r=TOOLS[S['tool']][0]*(1+.1*min(3,m['w']))*(1.2 if m['w']>=4 else 1)*(1+.08*S['perk_r'])
        cap=TOOLS[S['tool']][1]*1.3**min(3,m['c'])*(1.5 if S['hop'] else 1)
        raw=2*r*(2.0+.3*r)*.62
        if S['boots']: raw=max(raw,2*r*1.2*7.5*.8)
        fill=cap/raw; trip=0 if m['c']>=4 else (4 if S['caps'] else 13)
        duty=fill/(fill+trip)
        h=CABLE[S['cable']]*.6 if S['gond'] else 2
        val=(1+h/P['alt'])*(1+(P['combo']+.5*S['perk_combo']-1)*.6)*1.15
        man=raw*duty*active
        pay=1.5*(1+.1*min(3,m['e']))*(1.25 if m['e']>=4 else 1)
        lm=(1+.2*min(3,m['l']))*(1.5 if m['l']>=4 else 1)*(1+.25*S['perk_l'])
        rob=sum(n*ROB[i][1]*lm*(2**sum(n>=k for k in(25,50,100))) for i,n in enumerate(S['rob']))
        R=P['r0']*P['rg']**(S['ref']-1) if S['ref'] else 0
        mult=(P['m2'] if S['kiln'] else P['m1'])
        mv=man*val; pv=min(R,mv); left=R-pv; pr=min(left,rob)
        inc=pay*(mv+pv*(mult-1)+rob*P['rp']+pr*P['rp']*(mult-1)+man*.15)
        return man,rob,inc,h
    def opts(S):
        o=[]
        def add(n,c,f): o.append((n,c,f))
        if S['tool']<5: add('tool%d'%(S['tool']+1),TOOLS[S['tool']+1][2],lambda Z:Z.update(tool=Z['tool']+1))
        if hand>=60:
            if not S['gond']: add('gond',60,lambda Z:Z.update(gond=1))
            elif S['cable']<4: add('cable%d'%(S['cable']+1),CABLEC[S['cable']],lambda Z:Z.update(cable=Z['cable']+1))
            if not S['hop']: add('cart+hop',P['cart']+900,lambda Z:Z.update(hop=1))
        if not S['caps']: add('caps',900,lambda Z:Z.update(caps=1))
        if S['gond'] and S['cable']>=1:
            for k in 'cwsle':
                if S['mx'][k]<4 : add('mx%s%d'%(k,S['mx'][k]+1),MX[S['mx'][k]],lambda Z,k=k:Z['mx'].__setitem__(k,Z['mx'][k]+1))
        if S['cable']>=2 and not S['boots']: add('boots',25000,lambda Z:Z.update(boots=1))
        if hand>=400 and S['ref']<14: add('ref%d'%(S['ref']+1),P['rc']*P['rcg']**S['ref'],lambda Z:Z.update(ref=Z['ref']+1))
        if S['ref'] and not S['kiln']: add('kiln',P['kiln'],lambda Z:Z.update(kiln=1))
        if hand>=1500:
            for i in range(7):
                if i<4 or S['cable']>=3: add('rob%d'%i,ROB[i][0]*P['g']**S['rob'][i],lambda Z,i=i:Z['rob'].__setitem__(i,Z['rob'][i]+1))
        return o
    import copy
    while clean<170e6 and t<6*3600:
        man,rob,inc,h=rates(S)
        while True:
            best=None
            for n,c,f in opts(S):
                Z=copy.deepcopy(S); f(Z); g=rates(Z)[2]-inc
                if n.startswith('cable'): g=max(g,inc*.12)
                if n.startswith('mxs'): g=max(g,inc*.03)
                if g<=0: continue
                pb=c/g
                if best is None or pb<best[0]: best=(pb,n,c,f)
            if best and money>=best[2]:
                money-=best[2]; best[3](S); man,rob,inc,h=rates(S)
                if not best[1].startswith('rob') or best[1] not in [e[1] for e in ev]: ev.append((t,best[1]))
            else: break
        dt=2; money+=inc*dt; clean+=(man+rob)*dt; hand+=man*dt; t+=dt
        if t>=nextcon:
            nextcon=t+100; money+=inc*75; S['med']+=1
            for k,mx,c in(('perk_r',3,2),('perk_combo',2,3),('perk_l',3,5)):
                if S[k]<mx and S['med']>=c: S['med']-=c; S[k]+=1; break
        if log and t%600==0: print('%3dm man %.3g rob %.3g inc %.3g %%%.4f tool%d cable%d ref%d kiln%d mx%s rob%s'%(t/60,man,rob,inc,100*clean/170e6,S['tool'],S['cable'],S['ref'],S['kiln'],''.join(str(v) for v in S['mx'].values()),S['rob']))
    print('=> %.0f min active=%.2f'%(t/60,active), 'manual share %.4f'%(hand/clean))
    if log: print(' | '.join('%.1f %s'%(a/60,b) for a,b in ev[:70]))
base=dict(alt=200,combo=2.0,r0=1.5,rg=3,m1=2.5,m2=5,rc=900,rcg=4.2,kiln=60000,g=1.18,cart=200,rp=.5)
if __name__=='__main__':
    run(base,log=True); run(base,active=.3)
