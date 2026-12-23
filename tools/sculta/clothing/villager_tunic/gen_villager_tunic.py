#!/usr/bin/env python3
"""Work tunic on the standard human. Run sh tools/clothing/build.sh villager_tunic."""
import math
import os
import sys
from math import cos, pi, sin, tau

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import garmentlib as gl
from garmentlib import mo, clothing
from leather_tunic import gen_leather_tunic as cut

WOOL = gl.mat("wool", (.31, .235, .14), .89)
PATCH = gl.mat("patch", (.41, .29, .18), .91)
LINEN = gl.mat("linen", (.63, .54, .43), .9)
CORD = gl.mat("cord", (.51, .36, .19), .8)
IRON = gl.mat("iron", (.49, .45, .39), .36, .9)
PREFIX = "Village"


def arm_weights(side, t):
    lower = mo.smoothstep(-.067, .067, t)
    return {side + "UpperArm": 1 - lower, side + "LowerArm": lower}


def roll_sleeve(shell, body, s):
    """Push wool back up the sleeve, then turn out three rumpled linen rolls."""
    elbow = body.j(s+"-elbow")
    axis = mo.normalize(mo.sub(body.j(s+"-hand"), elbow))
    side = "Left" if s == "l" else "Right"
    horizontal = mo.normalize(mo.cross(axis, (0, 1, 0)))
    depth = mo.cross(axis, horizontal)

    def centre(t):
        return mo.add(elbow, mo.mul(axis, t))

    for i, p in enumerate(shell.positions):
        if (p[0] > 0) != (s == "l"):
            continue
        # Positive on the torso, negative down the arm. Avoid a second,
        # spurious seam across the shoulder where the charts meet.
        if abs(p[0]) < .215:
            shell.seam[i] = (abs(p[1]+.022) if p[2] < 1.355 else .06, p[2])
            continue
        t, a = clothing.ring_coordinates(p, elbow, axis)
        radial = mo.sub(p, centre(t))
        r = mo.length(radial)
        shell.seam[i] = (-t-.17-.006*sin(2*a)+max(0, r-.082), a*.078)
        if t < -.15 or abs(p[0]) < .249:
            continue
        at = -.15 + .49*(t+.15)
        gather = mo.smoothstep(-.15, -.015, at)
        fold = sin(150*at + 1.5*cos(a) + .7*sin(3*a+20*at))
        # Preserve some of the original radial thickness inside the roll.
        r += gather * (.074 - r + .008*fold + .005*sin(6*a + 16*at) + .18*(r-.06))
        r += .82*mo.smoothstep(.004, .033, at)*(.055 - r)
        shell.positions[i] = mo.add(centre(at), mo.mul(mo.normalize(radial), r))
        shell.rig[i] = arm_weights(side, at)
        shell.edge[i] = (.036-at, .07*a)

    # Section in millimetres, from the tucked lip to the turned-under edge.
    section = [(10,58), (5,75), (8,81), (16,84), (24,81), (29,74),
               (27,80), (34,84), (43,82), (52,77), (56,71), (53,76),
               (61,79), (73,77), (84,72), (90,63), (90,53), (86,42), (80,35)]
    points, weights = [], []
    cols = 48
    for along, radius in section:
        for k in range(cols):
            a = tau*k/cols
            t = along*.001 + .007*sin(a+along*.023) + .004*cos(3*a+.025*along)
            r = radius*.001 + .003*sin(6*a+.039*along) + .0016*cos(10*a-.02*along)
            radial = mo.add(mo.mul(horizontal, cos(a)), mo.mul(depth, sin(a)))
            points.append(mo.add(centre(t), mo.mul(radial, r)))
            weights.append(arm_weights(side, t))
    faces = gl.grid_faces(len(section), cols, closed=True)
    faces = clothing.orient_outward(points, faces, lambda p: centre(mo.dot(mo.sub(p, elbow), axis)))
    cuff = gl.Piece("chest__roll_"+s, points, faces, LINEN)
    cuff.rig = weights
    gl.compute_edges(cuff)
    gl.compute_shading(cuff, wear_scale=.45, seed=12)
    gl.add_hem(cuff, .003)
    return cuff


