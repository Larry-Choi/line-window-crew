"""고양이 메시: 부드러운 덩어리(SDF)를 합쳐 만든다. python3 tools/models/cat.py → assets/models/cat/*.glb
앞은 -Z, 위는 +Y, 단위 m. 꼭짓점 색은 무늬 가중치다(shaders/cat.gdshader가 털색으로 바꾼다):
R 흰 부분, G 줄무늬, B 얼룩(삼색·샴 포인트), A 분홍(귀 안, 코)."""
import os, numpy as np, trimesh
from skimage.measure import marching_cubes
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/models/cat/')
os.makedirs(OUT, exist_ok=True)
V = lambda *a: np.array(a, float)
def smin(a, b, k):
    h = np.clip(.5+.5*(b-a)/k, 0, 1); return b*(1-h)+a*h-k*h*(1-h)
def ell(p, c, r, rot=None):
    q = p-c
    if rot is not None: q = q@rot
    r = V(*r); k0 = np.linalg.norm(q/r, axis=-1); k1 = np.linalg.norm(q/(r*r), axis=-1)
    return k0*(k0-1)/np.maximum(k1, 1e-9)
def cap(p, a, b, ra, rb):
    ba = b-a; h = np.clip(((p-a)@ba)/(ba@ba), 0, 1); return np.linalg.norm(p-a-h[..., None]*ba, axis=-1)-(ra+(rb-ra)*h)
def rx(d):
    c, s = np.cos(np.radians(d)), np.sin(np.radians(d)); return np.array([[1,0,0],[0,c,-s],[0,s,c]]).astype(float)
def chain(p, pts, r0, r1, k=.012):
    d = None; n = len(pts)-1
    for i in range(n):
        e = cap(p, V(*pts[i]), V(*pts[i+1]), r0+(r1-r0)*i/n, r0+(r1-r0)*(i+1)/n); d = e if d is None else smin(d, e, k)
    return d
def build(name, f, lo, hi, paint, h=.0065):
    ax = [np.arange(lo[i], hi[i]+h, h) for i in range(3)]
    P = np.stack(np.meshgrid(*ax, indexing='ij'), -1)
    v, t, _, _ = marching_cubes(f(P), 0.0, spacing=(h, h, h)); v = v+V(*lo)
    e = 1e-3; g = np.stack([f(v+V(*(e*np.eye(3)[i])))-f(v-V(*(e*np.eye(3)[i]))) for i in range(3)], -1); g /= np.linalg.norm(g, axis=1, keepdims=True)+1e-9
    m = trimesh.Trimesh(v, t[:, ::-1], process=False)
    if m.volume < 0: m.faces = m.faces[:, ::-1]
    c = np.clip(paint(v, g), 0, 1); m.vertex_normals = g
    m.visual = trimesh.visual.ColorVisuals(m, vertex_colors=(c*255).astype(np.uint8))
    m.vertex_normals = g
    m.export(OUT+name+'.glb', include_normals=True); print(name, len(v), len(t))
def ss(a, b, x): x = np.clip((x-a)/(b-a), 0, 1); return x*x*(3-2*x)
def stripes(v, f=52, w=.0): return ss(.25, .62, np.sin(v[:, 2]*f+np.sin(v[:, 0]*30)*.9+w)*.5+.5+.12*np.sin(v[:, 1]*70))
def blot(v, s=0.): return ss(.10, .30, np.sin(v[:, 0]*21+s)*np.sin(v[:, 2]*17+1.3+s)+.45*np.sin(v[:, 1]*26+s*2))
# ── 머리: 원점은 목 가운데 ──
def head(p):
    q = p.copy(); q[..., 0] = np.abs(q[..., 0])
    d = ell(q, V(0, .055, -.030), (.082, .070, .074))
    d = smin(d, ell(q, V(.040, .034, -.052), (.040, .034, .038)), .020)       # 볼
    d = smin(d, ell(q, V(.016, .031, -.098), (.0205, .0165, .0175)), .012)    # 주둥이
    d = smin(d, ell(q, V(0, .018, -.092), (.016, .012, .014)), .010)          # 턱
    d = smin(d, ell(q, V(0, .0445, -.110), (.0095, .0065, .0075)), .004)      # 코
    e = cap(q, V(.043, .100, -.022), V(.063, .163, -.020), .031, .0055)       # 귀
    e = np.maximum(e, -ell(q, V(.053, .128, -.050), (.019, .036, .024)))
    d = smin(d, e, .010)
    return smin(d, cap(q, V(0, .010, .0), V(0, -.03, .02), .046, .050), .03)
