"""Tileable Croncle hides and threadbare linen, baked into the glTF material slots."""

import sys
from pathlib import Path

import bpy
import numpy as np

# Use the same periodic noise kernels and yarn spacing as the other Oreum robes.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from aptyne.fabric import _noise, _yarn
from aptyne.hide import _cells


_SIZE = 1024


def _hide():
    """Bark-like overlapping plates split into smaller, burnished scales."""
    rng = np.random.default_rng(810)
    coord = np.arange(_SIZE, dtype='f') / _SIZE

    def noise(x, y=None):
        return _noise(rng, _SIZE, x, y or x)

    # Warp the longitudinal grooves at several scales. The plate edges
    # share a grain direction with the much finer, interrupted fissures.
    u = (coord[None, :] + .032 * noise(4, 3) + .011 * noise(11, 9)
         + .0035 * noise(38, 27) + .0012 * noise(103, 68))
    v = coord[:, None] + .021 * noise(6) + .0042 * noise(29) + .0011 * noise(132)
    cleft, depth = _cells(rng, u, v, 23, 6)
    split, radius = _cells(rng, u, v, 70, 22)
    grain = noise(418, 195)
    fibre = noise(177, 33)
    streak = noise(79, 9)
    ash = .59 * noise(7, 5) + .41 * noise(19, 11)
    furrow = np.exp(-7.4 * cleft)
    edge = np.exp(-((cleft - .21) * 7.0) ** 2)
    cracks = np.exp(-4.8 * split) * (.71 + .27 * streak)
    chips = np.clip(2 * (.56 * noise(96, 137) + .31 * grain - .27), 0, 1)
    height = (1.29 - 1.14 * depth - 1.46 * furrow + .36 * edge
              - .58 * cracks - .21 * radius + .14 * streak + .12 * fibre
              + .052 * grain - .19 * chips)
    height = (4 * height + sum(np.roll(height, n, axis)
                               for n in (-1, 1) for axis in (0, 1))) / 8
    dx, dy = [(np.roll(height, 1, axis) - np.roll(height, -1, axis)) * 1.24
              for axis in (1, 0)]
    nz = 1 / np.sqrt(1 + dx * dx + dy * dy)
    normal = .5 + .5 * np.stack((dx * nz, dy * nz, nz), axis=-1)
    tone = (1.1 + .24 * ash + .09 * streak + .085 * fibre + .056 * grain
            - .55 * furrow - .37 * cracks + .16 * edge - .19 * chips)
    color = tone[..., None] * np.array([52, 51, 66], dtype='f') / 255
    rough = .52 + .26 * furrow + .19 * cracks - .112 * edge + .10 * ash + .06 * grain
    # Roughness varies more slowly than the micro-normal. Reduce to half resolution.
    rough = rough.reshape(_SIZE // 2, 2, _SIZE // 2, 2).mean(axis=(1, 3))
    orm = np.stack((np.ones_like(rough), rough, np.zeros_like(rough)), axis=-1)
    return color, normal, orm


def _rags():
    """Smoky dye with sun-bleached patches and discoloured warp threads."""
    color, normal = _yarn(False)
    rng = np.random.default_rng(9136)
    n = color.shape[0]
    wear = .34 * _noise(rng, n, 8, 6) + .16 * _noise(rng, n, 32, 16)
    pulled = np.maximum(0, _noise(rng, n, 231, 25) - .4)
    dye = np.array([49, 51, 68], dtype='f') / (255 * .59)
    return color * dye * (1 + wear + .55 * pulled)[..., None], normal


def _pack(label, rgb, linear=True):
    n = rgb.shape[0]
    image = bpy.data.images.new('Croncle ' + label, n, n, alpha=False, is_data=linear)
    pixels = np.ones((n, n, 4), dtype='f')
    pixels[..., :3] = np.clip(rgb, 0, 1)
    image.pixels.foreach_set(pixels.ravel())
    image.update()
    image.pack()
    return image


def _material(name, images, tint=None):
    mat = bpy.data.materials.new("Croncle | " + name)
    mat.use_nodes = True
    mat.use_backface_culling = False
    tree = mat.node_tree
    surf = tree.nodes["Principled BSDF"]

    def texture(i, y):
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = images[i]
        node.location = -910, y
        return node.outputs["Color"]

    base = texture(0, 420)
    if tint:
        # Multiply the albedo in linear space so the ridges and the hide can
        # share every map, using a different glTF baseColorFactor.
        dye = tree.nodes.new("ShaderNodeMix")
        dye.location = -520, 420
        dye.data_type = 'RGBA'
        dye.blend_type = 'MULTIPLY'
        dye.inputs[0].default_value = 1
        dye.inputs[7].default_value = (*tint, 1)
        tree.links.new(base, dye.inputs[6])
        base = dye.outputs[2]
    tree.links.new(base, surf.inputs["Base Color"])
    bump = tree.nodes.new("ShaderNodeNormalMap")
    bump.location = -520, -360
    tree.links.new(texture(1, -360), bump.inputs["Color"])
    tree.links.new(bump.outputs["Normal"], surf.inputs["Normal"])
    if len(images) == 3:
        separate = tree.nodes.new("ShaderNodeSeparateColor")
        separate.location = -520, 0
        tree.links.new(texture(2, 0), separate.inputs["Color"])
        tree.links.new(separate.outputs["Green"], surf.inputs["Roughness"])
    else:
        surf.inputs["Roughness"].default_value = .85
        surf.inputs["Specular IOR Level"].default_value = .28
    return mat


def generate():
    color, normal, orm = _hide()
    hide = (_pack("Obsidian", color, False), _pack("Fissures", normal), _pack("Wear", orm))
    color, normal = _rags()
    cloth = (_pack("Ash linen", color, False), _pack("Fibres", normal))
    return {
        "skin": _material("Charred hide", hide, (.483, .495, .546)),
        "ridge": _material("Burnished ridges", hide),
        "cloth": _material("Rags", cloth),
    }
