from play import *
p=Play('p8','--late'); p.tap('h'); p.click(480,60)
def shot(n): subprocess.run(['import','-window','root',OUT+n+'.png'])
def drive(tx,tz,tol=5,maxn=60):   # W와 A/D만으로 몬다
    for _ in range(maxn):
        d=p.st(); x,z=d['cart']; dx,dz=tx-x,tz-z; dist=math.hypot(dx,dz)
        if dist<tol: return True
        e=(math.atan2(-dx,-dz)-d['cyaw']+math.pi)%(2*math.pi)-math.pi
        if abs(e)>.12:
            k='a' if e>0 else 'd'; p.x('keydown','w','keydown',k); time.sleep(min(.9,.15+abs(e)*.4)); p.x('keyup',k,'keyup','w')
        else: p.key('w',min(1.0,max(.15,dist/40)))
        time.sleep(.15)
    return False
p.tap('c'); print('카트 옴',p.wait(lambda d:math.hypot(d['cart'][0]-d['pos'][0],d['cart'][1]-d['pos'][2])<3.2,25)); 
c=p.st()['cart']; p.walk(c[0]-1.6,c[1],1.0); p.tap('e'); p.say('카트 탑승','mode','cart','cyaw')
for w in [(0,113),(-20,100),(-21,40),(-21,-60),(-18,-108),(30,-113),(80,-113)]:
    r=drive(*w,tol=7 if w[1]==113 else 9); d=p.st(); print('  경유',w,r,d['cart'],'side',d['side'],flush=True)
shot('n0')
p.x('keydown','s'); p.wait(lambda d:d['cv']<1,8); p.x('keyup','s'); time.sleep(.5)
p.tap('e'); p.say('북벽에서 내림','mode','pos','side')
p.walk(70,-103,1.2); p.turn(math.pi,0); p.wipe(50); time.sleep(.5); p.say('북벽을 손으로 닦기','nd','carried','combo')
p.tap('t'); print('  트럭이 북벽으로',p.wait(lambda d:abs(d['truck']-d['pos'][0])<.4,25)); p.walk(p.st()['truck'],-107.6,1.2); p.tap('e'); p.wait(lambda d:d['carried']==0,15); p.say('비우기','carried','money')
p.walk(84,-119,1.5); p.tap('e'); time.sleep(.8); shot('n1'); print('상점',p.st()['shop'])
p.click(770,290); shot('n2'); p.say('클릭 구매','gunn','money'); 
p.end() if '--stop' in sys.argv else None
p.tap('e'); 
p.walk(84,-104.5,1.2); p.turn(math.pi,.1); p.tap('y'); time.sleep(4); p.say('Y로 포탑 설치','guns','nd'); time.sleep(6); p.say('포탑이 닦는 중','nd'); shot('n3')
p.walk(128,-119,1.5); p.tap('e'); time.sleep(.8); shot('n4')
for y in (150,150,215,275): p.click(770,y)
p.say('로봇 구매','bots','units','crew'); p.tap('e'); p.walk(110,-108,1.5); time.sleep(8); p.say('로봇이 닦는 중','nd','crew'); shot('n5')
p.turn(math.pi-.6,.3); p.tap('j'); p.say('J로 깃발','flag'); 
p.walk(40,-119,1.5); p.tap('e'); time.sleep(.8); shot('n6')
p.click(770,430); p.say('물결포 구매','wave','money'); p.tap('e'); p.walk(40,-106,1.2); p.turn(math.pi,.1); a=p.st()['nd']; p.key('z',1.6); time.sleep(3); d=p.say('Z로 물결포','wcd','nd'); shot('n7')
p.end()
