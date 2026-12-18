"""Export modular Sunwell masonry with foundations for uneven forest ground."""
import sys
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build
import ivy
import ruin

OUT = build.OUT / 'kit'


class Piece(build.Mesh):
    @staticmethod
    def h(x, y):
        return -.26

    def card(self, a, b, c, d, mat):
        # Share the forest floor atlas between fern fronds and ivy clusters.
        super().card(a, b, c, d, 'fern' if mat == 'fern' else 'bramble')

    def foundation(self, x, y, w, d, top=-.10):
        for i in range(3):
            self.block((x, y, top-.20-i*.396), (w+i*.025, d+i*.025, .40),
                       'rock', bevel=.018, rough=.009)

    def finish_piece(self, kind, x, y):
        # Keep the study's world-space UV projections, but recenter geometry
        # and shapes at the footprint in their respective coordinate systems.
        for vertices, _, _ in self.batches.values():
            for i, v in enumerate(vertices):
                vertices[i] = Vector(v) - Vector((x, y, 0))
        for i, (a, z, b, w, h, d, angle) in enumerate(self.boxes):
            if z - h*.5 < .05:
                h = z + h*.5 + 1.25
                z = h*.5 - 1.25
            self.boxes[i] = (a-x, z, b+y, w, h, d, angle)
        build.MODELS = build.OUT = OUT / kind
        build.OUT.mkdir(parents=True, exist_ok=True)
        self.finish()


def gate():
    m = Piece()
    ruin.build(m, walls=False)
    # The study's buttresses are backed by complete curtain walls. Keep a
    # remnant on each side to brace them when the arch stands by itself.
    for side in [-1, 1]:
        x = ruin.X + side * 2.95
        for i in range(9):
            m.block((x, .09, i*.397+.04), (.80, .83, .40), 'stone')
        m.block((x, .09, 3.43), (.84, .87, .063), 'moss', bevel=.016)
        m.collider((x, .09, 1.7), (.80, .83, 3.4))
        m.foundation(x, -.34, .91, 1.75)
        m.foundation(ruin.X + side * 2.13, -.085, 1.02, 1.44)
    ivy.build(m, 'gate')
    m.finish_piece('gate', ruin.X, -.33)


def wall():
    m = Piece()
    ruin.wall(m, Random(8224), 1, rubble=False)
    center = ruin.X + 4.91
    m.foundation(center, 0, 4.52, .97, top=-.75)
    ivy.build(m, 'wall')
    m.finish_piece('wall', center, 0)


def pillar():
    m = Piece()
    ruin.pier(m, Random(423), -1)
    x = ruin.X - 2.93
    m.foundation(x, -.73, 1.05, 1.16)
    m.finish_piece('pillar', x, -.73)


def relic():
    m = Piece()
    build.shrine(m)
    # Bury the disc beneath the steps and give the ring physical thickness.
    m.tube((-.8, 6, -1.25), (-.8, 6, .13), 1.54, 1.46, 'rock', 16)
    m.collider((-.8, 6, 2.06), (2.40, .24, 2.48))
    m.finish_piece('relic', -.8, 6)


if __name__ == '__main__':
    build.BAKE = True
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT.parent / '.gdignore').touch()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for produce in [gate, wall, pillar, relic]:
        print(produce.__name__, flush=True)
        produce()
