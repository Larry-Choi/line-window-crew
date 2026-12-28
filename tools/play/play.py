# 실제 키·마우스 입력으로 해 보는 도구(리눅스, xvfb·xdotool·imagemagick 필요).
# 예: xvfb-run -a -s "-screen 0 960x540x24" python3 tools/play/north.py
import subprocess,time,re,sys,math,os
import shutil
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.abspath(HERE+'/../..'); OUT=ROOT+'/tools/out/play/'; os.makedirs(OUT,exist_ok=True)
G=os.environ.get('GODOT') or shutil.which('godot') or shutil.which('godot4')
class Play:
    def __init__(s,name,*args):
        s.log=OUT+name+'.log'; f=open(s.log,'w')
        s.p=subprocess.Popen([G,'--path',ROOT,'--rendering-method','gl_compatibility','--rendering-driver','opengl3','--resolution','960x540','--position','0,0','--','--fresh','--probe',*args],stdout=f,stderr=f)
        for _ in range(90):
            time.sleep(1)
            if 'PROBE' in open(s.log).read(): break
        time.sleep(2)
    def st(s):
        L=[l for l in open(s.log,errors='ignore').read().split('\n') if l.startswith('PROBE') and 'offer=' in l and 'tool' in l][-1]
        d={}
        for k,v in re.findall(r'(\w+)=(\([^)]*\)|(?:true|false)?\([^)]*\)|.*?)(?= \w+=|$)',L[6:]):
            m=re.match(r'^(true|false)?\((.*)\)$',v)
            if m: d[k]=tuple(float(x) for x in m.group(2).split(',')); d[k+'_on']=m.group(1)=='true'
            elif v in('true','false'): d[k]=v=='true'
            else:
                try:d[k]=float(v)
                except: d[k]=v
        return d
    def x(s,*a): subprocess.run(['xdotool',*map(str,a)])
    def key(s,k,t=.3): s.x('keydown',k); time.sleep(t); s.x('keyup',k)
    def tap(s,k): s.key(k,.35); time.sleep(.45)
    def turn(s,yaw,pitch=None):
        for _ in range(60):
            d=(yaw-s.st()['yaw']+math.pi)%(2*math.pi)-math.pi
            if abs(d)<.06: break
            s.key('Left' if d>0 else 'Right',min(1.2,max(.06,abs(d)*.45))); time.sleep(.3)
        if pitch is not None:
            for _ in range(40):
                d=pitch-s.st()['pitch']
                if abs(d)<.06: break
                s.key('Up' if d>0 else 'Down',min(1,max(.06,abs(d)*.5))); time.sleep(.3)
    def walk(s,x,z,tol=1.0,maxn=40):
        for _ in range(maxn):
            p=s.st()['pos']; dx,dz=x-p[0],z-p[2]; d=math.hypot(dx,dz)
            if d<tol: return True
            s.turn(math.atan2(-dx,-dz)); s.key('w',min(3,max(.12,d/5.5)))
            time.sleep(.3)
        return False
    def wipe(s,n,x0=300,x1=660,y0=180,y1=400):
        s.x('mousemove',480,270,'mousedown',1)
        for i in range(n): s.x('mousemove',x0+(i*41)%(x1-x0),y0+(i*57)%(y1-y0)); time.sleep(.1)
        s.x('mouseup',1); time.sleep(.3)
    def click(s,x,y): s.x('mousemove',x,y); time.sleep(.2); s.x('mousedown',1); time.sleep(.15); s.x('mouseup',1); time.sleep(.45)
    def say(s,t,*ks):
        d=s.st(); print('[%s]'%t,' '.join('%s=%s'%(k,d.get(k)) for k in ks),flush=True); return d
    def shot(s,n): subprocess.run(['import','-window','root',OUT+n+'.png'])
    def wait(s,f,t=20):
        t0=time.time()
        while time.time()-t0<t:
            if f(s.st()): return True
            time.sleep(.25)
        return False
    def end(s):
        s.p.kill(); L=open(s.log,errors='ignore').read().split('\n'); e=[l for i,l in enumerate(L) if 'SCRIPT ERROR' in l or 'SHADER ERROR' in l or 'at: ' in l and 'res://' in l]
        print('스크립트 오류:',sorted(set(e))[:10] or '없음')