def neckline(garment, body):
    """A short linen slit below the open standing collar, bound in wool."""
    garment.add(cut.collar(body, linen=False))
    garment.add(cut.collar(body, linen=True))
    rows, cols = 14, 7
    for side in (-1, 0, 1):
        points, chart = [], []
        for j in range(rows):
            t = j/(rows-1)
            for k in range(cols):
                u = k/(cols-1)
                if side == 0:
                    x = (2*u-1)*(.004+.012*t)
                    z = 1.414+.072*t
                    lift = .003 + .0025*sin(2*pi*u)**2
                else:
                    x = side*(.014*t+.016*u)
                    z = 1.410+.074*t+.007*u*(1-t)
                    lift = .009-.005*u-.005*t**6
                y = -.148 + .58*(z-1.415) - lift
                points.append((x, y, z))
                chart.append((u*.016, t*.082))
        faces = clothing.orient_outward(points, gl.grid_faces(rows, cols), lambda p: (p[0], 0, p[2]))
        piece = garment.add(gl.Piece("chest__neck%d" % (side+1), points, faces, WOOL if side else LINEN))
        if side:
            piece.edge = chart
        gl.compute_shading(piece, wear_scale=.4)
        gl.add_hem(piece, .0015)


def add_strand(points, faces, path, radius, sides=6):
    """Sweep thread along a short path. Transport the frame around each bend."""
    base = len(points)
    across = (0, 0, 1)
    for j, p in enumerate(path):
        along = mo.normalize(mo.sub(path[min(j+1, len(path)-1)], path[max(j-1, 0)]))
        if abs(mo.dot(along, across)) > .98:
            across = (1, 0, 0) if abs(along[0]) < .9 else (0, 1, 0)
        up = mo.normalize(mo.cross(along, across))
        across = mo.cross(up, along)
        for k in range(sides):
            a = tau*k/sides
            out = mo.add(mo.mul(across, cos(a)), mo.mul(up, sin(a)))
            points.append(mo.add(p, mo.mul(out, radius)))
    for f in gl.grid_faces(len(path), sides, closed=True):
        faces.append([base+i for i in f])


def repair(garment, tab):
    """Darned patch over the knee. Follow the pleated front panel's grid and rig."""
    rows, cols = 5, 10
    start = 22*33+11

    def on_panel(u, v, lift):
        x, y = (cols-1)*u, (rows-1)*v
        i = start + math.floor(x) + 33*math.floor(y)
        p = tab.positions
        a = mo.lerp(p[i], p[i+1], x % 1)
        b = mo.lerp(p[i+33], p[i+34], x % 1)
        return mo.add(mo.lerp(a, b, y % 1), (0, -lift, .004*(u-.5)+.001*sin(9*u+v)))

    points = [on_panel(k/(cols-1), j/(rows-1), .003+.0007*sin(k+2*j))
              for j in range(rows) for k in range(cols)]
    faces = clothing.orient_outward(points, gl.grid_faces(rows, cols), lambda p: (p[0], 0, p[2]))
    piece = garment.add(gl.Piece("chest__repair", points, faces, PATCH))
    piece.rig = [tab.rig[start+j*33+k] for j in range(rows) for k in range(cols)]
    piece.edge = [(.04+k*.008, j*.02) for j in range(rows) for k in range(cols)]
    gl.compute_shading(piece, wear_scale=.8)
    gl.add_hem(piece, .002)

    points, faces = [], []
    for edge in range(4):
        for j in range(11):
            t = (j+.48+.09*cos(5*j+edge))/11
            path = []
            for d, lift in ((-.051, 0), (-.017, .004), (.028, .0047), (.067, .002)):
                u, v = (t+.22*d, d) if edge % 2 == 0 else (d, t-.24*d)
                if edge >= 2:
                    u, v = 1-u, 1-v
                path.append(on_panel(u, v, lift))
            add_strand(points, faces, path, .00115, 5)
    stitches = garment.add(gl.Piece("chest__darning", points, faces, LINEN))
    stitches.rig = [{PREFIX+"Tab3_3": 1.0}] * len(points)


