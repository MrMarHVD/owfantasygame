"""Sculpt and pose the CC0 MakeHuman-based player mesh in Blender metres."""

import json
import struct
from pathlib import Path

import numpy as np

PLAYER = Path(__file__).resolve().parents[3] / "assets/models/player"


def _source():
    """Read just the continuous skin, without importing any game materials."""
    with (PLAYER / "player_male_detail.glb").open("rb") as model:
        model.seek(12)
        size, _ = struct.unpack("<II", model.read(8))
        gltf = json.loads(model.read(size))
        model.read(8)
        blob = model.read()
    skin = next(m for m in gltf["meshes"] if m["name"] == "skin__body")["primitives"][0]

    def matrix(key, dtype, width):
        accessor = gltf["accessors"][key]
        view = gltf["bufferViews"][accessor["bufferView"]]
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return np.frombuffer(blob, dtype, accessor["count"] * width, offset).reshape(-1, width)

    verts = matrix(skin["attributes"]["POSITION"], "<f4", 3).astype(float)
    faces = matrix(skin["indices"], "<u4", 1).reshape(-1, 3)
    # Leave enough of the neck to join the new throat.
    faces = faces[(verts[faces, 1] < 1.574).all(axis=1)]
    indices, remap = np.unique(faces.reshape(-1), return_inverse=True)
    return verts[indices], remap.reshape(-1, 3)


def _ramp(v, lo, hi):
    u = np.clip((v - lo) / (hi - lo), 0, 1)
    return u * u * (3 - 2 * u)


def _g(d, spread):
    return np.exp(-np.square(d / spread))


def _pose(verts):
    side = np.sign(verts[:, 0])
    x, z, d = verts.T
    x = abs(x)
    # The existing figure supplies the ratios of limbs, hands, feet and torso.
    # Keep a little slack at the belt and collar of the fitted garments.
    leg = _ramp(z, 0.99, 0.7)
    width = np.interp(
        z,
        [0, 0.55, 0.84, 0.98, 1.15, 1.215, 1.31, 1.4, 1.52],
        [1.00, 1, 0.935, 0.895, 0.935, 0.968, 0.961, 0.97, 0.985],
    )
    shift = np.interp(
        z,
        [0, 0.56, 0.89, 1.01, 1.21, 1.38, 1.49, 1.55],
        [0.019, -0.014, 0.01, 0.018, 0.008, -0.002, -0.012, -0.024],
    )
    X = x * width - 0.031 * _ramp(z, 0.92, 0.14)
    Y = shift - d * (1 - 0.08 * _g(z - 1.158, 0.13))
    Z = z * 1.11 - 0.000635
    # Turn the toes out slightly and set one foot just ahead of the other.
    turn = 0.146 * _ramp(z, 0.39, 0.11)
    X += (d - 0.015) * np.sin(turn) + 0.005 * _g(z - 0.49, 0.24)
    Y += (x - 0.196) * np.sin(turn) + side * (0.049 * leg + 0.009 * _g(z - 0.48, 0.26))
    # Ease the collar into the base of the neck.
    neck = _ramp(z, 1.50, 1.56) * _ramp(x, 0.16, 0.065)
    X = X * (1 - neck) + x * 0.93 * neck
    Y = Y * (1 - neck) + (-0.035 - 0.88 * (d - 0.026)) * neck
    Z += 0.042 * _ramp(z, 1.53, 1.614) * neck

    # Bend in the upper arm's local frame. Interpolate across the armpit
    # and elbow to preserve the side of the chest.
    arm = _ramp(x, 0.161 + 0.25 * np.maximum(1.346 - z, 0), 0.256 + 0.5 * np.maximum(1.346 - z, 0))
    arm *= _ramp(x, 0.165, 0.23)
    along = 0.66 * (x - 0.218) - 0.751 * (z - 1.451)
    outward = 0.751 * (x - 0.218) + 0.66 * (z - 1.451)
    elbow = _ramp(along, 0.19, 0.345)
    palm = _ramp(along, 0.312, 0.609)
    width = 1.017 - 0.035 * _g(along - 0.238, 0.085) + 0.016 * _g(along - 0.36, 0.066)
    # Retain the hand and digit lengths from the anatomical source.
    length = along * 1.11
    out = outward * width + 0.009 * palm
    # Rotate the back of the hand forward as the radius crosses the ulna.
    depth = (d - 0.024) * width
    twist = palm * (0.622 + side * 0.042)
    out, depth = (
        out * np.cos(twist) - depth * np.sin(twist),
        out * np.sin(twist) + depth * np.cos(twist),
    )
    fore = 0.214 + side * 0.048
    bend = np.maximum(length - 0.308, 0)
    a = length - (1 - np.cos(fore)) * bend - np.sin(fore) * elbow * depth
    dz = depth * (1 - elbow * (1 - np.cos(fore))) + bend * np.sin(fore)
    angle = 0.207 - 0.012 * side
    ax = 0.217 + np.sin(angle) * a + np.cos(angle) * out
    ay = -0.038 - dz + 0.026 * np.sin(np.minimum(along / 0.31, 1) * 3.14)
    az = 1.606 - np.cos(angle) * a + np.sin(angle) * out
    return np.stack(
        [side * (X * (1 - arm) + ax * arm), Y * (1 - arm) + ay * arm, Z * (1 - arm) + az * arm], axis=1
    )


