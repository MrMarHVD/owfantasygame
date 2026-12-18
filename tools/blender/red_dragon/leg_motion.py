"""Plant four independent feet, solve bent elbows and hocks, then spread the toes."""

from math import pi, sin, sqrt, tau
import bpy
from mathutils import Matrix, Quaternion, Vector as V
from limbs import legs

ROOT = {"Fore": "Chest", "Hind": "Hips"}
PARTS = {"Fore": ("Arm", "Elbow", "Hand"), "Hind": ("Thigh", "Knee", "Hock", "Foot")}
STRIDE = 3.6      # Model units before the common scale factor.
SUPPORT = .64
DOWN = V((0, 0, -1))


def _prefix(kind, side):
    return kind + ("R" if side > 0 else "L")


def _smooth(x):
    x = max(0., min(1., x))
    return x*x*(3 - 2*x)


def setup(rig):
    obj = bpy.data.objects["Dragon | Limbs"]
    for (kind, side), (joints, spans, digits) in legs.items():
        prefix = _prefix(kind, side)
        parent = ROOT[kind]
        names = [prefix + part for part in PARTS[kind]]
        for i, name in enumerate(names):
            rig.bone(name, parent, joints[i], joints[i+1])
            parent = name
        for k, (_, _, _, root, knuckle, tip, _, _) in enumerate(digits):
            toe = prefix + "Toe" + str(k)
            rig.bone(toe, parent, root, knuckle)
            rig.bone(toe + "Claw", toe, knuckle, tip)

        # Bone ownership follows the sculpt's independent patches. Only blend
        # tissue close to a pivot, keeping the longer bony spurs rigid.
        for i, name in enumerate(names):
            parent = names[i-1] if i else ROOT[kind]
            for index in range(spans[i], spans[i+1]):
                point = obj.data.vertices[index].co
                joint = joints[i]
                if not i:
                    # The inner shoulder remains attached during the stride.
                    weight = .9 * _smooth((.12 - (point.x-joint.x)*side) / .47)
                else:
                    weight = .5 * _smooth(1 - (point-joint).length / .34)
                other = parent
                if i + 1 < len(names):
                    influence = .5 * _smooth(1 - (point-joints[i+1]).length / .34)
                    if influence > weight:
                        weight, other = influence, names[i+1]
                else:
                    for k, (start, nail, end, root, joint, *_) in enumerate(digits):
                        if start <= index < end:
                            toe = prefix + "Toe" + str(k)
                            if index < nail:
                                weight = .68 * _smooth(1 - (point-root).length / .17)
                                weights = {toe: 1-weight, name: weight}
                            else:
                                weights = {toe + "Claw": 1.}
                            break
                    else:
                        weights = {name: 1.}
                    rig.weight(obj, index, weights)
                    continue
                rig.weight(obj, index, {name: 1-weight, other: weight} if weight else {name: 1.})


def _transform(a, b, rotation):
    """Rigid deformation rotating the bind pose about a and placing a at b."""
    matrix = rotation.to_matrix().to_4x4()
    matrix.translation = b - rotation @ a
    return matrix


def _bend(start, end, length, reach, pole):
    aim = end - start
    distance = min(aim.length, length + reach - .004)
    along = (distance*distance + length*length - reach*reach) / (2 * distance)
    aim.normalize()
    outward = (pole - aim * pole.dot(aim)).normalized()
    return start + aim * along + outward * sqrt(max(0, length*length - along*along))


def _step(s, fore, side):
    """Four-beat lateral sequence. Root travel cancels the whole support stroke."""
    if s.clip != "walk":
        return 0., 0., 0.
    phase = (s.t + (0 if fore else .25) + (.5 if side < 0 else 0)) % 1.
    time = (phase - .5*SUPPORT) / (1. - SUPPORT)
    lift = sin(pi*time)**2 if 0 < time < 1 else 0.
    return STRIDE*(phase - _smooth(time)), lift, lift * sin(tau*time)