def head_c(v, n):
    x = np.abs(v[:, 0]); y, z = v[:, 1], v[:, 2]
    white = np.maximum(ss(.050, .036, y)*ss(-.055, -.080, z), ss(.020, .006, x-.10*np.maximum(0, .085-y))*ss(-.050, -.075, z)*ss(.10, .07, y))
    st = np.maximum(ss(.35, .7, np.sin(x*150)*.5+.5)*ss(.085, .100, y)*ss(-.01, -.04, z), ss(.4, .75, np.sin((y-.03)*170+x*40)*.5+.5)*ss(.045, .065, x)*ss(.125, .105, y))
    pt = np.maximum(ss(.098, .118, y), ss(-.070, -.088, z)*ss(.075, .055, y)); pt = np.maximum(pt*.0+blot(v, 2.1)*ss(.05, .08, y), 0)
    ear = ss(.105, .118, y)*ss(-.15, -.45, n[:, 2])*ss(.030, .040, x)
    nose = ss(.0105, .0085, np.linalg.norm((v-V(0, .0455, -.1165))/V(1.05, .8, 1), axis=1))
    return np.stack([white, st, pt, np.maximum(ear, nose)], 1)
def body_c(belly, feet=None):
    def f(v, n):
        w = belly(v, n)
        if feet is not None: w = np.maximum(w, feet(v))
        s = stripes(v)*(1-ss(.15, .5, -n[:, 1]))
        return np.stack([w, s, blot(v), np.zeros(len(v))], 1)
    return f
paws = lambda y: (lambda v: ss(y+.012, y-.004, v[:, 1]))
# ── 앉은 자세: 목 자리 (0, .265, -.075) ──
def sit(p):
    q = p.copy(); q[..., 0] = np.abs(q[..., 0])
    d = ell(q, V(0, .105, .045), (.088, .105, .105), rx(-18)); d = smin(d, ell(q, V(0, .190, -.035), (.064, .098, .066), rx(-14)), .05)
    d = smin(d, ell(q, V(.068, .062, .030), (.038, .062, .078)), .022)
    d = smin(d, cap(q, V(.030, .165, -.078), V(.031, .018, -.098), .027, .0185), .020); d = smin(d, ell(q, V(.031, .0145, -.112), (.0215, .0155, .029)), .010)
    d = smin(d, ell(q, V(.078, .0150, -.040), (.0225, .0155, .036)), .012)
    d = smin(d, cap(q, V(0, .245, -.065), V(0, .268, -.075), .052, .046), .03)
    t = chain(p, [(0, .035, .135), (.075, .024, .140), (.135, .021, .080), (.140, .020, .000), (.105, .019, -.065)], .0215, .015)
    return np.minimum(smin(d, t, .012), 1.)
# ── 식빵 자세: 목 (0, .150, -.135) ──
def loaf(p):
    q = p.copy(); q[..., 0] = np.abs(q[..., 0])
    d = ell(q, V(0, .088, .030), (.104, .088, .168)); d = smin(d, ell(q, V(.060, .062, .085), (.052, .062, .085)), .03)
    d = smin(d, ell(q, V(0, .098, -.095), (.074, .076, .070)), .04); d = smin(d, ell(q, V(.034, .018, -.140), (.026, .0175, .034)), .014)
    d = smin(d, cap(q, V(0, .125, -.110), V(0, .152, -.135), .055, .046), .03)
    t = chain(p, [(0, .030, .190), (.085, .024, .165), (.128, .021, .080), (.128, .020, -.010), (.105, .019, -.080)], .0215, .015)
    return smin(d, t, .012)
