"""Procedural hair strand atlas and skin detail normal map for the player.

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        --python tools/blender/player/gen_hair_textures.py

Runs in Blender's bundled Python for numpy; bpy is not used. Deterministic (fixed seeds).
Outputs (own work, CC0):

assets/textures/player/hair_strands.png  2048x1024 RGBA, 8 columns of 256 px, strands
    run top (root) to bottom (tip). R = strand brightness (x0.7), G = per-strand random id,
    B = strand depth (0 back .. 1 front), A = coverage. Columns (see hair_cards.py):
    0-1 dense, 2-3 clumpy, 4 top clumps, 5 sparse strays, 6 dense short beard, 7 curly beard.
assets/textures/player/skin_detail_normal.png  512x512 tileable tangent-space normal map
    (OpenGL / Y+): pores, the fine cell network of skin creases and micro bumps.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pngio import write_png  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "textures", "player")

COLUMN_WIDTH = 256
HEIGHT = 1024
COLUMNS = 8

## Per column: strand count, length range (fraction of height), root start range,
## width range (px), wave amplitude (px) and frequency (cycles over the length),
## clump count and pull strength toward clump centres at the tips, spread (sigma of x as
## a fraction of the column width).
KINDS = [
    dict(count=430, length=(0.75, 1.0), start=(0.0, 0.07), width=(1.0, 1.8), amp=(0.5, 2.5), freq=(0.5, 2.0), clumps=7, pull=0.35, spread=0.26),
    dict(count=430, length=(0.7, 1.0), start=(0.0, 0.08), width=(1.0, 1.7), amp=(0.5, 3.0), freq=(0.5, 2.5), clumps=6, pull=0.45, spread=0.26),
    dict(count=280, length=(0.7, 1.0), start=(0.0, 0.10), width=(1.0, 1.8), amp=(1.0, 4.0), freq=(0.5, 2.0), clumps=4, pull=0.75, spread=0.24),
    dict(count=260, length=(0.75, 1.0), start=(0.0, 0.08), width=(1.0, 1.9), amp=(1.0, 3.0), freq=(0.5, 1.5), clumps=4, pull=0.6, spread=0.22),
    dict(count=200, length=(0.8, 1.0), start=(0.0, 0.06), width=(1.1, 2.0), amp=(1.0, 3.0), freq=(0.5, 1.5), clumps=4, pull=0.5, spread=0.22),
    dict(count=34, length=(0.45, 1.0), start=(0.0, 0.3), width=(0.8, 1.4), amp=(3.0, 9.0), freq=(0.5, 2.0), clumps=0, pull=0.0, spread=0.22),
    dict(count=420, length=(0.45, 1.0), start=(0.0, 0.10), width=(1.3, 2.2), amp=(2.0, 5.0), freq=(2.0, 5.0), clumps=5, pull=0.3, spread=0.26),
    # Short beard cards need individually separated, gently curved bristles.
    dict(count=21, length=(0.55, 1.0), start=(0.0, 0.32), width=(1.6, 2.6), amp=(2.0, 7.0), freq=(0.4, 1.4), clumps=0, pull=0.0, spread=0.28),
]


def hair_atlas():
    width = COLUMN_WIDTH * COLUMNS
    premultiplied = np.zeros((HEIGHT, width, 3), np.float32)  # brightness, id, depth (premultiplied)
    alpha = np.zeros((HEIGHT, width), np.float32)
    for column, kind in enumerate(KINDS):
        rng = np.random.default_rng(1000 + column)
        left = column * COLUMN_WIDTH
        centre = COLUMN_WIDTH * 0.5
        clump_x = rng.normal(centre, COLUMN_WIDTH * kind["spread"] * 0.8, max(kind["clumps"], 1))
        for index in range(kind["count"]):
            y0 = int(rng.uniform(*kind["start"]) * HEIGHT)
            length = int(rng.uniform(*kind["length"]) * HEIGHT)
            y1 = min(HEIGHT, y0 + length)
            if y1 - y0 < 8:
                continue
            rows = np.arange(y0, y1)
            t = (rows - y0) / float(max(y1 - y0 - 1, 1))
            x0 = rng.normal(centre, COLUMN_WIDTH * kind["spread"])
            amp, freq, phase = rng.uniform(*kind["amp"]), rng.uniform(*kind["freq"]), rng.uniform(0, 2 * np.pi)
            drift = rng.normal(0.0, 6.0)
            x = x0 + drift * t + amp * np.sin(2 * np.pi * freq * t + phase) * (0.3 + 0.7 * t)
            if kind["clumps"] > 0:
                target = clump_x[rng.integers(len(clump_x))]
                x += (target - x0) * kind["pull"] * t ** 1.5
            x = np.clip(x, 6.0, COLUMN_WIDTH - 7.0)
            slope = np.abs(np.gradient(x))
            strand_width = rng.uniform(*kind["width"]) * (1.0 - 0.65 * t ** 2) * np.sqrt(1.0 + slope ** 2)
            brightness = np.clip(rng.normal(1.0, 0.13), 0.6, 1.4) * (0.92 + 0.18 * t)
            strand_id = rng.random()
            depth = index / float(kind["count"])
            fade = np.clip((1.0 - t) / 0.12, 0.0, 1.0) * np.clip(t / 0.03 + 0.4, 0.0, 1.0)
            for offset in range(-3, 4):
                px = np.floor(x).astype(np.int32) + offset
                distance = np.abs(px + 0.5 - x)
                coverage = np.clip(strand_width * 0.5 + 0.5 - distance, 0.0, 1.0) * fade
                body = 0.78 + 0.22 * np.clip(1.0 - distance / np.maximum(strand_width * 0.5, 0.5), 0.0, 1.0)
                columns_px = left + px
                a = coverage
                old_alpha = alpha[rows, columns_px]
                for channel, value in enumerate((brightness * body, strand_id, depth)):
                    old = premultiplied[rows, columns_px, channel]
                    premultiplied[rows, columns_px, channel] = value * a + old * (1.0 - a)
                alpha[rows, columns_px] = a + old_alpha * (1.0 - a)
    colour = premultiplied / np.maximum(alpha[:, :, None], 1e-4)
    colour[:, :, 0] *= 0.7
    # Where coverage is zero, keep the colour of nearby strands so mip/filter fringes stay dark-haired.
    empty = alpha < 1e-3
    colour[empty] = (0.7, 0.5, 0.5)
    return np.dstack([np.clip(colour, 0, 1), np.clip(alpha, 0, 1)])


def skin_detail_normal(size=512, seed=5):
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    height = np.zeros((size, size), np.float32)
    # Cell network of fine creases: distance to the nearest two jittered grid points (tileable).
    cells = 18
    points = (np.stack(np.meshgrid(np.arange(cells), np.arange(cells)), -1).reshape(-1, 2) + rng.random((cells * cells, 2))) * (size / cells)
    f1 = np.full((size, size), 1e9, np.float32)
    f2 = np.full((size, size), 1e9, np.float32)
    for px, py in points:
        dx = np.abs(xx - px)
        dy = np.abs(yy - py)
        dx = np.minimum(dx, size - dx)
        dy = np.minimum(dy, size - dy)
        d = np.sqrt(dx * dx + dy * dy)
        f2 = np.where(d < f1, f1, np.minimum(f2, d))
        f1 = np.minimum(f1, d)
    crease = np.clip((f2 - f1) / 3.0, 0.0, 1.0)
    height += 0.6 * (crease - 1.0)
    # Pores: small soft dimples.
    for _ in range(int(size * size / 70)):
        px, py = rng.random(2) * size
        radius = rng.uniform(0.9, 2.2)
        dx = np.abs(xx - px)
        dy = np.abs(yy - py)
        dx = np.minimum(dx, size - dx)
        dy = np.minimum(dy, size - dy)
        mask = (dx < radius * 3) & (dy < radius * 3)
        height[mask] -= rng.uniform(0.4, 1.0) * np.exp(-(dx[mask] ** 2 + dy[mask] ** 2) / (radius * radius))
    # Micro bumps: blurred white noise (tileable via FFT low-pass).
    noise = rng.normal(0.0, 1.0, (size, size)).astype(np.float32)
    fx = np.fft.fftfreq(size)[None, :]
    fy = np.fft.fftfreq(size)[:, None]
    lowpass = np.exp(-(fx * fx + fy * fy) / (2 * 0.06 ** 2))
    noise = np.real(np.fft.ifft2(np.fft.fft2(noise) * lowpass)).astype(np.float32)
    height += 0.35 * noise / np.std(noise)
    strength = 0.9
    gx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    gy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    normal = np.dstack([-gx, gy, np.ones_like(gx)])  # OpenGL convention: +Y up in the image
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    return normal * 0.5 + 0.5


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    write_png(os.path.join(OUT_DIR, "hair_strands.png"), hair_atlas())
    print("wrote hair_strands.png")
    write_png(os.path.join(OUT_DIR, "skin_detail_normal.png"), skin_detail_normal())
    print("wrote skin_detail_normal.png")


main()
