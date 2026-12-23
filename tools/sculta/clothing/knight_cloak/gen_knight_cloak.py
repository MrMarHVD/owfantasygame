#!/usr/bin/env python3
"""Knight's mantle. Run sh tools/clothing/build.sh knight_cloak from the repository root."""
import os
import sys
from math import cos, sin, tau

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import garmentlib as gl
from garmentlib import mo
from wool_cape import gen_wool_cape as cape

# Sculta space, millimetres. The first row fits under the sun pin on the
# left pauldron. The inner selvedge passes behind the gorget. The outer edge
# rolls over the shoulder towards the long free corner of the cloak.
STATIONS = [
    [(134,-128,1494), (140,-128,1488), (146,-128,1482), (152,-128,1476), (158,-128,1470)],
    [(127,-103,1534), (150,-116,1536), (181,-127,1527), (211,-133,1510), (232,-136,1481)],
    [(135,-45,1569), (171,-61,1575), (221,-79,1563), (277,-99,1540), (312,-112,1495)],
    [(126,37,1559), (164,22,1576), (223,9,1577), (299,0,1550), (359,-11,1481)],
    [(71,111,1514), (130,103,1534), (209,101,1530), (297,98,1498), (364,94,1422)],
    [(-13,145,1458), (70,157,1473), (165,166,1479), (265,155,1452), (340,140,1395)],
    [(-112,169,1339), (-8,185,1343), (122,190,1347), (244,183,1345), (331,167,1331)],
]


def mantle():
    points = []
    for col in range(cape.COLUMNS):
        u = col / (cape.COLUMNS - 1)
        path = [cape.section(profile, u) for profile in STATIONS]
        for row in range(cape.ROWS):
            v = min(1, row / cape.YOKE_ROWS)
            fall = max(0, (row - cape.YOKE_ROWS) / (cape.ROWS - 1 - cape.YOKE_ROWS))
            x, y, z = cape.section(path, v)
            # Spread below the backplate. Cut the inner corner shorter so
            # the hem sweeps diagonally towards the side of the clasp.
            x += fall * (206*u - 113) - 39 * mo.smoothstep(0, .28, fall) * (1-u)
            y += 75 * mo.smoothstep(0, .43, fall) + 24 * fall - 63 * fall * u**4
            z -= fall * (1196 - 139 * (1-u)**3 - 107 * u**9)
            # Deep gathers radiate from the brooch and relax below the yoke.
            phase = tau * (5.6*u + .123*sin(11*u + 2*fall) + .085*cos(16*u - 3*fall))
            wave = cos(phase + .87*fall + .42*v) + .24*cos(phase*1.97 - 1.9*fall)
            ridge = wave * (12*mo.smoothstep(.08, .46, v) + 25*fall)
            angle = tau * .5 * mo.smoothstep(.09, .87, v)
            y -= ridge * cos(angle)
            z += ridge * sin(angle) + fall**4 * (13*wave + 25*sin(11*u+2))
            x += u**3 * sin(angle) * ridge + fall**2 * 11*sin(25*u+2)
            # Gather the wool under the 30 mm rim of the tilted brooch.
            d = (x-146, y+133, z-1482)
            plane = mo.dot(d, (.28, -.898, .34))
            y += max(0, plane + 4) * mo.smoothstep(63, 34, mo.length(d)) / .898
            points.append((x*.001, y*.001, z*.001))
    # The cape rig addresses the sheet by row.
    return [points[col*cape.ROWS + row] for row in range(cape.ROWS) for col in range(cape.COLUMNS)]


def bind(piece, garment, body):
    # The adventurer's existing cape bones stay on the skeleton after a swap.
    # This longer, offset mantle needs its own bind poses and spring chains.
    cape.rig_cape(piece, piece.positions, garment, body)
    names = {bone["name"]: "Knight" + bone["name"] for bone in garment.bones}
    for bone in garment.bones:
        bone["name"] = names[bone["name"]]
        bone["parent"] = names.get(bone["parent"], bone["parent"])
    for chain in garment.chains:
        chain["bones"] = [names[name] for name in chain["bones"]]
        for key in ("root", "end"):
            chain[key] = names[chain[key]]
        chain.update(drag=.31, stiffness=.58, gravity=1.82, radius=.035)
    for i, weights in enumerate(piece.rig):
        if i < cape.YOKE_ROWS * cape.COLUMNS:
            # The pin stays on the cuirass. Carry the outer folds with the
            # sliding pauldron when drawing a bow, easing back to the clavicle
            # across the crown so the rear pleats do not double over.
            x, back, height = piece.positions[i]
            shoulder = (mo.smoothstep(.145, .24, x) * mo.smoothstep(.134, .036, back)
                        * mo.smoothstep(1.382, 1.465, height))
            crown = mo.smoothstep(1.49, 1.55, height) * mo.smoothstep(-.10, 0, back)
            arm = shoulder * .66 * mo.smoothstep(.18, .30, x) * (1 - .32*crown)
            piece.rig[i] = {"UpperChest": 1 - shoulder,
                            "LeftShoulder": shoulder - arm, "LeftUpperArm": arm}
        else:
            piece.rig[i] = {names.get(k, k): w for k, w in weights.items()}

    limbs = gl.body_colliders(body, thigh=.124, shin=.091, upper_arm=.095)
    garment.colliders = [c for c in limbs if not c["name"].startswith("forearm")] + [
        gl.capsule("upper_back", "UpperChest", (-.148, 0, 1.35), (.148, 0, 1.35), .143),
        gl.capsule("lower_back", "Spine", (-.083, -.021, 1.16), (.083, -.021, 1.16), .151),
        gl.capsule("hips", "Hips", (-.083, 0, .96), (.083, 0, .96), .158),
        gl.capsule("skirt", "Hips", (-.096, 0, .81), (.096, 0, .81), .157),
    ]


def main():
    garment = gl.Garment("knight_cloak", HERE)
    piece = garment.add(gl.Piece("cloak__mantle", mantle(), gl.grid_faces(cape.ROWS, cape.COLUMNS),
                                 gl.mat("wool", (.335, .082, .066), .92)))
    bind(piece, garment, gl.Body())
    gl.compute_edges(piece)
    gl.compute_shading(piece, lambda p: 1 - .27 * mo.smoothstep(1.51, 1.57, p[2]), wear_scale=.52, seed=38)
    gl.add_hem(piece, .0045)
    garment.write()
    garment.export(render=os.path.join(gl.ROOT, "screenshots", "player", "sculta_knight_cloak.png"))


if __name__ == "__main__":
    main()
