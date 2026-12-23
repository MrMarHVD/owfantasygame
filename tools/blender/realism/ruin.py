"""The Gate of Noon. Radially cut ashlar, clustered piers and inset sun dials."""

from math import acos, cos, pi, sin, sqrt, tau
from random import Random

X = -.8
SPRING = 2.25
OFFSET = .60
STONE = ('stone', 'stone', 'stone', 'rock')


def _point(side, radius, y, t):
    # Every profile lands exactly at the joint above the opening.
    a = max(0, t) * acos(OFFSET / radius)
    return (X + side * (cos(a)*radius - OFFSET), y,
            SPRING + sin(a)*radius + min(0, t))


def _sweep(m, side, profile, t0, t1, mat, steps=1):
    last = None
    for i in range(steps+1):
        t = t0 + (t1-t0) * i / steps
        ring = [_point(side, r, y, t) for r, y in profile]
        if last:
            for j in range(len(ring)):
                a, b, c, d = last[j-1], last[j], ring[j], ring[j-1]
                if side < 0:
                    a, b, c, d = b, a, d, c
                m.quad(a, b, c, d, mat)
        if i in (0, steps):
            center = tuple(sum(p[j] for p in ring)/len(ring) for j in range(3))
            rim = ring if (i == 0) == (side < 0) else ring[::-1]
            for j in range(len(rim)):
                m.tri(center, rim[j-1], rim[j], mat)
        last = ring


def _cut(lo, hi, front, back, bevel):
    b = bevel
    return [(lo, front+b), (lo+b, front), (hi-b, front), (hi, front+b),
            (hi, back-b), (hi-b, back), (lo+b, back), (lo, back-b)]


def _round(r, y, size, sides=10):
    return [(r+size*cos(tau*i/sides), y+size*sin(tau*i/sides)) for i in range(sides)]


def _ridge(m, points, radius, mat='stone', sides=6):
    for a, b in zip(points, points[1:]):
        m.tube(a, b, radius, radius, mat, sides=sides)


def _gem(m, x, y, z, w, h, mat):
    rim = [(x+w, y, z), (x, y, z+h), (x-w, y, z), (x, y, z-h)]
    for j, p in enumerate(rim):
        m.tri((x, y-min(.06, w*.65), z), rim[j-1], p, mat)


def _dial(m, x, y, z, scale):
    # Carved stone boss, dark bed, concentric gold fillets and a luminous pupil.
    def pt(r, angle, depth):
        return x+r*scale*cos(angle), y-depth*scale, z+r*scale*sin(angle)

    # The stepped plinth sinks into the recess behind the filigree.
    m.tube((x,y+.23,z),(x,y,z),.25*scale,.32*scale,'rock',sides=32)
    for j in range(32):
        a, b = j*tau/32, (j+1)*tau/32
        for r1, r2, d1, d2, mat in [
                (.295, .32, .083, -.018, 'stone'), (.253, .295, .084, .083, 'stone'),
                (.237, .253, .061, .084, 'gold'), (.092, .237, .06, .061, 'slate'),
                (.063, .092, .105, .06, 'gold')]:
            m.quad(pt(r1,a,d1), pt(r2,a,d2), pt(r2,b,d2), pt(r1,b,d1), mat)
        m.tri(pt(0,0,.15), pt(.063,a,.105), pt(.063,b,.105), 'amber')
        if j % 2 == 0:
            tip = .218 if j % 4 == 0 else .165
            base = pt(.089,a,.069)
            end = pt(tip,a,.066)
            ridge = pt(.117,a,.097)
            for k in (-1, 1):
                corner = pt(.116,a+k*.17,.065)
                u, v = (base, end) if k > 0 else (end, base)
                m.tri(u, ridge, corner, 'gold')
                m.tri(ridge, v, corner, 'gold')