def pouch(garment, origin, normal):
    """Soft hide purse pinched into a fluted mouth and tied to the belt."""
    tangent = mo.cross((0, 0, 1), normal)

    def frame(x, depth, z):
        shift = mo.add(mo.mul(tangent, x), mo.mul(normal, depth))
        return mo.add(mo.add(origin, shift), (0, 0, z))

    def rig(piece):
        for i, (_, _, z) in enumerate(piece.positions):
            w = mo.smoothstep(cut.BELT_LOW+.01, cut.TAB_HINGE-.015, z)
            piece.rig[i] = {"Hips": 1-w, PREFIX+"Tab3_1": w}

    points = []
    cols = 48
    section = [(-66,12), (-65,21), (-62,37), (-54,48), (-43,52), (-30,50),
               (-16,46), (0,41), (13,34), (25,26), (35,18), (40,17),
               (44,21), (49,26), (55,27), (59,21), (60,12), (53,5)]
    for h, width in section:
        for k in range(cols):
            a = tau*k/cols
            gather = (.045+.12*mo.smoothstep(-50, 42, h))*sin(9*a+.014*h+sin(3*a))
            r = width*.001*(1+gather+.04*cos(6*a-.03*h))
            wave = .002*sin(3*a)*mo.smoothstep(2, 20, width)
            points.append(frame(r*cos(a), .74*r*sin(a), h*.001+wave))
    faces = gl.grid_faces(len(section), cols, closed=True)
    faces = clothing.orient_outward(points, faces, lambda p: (*origin[:2], p[2]))
    bottom = len(points)
    points.append(frame(0, 0, -.067))
    faces.extend([[k, (k+1)%cols, bottom] for k in range(cols)])
    bag = garment.add(gl.Piece("chest__purse", points, faces, gl.mat("belt", cut.DARK_LEATHER, .58)))
    gl.compute_edges(bag)
    gl.compute_shading(bag, wear_scale=.9, seed=9)
    rig(bag)

    points, faces = [], []
    # Two turns at the throat, looped twice over the belt, ends hanging free.
    for sign in (-1, 1):
        path = [frame(.019*cos(a), .014*sin(a), .037+.0025*sign+.0014*cos(2*a))
                for a in (tau*i/32 for i in range(33))]
        add_strand(points, faces, path, .003)
        path = [frame(sign*x, y, z) for x, y, z in
                [(.012, -.009, .037), (.012,-.035,.09), (.009,-.052,.105),
                 (.007,-.063,.108), (.007,-.079,.105), (.007,-.08,.074), (.012,-.014,.035)]]
        add_strand(points, faces, path, .004)
        path = [frame(.006*sign+.003*sin(6*t), .018+.022*sin(1.3*t),
                      .039-(.057+.015*sign)*t) for t in [i/10 for i in range(11)]]
        add_strand(points, faces, path, .0024)
    knot = [frame(.009*cos(a), .017+.004*sin(2*a), .037+.007*sin(a))
            for a in (tau*i/24 for i in range(25))]
    add_strand(points, faces, knot, .004)
    cords = garment.add(gl.Piece("chest__drawstring", points, faces, CORD))
    rig(cords)
    gl.compute_shading(cords, wear_scale=.45)


def tuck_waist(shell, radii, centre):
    """Gather the back into the waistband so bending leaves no open ring."""
    for i, (x, y, z) in enumerate(shell.positions):
        dx, dy = x-centre[0], y-centre[1]
        radius = math.hypot(dx, dy)
        if z > cut.BELT_HIGH+.08 or dy <= 0 or radius > .22:
            continue
        u = math.atan2(dy, dx) * len(radii) / tau
        k = int(u)
        band = radii[k] + (radii[k+1]-radii[k]) * (u-k)
        ease = mo.smoothstep(0, .4, dy/radius) * mo.smoothstep(.08, .006, z-cut.BELT_HIGH)
        tuck = ease * max(0, band-.003-radius) / radius
        shell.positions[i] = (x+dx*tuck, y+dy*tuck, z)


def main():
    body = gl.Body()
    garment = gl.Garment("villager_tunic", HERE)
    centre = (0, -.02)
    shell = garment.add(cut.bodice(body))
    for s in ("l", "r"):
        garment.add(roll_sleeve(shell, body, s))
    neckline(garment, body)
    tabs = [garment.add(t) for t in cut.skirt_tabs(garment, centre, PREFIX)]
    repair(garment, next(t for t in tabs if t.name == "chest__tab3"))
    belt, radii = cut.belt([shell]+tabs, centre)
    tuck_waist(shell, radii, centre)
    garment.add(belt)
    anchor = cut.hardware(garment, radii, centre, include_purse=False, tab_prefix=PREFIX,
                          buckle_material=IRON)
    pouch(garment, *anchor)
    for piece in garment.pieces:
        if piece.material == cut.WOOL:
            piece.material = WOOL
    garment.colliders = cut.fit_colliders_to_rest(cut.default_colliders(body), garment.chains)
    garment.write()
    garment.export()


if __name__ == "__main__":
    main()
