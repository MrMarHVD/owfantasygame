"""The axial skeleton is a continuous sweep from the occiput to the tail."""

from math import pi, sin, cos, tau
from random import Random
from functools import lru_cache
from bisect import bisect_left
from kit import V, Batch, sample


# X, Y, Z, width and depth radii. Narrow the waist behind the rib cage.
STATIONS = [
    # Long, craned neck, braced down into the shoulder girdle.
    (1.23, -6.04, 5.01, .31, .30),
    (1.04, -5.66, 5.17, .49, .49),
    (.79, -5.10, 5.39, .438, .46),
    (.53, -4.45, 5.53, .425, .455),
    (.27, -3.82, 5.46, .452, .46),
    (.09, -3.17, 5.09, .495, .52),
    (.02, -2.46, 4.45, .55, .60),
    (0, -1.82, 3.90, .612, .68),
    (0, -1.19, 3.49, .761, .79),
    (0, -.59, 3.22, .88, .95),
    (0, -.17, 3.09, .929, .99),
    (0, .27, 2.99, .94, .984),
    (0, .96, 2.77, .89, .922),
    (0, 1.76, 2.53, .76, .783),
    (0, 2.52, 2.34, .66, .68),
    (0, 3.21, 2.18, .628, .65),
    (0, 3.79, 2.08, .69, .70),
    (0, 4.25, 2.01, .628, .622),
    (.02, 4.96, 1.81, .534, .53),
    # Whiplash arc. Change both lateral sweep and elevation so the
    # silhouette reads in profile as well as from beneath and behind.
    (.21, 5.81, 1.48, .469, .46),
    (.60, 6.76, .86, .418, .39),
    (1.20, 7.65, .11, .379, .35),
    (1.96, 8.49, -.55, .344, .326),
    (2.77, 9.46, -.76, .318, .301),
    (3.36, 10.56, -.33, .285, .27),
    (3.54, 11.68, .57, .258, .246),
    (3.39, 12.57, 1.56, .23, .215),
    (3.15, 13.58, 2.38, .211, .194),
    (3.07, 14.61, 2.65, .187, .177),
    (3.47, 15.48, 2.46, .156, .147),
    (4.16, 16.15, 1.93, .13, .121),
    (4.98, 16.58, 1.35, .111, .101),
    (5.71, 16.94, .98, .083, .072),
    (6.31, 17.55, .92, .063, .051),
    (6.76, 18.07, 1.36, .002, .002),
]
centers = [V(row[:3]) for row in STATIONS]
radii = [V(row[3:]) for row in STATIONS]
arc = [0.]
for i in range(1, 12*(len(centers)-1)+1):
    arc.append(arc[-1]+(sample(centers, i/12)-sample(centers, (i-1)/12)).length)
length = arc[-1]


@lru_cache(maxsize=6000)
def frame(s):
    s = max(0., min(length, s))
    i = max(1, bisect_left(arc, s))
    t = (i-1+(s-arc[i-1])/(arc[i]-arc[i-1]))/12
    p = sample(centers,t)
    d = (sample(centers,min(t+.02,len(centers)-1))-sample(centers,max(0,t-.02))).normalized()
    side = d.cross(V((0,0,1))).normalized()
    under = d.cross(side)
    w,h = sample(radii,t)
    return p, side, under, d, w, h


def shell(s, a, height=0.):
    p, x, y, d, w, h = frame(s)
    # Raised tendons and subtle asymmetries between the rows of plates.
    r = 1+.016*cos(a*8+.4*sin(s*2))+.009*sin(a*13+6*s)+.005*cos(a*19+17*s)
    return p + x*((w*r+height)*sin(a)) + y*((h*r+height)*cos(a))


def scute(b, mat, s, a, span, step, height, bend, large):
    # Tuck the flanks under the hide. The last band folds sharply back under
    # the raised cutting edge to give real thickness to the silhouette.
    rings = [(-.7,-.3),(-.23,.41),(.19,.70),(.47,.96),(.52,.68),(.50,-.32)]
    rows = []
    n = 12 if large else 4
    for f, lift in rings:
        row = []
        for k in range(n+1):
            u = 2*k/n-1
            keel = (1-abs(u))**4
            back = .45*(1-abs(u)) + bend*u
            x = s + (f + back)*step
            h = lift*(.77+.36*keel)-.83*abs(u)**4
            row.append(shell(x,a+span*u*(1-.24*abs(f)),h*height))
        rows.append(row)
    b.grid(mat,rows,(max(.06,span*frame(s)[4]*2),step*1.6),flip=True)


def armor(b):
    rng = Random(825)
    s = .22
    while s < length-.36:
        w = frame(s)[4]
        step = .095+.215*w
        if s > 10:
            step *= 1.32
        width = .49 if s < 10.8 else .355
        scute(b,'belly',s,0,width,step,.083*w,0,True)
        for side in [-1,1]:
            scute(b,'belly',s-.22*step,(width+.083)*side,.155,step,.066*w,-side*.26,False)
            for i in range(1, 8 if s < 11 else 6):
                angle = (width+.11 + i*(.329 if s < 11 else .446))*side
                shift = (i%2-.5)*.49 + rng.uniform(-.09,.09)
                mat = rng.choice(['plate','skin','plate']) if i<5 else rng.choice(['skin','ridge','skin'])
                scute(b,mat,s+shift*step,angle,.237 if s < 11 else .302,
                      step*1.1, w*rng.uniform(.059,.109), -side*.19,False)
        s += step


def crest(b):
    rng = Random(561)
    s = .78
    while s < length-.34:
        p, x, under, axis, w, h = frame(s)
        root = shell(s,pi,-.04*h)
        height = (.13+.26*w)*rng.uniform(.86,1.16)
        if s < 5.25:
            height *= 1.79 + .49*sin(s*2.24)
        elif s < 9.:
            height *= 1.22
        elif s > length-4.2:
            height *= 1.59
        if s > length-1.5:
            height *= min(1.,length-s)
        step = .162 + w*.267
        tip = root + axis*(step*1.74) - under*height
        # Thin serrated sail. Each spur casts a shadow onto its own webbing.
        arc_points = [root,root+axis*step*.44-under*height*.59,
                      root+axis*step-under*height*.93,tip]
        b.tube('ridge',arc_points,[(.102*w,.51*step),(.086*w,.29*step),
                                    (.045*w,.124*step),.002],sides=9,steps=3,scale=1.55)
        for side in [-1,1]:
            rows = []
            for k in range(5):
                f = k/4
                shoulder = sample(arc_points, 1.45+1.46*f)
                base = shell(s+step*(.38+1.42*f),pi,-.04*w)
                rows.append([base.lerp(shoulder,u)+x*side*(.04*w*(1-.7*f)*(1-.85*u))+
                             under*(.24*height*sin(pi*f)*u) for u in [0,.33,.66,1]])
            b.grid('web',rows,uv=(.47,.3),flip=side<0)
            if s < 5.35 or 8.2 < s < 11.8 or s > length - 4.:
                a = pi+side*.55
                start = shell(s,a,-.08*w)
                end = start + axis*step*1.87 - (side*x*.51+under*.87)*height*.75
                b.tube('ridge',[start,start.lerp(end,.5)-under*.059,end],
                       [.161*w,.114*w,.002],sides=8,steps=3)
        s += step


def build():
    b = Batch()
    b.grid('skin', [[shell(i*length/360, pi+tau*j/48) for j in range(49)] for i in range(361)],
           uv=(3.33,length/1.1), flip=True, caps=True)
    armor(b)
    crest(b)
    b.finish('Dragon | Spine and ventral shields')