def _arch(m, rng, side):
    # Recessed mortar core closes the wedge joints from both sides.
    core = _cut(2.30,3.132,-.477,.48,.019)
    _sweep(m,side,core,-2.54,0,'slate')
    _sweep(m,side,core,0,1,'slate',32)
    # Jamb courses, then successive voussoirs. Small gaps darken the joints.
    for count, start, end, inset in [(6, -2.56, 0, .008), (13, 0, 1, .0019)]:
        for i in range(count):
            t0 = start+(end-start)*i/count + inset
            t1 = start+(end-start)*(i+1)/count - inset
            face = rng.uniform(-.56, -.526)
            mat = rng.choice(STONE)
            steps = 2 if start == 0 else 1
            _sweep(m, side, _cut(2.27,3.18,face,.54,rng.uniform(.026,.052)), t0,t1,mat,steps)
            # Stepped drip edge, interrupted where the outer moulding has chipped away.
            if start == 0 and (i, side) not in ((2, -1), (4, 1), (5, 1)):
                _sweep(m,side,_cut(3.095,3.236,face-.105,.58,.031),t0,t1,mat,2)
                if rng.random() < .61:
                    _sweep(m,side,_cut(3.228,3.259,face-.09,.15,.01),t0+.004,t1-.006,'moss',2)
            _sweep(m,side,_cut(2.53,2.91,-.589,-.5,.018),t0,t1,'slate',steps)
            if i % 2 == 1:
                _sweep(m,side,_cut(2.277,2.42,.53,.62,.022),t0,t1,mat,steps)

    # Bundle of mouldings surrounding a ribbon of pierced lancets.
    for r, y, size, mat in [(2.29,-.548,.064,'stone'), (2.41,-.624,.122,'stone'),
                            (2.52,-.612,.035,'rock'), (2.565,-.609,.016,'gold'),
                            (2.882,-.596,.021,'gold'), (2.955,-.607,.071,'stone'),
                            (3.039,-.574,.033,'rock'), (3.119,-.609,.042,'stone')]:
        profile = _round(r, y, size)
        _sweep(m,side,profile,-2.10,0,mat)
        _sweep(m,side,profile,0,1,mat,32)
    for count, start, end, mid in [(4,-1.77,-.16,2.72), (8,.047,.905,2.72)]:
        for i in range(count):
            dt = (end-start)/count
            center = start+(i+.5)*dt
            for direction in (1,-1):
                points = [_point(side,mid+direction*.13*sin(pi*k/6)**1.3,
                                 -.617,center+dt*(k/6-.5)) for k in range(7)]
                _ridge(m,points,.025)
            x, _, z = _point(side,mid,0,center)
            _gem(m,x,-.591,z,.047,.065,'gold' if i % 3 == 1 else 'stone')
    for z, width, depth, ht, mat in [
            (.064,1.05,1.50,.40,'rock'), (.285,.99,1.59,.15,'stone'),
            (.393,.85,1.52,.095,'stone'), (2.077,.88,1.40,.086,'rock'),
            (2.16,.98,1.55,.119,'stone'), (2.26,1.04,1.70,.103,'stone')]:
        m.block((X+side*2.13,-.085,z),(width,depth,ht),mat,
                bevel=min(.034,ht*.25),rough=.005)
    m.collider((X+side*2.125,0,1.7),(.96,1.36,3.7))
    for r in (.3,.91,1.42):
        low = SPRING+sqrt(2.27**2-(min(1.67,r+.26)+OFFSET)**2)
        m.collider((X+side*r,0,(low+4.64)*.5),(.6,1.13,4.64-low))


