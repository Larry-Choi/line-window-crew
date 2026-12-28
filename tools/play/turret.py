from play import *
p=Play('p9','--rich'); p.tap('h'); p.click(480,60)
p.tap('e'); time.sleep(.8); print('상점',p.st()['shop']); subprocess.run(['import','-window','root',OUT+'g1.png'])
for y in range(120,460,18):
    if p.st()['gunn']>=1: break
    if p.st()['money']<700: break
    p.click(770,y) if y>280 else None
p.say('포탑 구매','gunn','money'); p.tap('e')
p.walk(78,105,1.2); p.turn(0,.1); p.tap('y'); a=p.say('Y로 설치','guns','cleaned'); time.sleep(10); p.say('10초 뒤','cleaned','money')
p.tap('y'); p.say('Y로 거두기','guns'); p.end()
