"""Build the spawnable Aptyne, from the same sources as the studio sculpt.

Run from the repository root with Blender 5.3 in background mode:
blender -b --factory-startup --python-exit-code 1 --python tools/blender/aptyne/game.py
"""
from collections import defaultdict
from pathlib import Path
import sys

import bpy
import bmesh
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import body
import face
import hair
import hide
import iris
import mantle

OUT = Path.cwd() / "assets/models/characters/aptyne_game.glb"

# Targets are per object. Preserve the facial contours, iris UVs and finger
# silhouettes preferentially. Never resample the groom as a solid surface.
BUDGET = {
    "Mask": 32900, "Pinna": 1900, "Sinew": 20700, "Nails": 1340,
    "Feeding slit": 980, "Lamella": 175,
    "Amber sensory buds": 504,
    "Noctilucent iris": 2550, "Corneal reflections": 260, "Orbital bulbs": 780,
    "Calyx • fluted membrane": 11300, "Calyx • hooked rim": 1960,
    "Antique metal": 1140, "Lapis": 210, "Oxblood leather": 720,
    "Burnished leather": 730, "Binding": 1330, "Rolled edges": 880,
    "Midnight twill": 4850, "Braided wool": 4650, "Faded braid": 670,
    "Coal wool": 5160,
}


def pigment(name, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    shader = tree.nodes['Principled BSDF']
    shader.inputs['Roughness'].default_value = roughness
    colour = tree.nodes.new('ShaderNodeVertexColor')
    colour.layer_name = 'Pigment'
    tree.links.new(colour.outputs['Color'], shader.inputs['Base Color'])
    return mat


def tint(mesh, mat, rgba):
    mesh.materials.clear()
    mesh.materials.append(mat)
    attr = mesh.color_attributes.new(name='Pigment', type='FLOAT_COLOR', domain='POINT')
    attr.data.foreach_set('color', np.asarray(rgba, dtype='f').ravel())


def groom(obj):
    """Thin wisps and reduce sections along each guide, retaining tapered tips."""
    mesh = obj.data
    shades = [tuple(mat.diffuse_color) for mat in mesh.materials]
    xyz = np.empty((len(mesh.vertices), 3), dtype='f')
    mesh.vertices.foreach_get('co', xyz.ravel())
    quads = np.empty((len(mesh.polygons), 4), dtype='i')
    mesh.loops.foreach_get('vertex_index', quads.ravel())
    # The first face of a new strand starts after all prior vertex indices.
    breaks = np.flatnonzero(quads[1:].min(axis=1) > quads[:-1].max(axis=1)) + 1
    batches = {True: ([], [], []), False: ([], [], [])}
    rng = np.random.default_rng(1977)
    for start, end in zip(np.r_[0, breaks], np.r_[breaks, len(quads)]):
        q = quads[start]
        sides = int(q.max() - q.min() - 1)
        steps = (end - start) // sides
        assert sides in (3, 4, 5, 6) and steps * sides == end - start
        if sides == 3 and rng.random() > .076:
            continue
        if sides == 4 and rng.random() > .58:
            continue
        keep = {3: 12, 4: 12, 5: 14, 6: 17}[sides]
        rows = np.linspace(0, steps, keep + 1).round().astype(int)
        rings = xyz[q.min():q.min() + sides * (steps + 1)].reshape(-1, sides, 3)[rows]
        if sides <= 4:
            # Give the remaining silver filaments a little more coverage.
            centre = rings.mean(axis=1, keepdims=True)
            rings = centre + (rings - centre) * 1.65
        # The foremost locks can fall through the opening of a hood.
        front = rings[round(.48 * keep), :, 1].mean() < -.117
        # Retain the longest of the core locks in the unhooded version.
        front = front and (sides <= 4 or (start % 7) < 4)
        if front:
            z = rings[:, :, 2].mean(axis=1)
            end_z = 1.781 + .048 * ((start % 37) / 37)
            crossings = np.flatnonzero(z < end_z)
            if len(crossings):
                k = crossings[0]
                t = (z[k - 1] - end_z) / (z[k - 1] - z[k])
                rings[k] = (1 - t) * rings[k - 1] + t * rings[k]
                rings = rings[:k + 1]
                keep = k
                centre = rings.mean(axis=1, keepdims=True)
                fade = np.clip((centre[:, :, 2:] - end_z) / .060, .025, 1)
                rings = centre + fade * (rings - centre)
        verts, faces, colours = batches[front]
        colour = shades[mesh.polygons[int(start)].material_index]
        pattern = quads[start:start + sides] - q.min()
        for i, ring in enumerate(rings):
            if i < keep:
                faces.extend((len(verts) + pattern).tolist())
            verts.extend(ring)
            colours.extend([colour] * sides)

    mat = pigment("Hair", .58)
    for front, (verts, faces, colours) in batches.items():
        name = "Locks" if front else "Base_Groom"
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts, [], faces)
        mesh.polygons.foreach_set('use_smooth', np.ones(len(faces), dtype=bool))
        tint(mesh, mat, colours)
        mesh.update()
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
    bpy.data.objects.remove(obj, do_unlink=True)


