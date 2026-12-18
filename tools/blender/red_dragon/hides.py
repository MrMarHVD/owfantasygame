"""Baked glTF materials for the red dragon, including the wing's leading-to-trailing gradient."""

from math import tau
from pathlib import Path
import sys

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from aptyne.fabric import _noise
from aptyne.hide import _cells


def _tile(seed, n=1024):
    rng = np.random.default_rng(seed)
    axis = np.arange(n, dtype='f') / n

    def noise(x, y=None):
        return _noise(rng, n, x, y or x)

    return rng, axis[None, :], axis[:, None], noise


def _mix(a, b, blend):
    a, b = np.asarray(a, dtype='f'), np.asarray(b, dtype='f')
    return a + (b - a) * blend.clip(0, 1)[..., None]


def _rgb(r, g, b):
    return np.stack((r, g, b), axis=-1)


def _weathering(u, v, noise):
    """Mineral deposits and short, tapered gashes crossing the grain of the plates."""
    dust = .58 * noise(7) + .43 * noise(28) + .28 * noise(121) + .19 * noise(434)
    soot = ((dust - .11) * 1.6).clip(0, 1)
    drag = .038 * noise(6, 9) + .02 * noise(27) + .009 * noise(131)
    healed, cut = 0, 0
    # Integer slopes allow the grooves to wrap continuously at tile boundaries.
    for a, b in [(2, -3), (3, 1), (2, 1)]:
        length = (2.4 * noise(11, 7) - .36).clip(0, 1)
        line = abs((a * u + b * v + drag + .5) % 1 - .5)
        distance = line / (.023 * length + .004)
        cut += length * np.exp(-3.6 * distance ** 2)
        healed += length * np.exp(-5 * (distance - .85) ** 2)
    return soot, cut, healed


def _scales():
    """Find the visible plate between two staggered, overlapping rows."""
    rng, u, v, noise = _tile(2101)
    x = u * 13 + .34 * noise(5) + .135 * noise(13) + .056 * noise(39) + .018 * noise(172)
    y = v * 12 + .37 * noise(7) + .16 * noise(14) + .058 * noise(32) + .024 * noise(95)

    def outline(row):
        lateral = abs((x + .5 * row) % 1 - .5) * 2
        return row + .42 - .84 * lateral ** 1.54

    # The valleys between tips can expose the second row beyond the floor.
    row = np.floor(y)
    for _ in range(2):
        row += outline(row) < y
    col = x + .5 * (row % 2)
    span = abs(col % 1 - .5) * 2
    base = y - outline(row - 1)
    tip = outline(row) - y
    edge = np.minimum(np.minimum(base, tip), .65 * (1 - span))
    tone = rng.uniform(-1, 1, (12, 13)).astype('f')[row.astype('i') % 12, np.floor(col).astype('i') % 13]

    gap = np.exp(-31 * edge)
    bevel = np.exp(-((edge - .082) * 19) ** 2)
    shadow = np.exp(-6.3 * base)
    keel = np.exp(-span * 5)
    patina = .65 * noise(4) + .43 * noise(19) + .25 * noise(62) + .39 * tone
    chip = np.maximum(0, noise(141) + .5 * noise(342) - .52)
    groove, dome = _cells(rng, x / 13, y / 12, 67, 62)
    texture = .15 * noise(347) + .28 * noise(217, 48) - .56 * np.exp(-8 * groove) - .31 * dome
    soot, cut, lip = _weathering(u, v, noise)
    height = (3.5 - 3.4 * gap - 2.3 * span ** 2 - 2 * shadow + .76 * bevel
              + 1.24 * keel + texture - 1.18 * chip - 1.75 * cut + .85 * lip)
    warmth = .53 * patina + .57 * bevel + .26 * keel + .18 * texture
    light = 1 + .26 * patina + .20 * texture - .55 * gap - .27 * shadow - .28 * chip - .36 * soot
    color = _rgb(177 + 42 * warmth, 26 + 42 * warmth, 25 + 20 * warmth) * light[..., None]
    color = _mix(color, [39, 13, 18], .83 * cut)
    color = _mix(color, [237, 146, 94], .53 * lip)
    rough = .48 + .24 * gap + .1 * shadow - .136 * bevel + .082 * patina + .12 * soot
    return _maps("Scales", color, height, rough)