def _anatomy(mesh):
    """Model shallow muscle contours, following the anatomical landmarks."""
    points = np.empty(3 * len(mesh.vertices), dtype=np.float32)
    mesh.vertices.foreach_get("co", points)
    pos = points.reshape(-1, 3)
    side = np.sign(pos[:, 0])
    x, y, z = np.abs(pos[:, 0]), pos[:, 1].copy(), pos[:, 2].copy()
    arm_edge = np.interp(z, [0.8, 1.25, 1.42, 1.5, 1.62], [0.26, 0.20, 0.19, 0.219, 0.242])
    torso = _ramp(x, arm_edge + 0.012, arm_edge - 0.020) * _ramp(z, 1.125, 1.22)
    front = torso * _ramp(y, -0.016, -0.092)
    back = torso * _ramp(y, 0.005, 0.053)
    # Join sloping paired pectorals to a central sternum.
    sternum = 0.004 * _g(x, 0.011) * _g(z - 1.534, 0.102)
    arc = 1.467 + 1.75 * (x - 0.088) ** 2
    pec = 0.021 * _g(z - arc - 0.046, 0.054) - 0.006 * _g(z - arc, 0.012)
    pec *= _ramp(x, 0.002, 0.026) * _ramp(x, 0.194, 0.133)
    clavicle = 1.599 + 0.227 * x + 0.008 * side * _g(x - 0.137, 0.079) - 0.017 * _g(x - 0.031, 0.035)
    collar = 0.014 * _g(z - clavicle, 0.011) * _ramp(x, 0.004, 0.036)
    collar -= 0.011 * _g(z - clavicle - 0.028, 0.018) * _g(x - 0.08, 0.047)
    # Subtle definition along the outer costal arch.
    rib = np.zeros_like(x)
    for i in range(4):
        route = (
            1.442
            - 0.031 * i
            + (0.62 - 0.043 * i) * (x - 0.113)
            + 0.008 * side * _g(x - 0.15, 0.067)
            - 1.9 * (x - 0.093) ** 2
            - 0.011 * _g(x - 0.168, 0.023)
        )
        taper = _g(x - 0.125 + 0.003 * i, 0.051)
        rib += taper * (0.009 * _g(z - route, 0.012) - 0.003 * _g(z - route + 0.013, 0.007))
    abdomen = -0.003 * _g(x, 0.011)
    for i in range(4):
        segment = 1.428 - 0.062 * i + 0.095 * x - 0.004 * side
        abdomen += (0.015 * _g(z - segment, 0.032) - 0.003 * _g(z - segment + 0.028, 0.007)) * _g(
            x - 0.035, 0.032
        )
    abdomen *= _g(z - 1.355, 0.17)
    # Sweep the sides of the belly into a taut flank.
    oblique = 0.011 * _g(x - (0.075 + 0.40 * (z - 1.22)), 0.013) * _g(z - 1.254, 0.078)
    pos[:, 1] -= front * (0.43 * (pec - sternum + collar) + 0.19 * rib + 0.26 * (abdomen + oblique))
    # Paired spinal columns flanking the spinous processes.
    spine = 0.009 * _g(x - 0.035, 0.023) - 0.002 * _g(x, 0.014)
    vertebra = (z - 1.4) * 135.0 - 0.4 * np.sin((z - 1.4) * 17.0)
    spine += 0.007 * _g(x, 0.015) * (0.5 + 0.5 * np.cos(vertebra)) ** 1.3 * _g(z - 1.42, 0.266)
    blade = 0.023 * _g(x - 0.117, 0.056) * _g(z - 1.535, 0.093)
    blade -= 0.009 * _g(x - 0.064 - (z - 1.45) * 0.24, 0.013) * _g(z - 1.512, 0.068)
    pos[:, 1] += back * (0.22 * spine + 0.38 * blade)
    # Tendons run from behind the jaw to the medial clavicle.
    tendon = 0.022 + 0.208 * (z - 1.598)
    pos[:, 1] -= front * 0.005 * _g(x - tendon, 0.010) * _g(z - 1.705, 0.113)
    # Deltoid, biceps, brachioradialis and extensor ridges.
    angle = 0.207 - 0.012 * side
    axis = 0.217 + np.tan(angle) * (1.606 - z)
    off = x - axis
    arm = _ramp(x, arm_edge - 0.02, arm_edge + 0.01) * _ramp(z, 0.99, 1.102)
    fore = 0.214 + side * 0.048
    depth = y + 0.038 + np.maximum(0, 1.296 - z) * np.tan(fore)
    bulge = 0.014 * _g(z - 1.562, 0.066) + 0.008 * _g(z - 1.423, 0.068) + 0.008 * _g(z - 1.210, 0.052)
    pos[:, 0] += 0.42 * side * arm * bulge * np.tanh(off / 0.045)
    pos[:, 1] += 0.48 * arm * np.tanh(depth / 0.044) * (bulge + 0.011 * _g(z - 1.412, 0.068))
    sinew = 0.0
    for i in range(4):
        sinew += 0.0012 * _g(off - (i - 1.5) * 0.017 + (z - 1.13) * 0.081, 0.006)
    pos[:, 1] -= sinew * arm * _g(z - 1.15, 0.128) * _ramp(depth, 0, -0.025)
    # Slope the shin around the raised tibia and leave the knee cap exposed.
    lower = _ramp(z, 0.16, 0.235) * _ramp(z, 0.93, 0.82)
    axis = np.interp(z, [0.2, 0.46, 0.56, 0.72, 0.85], [0.165, 0.145, 0.137, 0.127, 0.12])
    off = x - axis
    leg_front = _ramp(y - side * (0.049 + 0.009 * _g(z - 0.532, 0.288)), 0.00, -0.1)
    patella = 0.018 * _g(z - 0.601, 0.041) * _g(off, 0.037)
    tibia = 0.012 * _g(z - 0.393, 0.157) * _g(off + 0.013, 0.012)
    knee = -0.007 * _g(z - 0.552, 0.012) * _g(off, 0.035)
    sinew = 0.009 * _g(off + 0.021 - 0.09 * (z - 0.691), 0.013) * _g(z - 0.78, 0.16)
    pos[:, 1] -= 0.36 * lower * leg_front * (patella + knee + tibia + sinew)
    mesh.vertices.foreach_set("co", points)
    mesh.update()


