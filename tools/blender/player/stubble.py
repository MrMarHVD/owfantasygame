"""Rasterize short beard fibres into the portrait UVs. Blender headless, CC0."""
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
sys.path.insert(0, str(ROOT / 'tools/sculta/player'))
from pngio import write_png
import gen_player as player
from clothing import FaceFields, Landmarks


def follicles():
    """Area-weighted samples. Project the comb direction into each triangle's UV basis."""
    mesh, vertices, joints = player.build_base()
    player.sculpt_portrait(vertices)
    body, _ = player.group_mesh(mesh, vertices, 'body')
    fields = FaceFields(Landmarks(joints, body))
    skin, *_ = player.head_detail.subdivided_skin(mesh, vertices)
    points = np.array(skin.positions)
    triangles = np.array(skin.indices).reshape(-1, 3)
    uv = (np.array(skin.uvs) * 4 - np.array([368, 200])/128) * 1536
    rng = np.random.default_rng(628)
    for tri in triangles:
        a, b, c = points[tri]
        if not 1.55 < a[2] < 1.68 or a[1] > -.055:
            continue
        area = np.linalg.norm(np.cross(b-a, c-a)) * 5e5
        count = rng.poisson(area * 2.6)
        if not count:
            continue
        roots = rng.dirichlet((1, 1, 1), count)
        spread = np.stack([b-a, c-a])
        coords = uv[tri]
        basis = np.linalg.pinv(spread) @ (coords[1:] - coords[0])
        for w, p in zip(roots, roots @ points[tri]):
            density = fields.density(p)
            if rng.random() > density:
                continue
            x, _, z = p
            across = .8 if z > 1.617 and abs(x) < .031 else .26
            direction = [np.sign(x)*across + rng.normal(0, .23), -.14, -1]
            start = w @ coords
            delta = (direction @ basis) * rng.uniform(.0013, .0043)
            yield start, delta, rng.uniform(.38, .94)


def main():
    mask = np.zeros((1536, 1536), dtype='f')
    for start, delta, opacity in follicles():
        end = start + delta
        lo = np.maximum(np.floor(np.minimum(start, end) - 2).astype(int), 0)
        hi = np.minimum(np.ceil(np.maximum(start, end) + 2).astype(int), 1536)
        if np.any(lo >= hi):
            continue
        box = np.s_[lo[1]:hi[1], lo[0]:hi[0]]
        y, x = np.ogrid[box]
        dx, dy = x-start[0], y-start[1]
        t = np.clip((dx*delta[0] + dy*delta[1]) / max(.01, delta @ delta), 0, 1)
        dist2 = (dx-t*delta[0])**2 + (dy-t*delta[1])**2
        alpha = opacity * np.exp(-dist2 / (.46-.26*t)) * (1-t*t)
        mask[box] += (1-mask[box]) * alpha
    print('Stubble coverage', np.count_nonzero(mask > .1))
    write_png(ROOT / 'assets/textures/player/stubble.png', mask)


main()