def _horn():
    """Transverse growth rings cross lengthwise horn fibres."""
    rng, u, v, noise = _tile(578)
    grain = .44 * noise(57, 5) + .36 * noise(133, 7) + .24 * noise(373, 32)
    t = v + .021 * noise(4, 5) + .012 * grain
    ridges = (.5 + .5 * np.cos(tau * (14 * t + .18 * noise(3, 9)))) ** 3
    cracks = np.maximum(0, .62 * noise(83, 8) + .44 * noise(13, 20) - .43)
    worn = (1 - v) ** 1.45
    bone = _mix([40, 18, 24], [134, 81, 47], t * 2.15)
    bone = _mix(bone, [246, 217, 162], (t - .50) * 1.68)
    color = bone * (1 + .34 * grain - .94 * cracks - .41 * worn * ridges)[..., None]
    height = 1.34 * grain - 5 * cracks - 4.9 * worn * ridges + .053 * noise(424)
    return _maps("Horn", color, height, .42 - .14 * v + .14 * cracks + .11 * grain, axis=0)


def _scute():
    rng, u, v, noise = _tile(927)
    # Bladed armour, with shallow breaks in a finely striated keratin surface.
    x = u + .023 * noise(8, 3) + .005 * noise(33, 12)
    y = v + .024 * noise(6, 7) + .004 * noise(51)
    lip, radius = _cells(rng, x, y, 28, 13)
    line = np.exp(-10 * lip)
    grain = .56 * noise(110, 24) + .33 * noise(230, 39) + .21 * noise(443)
    soot, cut, healed = _weathering(u, v, noise)
    stain = (.54 * noise(4) + .35 * noise(13) + .35 * grain - .56 * line
             - .27 * radius - 1.2 * soot - 1.6 * cut + .74 * healed)
    height = (1.16 * grain - 2.1 * radius - 1.3 * line + 1.1 * noise(19)
              - 2.6 * cut + .75 * healed - .41 * soot)
    color = _rgb(221 + 76 * stain, 211 + 82 * stain, 196 + 95 * stain)
    return _maps("Scute", color, height, .48 + .15 * line + .11 * grain + .18 * soot)


def _wing():
    """U runs outward from the wrist. V runs across the sail, from one rib to another."""
    rng, u, v, noise = _tile(814)
    ripple = .56 * noise(15, 22) + .37 * noise(48, 58) + .22 * noise(95, 130)
    x = u + .027 * noise(9, 8) + .014 * ripple
    y = v + .044 * noise(4, 7) + .008 * ripple
    edge = np.minimum(v, 1 - v)
    rib = np.exp(-16 * edge)
    smoke = .62 * noise(6, 4) + .41 * ripple + .28 * noise(135, 322)
    # Burnt margins creep inland along the radial tension lines.
    abrasion = .31 * noise(12, 68) + .29 * noise(27, 112) + .16 * noise(113, 302)
    scorch = (.066 * noise(3, 8) + .14 * abrasion - .093 * smoke)
    ash = ((x + scorch - .57) * 3.3).clip(0, 1)
    char = (.46 * rib + ash ** 1.7 * (.92 - .27 * rib)).clip(0, 1)

    # Primary vessels and the much finer network stretched between them.
    crease, _ = _cells(rng, x, y, 7, 14)
    thread, _ = _cells(rng, x, y, 26, 48)
    vessels = np.exp(-32 * crease) * (.62 + .37 * noise(10))
    capillary = np.exp(-12 * thread) * (.49 + .43 * noise(27))
    pleat = np.cos(tau * (y * 23 + .26 * noise(8, 31)))
    crease_light = .64 * noise(33, 102) + .23 * noise(178, 330) + .22 * noise(435)
    burn = .55 + .48 * smoke + .20 * np.sin(tau * (u * 1.65 + v * .36)) + .13 * crease_light
    skin = _mix([122, 13, 25], [222, 38, 24], burn * 1.18)
    skin = _mix(skin, [255, 101, 32], 2.3 * (burn - .63))
    skin = _mix(skin, [94, 22, 32], ash)
    skin = _mix(skin, [44, 17, 26], char * (1 - .72 * abrasion))
    shade = (1 - .24 * rib - .24 * vessels - .12 * capillary + .026 * pleat
             + .11 * crease_light + .11 * smoke + .17 * abrasion)
    height = (1.59 * vessels + .76 * capillary + 1.27 * pleat * (.18 + rib)
              + .44 * crease_light + 1.6 * ripple + .8 * smoke + .97 * ash * abrasion)
    return _maps("Sails", skin * shade[..., None], height, .72 + .11 * smoke + .10 * ash, axis=1)