def _throat(bm):
    """Continue the throat into the creature's skull instead of the human chin."""
    from math import atan2, cos, sin, tau

    import bmesh

    base = 1.73
    bmesh.ops.bisect_plane(
        bm,
        geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
        plane_co=(0, 0, base),
        plane_no=(0, 0, 1),
        clear_outer=True,
        dist=0.00005,
    )
    bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if v.co.z > base - 0.001], dist=0.0003)
    boundary = [e for e in bm.edges if e.is_boundary]
    # Walk the open loop starting at the back of the neck.
    first = max((v for e in boundary for v in e.verts), key=lambda v: v.co.y)
    rim = [first]
    while len(rim) < len(boundary):
        rim.append(
            next(
                e.other_vert(rim[-1])
                for e in rim[-1].link_edges
                if e.is_boundary and e.other_vert(rim[-1]) not in rim
            )
        )
    if rim[1].co.x > rim[-1].co.x:
        rim = rim[:1] + rim[1:][::-1]
    phase = atan2(-first.co.x, first.co.y + 0.04)
    n = len(rim)
    last = rim
    for i in range(1, 15):
        t = i / 14
        r = 0.057 + 0.006 * t * t
        ring = []
        for j, v in enumerate(rim):
            angle = phase + tau * j / n
            u = 1 - (1 - t) ** 5
            ring.append(
                bm.verts.new(
                    (
                        v.co.x * (1 - u) - r * sin(angle) * u,
                        v.co.y * (1 - u) + (r * cos(angle) - 0.035) * u,
                        base + 0.105 * t,
                    )
                )
            )
        for j in range(n):
            bm.faces.new((last[j - 1], last[j], ring[j], ring[j - 1]))
        last = ring
    bm.faces.new(last)


