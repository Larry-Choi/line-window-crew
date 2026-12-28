from play import *
import subprocess
def bot(name,*a): return subprocess.Popen([G,'--headless','--path',ROOT,'--','--autotest','--net=idle','--name='+name,*a],stdout=open(OUT+name+'.log','w'),stderr=subprocess.STDOUT)
def last(name): 
    L=[l for l in open(OUT+name+'.log') if 'NET-IDLE' in l]; return L[-1].strip() if L else ''
h=bot('hostbot'); p=Play('p7'); p.tap('h'); p.click(100,470); p.tap('p'); time.sleep(3.5)
p.click(480,284); p.wait(lambda d:d['client'],20); time.sleep(1); p.say('목록 클릭으로 참가','client','peers','menu','tool')
p.walk(30,103,1.2); p.say('걸어서 이동','pos'); p.turn(0,0); p.wipe(60); time.sleep(1.5); p.say('참가자가 닦기','cleaned','carried','combo'); print('  방장 기록:',last('hostbot'))
p.tap('t'); print('  트럭 옴',p.wait(lambda d:abs(d['truck']-d['pos'][0])<.4,25))
p.walk(p.st()['truck'],107.6,1.2); p.tap('e'); p.wait(lambda d:d['carried']==0,15); time.sleep(1); p.say('참가자가 E로 비우기 → 공동 잔고','carried','money')
p.tap('x'); time.sleep(.5)
p.tap('p'); time.sleep(1.5); p.click(480,301); time.sleep(2); p.say('나가기 → 내 작업장','client','peers','cleaned','money','tool')
h.kill(); time.sleep(.5)
p.tap('p'); time.sleep(1); 
if p.st()['menu']!=True: p.tap('p')
subprocess.run(['import','-window','root',OUT+'m0.png'])
p.click(480,250); time.sleep(3); p.say('방 만들기','peers','client','menu')
g=bot('guest','--ip=127.0.0.1'); print('  손님 들어옴',p.wait(lambda d:d['peers']==2,40)); time.sleep(2)
subprocess.run(['import','-window','root',OUT+'m1.png']); g.kill(); print('  손님 끊김 감지',p.wait(lambda d:d['peers']==1,60))
p.end()
