"""성장 곡선 시뮬레이션: python3 tools/balance.py [활동 비율]
사람이 값 대비 이득이 가장 큰 것부터 산다고 보고, 10분마다 닦는 속도와 진행도를 찍는다.
숫자는 scripts/game.gd의 상수와 맞춰 둔다(지금 규칙과 옛 규칙을 나란히 비교할 수 있게 표로 받는다)."""
import sys, copy
GOAL = 170e6
NEW = dict(
    tools=[(.35, 25, 0), (.55, 50, 40), (.9, 110, 300), (1.5, 400, 2400), (2.4, 2000, 20000), (4.0, 12000, 160000)],
    gond=120, cable=[15, 40, 100, 220, 500], cablec=[600, 6000, 60000, 6e5], mx=[400, 6000, 1e5, 2.5e6],
    rob=[(700, 1), (8000, 7), (1e5, 50), (1.6e6, 400), (1.8e7, 3500), (1.6e8, 30000), (9e8, 300000)], g=1.18,
    caps=1500, boots=40000, hop=1600, rp=.5, rc=1500, rcg=4.6, kiln=120000, turret=(1000, 2.4, 3.0), press=(4000, 4.0),
    hubs=dict(garage=60, office=150, glass=400, robots=1500, hangar=3000), jet=120000, ship=4e6, boom=1e7, boom2=6e7,
    mega=[(1.2e6, .2e6, 60), (7e6, 1.25e6, 75), (3.6e7, 5e6, 90), (1.1e8, 30e6, 150)], mg=2.2, mlen=1.5, mmax=5, zones=True)
OLD = dict(
    tools=[(.35, 25, 0), (.55, 50, 30), (.9, 110, 180), (1.5, 400, 1200), (2.4, 2000, 9000), (4.0, 12000, 80000)],
    gond=60, cable=[15, 40, 100, 220, 500], cablec=[300, 2500, 30000, 400000], mx=[200, 3000, 50000, 1.5e6],
    rob=[(400, 1), (4500, 8), (55000, 60), (7e5, 450), (9e6, 4000), (1.2e8, 38000), (1.5e9, 350000)], g=1.18,
    caps=900, boots=25000, hop=1100, rp=.5, rc=900, rcg=4.2, kiln=60000, turret=(700, 2.4, 3.0), press=(2500, 4.0),
    hubs=dict(garage=60, office=150, glass=400, robots=1500, hangar=3000), jet=60000, ship=3e6, boom=1.2e7, boom2=2e8,
    mega=[], mg=3, mlen=1.5, mmax=0, zones=False)

