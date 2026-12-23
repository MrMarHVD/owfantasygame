"""Adult female MakeHuman base registered to the shared combat and clothing rig.

The same hm08 vertex index identifies the same point on both surfaces. Use
this correspondence for exact equipment seams, retaining female proportions
between the seams. Coordinates are Sculta metres, Z up, facing -Y.
"""
import math

import gen_player
import meshops as mo
from makehuman import BaseMesh

# Average weight and an athletic build. The two height files for this weight
# have identical deltas in hm08, so use the combined weight on one copy.
MORPHS = {
    "macrodetails_caucasian-female-young": 1.0,
    "macrodetails_universal-female-young-maxmuscle-averageweight": 0.4,
    "macrodetails_height_female-young-averagemuscle-averageweight-maxheight": 0.2,
    "macrodetails_proportions_female-young-averagemuscle-averageweight-idealproportions": 0.48,
    "macrodetails_proportions_female-young-maxmuscle-averageweight-idealproportions": 0.32,
    "head_head-scale-horiz-incr": 0.25,
    "head_head-fat-decr": 0.15,
    "chin_chin-prominent-incr": 0.12,
    "mouth_mouth-angles-up": 0.18,
}
for side in ("l", "r"):
    MORPHS.update({
        f"armslegs_{side}-upperleg-muscle-incr": 0.12,
        f"cheek_{side}-cheek-bones-incr": 0.23,
        f"eyes_{side}-eye-height1-incr": 0.25,
        f"eyes_{side}-eye-height2-incr": 0.42,
        f"eyes_{side}-eye-height3-incr": 0.25,
        f"eyes_{side}-eye-eyefold-up": 0.30,
        f"eyes_{side}-eye-bag-decr": 0.30,
    })


def _portrait(p, eye_shift):
    """Fit the lids around the shared eye helpers. Sculpt in millimetres."""
    x, depth, z = (v * 1000 for v in p)
    front = mo.smoothstep(48, 111, -depth)
    socket = mo.smoothstep(1634, 1671, z) * (1 - mo.smoothstep(1700, 1760, z))
    socket *= (1 - mo.smoothstep(63, 83, x)) * mo.smoothstep(0, 15, x)

    def area(cx, cz, width, height):
        return math.exp(-((x - cx) / width) ** 2 - ((z - cz) / height) ** 2)

    # Malar planes, rounded chin, a slight bow to the upper lip and a
    # relaxed outer brow. Keep the nose and lip line inside the rig masks.
    cheek = area(48, 1657, 18, 14)
    chin = area(0, 1590, 24, 15)
    dx = 1.4 * cheek - 1.0 * area(43, 1625, 17, 23) - 1.0 * area(11, 1650, 9, 14)
    forward = 3.4 * cheek + 4.6 * chin + 1.5 * area(0, 1664, 9, 16)
    forward += 3.5 * area(0, 1612, 16, 7) - 0.8 * area(3, 1626, 12, 6)
    dz = 2.8 * area(40, 1701, 14, 9) - 1.2 * area(13, 1702, 11, 8)
    dz += 2.1 * area(24, 1616, 10, 8) - 0.5 * area(0, 1624, 4, 4)
    dz -= 1.6 * math.tanh((z - 1617.0) / 2.5) * area(0, 1617, 28, 10)
    # Ease the upper lid over the cornea, keeping the lower lid off the iris.
    dz += (area(32, 1677, 13, 5) - 2.4 * area(32, 1689, 16, 5)) * mo.smoothstep(120, 132, -depth)
    dx *= mo.smoothstep(0, 10, x)
    offset = mo.add(mo.mul(eye_shift, socket), mo.mul((dx, -forward, dz), .001))
    return mo.add(p, mo.mul(offset, front))


def build_base():
    """Return the mesh, sculpted positions and the existing rig's joint centres."""
    _, reference, rig = gen_player.build_base()
    mesh = BaseMesh()
    for name, weight in MORPHS.items():
        mesh.apply_target(name, weight)
    positions = mesh.positions_sculta()
    joints = {k: gen_player.joint(mesh, positions, k) for k in rig}
    positions, joints = gen_player.straighten_arms(positions, joints)
    positions, joints = gen_player.normalise_scale(mesh, positions, joints)

    # Work in the positive half-space so the same anchors fit either arm.
    def shift(name):
        return mo.sub(rig["l-" + name], joints["l-" + name])

    shoulder, elbow, wrist = shift("shoulder"), shift("elbow"), shift("hand")
    axis = mo.normalize(mo.sub(rig["l-hand"], rig["l-elbow"]))
    knee = shift("knee")
    hip = shift("upper-leg")
    eye = shift("eye")
    for i, (p, ref) in enumerate(zip(positions, reference)):
        if ref[2] <= .32:  # Boot seam is at .28 m. Include the subdivision support ring.
            positions[i] = ref
            continue
        sign = 1 if ref[0] >= 0 else -1
        x, y, z = abs(ref[0]), ref[1], ref[2]
        point = (abs(p[0]), p[1], p[2])
        # The upper thighs and wrists overlap in height. Blend toward the
        # arms only beyond the hips until we reach the rib cage.
        upper = max(mo.smoothstep(1.14, 1.26, z), mo.smoothstep(.245, .310, x))
        if upper < 1:
            offset = mo.lerp(knee, hip, mo.smoothstep(.54, .98, z))
            fade = 1 - mo.smoothstep(.89, 1.15, z)
            lower = mo.add(point, mo.mul((0, offset[1], offset[2] * .5), fade))
            lower = mo.lerp((x, y, z), lower, mo.smoothstep(.32, .51, z))
        if upper > 0:
            # Lock the collar and cuffs. The forearm and upper arm follow
            # the action line between combat joints without scaling hands.
            along = mo.dot(mo.sub((x, y, z), rig["l-elbow"]), axis)
            offset = mo.lerp(shoulder, elbow, mo.smoothstep(-.27, 0, along))
            offset = mo.lerp(offset, wrist, mo.smoothstep(0, .26, along))
            arm = mo.smoothstep(.122, .236, x)
            trunk = (0, .019 * mo.smoothstep(1.15, 1.28, z), 0)
            torso = mo.add(point, mo.lerp(trunk, offset, arm))
            cuff = mo.smoothstep(.052, .175, along)
            collar = mo.smoothstep(1.35, 1.45, z) * (1 - mo.smoothstep(.12, .23, x))
            torso = mo.lerp((x, y, z), torso, 1 - max(cuff, collar))
            if z > 1.5:
                # Release the raised collar into the narrower neck below the chin.
                torso = mo.lerp(torso, _portrait(point, eye), mo.smoothstep(1.50, 1.57, z))
            point = torso if upper == 1 else mo.lerp(lower, torso, upper)
        else:
            point = lower
        positions[i] = (sign * point[0], point[1], point[2])

    for side in ("l", "r"):
        for i in mesh.group_vertex_indices(f"helper-{side}-eye"):
            positions[i] = reference[i]
    return mesh, positions, rig
