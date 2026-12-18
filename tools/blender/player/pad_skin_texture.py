"""Edge-pads the CC0 MakeHuman skin texture so UV seams don't show.

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        --python tools/blender/player/pad_skin_texture.py

The MakeHuman skin's UV islands sit on a flat background colour; bilinear filtering and
mipmaps blend that background into the island borders, which shows as thin light lines
along the seams (e.g. behind the ear and down the neck). This rasterises the body UV
islands of the base mesh (tools/sculta/player/base/base.obj) into a mask and grows the
island colours outward into the background (iterated masked averaging, 48 px).

In:  tools/sculta/player/base/textures/skin_young_lightskinned_male_diffuse.png (CC0, MakeHuman)
Out: assets/textures/player/skin_albedo.png and face_albedo.png (portrait detail)
Uses bpy only to read the PNG; numpy does the work.
"""
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pngio import write_png  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
SOURCE = os.path.join(ROOT, "tools", "sculta", "player", "base", "textures", "skin_young_lightskinned_male_diffuse.png")
OUT = os.path.join(ROOT, "assets", "textures", "player", "skin_albedo.png")
BASE_OBJ = os.path.join(ROOT, "tools", "sculta", "player", "base", "base.obj")
PADDING = 48


def body_uv_triangles():
    uvs, triangles, group = [], [], None
    with open(BASE_OBJ) as f:
        for line in f:
            if line.startswith("vt "):
                _, u, v = line.split()[:3]
                uvs.append((float(u), float(v)))
            elif line.startswith("g "):
                group = line.split()[1]
            elif line.startswith("f ") and group == "body":
                corners = [int(token.split("/")[1]) - 1 for token in line.split()[1:]]
                for i in range(1, len(corners) - 1):
                    triangles.append((corners[0], corners[i], corners[i + 1]))
    return np.array(uvs), triangles


def island_mask(size):
    uvs, triangles = body_uv_triangles()
    # Image rows run top to bottom; OBJ v runs bottom to top.
    points = np.stack([uvs[:, 0] * size, (1.0 - uvs[:, 1]) * size], axis=1)
    mask = np.zeros((size, size), bool)
    for a, b, c in triangles:
        tri = points[[a, b, c]]
        x0, y0 = np.floor(tri.min(axis=0)).astype(int) - 1
        x1, y1 = np.ceil(tri.max(axis=0)).astype(int) + 1
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        ys, xs = np.mgrid[y0:y1 + 1, x0:x1 + 1]
        px, py = xs + 0.5, ys + 0.5
        (ax, ay), (bx, by), (cx, cy) = tri
        d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(d) < 1e-12:
            continue
        w0 = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / d
        w1 = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / d
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        mask[y0:y1 + 1, x0:x1 + 1] |= inside
    return mask


