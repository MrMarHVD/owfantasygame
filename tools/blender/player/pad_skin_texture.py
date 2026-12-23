"""Edge-pads the CC0 MakeHuman skin texture so UV seams don't show.

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        --python tools/blender/player/pad_skin_texture.py

The MakeHuman skin's UV islands sit on a flat background colour; bilinear filtering and
mipmaps blend that background into the island borders, which shows as thin light lines
along the seams (e.g. behind the ear and down the neck). This rasterises the body UV
islands of the base mesh (tools/sculta/player/base/base.obj) into a mask and grows the
island colours outward into the background (iterated masked averaging, 48 px).

In:  tools/sculta/player/base/textures/skin_young_lightskinned_male_diffuse.png (CC0, MakeHuman)
Out: assets/textures/player/skin_albedo.png, face_albedo.png (roughness in alpha),
     face_normal.png and face_detail.png (freckles, cavities, wrinkle relief)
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
        grid = rng.standard_normal((size // step + 2, size // step + 2), dtype=np.float32)
        return sample(grid, x / step, y / step).astype(np.float32)

    def area(cx, cy, width, height):
        return np.exp(-((u - cx) / width)**2 - ((v - cy) / height)**2)

    # Coordinates measured on the sculpt. U runs from hairline to chin.
    # The nose ridge is at v=263.4 and the outer eye corners at +/-23.
    side = v - 263.4
    lateral = np.abs(side)
    cheeks = area(443, 240, 10, 11) + area(443, 287, 10, 11)
    nose = area(445, 263.4, 9, 6)
    brow = area(408, 263.4, 15, 26)
    eyes = area(434, 247, 4.6, 9) + area(434, 280, 4.6, 9)
    lips = area(465, 263.4, 5, 10)
    temples = area(426, 230, 15, 9) + area(426, 297, 15, 9)
    sun = np.minimum(1, .85*brow + cheeks + .83*nose + .62*temples)
    skin = np.minimum(1, area(429, 263.4, 42, 40) + .6*sun)
    # Break up the larger colour fields with capillary mottling and small spots.
    cloud = noise(88)*.023 + noise(37)*.019 + noise(11)*.013
    flush = (cheeks + nose) * (.042 + cloud) + skin * (.43*cloud + noise(6)*.008)
    pigment = sun*(.049 + noise(57)*.016 + noise(18)*.014) + skin*noise(4)*.012
    freckles = np.zeros_like(x)
    for cx, cy in rng.uniform([280, 150], [1130, 1386], (2600, 2)):
        i, j = int(cx), int(cy)
        box = np.s_[j-14:j+15, i-14:i+15]
        r2 = (x[box] - cx)**2 + ((y[box] - cy)*rng.uniform(.74, 1.32))**2
        freckles[box] += rng.uniform(.018, .15) * np.exp(-r2 / rng.uniform(2, 28))
    spots = freckles * (cheeks + .68*nose + .4*brow + .52*temples)
    pigment += spots
    # Pores are wider around the nose and inner cheeks. Keep the lids softer.
    pores = np.maximum(noise(2)*.8 + noise(1)*.30 - .55, 0)
    pores *= np.clip(.52*skin + .53*cheeks + .65*nose - .48*eyes, 0, 1.2)
    grain = noise(3)*.55 + noise(6)*.29 + noise(1)*.16

    # Height in portrait texels. Each crease cuts a narrow channel with a
    # shallow raised lip on each side. Colour is only the residual cavity shade.
    height = (.12*grain - .48*pores) * skin
    cavities = np.zeros_like(x)
    relief = np.zeros_like(x)
    broken = np.clip(.75 + .45*noise(22) + .26*noise(6), .1, 1.24)
    jitter = .16*noise(32) + .055*noise(8) + .019*noise(2)

    def fold(distance, width, amplitude):
        d = (distance + jitter) / width
        core = np.exp(-d*d)
        roll = np.exp(-((np.abs(d)-1.72)/1.08)**2)
        weight = amplitude * broken
        height[:] += weight * (.23*roll - core)
        cavities[:] += weight * core
        # Include the raised edges so reducing wrinkles softens both slopes.
        relief[:] += weight * (roll + core)

    # Discontinuous forehead lines and the vertical furrows between the brows.
    for level, span, phase, strength in [(403.5, 15, .6, .55), (407.6, 21, .1, .83),
                                         (411.1, 18, -.34, .70), (414, 12, 1.3, .32)]:
        wave = .52*np.cos(side*.29+phase*2) + .23*np.sin(side*.68+level)
        line = u - level - wave + .0027*side**2
        fold(line, .23, strength*np.exp(-(lateral/span)**4))
    fold(lateral - 2.5 - .068*(u-418)**2 + .4*np.sin(side), .34,
         .86*np.exp(-((u-417.6)/4.1)**2))
    # Lower lid folds follow the orbital rim. Shorter, splayed crow's feet
    # start beyond the outer corner and fade before the hairline.
    rim = (lateral - 16.8)**2
    fold(u - 434.0 + .055*rim, .32, .89*np.exp(-rim/58))
    fold(u - 436.5 + .050*rim, .23, .58*np.exp(-rim/69))
    for start, slope, length, depth in [(427, -.34, 5, .50), (428.6, .06, 6, .78),
                                        (429.4, .40, 5, .74), (430.5, .79, 4, .56)]:
        line = u - start - slope*(lateral-23) + .012*(lateral-26)**2
        fold(line, .22, depth*np.exp(-((lateral-28)/length)**2))
    # Alar crease and smile folds curve away from the mouth. A separate
    # fine pattern follows the vertical striations of the lips.
    fold(lateral - 9.2 + .12*(u-449)**2, .37, .92*np.exp(-((u-449)/3.5)**2))
    smile = lateral - 10.5 - .59*(u-451) + .019*(u-451)**2
    fold(smile, .50, .78*np.exp(-((u-457)/7.8)**2))
    fold(smile-1.4, .23, .34*np.exp(-((u-455)/5.2)**2))
    height += .24 * lips * np.sin(side*6.1 + 2.1*noise(20) + jitter)
    pigment += .082*cavities + .064*pores
    rough = .5 + .066*noise(6) + .046*noise(17) + .034*noise(55)
    rough += .26*pores + .18*cavities - .23*nose - .09*brow - .24*lips + .10*temples
    result = np.empty((size, size, 4), np.float32)
    result[:, :, 3] = np.clip(rough, .08, .92)
    for c in range(3):
        base = sample(crop[:, :, c], (x+.5)/3-.5, (y+.5)/3-.5)
        delta = -pigment * (.72, 1, .97)[c] + flush * (.45, -.64, -.52)[c]
        delta -= eyes * (.080, .069, .038)[c] + lips * (.054, .023, .012)[c]
        result[:, :, c] = base + delta
    # OpenGL tangent convention. Image rows increase downwards.
    gy, gx = np.gradient(height)
    normal = np.dstack((-gx, gy, np.ones_like(gx)))
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    # One shared, half-resolution linear mask. Derive it from the exact marks
    # above so the character sliders stay registered with the baked portrait.
    detail = np.dstack((4*spots, .5*cavities, 2*relief)).clip(0, 1)
    detail = detail.reshape(size//2, 2, size//2, 2, 3).mean(axis=(1, 3))
    return result, .5 + .5*normal, detail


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
    colour, normal, detail = portrait(result)
    write_png(os.path.join(os.path.dirname(OUT), "face_albedo.png"), colour)
    write_png(os.path.join(os.path.dirname(OUT), "face_normal.png"), normal)
    write_png(os.path.join(os.path.dirname(OUT), "face_detail.png"), detail)
    print("wrote", OUT, "island coverage %.1f%%" % (100.0 * mask.mean()))


main()
