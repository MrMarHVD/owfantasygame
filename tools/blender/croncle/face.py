"""A continuous, hollow-eyed sculpt. The light comes from the walls of the socket itself."""

import bpy
from math import sin, cos, exp, pi
import numpy as np
from mathutils import Vector as V

PROFILE = [
    (2.035, 0.001, -0.112, 0.003),
    (2.042, 0.032, -0.107, 0.052),
    (2.057, 0.049, -0.097, 0.074),
    (2.081, 0.063, -0.091, 0.085),
    (2.118, 0.075, -0.075, 0.101),
    (2.158, 0.084, -0.067, 0.11),
    (2.196, 0.094, -0.061, 0.119),
    (2.24, 0.094, -0.063, 0.122),
    (2.291, 0.093, -0.061, 0.122),
    (2.333, 0.083, -0.059, 0.112),
    (2.367, 0.055, -0.062, 0.075),
    (2.381, 0.001, -0.071, 0.003),
]
MOUTH = 2.109
EYE = 2.218


def orbit(x, z):
    dx = (abs(x) - 0.043) / 0.032
    dz = (z - EYE - 0.006 * dx + 0.003 * dx**2) / 0.0215
    return (abs(dx) ** 2.25 + abs(dz) ** 2.25) ** (1 / 2.25)


def surface(m):
    # Bake an emission mask in the sculpture's own angular UVs. Leave the
    # depths dark and pool violet light along the inner orbital ridge.
    n = 1024
    u = (np.arange(n)[None, :] + 0.5) / n
    z = PROFILE[0][0] + (PROFILE[-1][0] - PROFILE[0][0]) * (np.arange(n)[:, None] + 0.5) / n
    x = 0.094 * np.sin((u - 0.5) * 2 * pi)
    radius = orbit(x, z)
    # A diffuse pool low in each cavity leaves the top wall black.
    h = (EYE - z + 0.005 * (abs(x) - 0.043) / 0.032) / 0.0215
    light = np.exp(-(((h - 0.41) / 0.33) ** 2)) * np.exp(-((radius / 0.75) ** 6)) * (abs(u - 0.5) < 0.22)
    rgb = light[..., None] * np.array([0.55, 0.058, 1.0])
    pixels = np.ones((n, n, 4), dtype="f")
    pixels[:, :, :3] = np.minimum(rgb, 1)
    image = bpy.data.images.new("Violet hollows", n, n, alpha=False, is_data=True)
    image.pixels.foreach_set(pixels.ravel())
    image.update()
    image.pack()
    mat = m.copy()
    mat.name = "Croncle | Graphite"
    nt = mat.node_tree
    surf = nt.nodes["Principled BSDF"]
    glaze = nt.nodes.new("ShaderNodeTexImage")
    glaze.image = image
    nt.links.new(glaze.outputs[0], surf.inputs["Emission Color"])
    surf.inputs["Emission Strength"].default_value = 2.8
    surf.inputs["Specular IOR Level"].default_value = 0.29
    # Keep the hide's roughness map so fine fissures remain matte while
    # the raised edges pick up the violet glow under the hood.
    for node in nt.nodes:
        if node.type == "NORMAL_MAP":
            node.inputs["Strength"].default_value = 0.70
        if node.type == "MIX":
            node.inputs[7].default_value = (0.77, 0.78, 0.85, 1)
    # Bake the shadow inside the actual cavities, including the incised mouth.
    for node in nt.nodes:
        if node.type == "TEX_IMAGE" and "Obsidian" in node.image.name:
            skin = np.empty(n * n * 4, dtype="f")
            node.image.pixels.foreach_get(skin)
            skin = skin.reshape(n, n, 4)
            # A second, smaller grain is baked into the same colour map to
            # break up smooth areas between the large scales at close range.
            repeat = (np.arange(n) * 4) % n
            grain = skin[repeat[:, None], repeat, 1]
            mottling = np.clip(1 + 4.6 * (grain - grain.mean()), 0.66, 1.26)
            skin[:, :, :3] = (skin[:, :, :3] * 0.64 + 0.005) * mottling[..., None]
            shadow = np.maximum(
                np.exp(-((radius / 1.1) ** 10)), np.exp(-(((z - MOUTH) / 0.0015) ** 2) - (x / 0.047) ** 10)
            )
            skin[:, :, :3] *= 1 - 0.99 * shadow[..., None]
            face_map = bpy.data.images.new("Graphite", n, n, alpha=False)
            face_map.pixels.foreach_set(skin.ravel())
            face_map.update()
            face_map.pack()
            node.image = face_map
    return mat


