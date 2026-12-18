"""Articulated bat wings with digit-anchored sails and delayed tip flexion."""

from math import cos, pi, sin, tau
import bpy
from mathutils import Matrix, Vector as V
from wings import DIGITS, ELBOW, SECTIONS, SHOULDER, WRIST

# Humerus and radius hinge independently. The shorter trailing cartilage
# springs from the elbow and tensions the sail between the wing and hips.
JOINTS = {
    "Arm": ("Chest", SHOULDER, ELBOW),
    "Wrist": ("Arm", ELBOW, WRIST),
    "Web": ("Arm", ELBOW, DIGITS[-1][-1]),
}
for digit in range(4):
    for joint in range(3):
        prev = "Wrist" if joint == 0 else f"Ray{digit}{joint-1}"
        JOINTS[f"Ray{digit}{joint}"] = (prev, DIGITS[digit][joint], DIGITS[digit][joint+1])


def name(bone, side):
    if bone in ("Chest", "Hips"):
        return bone
    return "Wing" + bone + ("_R" if side == 1 else "_L")


def mirror(pt, side):
    return V((side * pt[0], pt[1], pt[2]))


def fade(lo, hi, t):
    t = max(0., min(1., (t-lo)/(hi-lo)))
    return t*t*(3.-2.*t)


def blend(a, b, w):
    result = {key: value * (1-w) for key, value in a.items()}
    for key, value in b.items():
        result[key] = result.get(key, 0.) + w*value
    return {key: value for key, value in result.items() if value > .00001}


def root(y):
    return blend({"Chest": 1.}, {"Hips": 1.}, fade(.8, 3.7, y))


def ray(i, u):
    # The fifth digit shares its entire proximal half with the forearm.
    if i == 4:
        return blend({"Wrist": 1.}, {"Web": 1.}, fade(.46, .54, u))
    if i == 5:
        if u < 2/7:
            return blend({"Arm": 1.}, {"Chest": 1.}, fade(.2, 2/7, u))
        return root(5*u)
    if u < .14:
        return blend({"Wrist": 1.}, {f"Ray{i}0": 1.}, fade(.0, .14, u))
    boundary = 1 if u < .5 else 2
    return blend({f"Ray{i}{boundary-1}": 1.}, {f"Ray{i}{boundary}": 1.},
                 fade(boundary-.27, boundary+.27, u*3))


def weights(p, group, coord):
    if coord is not None:
        # Interpolate in the authored patch coordinates. This gives each
        # adjacent membrane and its veins identical weights along the seam.
        u, v = coord
        first = ray(group, .5+.5*u if group == 4 else u)
        return blend(first, ray(group+1, u), v)
    if group == "root":
        return root(p.y)
    if group == "web":
        return ray(4, .5 + (p.y-1.)*.087)
    if group == "thumb":
        return {"Wrist": 1.}
    if group == "arm":
        if p.z < 4.5:
            return blend({"Chest": 1.}, {"Arm": 1.}, fade(3.49, 4.23, p.z))
        return blend({"Arm": 1.}, {"Wrist": 1.}, fade(5.43, 5.88, p.z))
    # Associate armour, knuckles and claw tips with the nearest phalanx.
    path = DIGITS[group]
    nearest, u = 1e5, 0.
    for j in range(3):
        a = V(path[j])
        d = V(path[j+1])-a
        f = max(0., min(1., (p-a).dot(d)/d.length_squared))
        dist = (p-a-f*d).length_squared
        if dist < nearest:
            nearest, u = dist, (j+f)/3.
    return ray(group, u)


def setup(rig):
    for side, spans in SECTIONS.items():
        for key, (parent, a, b) in JOINTS.items():
            rig.bone(name(key, side), name(parent, side), mirror(a, side), mirror(b, side))
        obj = bpy.data.objects["Dragon | Wing " + ("R" if side > 0 else "L")]
        for start, end, group, coords in spans:
            if coords is not None:
                assert len(coords) == end-start
            for index in range(start, end):
                p = mirror(obj.data.vertices[index].co, side)
                w = weights(p, group, coords[index-start] if coords else None)
                rig.weight(obj, index, {name(k, side): v for k, v in w.items()})


def _beat(s):
    # Unfurl before springing off the hind feet and brake on outstretched
    # sails. The first and last power strokes must clear the ground.
    if s.clip == "takeoff":
        return fade(.015, .30, s.t), max(-tau, s.phase), .52+.48*fade(.53, .84, s.t)
    if s.clip == "landing":
        return 1.-fade(.685, 1., s.t), min(tau, s.phase), 1.-.43*fade(.035, .31, s.t)
    return s.air, s.phase, 1.


def pose(s, m):
    open_amount, phase, depth = _beat(s)
    # Bias the second beat towards a short, broad glide. Use a smooth
    # phase warp with zero value and derivative at the two cycle seams.
    glide = 0.
    if s.clip in ("flight", "air_breath"):
        glide = fade(.5, .61, s.t)*(1.-fade(.88, 1., s.t))
    for side in (1, -1):
        chest = m["Chest"]
        sway = sin(tau*s.t)
        if s.clip == "walk":
            sway *= 1.6*side
        # The wing is never entirely still. Breathing lifts the wrist while
        # the furthest hooks hang behind it with a different rhythm.
        flare = sin(pi*s.t)**2 if s.clip == "breath" else 0.
        fold = {
            "Arm": (.65 + .045*sway + .35*flare, 2.32, 1.56 + .05*sway),
            "Wrist": (.35 + .085*flare, -2.7, 1.66 + .095*sway),
            "Web": (.59 + .28*flare, 5.75, -2.6),
        }
        for i in range(4):
            for j in range(3):
                # The four fingers concertina to a shallow arched fan over
                # the flanks. Arch the first joint above the bony elbow.
                fold[f"Ray{i}{j}"] = (.13-.026*i-.032*j+.09*flare, 1.,
                                         .28-.088*i-.32*j-.084*j*j-.019*sway)

        for key, (parent, a, b) in JOINTS.items():
            pivot = mirror(a, side)
            source = mirror(b, side)-pivot
            resting = source.rotation_difference(mirror(fold[key], side))
            if key.startswith("Ray"):
                index, joint = int(key[3]), int(key[4])
                lag = .47+.17*joint+.04*index
                amplitude = 1.08+.08*joint-.09*index
            else:
                lag, amplitude = {"Arm": (0., .64), "Wrist": (.24, .96), "Web": (.38, .64)}[key]
            sweep_cos = cos(phase-lag)
            stroke = .5-.5*sweep_cos + .38*glide*sweep_cos*(1.-sweep_cos*sweep_cos)
            # Draw the fingers back on recovery. On the drive they spread
            # and cup the air, with a travelling wave down each long spar.
            recovery = max(0., -sin(phase-lag))
            sweep = -.068 + .055*side + (.04+.30*lag)*recovery**2
            flying = (Matrix.Rotation(side*sweep, 3, 'Z') @
                      Matrix.Rotation(side*(depth*amplitude*stroke-.041), 3, 'Y')).to_quaternion()
            orientation = resting.slerp(flying, open_amount).to_matrix().to_4x4()
            attach = m[name(parent, side)] @ pivot
            m[name(key, side)] = (Matrix.Translation(attach) @ chest.to_3x3().to_4x4()
                                  @ orientation @ Matrix.Translation(-pivot))
