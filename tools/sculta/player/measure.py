#!/usr/bin/env python3
"""Measures the generated skin (build/skin.obj) like a tape measure and compares it
with the ANSUR II male means scaled to our 1.80 m stature (reference/MEASUREMENTS.md).

    python3 tools/sculta/player/measure.py

Circumferences are convex-hull perimeters of plane sections (what a tape measures).
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import meshops as mo  # noqa: E402

ANSUR_STATURE = 1756.2
SCALE = 1800.0 / ANSUR_STATURE

# ANSUR II male means in mm (2012 survey, 4082 subjects).
ANSUR = {
    "neck circumference": 397.6, "chest circumference": 1058.7, "waist circumference (omphalion)": 940.6,
    "buttock circumference": 1019.5, "thigh circumference": 625.1, "calf circumference": 392.3,
    "ankle circumference": 229.3, "upper arm circumference (relaxed, ANSUR flexed 358)": 330.0,
    "forearm circumference (relaxed, ANSUR flexed 310)": 285.0, "wrist circumference": 175.9,
    "head breadth": 154.3, "head length": 199.5, "hand length": 193.3, "foot length": 271.2,
}


def load_obj(path):
    positions, faces = [], []
    with open(path) as f:
        for line in f:
            if line.startswith("v "):
                positions.append(tuple(float(t) for t in line.split()[1:4]))
            elif line.startswith("f "):
                faces.append([int(t.split("/")[0]) - 1 for t in line.split()[1:]])
    return positions, faces


def section_points(positions, faces, origin, normal, keep):
    """Intersection points of the mesh edges with a plane, filtered by keep(point)."""
    points = []
    seen = set()
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            key = (min(a, b), max(a, b))
            if key in seen:
                continue
            seen.add(key)
            da = mo.dot(mo.sub(positions[a], origin), normal)
            db = mo.dot(mo.sub(positions[b], origin), normal)
            if (da < 0) != (db < 0):
                p = mo.lerp(positions[a], positions[b], da / (da - db))
                if keep(p):
                    points.append(p)
    return points


def hull_perimeter(points, normal):
    if len(points) < 3:
        return 0.0
    u = mo.normalize(mo.cross(normal, (0.0, 0.0, 1.0) if abs(normal[2]) < 0.9 else (1.0, 0.0, 0.0)))
    v = mo.cross(normal, u)
    pts = sorted(set((round(mo.dot(p, u), 6), round(mo.dot(p, v), 6)) for p in points))

    def turn(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and turn(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and turn(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    hull = lower[:-1] + upper[:-1]
    return sum(math.dist(hull[i], hull[(i + 1) % len(hull)]) for i in range(len(hull)))


def horizontal(positions, faces, z, keep):
    return hull_perimeter(section_points(positions, faces, (0, 0, z), (0, 0, 1), keep), (0, 0, 1))


def extreme_over(fn, lo, hi, steps, pick):
    values = [fn(lo + (hi - lo) * i / steps) for i in range(steps + 1)]
    return pick(v for v in values if v > 0)


def main():
    positions, faces = load_obj(os.path.join(HERE, "build", "skin.obj"))
    joints_godot = json.load(open(os.path.join(HERE, "..", "..", "..", "assets", "models", "player", "player_joints.json")))
    j = {k: (v[0], -v[2], v[1]) for k, v in joints_godot.items()}  # back to Sculta axes
    torso = lambda p: abs(p[0]) < 0.21
    left = lambda p: p[0] > 0.02
    m = {}
    m["neck circumference"] = extreme_over(lambda z: horizontal(positions, faces, z, lambda p: abs(p[0]) < 0.09 and p[1] > -0.09), 1.52, 1.57, 10, min)
    m["chest circumference"] = horizontal(positions, faces, 1291.1 * SCALE / 1000, torso)
    m["waist circumference (omphalion)"] = horizontal(positions, faces, 1056.5 * SCALE / 1000, torso)
    m["buttock circumference"] = extreme_over(lambda z: horizontal(positions, faces, z, torso), 0.86, 0.98, 12, max)
    m["thigh circumference"] = horizontal(positions, faces, 845.9 * SCALE / 1000 - 0.02, left)
    m["calf circumference"] = extreme_over(lambda z: horizontal(positions, faces, z, left), 0.25, 0.42, 17, max)
    m["ankle circumference"] = extreme_over(lambda z: horizontal(positions, faces, z, left), 0.11, 0.17, 6, min)

    def limb(a, b, t, radius):
        origin = mo.lerp(j[a], j[b], t)
        normal = mo.normalize(mo.sub(j[b], j[a]))
        pts = section_points(positions, faces, origin, normal, lambda p: mo.length(mo.sub(p, origin)) < radius)
        return hull_perimeter(pts, normal)

    m["upper arm circumference (relaxed, ANSUR flexed 358)"] = max(limb("l-shoulder", "l-elbow", t, 0.08) for t in (0.4, 0.5, 0.6))
    m["forearm circumference (relaxed, ANSUR flexed 310)"] = max(limb("l-elbow", "l-hand", t, 0.07) for t in (0.15, 0.25, 0.35))
    m["wrist circumference"] = min(limb("l-elbow", "l-hand", t, 0.05) for t in (0.85, 0.9, 0.95))
    head = [p for p in positions if p[2] > j["l-eye"][2] + 0.01]
    m["head breadth"] = max(abs(p[0]) for p in head if p[2] > j["l-eye"][2] + 0.05) * 2
    brow = [p for p in positions if abs(p[2] - (j["l-eye"][2] + 0.03)) < 0.01 and abs(p[0]) < 0.02]
    m["head length"] = max(p[1] for p in brow) - min(p[1] for p in brow)
    arm_dir = mo.normalize(mo.sub(j["l-hand"], j["l-elbow"]))
    m["hand length"] = max(mo.dot(mo.sub(p, j["l-hand"]), arm_dir) for p in positions if p[0] > 0.3)
    foot = [p for p in positions if p[0] > 0.05 and p[2] < 0.06]
    m["foot length"] = max(p[1] for p in foot) - min(p[1] for p in foot)

    print("| Measure | ANSUR II mean x %.3f (mm) | Model (mm) | Diff |" % SCALE)
    print("|---|---|---|---|")
    for name, ref in ANSUR.items():
        target = ref * SCALE
        value = m[name] * 1000
        print(f"| {name} | {target:.0f} | {value:.0f} | {100 * (value - target) / target:+.0f}% |")
    print()
    print("| Landmark height | ANSUR II scaled (mm) | Model joint (mm) |")
    print("|---|---|---|")
    for name, ref, key in [("acromion / shoulder joint", 1440.7, "l-shoulder"),
                           ("hip joint / trochanter", 900.9, "l-upper-leg"), ("knee (mid patella)", 488.4, "l-knee"),
                           ("ankle (lateral malleolus)", 72.9, "l-ankle"), ("eye", 1800 * 0.9375 / SCALE, "l-eye")]:
        print(f"| {name} | {ref * SCALE:.0f} | {j[key][2] * 1000:.0f} |")
    print()
    print("| Segment length | ANSUR II scaled (mm) | Model joints (mm) |")
    print("|---|---|---|")
    for name, ref, a, b in [("upper arm (acromion-radiale ~ shoulder-elbow)", 335.2, "l-shoulder", "l-elbow"),
                            ("forearm (radiale-stylion ~ elbow-wrist)", 267.9, "l-elbow", "l-hand")]:
        print(f"| {name} | {ref * SCALE:.0f} | {mo.length(mo.sub(j[a], j[b])) * 1000:.0f} |")


if __name__ == "__main__":
    main()
