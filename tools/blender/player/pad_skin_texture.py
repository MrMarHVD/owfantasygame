"""Edge-pads the CC0 MakeHuman skin texture so UV seams don't show.

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        --python tools/blender/player/pad_skin_texture.py

The MakeHuman skin's UV islands sit on a flat background colour; bilinear filtering and
mipmaps blend that background into the island borders, which shows as thin light lines
along the seams (e.g. behind the ear and down the neck). This rasterises the body UV
islands of the base mesh (tools/sculta/player/base/base.obj) into a mask and grows the
island colours outward into the background (iterated masked averaging, 48 px).

In:  tools/sculta/player/base/textures/skin_young_lightskinned_male_diffuse.png (CC0, MakeHuman)
Out: assets/textures/player/skin_albedo.png (same image, padded)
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
    print("wrote", OUT, "island coverage %.1f%%" % (100.0 * mask.mean()))


main()