def run(P, active=.75, log=True, cap_h=8):
    S = dict(tool=0, gond=0, cable=0, mx=dict(c=0, w=0, s=0, l=0, e=0), rob=[0]*7, ref=0, kiln=0, caps=0, boots=0, hop=0,
             pr=0, pc=0, pl=0, tn=0, press=0, jet=0, ship=0, mega=[0]*len(P['mega']))
    money = hand = clean = t = 0.0; ev = []; nextcon = 90; med = 0; hist = []; zones = 0
    def rates(S):
        m = S['mx']; z = zones if P['zones'] else 0
        r = P['tools'][S['tool']][0]*(1+.1*min(3, m['w']))*(1.2 if m['w'] >= 4 else 1)*(1+.08*S['pr'])*(1+.01*z)
        cap = P['tools'][S['tool']][1]*1.3**min(3, m['c'])*(1.5 if S['hop'] else 1)
        raw = 2*r*(2.0+.3*r)*.62
        if S['boots']: raw = max(raw, 2*r*1.2*7.5*.8)
        if S['ship'] >= 2: raw = max(raw, (20 if S['ship'] >= 3 else 10)*15*.8)
        fill = cap/raw; trip = 0 if m['c'] >= 4 else (4 if S['caps'] else 13)
        duty = fill/(fill+trip)
        h = P['cable'][S['cable']]*.6 if S['gond'] else 2
        if S['jet'] or S['ship']: h = 280
        val = (1+h/200)*(1+(2.0+.5*S['pc']-1)*.6)*1.15
        man = raw*duty*active
        pay = 1.5*(1+.1*min(3, m['e']))*(1.25 if m['e'] >= 4 else 1)*(1+.015*z)
        lm = (1+.2*min(3, m['l']))*(1.5 if m['l'] >= 4 else 1)*(1+.25*S['pl'])*(1+.03*z)
        rob = sum(n*P['rob'][i][1]*lm*(2**sum(n >= k for k in (25, 50, 100))) for i, n in enumerate(S['rob']))
        tur = S['tn']*P['turret'][2]*1.6**S['press']*.6
        R = 1.5*3**(S['ref']-1) if S['ref'] else 0
        mult = 5 if S['kiln'] else 2.5
        mv = man*val; pv = min(R, mv); left = R-pv; pr = min(left, rob)
        mg = sum((P['mega'][i][1]*P['mlen']**(l-1))/(P['mega'][i][2]*.95**(l-1)) for i, l in enumerate(S['mega']) if l)*.7
        inc = pay*(mv+pv*(mult-1)+(rob+mg)*P['rp']+pr*P['rp']*(mult-1)+man*.15+tur)
        return man, rob+tur, mg, inc
    def opts(S):
        o = []; H = P['hubs']
        def add(n, c, f): o.append((n, c, f))
        if S['tool'] < 5: add('도구%d' % (S['tool']+1), P['tools'][S['tool']+1][2], lambda Z: Z.update(tool=Z['tool']+1))
        if hand >= H['garage']:
            if not S['gond']: add('곤돌라', P['gond'], lambda Z: Z.update(gond=1))
            elif S['cable'] < 4: add('케이블%d' % (S['cable']+1), P['cablec'][S['cable']], lambda Z: Z.update(cable=Z['cable']+1))
            if not S['hop']: add('카트', P['hop'], lambda Z: Z.update(hop=1))
            if not S['caps']: add('캡슐', P['caps'], lambda Z: Z.update(caps=1))
            if S['tn'] < 8: add('포탑', P['turret'][0]*P['turret'][1]**S['tn'], lambda Z: Z.update(tn=Z['tn']+1))
            if S['tn'] and S['press'] < 8: add('수압', P['press'][0]*P['press'][1]**S['press'], lambda Z: Z.update(press=Z['press']+1))
        if S['gond'] and S['cable'] >= 1:
            for k in 'cwsle':
                if S['mx'][k] < 4: add('매트릭스%s%d' % (k, S['mx'][k]+1), P['mx'][S['mx'][k]], lambda Z, k=k: Z['mx'].__setitem__(k, Z['mx'][k]+1))
        if S['cable'] >= 2 and not S['boots']: add('부츠', P['boots'], lambda Z: Z.update(boots=1))
        if hand >= H['glass'] and S['ref'] < 14: add('용해로%d' % (S['ref']+1), P['rc']*P['rcg']**S['ref'], lambda Z: Z.update(ref=Z['ref']+1))
        if S['ref'] and not S['kiln']: add('가마', P['kiln'], lambda Z: Z.update(kiln=1))
        if hand >= H['robots']:
            for i in range(7):
                if i < 4 or S['cable'] >= 3: add('로봇%d' % (i+1), P['rob'][i][0]*P['g']**S['rob'][i], lambda Z, i=i: Z['rob'].__setitem__(i, Z['rob'][i]+1))
        if hand >= H['hangar']:
            if not S['jet']: add('제트팩', P['jet'], lambda Z: Z.update(jet=1))
            if S['ship'] < 3: add('비행선%d' % (S['ship']+1), [P['ship']+P['boom'], P['boom'], P['boom2']][S['ship']], lambda Z: Z.update(ship=Z['ship']+1))
        if S['cable'] >= 3:
            for i, (c, a, cd) in enumerate(P['mega']):
                l = S['mega'][i]
                if l < P['mmax'] and (i == 0 or S['mega'][i-1]): add('초대형%d' % (i+1) if l == 0 else '초대형%d+' % (i+1), c*P['mg']**l, lambda Z, i=i: Z['mega'].__setitem__(i, Z['mega'][i]+1))
        return o
    while clean < GOAL and t < cap_h*3600:
        zones = int(clean/5e6)
        cur = rates(S)
        for _ in range(60):
            best = None
            for n, c, f in opts(S):
                Z = dict(S, mx=dict(S['mx']), rob=list(S['rob']), mega=list(S['mega'])); f(Z); g = rates(Z)[3]-cur[3]
                if n.startswith('케이블'): g = max(g, cur[3]*.12)
                if n.startswith('매트릭스s'): g = max(g, cur[3]*.03)
                if n == '제트팩': g = max(g, cur[3]*.05)
                if g <= 0: continue
                sc = c/g + max(0.0, c-money)/max(cur[3], .01)   # 되찾는 시간 + 모으는 시간
                if best is None or sc < best[0]: best = (sc, n, c, f)
            if best and money >= best[2]:
                money -= best[2]; best[3](S); cur = rates(S)
                if best[1] not in [e[1] for e in ev]: ev.append((t, best[1]))
            else: break
        dt = 2.0; man, rob, mg, inc = cur
        money += inc*dt; clean += (man+rob+mg)*dt; hand += man*dt; t += dt
        if t >= nextcon:
            nextcon = t+110; money += inc*60; med += 1
            for k, mx, c in (('pr', 3, 2), ('pc', 2, 3), ('pl', 3, 5)):
                if S[k] < mx and med >= c: med -= c; S[k] += 1; break
        if t % 300 == 0: hist.append((t/60, man, rob, mg, inc, 100*clean/GOAL, S['tool'], list(S['rob']), list(S['mega'])))
    print('끝까지 %.0f분 (활동 %.2f)' % (t/60, active))
    if log:
        for h in hist[1::2]: print('%4d분  손 %6.1f  로봇 %9.3g  초대형 %9.3g m²/초  수입 %9.3g/초  진행 %8.4f%%  도구%d 로봇%s 초대형%s' % h)
        print(' · '.join('%.0f분 %s' % (a/60, b) for a, b in ev))
    return t/60, hist, ev
if __name__ == '__main__':
    a = float(sys.argv[1]) if len(sys.argv) > 1 else .75
    print('── 옛 규칙'); run(OLD, a); print('── 지금 규칙'); run(NEW, a); run(NEW, .4, False)