def flecks(obj):
    # Replace each tiny 5x3 UV sphere with a luminous front-facing diamond.
    # General edge collapse destroys these sub-millimetre disconnected shells.
    mesh = obj.data
    coords = np.empty((len(mesh.vertices), 3), dtype='f')
    mesh.vertices.foreach_get('co', coords.ravel())
    spots = coords.reshape(-1, 12, 3)
    center = spots[:, :1, :]
    radii = (spots.max(axis=1) - spots.min(axis=1)) * .58
    points = center + radii[:, None, :] * np.array([
        [1, 0, 0], [0, 0, 1], [-1, 0, 0], [0, 0, -1]])
    obj.data = bpy.data.meshes.new("Flecks")
    obj.data.from_pydata(points.reshape(-1, 3).tolist(), [],
                         np.arange(len(spots) * 4).reshape(-1, 4).tolist())
    obj.data.materials.append(mesh.materials[0])
    obj.data.update()


def simplify():
    trim = pigment("Trim", .69)
    detail = pigment("Detail", .31)
    for obj in list(bpy.context.scene.objects):
        name = obj.name.removeprefix("Aptyne | ").split('.')[0]
        if name == "swept silver locks":
            groom(obj)
            continue
        if name == "Phosphor flecks":
            flecks(obj)
            continue
        mesh = obj.data
        mesh.calc_loop_triangles()
        ratio = BUDGET[name] / len(mesh.loop_triangles)
        if ratio < 1:
            bpy.context.view_layer.objects.active = obj
            mod = obj.modifiers.new("Reduce", "DECIMATE")
            mod.ratio = ratio
            mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod.name)
        # Consolidate small untextured accessories into vertex-coloured batches.
        mat = mesh.materials[0]
        if name in ("Binding", "Braided wool", "Faded braid", "Rolled edges",
                    "Burnished leather", "Oxblood leather", "Lapis", "Nails",
                    "Feeding slit", "Orbital bulbs") or mat.name.endswith("Fluted membrane"):
            batch = detail if name in ("Feeding slit", "Lamella", "Orbital bulbs", "Nails") else trim
            rgba = mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value
            tint(mesh, batch, np.tile(rgba, (len(mesh.vertices), 1)))


def split_body():
    """Separate covered skin and both hands along existing triangle edges."""
    for src, prefix in [('Aptyne | Sinew', 'Hand'), ('Aptyne | Nails', 'Nails')]:
        original = bpy.data.objects[src]
        parts = {'': original, prefix + '_L': None, prefix + '_R': None}
        if prefix == 'Hand':
            parts['Base_Torso'] = None
        for name in parts:
            if name:
                ob = bpy.data.objects.new(name, original.data.copy())
                bpy.context.collection.objects.link(ob)
                parts[name] = ob
        for name, obj in parts.items():
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            cut = []
            for poly in bm.faces:
                x, _, height = poly.calc_center_median()
                if .7 < height < 1.20 and abs(x) > .22:
                    part = prefix + ('_R' if x < 0 else '_L')
                elif .35 <= height <= 1.70:
                    part = 'Base_Torso'
                else:
                    part = ''
                if part != name:
                    cut.append(poly)
            bmesh.ops.delete(bm, geom=cut, context='FACES')
            bm.to_mesh(obj.data)
            bm.free()


def batch_meshes():
    # Objects sharing a material can be combined unless the hooded outfit
    # requires them to toggle separately. All origins stay at the feet.
    bpy.ops.object.select_all(action='DESELECT')
    groups = defaultdict(list)
    for ob in bpy.context.scene.objects:
        if ob.name.startswith(("Hand_", "Nails_")):
            continue
        assert len(ob.data.materials) == 1
        mat = ob.data.materials[0]
        covered = ob.name.startswith("Base_") or mat.name in {
            'Trim', 'Aptyne | Antique metal', 'Aptyne | Coal wool', 'Aptyne | Midnight twill'}
        groups[mat, covered].append(ob)
    for (mat, covered), objects in groups.items():
        for ob in objects:
            ob.select_set(True)
        first = objects[0]
        bpy.context.view_layer.objects.active = first
        if len(objects) > 1:
            bpy.ops.object.join()
        first.name = ('Base_' if covered else '') + mat.name.removeprefix('Aptyne | ')
        first.select_set(False)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    hide.SIZE = 1024
    skin = hide.material()
    for part in (body, face, iris, mantle, hair):
        part.build(skin)
    simplify()
    # Regenerate charts after edge collapse to keep the scales sharp at seams.
    hide.finish(skin)
    skin.name = "Skin"
    bpy.data.materials["Aptyne | Orbital folds"].name = "Face"
    split_body()
    batch_meshes()
    # ACTIVE puts the mask's furrow occlusion in COLOR_0. Blender's MATERIAL
    # mode puts it in a second channel, which the game shader cannot sample.
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB',
                              export_animations=False, export_apply=True,
                              export_yup=True, export_vertex_color='ACTIVE',
                              export_image_format='AUTO', export_cameras=False,
                              export_lights=False, export_extras=False)


if __name__ == '__main__':
    main()