def relief(x, z, radius):
    """Submillimetre folds in the hide, with a clear margin at eyes and mouth."""
    # Uneven banks beyond each socket flatten toward the centre of the face.
    temple = exp(-(((radius - 1.68) / 0.54) ** 2))
    drift = 0.58 * sin(106 * x + 42 * z) + 0.33 * sin(148 * z - 41 * x)
    ripples = temple * sin(9.6 * radius + drift)
    # Grain fans outward over the cheek, curving inwards below the jaw.
    jaw = exp(-(((z - 2.139) / 0.069) ** 2) - ((abs(x) - 0.047) / 0.034) ** 2)
    fan = jaw * sin(362 * x + 2.8 * sin(36 * x) * cos(29 * z) + drift)
    lip = exp(-(((z - MOUTH) / 0.01) ** 2) - (x / 0.048) ** 8)
    return (1.0 - lip) * (0.00071 * ripples + 0.00065 * fan)


def sculpt(source):
    angles = (
        [-pi + i * pi / 64 for i in range(33)]
        + [(i / 120 - 0.5) * pi for i in range(121)]
        + [pi / 2 + i * pi / 64 for i in range(1, 33)]
    )
    zvalues = sorted(
        set(
            np.linspace(PROFILE[0][0], PROFILE[-1][0], 99).tolist() + [MOUTH + x * 0.0011 for x in range(-5, 6)]
        )
    )
    verts, uvs, faces = [], [], []
    for j, z in enumerate(zvalues):
        i = min(len(PROFILE) - 2, sum(1 for row in PROFILE if row[0] <= z) - 1)
        a, b, c, d = [V(PROFILE[min(max(0, k), len(PROFILE) - 1)]) for k in (i - 1, i, i + 1, i + 2)]
        t = (z - b[0]) / (c[0] - b[0])
        _, w, y0, depth = b + 0.5 * t * ((c - a) + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)))
        for k, angle in enumerate(angles):
            x = w * sin(angle)
            y = y0 - depth * cos(angle)
            if abs(angle) < pi / 2:
                # Broad, nearly flat midface with a slight transition at the temples.
                y -= 0.022 * sin(angle * 2) ** 2 * min(1, w / 0.058)
                r = orbit(x, z)
                y += 0.031 * exp(-0.76 * r**4) - 0.0038 * exp(-(((r - 1.17) / 0.197) ** 2))
                y -= 0.004 * exp(-(((abs(x) - 0.058) / 0.024) ** 2) - ((z - 2.174) / 0.023) ** 2)
                y += 0.009 * exp(-(((abs(x) - 0.056) / 0.019) ** 2) - ((z - 2.139) / 0.035) ** 2)
                lip = exp(-((x / 0.047) ** 10))
                y += lip * (
                    0.009 * exp(-(((z - MOUTH) / 0.00175) ** 2))
                    - 0.0017 * exp(-(((abs(z - MOUTH) - 0.004) / 0.004) ** 2))
                )
                y -= relief(x, z, r) * cos(angle)
                y -= 0.003 * exp(-(((z - 2.076) / 0.011) ** 2) - (x / 0.036) ** 2)
            verts.append((x, y, z))
            uvs.append((angle / (pi * 2) + 0.5, (z - zvalues[0]) / (zvalues[-1] - zvalues[0])))
            if j and k:
                a0 = len(verts) - 1
                n = len(angles)
                faces.append((a0 - n - 1, a0 - n, a0, a0 - 1))
    mesh = bpy.data.meshes.new("Hollows")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(surface(source))
    uv = mesh.uv_layers.new()
    for poly in mesh.polygons:
        poly.use_smooth = True
        for i in poly.loop_indices:
            uv.data[i].uv = uvs[mesh.loops[i].vertex_index]
    mesh.update()
    obj = bpy.data.objects.new("Croncle • Face", mesh)
    bpy.context.scene.collection.objects.link(obj)
