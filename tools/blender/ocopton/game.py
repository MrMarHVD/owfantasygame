"""Build the animated Ocopton's rest meshes in Blender 5.3 from the project root.

blender -b --factory-startup --python-exit-code 1 --python tools/blender/ocopton/game.py
Append -- proof for offline views of the exported asset.
"""

from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from ocopton import build as study, umbra, vestments

MODEL = study.MODELS / 'ocopton_game.glb'


class Costumes(vestments.Tailor):
    """Replace the round embroidery yarn with double-sided flat goldwork."""

    def cord(self, points, r=.002, mat='hem', sides=5):
        if len(points) < 2:
            return
        # Keep the scallops and frays, sample the two long interlaced threads
        # further apart. The end of every seam must meet the adjoining one.
        stride = 3 if len(points) > 90 else 2
        path = points[:-1:stride] + points[-1:]
        rows = []
        across = Vector((1, 0, 0))
        for i, point in enumerate(path):
            tangent = path[min(i+1, len(path)-1)] - path[max(0, i-1)]
            outward = Vector((point.x, point.y-.09, .04))
            if abs(point.x) < .35 and point.y < -.1:
                outward = Vector((0, -1, 0))
            side = outward.cross(tangent).normalized()
            if side.dot(across) < 0:
                side.negate()
            across = side
            rows.append([point-1.45*r*side, point+1.45*r*side])
        self.panel(rows, mat, closed=False)


class Vapour(umbra._Mesh):
    """Keep UV landmarks across each plume so its transparent edges stay soft."""

    def __init__(self):
        super().__init__()
        self.random = umbra.Random(624)

    def strip(self, rows, closed=False, uv_start=0., uv_len=1., veil=False):
        if len(rows[0]) == 3 and len(rows) < 44 and self.random.random() > .52:
            return
        # Preserve all ten curved spines, broad smoke layers and the origins
        # of the clinging banks. March fewer rings down each guide.
        stride = 3 if len(rows) > 44 else 2
        rows = rows[:-1:stride] + rows[-1:]
        if closed and len(rows[0]) == 12:
            rows = [ring[::2] for ring in rows]
        super().strip(rows, closed, uv_start, uv_len, veil)


def silver_locks(obj):
    """Resample guide rings without collapsing disconnected flyaways."""
    mesh = obj.data
    xyz = np.empty((len(mesh.vertices), 3), dtype='f')
    mesh.vertices.foreach_get('co', xyz.ravel())
    rgba = np.empty((len(xyz), 4), dtype='f')
    mesh.color_attributes['Silver'].data.foreach_get('color', rgba.ravel())
    quads = np.empty((len(mesh.polygons), 4), dtype='i')
    mesh.loops.foreach_get('vertex_index', quads.ravel())
    cuts = np.flatnonzero(quads[1:].min(1) > quads[:-1].max(1)) + 1

    points, faces, colors = [], [], []
    rng = np.random.default_rng(1704)
    for start, end in zip(np.r_[0, cuts], np.r_[cuts, len(quads)]):
        q = quads[start]
        sides = int(q.max() - q.min() - 1)
        steps = (end-start) // sides
        assert steps*sides == end-start and sides in (3, 5, 6)
        if sides == 3 and rng.random() > .16:
            continue
        if sides == 5 and rng.random() > .6:
            continue
        keep = {6: 19, 5: 16, 3: 14}[sides]
        rows = np.linspace(0, steps, keep+1).round().astype(int)
        indices = np.arange(q.min(), q.min()+sides*(steps+1)).reshape(-1,sides)[rows]
        rings = xyz[indices]
        middle = rings.mean(axis=1, keepdims=True)
        rings = middle + (rings-middle) * {6: 1.08, 5: 1.27, 3: 1.78}[sides]
        pattern = quads[start:start+sides]-q.min()
        for i, ring in enumerate(rings):
            if i < keep:
                faces.extend((len(points)+pattern).tolist())
            points.extend(ring)
            colors.extend(rgba[indices[i]])
    new = bpy.data.meshes.new(mesh.name)
    new.from_pydata(points, [], faces)
    new.materials.append(mesh.materials[0])
    tint = new.color_attributes.new(name="Silver", type='FLOAT_COLOR', domain='POINT')
    tint.data.foreach_set('color', np.asarray(colors, dtype='f').ravel())
    new.polygons.foreach_set('use_smooth', np.ones(len(faces), dtype=bool))
    new.update()
    obj.data = new


# Keep the Aptyne facial furrows and fingers intact at melee distance. Sleeve
# folds need extra samples across the shoulders, elbows and hanging cuffs.
BUDGET = {
    'Face': 35400, 'Calyx • fluted membrane': 6600, 'Skin': 3400,
    'Bias cut skirts': 28200, 'Mantle': 19700, 'Wrapped collar': 11000,
    'Sleeve_L': 9700, 'Sleeve_R': 9700, 'Left stole': 15100, 'Right stole': 15100,
    'Ocopton | Blackened bronze': 3950, 'Ocopton | Pale electrum': 3850,
    'Ocopton | Worn vermeil': 9900, 'Ocopton | Night hide': 1550,
    'Ocopton | Crown wire': 1520,
}


def main():
    # Generate the same seeded pose as the study with lighter trim and smoke.
    vestments.Tailor = Costumes
    umbra._Mesh = Vapour
    study.hide.SIZE = 1024
    study.assemble()
    silver_locks(bpy.data.objects['Ocopton | windblown silver'])
    for name, tris in BUDGET.items():
        ob = bpy.data.objects[name]
        before = len(ob.data.loop_triangles)
        if before > tris:
            bpy.context.view_layer.objects.active = ob
            modifier = ob.modifiers.new("Gameplay detail", "DECIMATE")
            modifier.ratio = tris/before
            modifier.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=modifier.name)
    study.hide.finish(bpy.data.materials['Ocopton | Ash hide'])
    count = sum(len(ob.data.loop_triangles) for ob in bpy.context.scene.objects)
    print('Ocopton game triangles', count, flush=True)
    bpy.ops.export_scene.gltf(filepath=str(MODEL), export_format='GLB',
                              export_animations=False, export_apply=True, export_yup=True,
                              export_vertex_color='ACTIVE', export_image_format='AUTO',
                              export_cameras=False, export_lights=False)
    if 'proof' in study.ARGS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(MODEL))
        scene = bpy.context.scene
        study.OUT.mkdir(parents=True, exist_ok=True)
        (study.OUT / '.gdignore').touch()
        study.stage(scene)
        scene.cycles.samples = 4
        study.shot(scene,'game_front',(-.29,-5.4,1.11),(0,0,1.02),2.62,963,912)
        study.shot(scene,'game_detail',(-1,-3.2,1.82),(0,-.04,1.66),1.145,960,854)


if __name__ == '__main__':
    main()