def _frame(direction, bend):
    x = direction.normalized()
    z = x.cross(bend).normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def _digits(s, m, prefix, hand, digits, side, lift, roll, heel, foot, wrist, fold):
    for k, (_, _, _, root, knuckle, tip, d, bend) in enumerate(digits):
        name = prefix + "Toe" + str(k)
        start = m[hand] @ root
        # Turn the opposed dewclaw back. Fan the other three claws out and
        # unfurl the hook so the ends meet the floor without curling under.
        out = V((-.79*side, .64, 0)) if k == 3 else V(((k-1)*.49*side, -1, 0))
        out.normalize()
        contact = heel + foot @ (root-wrist)
        palm = m[hand].to_quaternion()
        for index, (bone, a, b) in enumerate(((name, root, knuckle), (name+"Claw", knuckle, tip))):
            segment = b - a
            height = (.005 if index else .118) + (.048 if k == 3 else 0.)
            height += lift * (.35 if index else .45) - roll * (.22 if index else .11)
            slope = min(.93, max(-.93, (contact.z-height) / segment.length))
            goal = out * sqrt(1-slope*slope) + DOWN*slope
            ground = (_frame(goal, DOWN) @ _frame(segment, bend).transposed()).to_quaternion()
            contact += goal*segment.length
            curl = .1 * sin(s.phase - k * .46 + side*.7)
            air = Quaternion(d.cross(bend), curl + .12*index)
            rotation = palm @ (foot.inverted() @ ground).slerp(air, fold)
            m[bone] = _transform(a, start, rotation)
            start = m[bone] @ b


def pose(s, m):
    for (kind, side), (joints, _, digits) in legs.items():
        fore = kind == "Fore"
        prefix = _prefix(kind, side)
        parent = m[ROOT[kind]]
        base = parent @ joints[0]
        sweep, lift, roll = _step(s, fore, side)
        # Ground support is in model space, independent of the shoulder bob.
        heel = V((side*(1.28 if fore else 1.09), -.45 if fore else 3.72, .355 if fore else .18))
        heel += V((side*.16*lift, sweep, .54*lift))
        foot = Quaternion((1,0,0), (1.49 if fore else -1.13) + .15*roll)
        if fore:
            end = heel
            pole = V((.50*side, 1., 0))
        else:
            # The rear metatarsal tilts towards the hips as the leg reaches.
            y = .51 - .24*sweep + .15*lift
            shank = (joints[3] - joints[2]).length
            end = heel + V((0, y, sqrt(shank*shank - y*y)))
            pole = V((.52*side, -1., 0))
        middle = _bend(base, end, (joints[1]-joints[0]).length, (joints[2]-joints[1]).length, pole)
        targets = [base, middle, end, heel]
        names = [prefix + part for part in PARTS[kind]]
        # Delay flexion until the body has lifted clear. The rear knees
        # extend below their planted level on the way into the flying pose.
        fold = s.air**2 if not fore else s.air
        pivot = base
        for i, name in enumerate(names):
            a, b = joints[i:i+2]
            ground = foot if i == len(names)-1 else (b-a).rotation_difference(targets[i+1]-targets[i])
            # As pressure leaves the pads the limbs slacken, then trail the
            # chest with successively greater lag towards each set of talons.
            lag = sin(s.phase - .51*i - (.31 if fore else .76) + .18*side)
            tuck = ((.08, .26, .55) if fore else (.16, -.18, .37, .14))[i]
            air = parent.to_quaternion() @ Quaternion((1,0,0), tuck + (.06+.039*i)*lag)
            rotation = ground.slerp(air, fold)
            m[name] = _transform(a, pivot, rotation)
            pivot = m[name] @ b
        _digits(s, m, prefix, names[-1], digits, side, lift, roll, heel, foot, joints[-2], fold)
