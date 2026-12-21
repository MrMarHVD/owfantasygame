"""Sculpt the four chromatic skulls around the red dragon's shared dental arcade."""

from math import cos, pi, sin, tau

from mathutils import Vector as V

import head


def horn(b, sections):
    """Fluted keratin with compressed growth rings near the point."""
    samples = list(head._sections(sections, 8))
    spine = [V(p[:3]) for p in samples]
    rows = []
    axis = V((1, 0, 0))
    for i, (center, section) in enumerate(zip(spine, samples)):
        t = i / (len(spine) - 1)
        direction = (spine[min(i + 1, len(spine) - 1)] - spine[max(i - 1, 0)]).normalized()
        axis = (axis - direction * direction.dot(axis)).normalized()
        cross = direction.cross(axis)
        row = []
        for j in range(17):
            a = j * tau / 16
            rib = sin(tau * (t * 11 + .15 * cos(a * 2 + 3 * t)))
            radius = section[3] * (1 + (.085 * rib + .037 * sin(a * 7 + 4 * t)) * (1 - t))
            row.append(center + radius * (axis * cos(a) + cross * sin(a)))
        rows.append(row)
    b.grid("horn", rows, caps=True)


def black(b):
    # The twin hooks flare wide enough to clear the lower jaw at full gape.
    for s in (-1, 1):
        horn(b, [(.29*s, -1.87, 5.94, .08), (.52*s, -1.60, 6.03, .202),
                 (.76*s, -1.53, 5.89, .187), (.94*s, -1.79, 5.65, .152),
                 (.96*s, -2.27, 5.39, .111), (.83*s, -2.84, 5.11, .078),
                 (.68*s, -3.35, 4.82, .037), (.58*s, -3.68, 4.74, .002)])
        for i in range(4):
            x = s * (.16 + .055 * i)
            y = -2.16 + .27 * i
            z = 6.02 - .05 * i
            b.tube("ridge", [(x,y,z), (x,y+.12,z+.17), (x+s*.108,y+.36,z+.46+.125*i)],
                   [.119,.086,.002], 10)
        for i in range(3):
            p = V((s*(.48-.038*i), -1.52+.13*i, 5.44+.045*i))
            b.tube("plate", [p, p+V((s*.16,.28,-.09)), p+V((s*.37,.63,-.13))],
                   [.103,.079,.002], 10)


def blue(b):
    horn(b, [(0,-2.39,5.79,.117), (0,-2.59,5.92,.239), (0,-2.65,6.20,.186),
             (0,-2.66,6.59,.125), (0,-2.61,6.99,.064), (0,-2.56,7.31,.002)])
    for s in (-1, 1):
        for i in range(4):
            p = V((s*.36, -2.13+.16*i, 5.92+.021*i))
            b.tube("plate", [p, p+V((s*.22,.41,.16)), p+V((s*.50,.95+.18*i,.24-.11*i))],
                   [.10,.089,.002], 10)
        for i in range(5):
            p = V((s*(.28+.05*i), -2.61+.215*i, 5.74+.045*i))
            b.tube("belly", [p, p+V((s*.049,.105,.046)), p+V((s*.021,.228,.073))],
                   [.028,.063,.004], 8)


def sail(b, path, width, swept):
    """Median crest with exposed tips standing proud of a pair of corrugated membranes."""
    previous = None
    for i, (y, z, height) in enumerate(path):
        foot = V((0,y,z))
        tip = foot + V((0,swept * height,height))
        b.tube("plate", [foot, foot.lerp(tip,.31), foot.lerp(tip,.71),tip],
               [width, width*.72, width*.32, .002], 12)
        if previous:
            base, end = previous
            for s in (-1, 1):
                rows = []
                for j in range(10):
                    u = j / 9
                    a = base.lerp(foot,u)
                    d = end.lerp(tip,u)
                    row = []
                    for k in range(8):
                        f = k / 7
                        p = a.lerp(d, f*(.94 - .11*sin(pi*u)))
                        p.x += s * width * (.95 - .69*f) * (1 + .12*sin(tau*u))
                        row.append(p)
                    rows.append(row)
                b.grid("web",rows,uv=(.83,.45),flip=s < 0)
        previous = foot, tip


def white(b):
    sail(b, [(-2.4,5.90,.26),(-2.22,5.94,.55),(-2.02,6.01,.77),(-1.82,6.03,1.01),
             (-1.63,5.96,1.22),(-1.42,5.93,1.10),(-1.21,5.8,.91)], .17, .86)
    for s in (-1, 1):
        for i in range(5):
            p = V((s*(.42+.018*i), -2.03+.112*i, 5.89-.086*i))
            b.tube("plate", [p, p+V((s*.18,.23,.096)), p+V((s*.31,.58+.083*i,.16-.12*i))],
                   [.090,.116,.001], 10)
        for i in range(3):
            p = V((s*.18,-2.24+i*.18,5.985))
            b.tube("ridge", [p,p+V((s*.053,.36,.44)),p+V((s*.024,.72,.66))],
                   [.087,.061,.002], 9)


def green(b):
    sail(b, [(-2.35,5.93,.28),(-2.17,6.00,.56),(-1.99,6.01,.82),(-1.76,6.03,.96),
             (-1.57,6.01,.83),(-1.35,5.93,.77),(-1.15,5.84,.56)], .086, .27)
    for s in (-1, 1):
        for i in range(5):
            p = V((s*(.27+.031*i), -2.27+.20*i, 5.89-.019*i))
            b.tube("ridge", [p, p+V((s*.18,.18,.25)), p+V((s*.295,.46,.42-.015*i))],
                   [.08,.056,.002], 9)
        for i in range(5):
            p = V((s*.48,-1.75+i*.055,5.39-.041*i))
            b.tube("belly", [p, p+V((s*.12,.09,-.17)),p+V((s*.21,.21,-.36))],
                   [.068,.042,.002], 8)


def skull(name):
    b = head.HeadBatch()
    b.mark("Head")
    head._skull(b)
    head._mouth(b)
    for side in (-1, 1):
        head._features(b,side)
        if name in ("Blue","Green"):
            head._frills(b,side)
    b.mark("Head")
    {"Blue": blue, "Black": black, "Green": green, "White": white}[name](b)
    return finish(b)


def red():
    # The central head carries the broad, scalloped cheek fan. Sweep the
    # trailing spines out beyond the two darker horns, leaving the base fixed.
    b = head.HeadBatch()
    b.mark("Head")
    head._skull(b)
    head._mouth(b)
    for s in (-1,1):
        head._features(b,s)
        head._temple_horn(b,s)
        start = len(b.points)
        head._frills(b,s)
        for i in range(start,len(b.points)):
            x,y,z = b.points[i]
            flare = min(1.,max(0.,(y+1.69)*.82))
            b.points[i] = (x*(1+.76*flare),y,z+.3*(z-5.6)*flare)
    head._scars(b)
    return finish(b)


def finish(b):
    b.points = [(x, y + min(y+1.65,0)*.22, z) for x,y,z in b.points]
    obj = b.finish("Dragon | Head")
    obj["_starts"] = [i for i, _ in b.regions]
    obj["_regions"] = [name for _, name in b.regions]
    obj.data.transform(head.MOUNT)
    return obj