def _hide(skin):
    import bmesh
    import bpy

    source, faces = _source()
    mesh = bpy.data.meshes.new("Vesper | Hide")
    mesh.from_pydata(_pose(source).tolist(), [], faces.tolist())
    actor = bpy.data.objects.new("Vesper | Sinew", mesh)
    bpy.context.collection.objects.link(actor)
    mesh.materials.append(skin)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.00002)
    _throat(bm)
    detail = [e for e in bm.edges if 1.13 < e.verts[0].co.z < 1.747]
    bmesh.ops.subdivide_edges(bm, edges=detail, cuts=2, use_grid_fill=True, smooth=0.36)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()
    _anatomy(mesh)
    for poly in mesh.polygons:
        poly.use_smooth = True
    return actor


def _nails():
    """Form short, slightly tapering nails on the dorsal side of each digit."""
    from math import cos, sin, tau

    import bpy
    from mathutils import Vector

    joints = json.loads((PLAYER / "player_joints.json").read_text())
    points, faces = [], []
    steps, n = 18, 16
    for member in ("finger", "toe"):
        for limb, side in (("l", 1), ("r", -1)):
            for digit in range(1, 6):
                key = f"{limb}-{member}-{digit}-"
                p = [joints[key + str(i)] for i in range(1, 5) if key + str(i) in joints]
                joint, tip = map(Vector, _pose(np.array(p[-2:])))
                axis = (tip - joint).normalized()
                if member == "toe":
                    length = (0.001, 0.001, 0.004, 0.005, 0.005)[digit - 1]
                    radius = (0.0085, 0.006, 0.005, 0.0045, 0.004)[digit - 1]
                    axis = Vector((0.146 * side, -1, 0)).normalized()
                    out = Vector((0, 0, 1))
                    offset = (0.76, 0.85, 0.92, 1.05, 1.12)[digit - 1] * radius
                else:
                    length = (0.005, 0.005, 0.004, 0.005, 0.005)[digit - 1]
                    radius = (0.0072, 0.006, 0.0062, 0.0058, 0.005)[digit - 1]
                    out = Vector((0.71 * side, -0.7, 0.27))
                    if digit == 1:
                        out = Vector((-0.72 * side, -0.56, 0.3))
                    out = (out - axis * out.dot(axis)).normalized()
                    offset = (0.46, 0.64, 0.91, 1.04, 1.00)[digit - 1] * radius
                bulge = radius * 0.27
                start = tip - axis * radius * 1.95 + out * offset * 0.72
                end = tip + axis * length + out * offset * 0.64
                across = axis.cross(out).normalized()
                base = len(points)
                for t in np.linspace(0, 1, steps + 1):
                    at = start.lerp(end, t) + out * (4 * bulge * t * (1 - t))
                    tangent = end - start + out * (4 * bulge * (1 - 2 * t))
                    radial = across.cross(tangent).normalized()
                    width = radius * (0.075 + 0.925 * (1 - t**3) ** 0.69) * (1 - 0.43 * _g(t, 0.15))
                    height = width * 0.26
                    for k in range(n):
                        angle = tau * k / n
                        ridge = 1 + 0.014 * cos(angle * 4)
                        points.append(
                            at + ridge * (across * sin(angle) * width + radial * cos(angle) * height)
                        )
                    if t > 0:
                        i = len(points) - n
                        for k in range(n):
                            a, b = i + k, i + (k + 1) % n
                            faces.append((a - n, b - n, b, a))
                faces.append(tuple(reversed(range(base, base + n))))
                faces.append(tuple(range(len(points) - n, len(points))))
    keratin = bpy.data.materials.new("Vesper | Keratin")
    keratin.use_nodes = True
    bsdf = keratin.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.138, 0.075, 0.053, 1)
    bsdf.inputs["Roughness"].default_value = 0.28
    mesh = bpy.data.meshes.new("Vesper | Nails")
    mesh.from_pydata(points, [], faces)
    mesh.materials.append(keratin)
    for poly in mesh.polygons:
        poly.use_smooth = True
    nails = bpy.data.objects.new("Vesper | Nails", mesh)
    bpy.context.collection.objects.link(nails)


def build(skin):
    """Create a single closed body surface and the twenty nails."""
    _hide(skin)
    _nails()
