"""Weave a tile of blue herringbone with an ochre tablet-woven border."""
from pathlib import Path
import sys
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/blender/player'))
from pngio import write_png

# Millimetres. X runs up from the hem, Y along the weft. Six motifs per repeat.
y, x = (np.mgrid[:512, :2048].astype(np.float32) + .5) * .375
rng = np.random.default_rng(726)
tau = 2 * np.pi
slub = rng.normal(0, 1, x.shape)
warp = rng.normal(0, .04, (1, x.shape[1]))
weft = rng.normal(0, .04, (x.shape[0], 1))
chevron = abs(y % 16 - 8)
twill = x + chevron + .18 * np.sin(tau*y/32) + .13 * slub
nap = .095*np.cos(tau*twill/4) + .07*np.cos(tau*twill/2) + .065*np.cos(tau*twill/8)
wool = 1 + warp + weft + nap + .097*slub - .15*(chevron < .6)

# Two crossing cords. Break one at each crossover to show the other passing over.
a = abs(x - 19)
b = abs(y % 32 - 16)
distance = abs(a + .73*b - 12.5)
cross = abs(a - .73*b + .82)
knot = np.minimum(distance, cross)
knot = np.where((distance < 3) & (cross < 3), np.where(y % 32 < 16, distance, cross), knot)
border = np.minimum(abs(a-14.9), abs(a-12.9)+.55)
stud = abs(a + .86*b - 3.4) + .25
thread = np.minimum(np.minimum(knot, border), stud)
thread = np.where(a < 17, thread, 50)
gold = np.clip((1.14 - thread)*2.7, 0, 1)
silk = .97 + .072*slub + .076*np.cos(tau*(x-y)/1.5) - .135*thread.clip(0, 1)
wool *= 1 - .25*np.exp(-thread**2/3)
pixels = (wool*(1-gold))[:, :, None] * np.array([61, 73, 87])
pixels += (gold*silk)[:, :, None] * np.array([207, 142, 65])
write_png(ROOT / 'assets/textures/clothing/tunic_weave.png', pixels/255)