def portrait(image):
    """Three samples per atlas texel on the face. The atlas has the chin to the right."""
    crop = image[800:1312, 1472:1984]
    size = 1536
    rng = np.random.default_rng(411)
    y, x = np.mgrid[:size, :size].astype(np.float32)
    u, v = 368 + (x + .5) / 12, 200 + (y + .5) / 12

    def sample(data, px, py):
        px = px.clip(0, data.shape[1] - 1.001)
        py = py.clip(0, data.shape[0] - 1.001)
        i, j = px.astype(int), py.astype(int)
        a, b = px - i, py - j
        return ((1 - b) * ((1 - a) * data[j, i] + a * data[j, i + 1])
                + b * ((1 - a) * data[j + 1, i] + a * data[j + 1, i + 1]))

    def noise(step):
        grid = rng.standard_normal((size // step + 2, size // step + 2))
        return sample(grid, x / step, y / step)

    def area(cx, cy, width, height):
        return np.exp(-((u - cx) / width)**2 - ((v - cy) / height)**2)

    # Break up pigmentation across the bridge, temples and upper cheeks.
    cheeks = area(444, 242, 11, 12) + area(444, 286, 11, 12)
    nose = area(445, 264, 10, 7)
    brow = area(407, 264, 17, 29)
    flush = (cheeks + .6 * nose) * (noise(47) * .007 + noise(13) * .004)
    pigment = (cheeks + nose + .5 * brow) * noise(5) * .005
    pores = (cheeks + nose + brow) * np.maximum(noise(2) - 1.0, 0) * .021
    # Sparse, soft-edged freckles of varying radius over the sun-exposed midface.
    freckles = np.zeros_like(x)
    for cx, cy in rng.uniform([0, 0], [size, size], (3900, 2)):
        i, j = int(cx), int(cy)
        box = np.s_[max(j-10, 0):j+11, max(i-10, 0):i+11]
        r2 = (x[box] - cx)**2 + (y[box] - cy)**2
        freckles[box] += rng.uniform(.015, .105) * np.exp(-r2 / rng.uniform(2, 19))
    pigment += freckles * (cheeks + .7 * nose + .25 * brow)
    # Large features survive mip filtering at dialogue distance. The mid-face
    # catches more sun, while the skin under the eyes is cooler and thinner.
    eyes = area(434, 246, 4, 9) + area(434, 282, 4, 9)
    lips = area(466, 264, 4, 10)
    temples = area(426, 232, 15, 8) + area(426, 296, 15, 8)
    sun = .65 * brow + cheeks + .65 * nose + .45 * temples
    variation = noise(76) * .009 + noise(22) * .006
    flush += (cheeks + nose) * .027 + sun * variation
    pigment += sun * (.035 + variation + .5 * freckles)
    # Broken creases below the lids, at the eye corners and across the brow.
    # Work in the atlas's rotated coordinate frame, allowing slight asymmetry.
    lateral = np.abs(v - 264)
    jitter = noise(28) * .12 + noise(7) * .04
    lids = u - 435.0 + .045 * (lateral - 18)**2 + jitter
    folds = np.exp(-(lids / .36)**2 - ((lateral - 18) / 7)**2)
    for slope in (-.22, .13, .52):
        line = u - 429.0 - slope * (lateral - 24) + jitter
        folds += np.exp(-(line / .24)**2 - ((lateral - 29) / 3.2)**2)
    for level in (403, 407, 411):
        line = u - level - 1.2 * np.cos(v * .19 + level * .08) + jitter
        folds += .50 * np.exp(-(line / .28)**2 - (lateral / 21)**2)
    folds *= np.clip(.7 + noise(12) * .35, 0, 1)
    pigment += .058 * folds
    # Alpha stores local roughness offset around neutral 0.5. Sebum gathers
    # around the nose and forehead; pores and creases stay less reflective.
    relief = noise(6) * .04 + noise(17) * .035 + noise(55) * .024
    result = np.empty((size, size, 4), np.float32)
    result[:, :, 3] = np.clip(.5 + relief + 3 * pores + .14 * folds
                              - .24 * nose - .11 * brow - .23 * lips + .1 * temples, .08, .92)
    for c in range(3):
        base = sample(crop[:, :, c], (x + .5) / 3 - .5, (y + .5) / 3 - .5)
        result[:, :, c] = base - pores - pigment * (.66, 1, .95)[c] + flush * (.55, -.65, -.55)[c]
        result[:, :, c] -= eyes * (.062, .047, .026)[c] + lips * (.035, .012, .006)[c]
    return result


def main():
    image = bpy.data.images.load(SOURCE)
    width, height = image.size
    pixels = np.array(image.pixels[:], np.float32).reshape(height, width, 4)[::-1, :, :3]  # top row first
    mask = island_mask(width)
    # Shrink the mask by 2 px: the outermost island texels are already mixed with background.
    for _ in range(2):
        mask = mask & np.roll(mask, 1, 0) & np.roll(mask, -1, 0) & np.roll(mask, 1, 1) & np.roll(mask, -1, 1)
    colour = pixels * mask[:, :, None]
    weight = mask.astype(np.float32)
    for _ in range(PADDING):
        grown_colour = sum(np.roll(colour, shift, axis) for shift in (1, -1) for axis in (0, 1))
        grown_weight = sum(np.roll(weight, shift, axis) for shift in (1, -1) for axis in (0, 1))
        empty = weight == 0
        fill = empty & (grown_weight > 0)
        colour[fill] = grown_colour[fill] / grown_weight[fill][:, None]
        weight[fill] = 1.0
    result = np.where(weight[:, :, None] > 0, colour, pixels)
    write_png(OUT, result)
    write_png(os.path.join(os.path.dirname(OUT), "face_albedo.png"), portrait(result))
    print("wrote", OUT, "island coverage %.1f%%" % (100.0 * mask.mean()))


main()
