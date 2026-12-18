"""Mandible, tongue, orbital membranes and throat of the red dragon."""
from math import sin, tau

import bpy
from mathutils import Matrix, Vector as V

from head import MOUNT

LOCAL = MOUNT.inverted()
HINGE = V((0, -1.65, 5.46))
FORK = V((0, -2.29, 4.76))
THROAT = V((0, -2.02, 5.26))
NOZZLE = V((0, -3.31, 5.11))
AXIS = V((0, -1, 0))
SIDES = [(-1, "L"), (1, "R")]


def _smooth(value):
    t = min(1., max(0., value))
    return t * t * (3. - 2. * t)


def _orbit(side):
    center = V((side * .465, -2.1441, 5.805))
    normal = V((side * .872, -.483, .079))
    along = V((side * .483, .872, .476))
    up = normal.cross(along).normalized() * side
    up.y *= 1.22
    return center, up.normalized()


def _frill(side):
    return V((side * .53, -1.735, 5.49))


def setup(rig):
    skull = bpy.data.objects["Dragon | Head"]
    # Bind the teeth at the gumline, independently of where their tips land.
    rig.bone("Jaw", "Head", MOUNT @ HINGE, MOUNT @ V((0, -2.73, 4.36)))
    rig.bone("Tongue", "Jaw", MOUNT @ FORK, MOUNT @ V((0, -2.71, 4.97)))
    rig.bone("Ember", "Head", MOUNT @ THROAT, MOUNT @ (THROAT + .12 * AXIS))
    rig.bone("Muzzle", "Head", MOUNT @ NOZZLE, MOUNT @ (NOZZLE + .20 * AXIS))
    rig.bone("MuzzleAim", "Muzzle", MOUNT @ (NOZZLE + .20 * AXIS), MOUNT @ (NOZZLE + .45 * AXIS))
    for side, suffix in SIDES:
        center, up = _orbit(side)
        rig.bone("Eye" + suffix, "Head", MOUNT @ center, MOUNT @ (center + up * .1))
        anchor = _frill(side)
        rig.bone("Frill" + suffix, "Head", MOUNT @ anchor, MOUNT @ (anchor - AXIS))

    starts = list(skull["_starts"]) + [len(skull.data.vertices)]
    for start, end, label in zip(starts, starts[1:], skull["_regions"]):
        for i in range(start, end):
            x, y, z = LOCAL @ skull.data.vertices[i].co
            # Keep both locator bones in deform-only exports. Their transforms
            # follow the skull exactly, sharing two rigid snout vertices.
            if i < 2:
                weights = {"Muzzle" if i == 0 else "MuzzleAim": 1.}
            elif label == "Hinge":
                w = _smooth((5.50 - z) / .52)
                weights = {"Jaw": w, "Head": 1. - w}
            elif label == "Tongue":
                w = _smooth((-y - 1.99) / .58)
                weights = {"Tongue": w, "Jaw": 1. - w}
            elif label == "Frill":
                w = _smooth((y + 1.70) / .66)
                weights = {"Frill" + ("R" if x > 0 else "L"): w, "Head": 1. - w}
            elif label == "Eye":
                weights = {"Eye" + ("R" if x > 0 else "L"): 1.}
            else:
                weights = {label: 1.}
            rig.weight(skull, i, {key: w for key, w in weights.items() if w > 0})
    del skull["_starts"], skull["_regions"]


def _about(center, transform):
    return Matrix.Translation(center) @ transform @ Matrix.Translation(-center)


def pose(s, m):
    # All positions here are in skull coordinates. The global head pose
    # already accounts for the neck turn and the inclination of the snout.
    skull = m["Head"] @ MOUNT
    phase = tau * s.t
    fire = s.fire
    air = s.air
    inhale = sin(phase)
    if s.clip in ("takeoff", "landing"):
        inhale = sin(phase * 2)
    # The bind pose is a roar. Close the jaw around its hinge on recovery,
    # retaining a small breathing gap between the tooth rows.
    closure = .625 - .066 * air + .022 * inhale
    closure = closure * (1 - fire) - fire * (.042 + .018 * sin(phase * 8))
    lower = skull @ _about(HINGE, Matrix.Rotation(-closure, 4, "X"))
    m["Jaw"] = lower @ LOCAL
    # The tongue retracts below the lower teeth as the flame starts.
    roll = .48 + .39 * fire + .055 * sin(phase * 3)
    m["Tongue"] = lower @ _about(FORK, Matrix.Rotation(roll, 4, "X")) @ LOCAL
    # Sink the cooled ember behind the pharynx and contract it to a point.
    heat = _smooth(fire * 1.22)
    scale = .001 + heat * (.999 + .06 * sin(phase * 11))
    m["Ember"] = (skull @ Matrix.Translation((0, .35 * (1 - heat), 0))
                  @ _about(THROAT, Matrix.Scale(scale, 4)) @ LOCAL)
    m["Muzzle"] = m["MuzzleAim"] = m["Head"]

    for side, suffix in SIDES:
        fold = .063 * air - .22 * fire + .025 * inhale
        fin = Matrix.Rotation(side * fold, 4, "Z")
        m["Frill" + suffix] = skull @ _about(_frill(side), fin) @ LOCAL
        center, up = _orbit(side)
        # Sweep the protective membrane across each eye for a brief blink.
        shut = _smooth(1 - abs(s.t - .79) / .041) if s.clip == "idle" else 0.
        blink = Matrix.Scale(1. - shut * .98, 4, up)
        m["Eye" + suffix] = skull @ _about(center, blink) @ LOCAL