def pier(m, rng, side):
    x = X + side*2.93
    y = -.73
    top = 3.67 if side < 0 else 4.16
    for i in range(10):
        z = -.28+(i+.5)*(top+.16)/10
        m.block((x,y,z),(.765,.906,(top+.16)/10-.006),rng.choice(STONE),
                angle=rng.uniform(-.022,.022),bevel=.026)
    m.collider((x,y,top*.5),(.84,1,top))
    for z, w, d, ht, mat in [(.15,1.11,1.22,.55,'rock'),(.465,1.01,1.1,.18,'stone'),
                              (.592,.89,1.036,.095,'stone'), (top-.35,.83,1,.115,'rock'),
                              (top-.226,.94,1.052,.173,'stone'),(top-.071,1.04,1.19,.14,'stone')]:
        m.block((x,y,z),(w,d,ht),mat,bevel=min(.038,ht*.22),rough=.008)
    m.block((x,y,top+.025),(.92,1.05,.082),'moss',.027,bevel=.018)
    # A broken cluster of colonnettes and an inset votive sun.
    for sign in [-1,1]:
        cx = x+sign*.28
        m.tube((cx,-1.187,.53),(cx,-1.187,top-.287),.074,.063,'stone',sides=14)
        for z in (.65,top-.433):
            m.tube((cx,-1.187,z-.054),(cx,-1.187,z+.054),.096,.096,'rock',sides=14)
        points = [(x,-1.203,.72),(cx,-1.203,1.3),(cx,-1.203,2.29),
                  (x+sign*.189,-1.203,2.57),(x,-1.203,2.86)]
        _ridge(m,points,.038)
    m.block((x,-1.168,1.388),(.128,.139,.80),'slate',bevel=.03)
    _dial(m,x,-1.20,2.16,.896)
    _gem(m,x,-1.20,1.376,.154,.45,'rock')
    _gem(m,x,-1.255,1.376,.066,.26,'gold')
    _gem(m,x,-1.302,1.376,.021,.088,'amber')
    if side > 0:
        m.block((x+.02,y,top+.29),(.70,.77,.53),'rock',.116,.054,.041)
        m.block((x+.11,y,top+.58),(.63,.59,.16),'moss',.15,.04,.033)


def wall(m, rng, side, rubble=True):
    # The curtain wall ends in broken half-courses and slumped rubble.
    for row in range(-2,10):
        z = (row+.5)*.405
        stop = min(7.25, 2.58+((3.30 if side < 0 else 3.80)-z)/.61)
        stop += rng.uniform(-.20,.20)
        cursor = 2.565
        while cursor+.22 < stop:
            step = min(stop-cursor, rng.uniform(.64,1.22) if cursor>2.6 or row%2 else .48)
            cx = X+side*(cursor+step*.5)
            rough = .013 if cursor+step < stop-.2 else .029
            m.block((cx,0,z),(step-.009,rng.uniform(.96,1.085),.398),
                    rng.choice(STONE),rng.uniform(-.015,.015),.031,rough)
            if cursor+step > stop-.26 and row > 0:
                m.block((cx,0,z+.201),(step*.92,.94,.076),'moss',.039,.019,.023)
            cursor += step
    for i in range(8):
        d = 2.58+(i+.5)*.584
        h = (3.30 if side < 0 else 3.80) - .61*(d-2.58)
        m.collider((X+d*side,0,h*.5-.25),(.584,1.02,h+.5))

    if not rubble:
        return
    for i in range(52):
        x = X+side*rng.uniform(3.55,7.40)
        y = rng.choice([-1,1])*rng.uniform(.62,2.94)
        scale = .08+rng.random()**3*.54
        m.block((x,y,m.h(x,y)+scale*.03),(scale,scale*.75,scale*.52),
                rng.choice(['stone','rock','rock','slate','moss']),rng.random()*tau,
                bevel=scale*.116,rough=scale*.079)


def build(m, walls=True):
    rng = Random(94203)
    for side in (-1,1):
        if walls:
            wall(m,rng,side)
        pier(m,rng,side)
        _arch(m,rng,side)
    _dial(m,X,-.74,4.94,1.21)
    m.collider((X,0,4.934),(1.1,1.38,.72))
    for side in (-1,1):
        for i in range(4):
            angle = .27+i*.15
            a = X + side*cos(angle)*.37, -.685, 4.94-sin(angle)*.37
            b = X + side*cos(angle)*(.89-.106*i), -.681, 4.94-sin(angle)*(.89-.106*i)
            m.tube(a,b,.052,.009,'stone',sides=7)