def _pack(name, rgb, linear):
    n = rgb.shape[0]
    image = bpy.data.images.new("Dragon " + name, n, n, alpha=False, is_data=linear)
    rgba = np.ones((n, n, 4), dtype='f')
    rgba[..., :3] = rgb.clip(0, 1)
    image.pixels.foreach_set(rgba.ravel())
    image.update()
    image.pack()
    return image


def _maps(name, color, height, rough, axis=None):
    # Use a one-sided gradient where a unique panel ends, periodic differences elsewhere.
    normals = []
    for dim in (1, 0):
        if axis == dim:
            normals.append(-np.gradient(height, axis=dim))
        else:
            normals.append((np.roll(height, 1, dim) - np.roll(height, -1, dim)) * .5)
    dx, dy = normals
    z = 1 / np.sqrt(1 + dx * dx + dy * dy)
    normal = .5 + .5 * _rgb(dx * z, dy * z, z)
    m = rough.shape[0] // 2
    rough = rough.reshape(m, 2, m, 2).mean(axis=(1, 3))
    orm = _rgb(np.ones_like(rough), rough, np.zeros_like(rough))
    return (_pack(name, color / 255, False), _pack(name + " Relief", normal, True),
            _pack(name + " Wear", orm, True))


def _material(name, images, tint=None):
    mat = bpy.data.materials.new("Dragon | " + name)
    mat.use_nodes = True
    mat.use_backface_culling = False
    tree = mat.node_tree
    surf = tree.nodes["Principled BSDF"]

    def link(node_type, y, image):
        tex = tree.nodes.new("ShaderNodeTexImage")
        tex.location = (-900, y)
        tex.image = image
        node = tree.nodes.new(node_type)
        node.location = (-560, y)
        return tex.outputs["Color"], node

    base = tree.nodes.new("ShaderNodeTexImage")
    base.location = (-900, 390)
    base.image = images[0]
    color = base.outputs["Color"]
    if tint:
        mix = tree.nodes.new("ShaderNodeMix")
        mix.location = (-560, 390)
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1
        mix.inputs[7].default_value = (*tint, 1)
        tree.links.new(color, mix.inputs[6])
        color = mix.outputs[2]
    tree.links.new(color, surf.inputs["Base Color"])
    normal, bump = link("ShaderNodeNormalMap", -330, images[1])
    tree.links.new(normal, bump.inputs["Color"])
    tree.links.new(bump.outputs["Normal"], surf.inputs["Normal"])
    orm, split = link("ShaderNodeSeparateColor", 0, images[2])
    tree.links.new(orm, split.inputs["Color"])
    tree.links.new(split.outputs["Green"], surf.inputs["Roughness"])
    return mat


def generate():
    plates = _scute()
    return {
        "skin": _material("Cinnabar", _scales()),
        "plate": _material("Vermilion", plates, (.88, .047, .034)),
        "ridge": _material("Ox blood", plates, (.211, .017, .023)),
        "belly": _material("Ochre", plates, (.81, .39, .123)),
        "web": _material("Fin", plates, (.5, .022, .034)),
        "wing": _material("Sails", _wing()),
        "horn": _material("Horn", _horn()),
    }
