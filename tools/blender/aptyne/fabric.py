"""Tileable linen and hemp for the Aptyne robe. One UV tile spans 36 cm."""

from math import tau

import bpy
import numpy as np


TILE = 0.36
# Linear glTF base-color factors. Share one woven pair across all dyed panels.
DYES = {
    "cloth":   (.199, .182, .176),
    "lining":  (.098, .079, .071),
    "hem":     (.311, .264, .211),
    "frayed":  (.416, .358, .291),
    "disc":    (.047, .039, .035),
    "rope":    (.364, .265, .177),
    "thread":  (.917, .765, .575),
}


def _noise(rng, size, nx, ny):
    """Periodic anisotropic noise for yarn slubs and uneven dye."""
    grid = rng.uniform(-1, 1, (ny, nx)).astype('f')

    def sample(data, count):
        coord = np.arange(size, dtype='f') * (count / size)
        i = coord.astype('i')
        f = coord - i.astype('f')
        f = f * f * (3 - 2 * f)
        return data[:, i] * (1 - f) + data[:, (i + 1) % count] * f

    return sample(sample(grid, nx).T, ny).T


def _yarn(rope):
    rng = np.random.default_rng(1229 if rope else 1228)
    size = 512 if rope else 1024
    row = np.arange(size, dtype='f') / size
    u, v = row[None, :], row[:, None]

    def noise(x, y=None):
        return _noise(rng, size, x, y or x)

    grain = noise(size)
    dust = .54 * noise(7) + .31 * noise(17) + .21 * noise(49) + .16 * noise(101)
    if rope:
        # Individual lengths are already braided in the mesh. Twist the
        # smaller fibers in the reverse direction inside each length.
        helix = u * 42 + v * 83 + .12 * noise(18) + .05 * noise(61)
        ply = np.cos(tau * helix)
        strand = np.cos(tau * (helix * 2 + .16 * noise(23)))
        height = .39 * ply + .09 * strand + .086 * grain
        tone = .718 + .079 * ply + .042 * strand + .087 * dust + .087 * grain
    else:
        # Alternating picks rise over and dip under the warp. Each thread
        # wanders sideways a little and has a different thickness and dye.
        x = 122 * u + .28 * noise(10) + .102 * noise(91, 23) + .041 * noise(182, 48)
        y = 110 * v + .31 * noise(12) + .102 * noise(26, 88) + .048 * noise(47, 166)
        warp = np.abs(np.cos(np.pi * x))
        pick = np.abs(np.cos(np.pi * y))
        over = .5 + .5 * np.cos(np.pi * x) * np.cos(np.pi * y)
        nap = np.maximum(warp * (.3 + .7 * over), pick * (1 - .7 * over))
        slub = over * noise(149, 13) + (1 - over) * noise(13, 158)
        fiber = over * noise(515, 89) + (1 - over) * noise(89, 515)
        # Patches of disrupted weave expose paler loose ends.
        wear = np.clip(2.1 * (dust + .3 * noise(207) - .34), 0, 1)
        height = 1.27 * nap + .21 * slub + .14 * fiber + .071 * grain + .22 * wear
        tone = (.57 + .29 * (nap - .6) + .108 * slub + .079 * fiber
                + .068 * grain + .112 * dust + wear * (.127 + .19 * grain))

    dx, dy = [np.roll(height, 1, axis) - np.roll(height, -1, axis) for axis in (1, 0)]
    z = 1 / np.sqrt(dx * dx + dy * dy + 1)
    normal = .5 + .5 * np.stack((dx * z, dy * z, z), axis=-1)
    color = np.stack((tone + .027 * dust, tone, tone - .043 * dust), axis=-1)
    return color, normal


def _swatch(rope):
    label = "Aptyne hemp" if rope else "Aptyne linen"
    names = (label + " fibers", label + " normal")
    if names[0] not in bpy.data.images:
        for i, pixels in enumerate(_yarn(rope)):
            n = pixels.shape[0]
            image = bpy.data.images.new(names[i], n, n, alpha=False, is_data=bool(i))
            rgba = np.ones((n, n, 4), dtype='f')
            rgba[..., :3] = pixels.clip(0, 1)
            image.pixels.foreach_set(rgba.ravel())
            image.update()
            image.pack()
    return [bpy.data.images[name] for name in names]


def material(kind="cloth"):
    name = "Aptyne | Robe " + kind
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = False
    tree = mat.node_tree
    surf = tree.nodes["Principled BSDF"]
    surf.inputs["Roughness"].default_value = .86
    surf.inputs["Specular IOR Level"].default_value = .29
    dye = tree.nodes.new("ShaderNodeMix")
    dye.location = (-510, 360)
    dye.data_type = 'RGBA'
    dye.blend_type = 'MULTIPLY'
    dye.inputs[0].default_value = 1
    dye.inputs[7].default_value = (*DYES[kind], 1)
    tree.links.new(dye.outputs[2], surf.inputs["Base Color"])
    bump = tree.nodes.new("ShaderNodeNormalMap")
    bump.location = (-510, -140)
    tree.links.new(bump.outputs["Normal"], surf.inputs["Normal"])
    for i, image in enumerate(_swatch(kind in ("rope", "thread"))):
        tex = tree.nodes.new("ShaderNodeTexImage")
        tex.location = (-900, 360 - 500 * i)
        tex.image = image
        tree.links.new(tex.outputs["Color"], bump.inputs["Color"] if i else dye.inputs[6])
    return mat


def build():
    return {kind: material(kind) for kind in DYES}


def map_uv(obj):
    """Fallback projection for small ornaments without tailored UVs."""
    mesh = obj.data
    if mesh.uv_layers.active:
        return
    layer = mesh.uv_layers.new(name="Weave")
    for face in mesh.polygons:
        axis = max(range(3), key=lambda i: abs(face.normal[i]))
        a, b = ((1, 2), (0, 2), (0, 1))[axis]
        for i in face.loop_indices:
            p = mesh.vertices[mesh.loops[i].vertex_index].co
            layer.data[i].uv = (p[a] / TILE, p[b] / TILE)