# ── 자는 자세: 동그랗게 만다. 머리 자리 (.075, .060, -.085), 옆으로 돌려 얹는다 ──
def sleep(p):
    a = np.linspace(-2.5, 1.9, 9); d = None
    for i in range(8):
        r0, r1 = [.050+.034*np.sin(np.pi*min(1, (i+j)/7.)) for j in (0, 1)]
        e = cap(p, V(.105*np.cos(a[i]), .062, .098*np.sin(a[i])), V(.105*np.cos(a[i+1]), .062, .098*np.sin(a[i+1])), r0, r1); d = e if d is None else smin(d, e, .03)
    d = np.maximum(smin(d, ell(p, V(0, .045, 0), (.10, .045, .10)), .04), -(p[..., 1]-.004))
    b = np.linspace(1.9, 4.5, 8); t = chain(p, [(.150*np.cos(x), .026, .145*np.sin(x)) for x in b], .024, .016)
    return smin(d, t, .012)
# ── 선 자세(다리는 따로): 목 (0, .245, -.165), 꼬리 뿌리 (0, .235, .165) ──
def stand(p):
    q = p.copy(); q[..., 0] = np.abs(q[..., 0])
    d = ell(q, V(0, .195, .010), (.066, .070, .175)); d = smin(d, ell(q, V(0, .190, -.105), (.060, .074, .070)), .04); d = smin(d, ell(q, V(.030, .185, .110), (.046, .066, .072)), .03)
    return smin(d, cap(q, V(0, .215, -.130), V(0, .250, -.165), .052, .045), .03)
def leg(p):   # 위쪽 끝이 원점
    d = cap(p, V(0, .0, .0), V(0, -.090, .006), .030, .020); d = smin(d, cap(p, V(0, -.090, .006), V(0, -.158, .0), .0195, .0165), .012)
    return smin(d, ell(p, V(0, -.1655, -.012), (.0205, .0145, .028)), .010)
def tail(p): return chain(p, [(0, 0, 0), (0, .060, .045), (0, .135, .055), (0, .205, .035), (0, .255, .055)], .0215, .0155)
N = lambda v, n: ss(-.35, -.75, n[:, 1])
if __name__ == '__main__':
    build('head', head, (-.125, -.085, -.135), (.125, .185, .085), head_c, .0048)
    build('sit', sit, (-.17, -.01, -.16), (.18, .34, .19), body_c(lambda v, n: np.maximum(ss(-.055, -.085, v[:, 2]-.10*(v[:, 1]-.12))*ss(.10, .14, v[:, 1])*ss(.055, .03, np.abs(v[:, 0])), 0), paws(.03)))
    build('loaf', loaf, (-.17, -.01, -.20), (.17, .22, .23), body_c(lambda v, n: ss(-.12, -.15, v[:, 2])*ss(.05, .03, np.abs(v[:, 0])), paws(.028)))
    build('sleep', sleep, (-.20, -.005, -.20), (.20, .16, .20), body_c(N))
    build('stand', stand, (-.10, .09, -.24), (.10, .32, .22), body_c(N))
    build('leg', leg, (-.05, -.19, -.06), (.05, .05, .05), body_c(lambda v, n: v[:, 0]*0, paws(-.135)), .0055)
    build('tail', tail, (-.04, -.04, -.04), (.04, .29, .10), lambda v, n: np.stack([ss(.225, .25, v[:, 1]), ss(.35, .7, np.sin(v[:, 1]*95)*.5+.5), blot(v), v[:, 0]*0], 1), .0055)
