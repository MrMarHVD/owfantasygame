"""Generate the villager's broken diamond twill with a hand-sewn flax hem.

Run from the project root in headless Blender. All lengths below are in mm.
"""
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/blender/player'))
from pngio import write_png


# Garment UV.x measures distance from the hem, UV.y measures distance along it.
# Match the 768 x 192 mm tile in garment_woven.gdshader.
y, x = (np.mgrid[:512, :2048].astype(np.float32) + .5) * .375
rng = np.random.default_rng(2217)
tau = 2 * np.pi


def fibres(scale):
    """Continuous felt and dye noise with a wrapping repeat."""
    rows, cols = (int(size / scale) for size in (192, 768))
    grid = rng.normal(0, 1, (rows, cols))
    u, v = x / scale, y / scale
    i, j = u.astype(int), v.astype(int)
    s, t = u - i, v - j
    return ((1-t) * ((1-s)*grid[j, i] + s*grid[j, (i+1) % cols]) +
            t * ((1-s)*grid[(j+1) % rows, i] + s*grid[(j+1) % rows, (i+1) % cols]))


# A 2/2 wool twill reverses on both axes. Slips in the diagonal ridges
# and the fringe of each yarn break the otherwise precise diamond repeat.
slub = rng.normal(0, 1, x.shape)
mottle = fibres(24)
nap = fibres(1.5)
warp = x + .48 * fibres(12) + .14 * nap
weft = y + .53 * fibres(8) + .11 * slub
across = abs(weft % 24 - 12)
along = abs(warp % 32 - 16)
ridge = along + across - .85 * (weft % 24 < 12)
yarn = (.058 * np.cos(tau*ridge/4) + .048 * np.cos(tau*ridge/2)
        + .036 * np.cos(tau*ridge/8) - .088 * np.exp(-(across/.64)**2))
yarn += rng.normal(0, .035, (1, x.shape[1])) + rng.normal(0, .039, (x.shape[0], 1))
wool = 1 + yarn + .069 * mottle + .057 * nap + .117 * slub
wool -= .28 * np.exp(-((x-3.2)/.83)**2)
wool += .14 * np.exp(-((x-1.7)/1.1)**2)
pixels = wool[..., None] * np.array([91, 74, 49])
pixels += fibres(48)[..., None] * np.array([-1, 2.6, .8])

# Sixteen slightly tilted running stitches. Punch marks darken both ends
# and a narrow raised highlight follows the centre of the twisted flax.
index = (y / 12).astype(int)
local = y % 12 - 6 + rng.uniform(-.52, .52, 16)[index]
half = rng.uniform(3.5, 4.15, 16)[index]
offset = rng.uniform(-.69, .69, 16)[index] + local * rng.uniform(-.14, .14, 16)[index]
distance = x - 8 - offset + .08 * nap
end = abs(local) - half
holes = np.exp(-((distance/1.4)**2 + (end/1.7)**2))
pixels *= (1 - .5 * holes - .16 * np.exp(-(distance/1.8)**2))[..., None]
radius = np.hypot(distance, np.maximum(0, end))
thread = np.clip((1.12 - radius) / .39, 0, 1)
flax = 1 - .21*radius - .24*holes + .08*slub + .051*np.cos(tau*(distance+local)/1.5)
pixels = pixels*(1-thread[..., None]) + (thread*flax)[..., None] * np.array([212, 177, 120])
write_png(ROOT / 'assets/textures/clothing/villager_weave.png', pixels / 255)
