"""A shared skin material for the Aptyne sculpt and its glTF export.

Generate three periodic maps once in Blender, then finish the skin meshes
in world metres. No external image dependencies or Blender-only shaders.
"""
import bpy
import numpy as np


TILE = 0.156
SIZE = 2048


def _noise(rng, count):
    """Periodic bicubic-like value noise, evaluated on the texel grid."""
    values = rng.uniform(-1, 1, (count, count)).astype('f')
    pos = np.arange(SIZE, dtype='f') * (count / SIZE)
    i = pos.astype(np.int32)
    f = pos - i.astype('f')
    f = f * f * (3 - 2 * f)
    j = (i + 1) % count
    row = values[:, i] * (1 - f) + values[:, j] * f
    return row[i, :] * (1 - f[:, None]) + row[j, :] * f[:, None]


def _cells(rng, u, v, nx, ny):
    """Jittered cellular rind. Edge distance and cell centre are independent."""
    sites = rng.uniform(0.035, 0.965, (ny, nx, 2)).astype('f')
    x, y = u * nx, v * ny
    ix, iy = np.floor(x).astype(np.int32), np.floor(y).astype(np.int32)
    x -= ix
    y -= iy
    first = second = np.full_like(x, 10)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            px, py = (ix + dx) % nx, (iy + dy) % ny
            d = (x - dx - sites[py, px, 0]) ** 2 + (y - dy - sites[py, px, 1]) ** 2
            second = np.minimum(second, np.maximum(first, d))
            first = np.minimum(first, d)
    first = np.sqrt(first)
    return np.sqrt(second) - first, first


def _textures():
    rng = np.random.default_rng(29094)
    row = np.arange(SIZE, dtype='f') / SIZE

    # Corrugations in the two layers of the hide line up only locally.
    # Warp both continuously so that a ridge can roll into the next fold.
    def warp():
        return sum(_noise(rng, n) * a for n, a in [
            (6, .026), (14, .009), (32, .0046), (74, .0016),
            (150, .00062), (280, .00028)])

    u, v = row[None, :] + warp(), row[:, None] + warp()
    furrow, _ = _cells(rng, u, v, 15, 31)
    islands = _noise(rng, 6)
    fleck = _noise(rng, 120)
    pores = _noise(rng, 440)
    grain = _noise(rng, SIZE)
    # Fine elongated lobes bunch up where a fold narrows. These are
    # intentionally irregular to avoid a mosaic of evenly spaced scales.
    rim, radius = _cells(rng, u + .0024 * fleck, v + .00135 * pores, 38, 72)
    thin = np.exp(-rim * 5.3)
    fold = np.exp(-furrow * 10) * (.65 + .35 * islands)
    strand = np.sin(2*np.pi*(v*41 + .27*np.sin(2*np.pi*u*11) + .15*fleck))
    cord = np.exp(-((strand-.2)*2.3)**2) * (.6 - .4*islands)

    # Rounded banks next to the furrows catch wet highlights. The finer
    # creases and raised pores interrupt the highlights on the broad rolls.
    lip = np.exp(-((rim - .30) * 4.6) ** 2)
    height = (.65 - .64*radius - .85*thin + .48*lip - 1.72*fold - .37*cord
              + .19*fleck + .11*pores + .028*grain)
    for _ in range(2):
        height = (height * 4 + sum(np.roll(height, n, ax)
                                   for n in (-1, 1) for ax in (0, 1))) / 8
    dx, dy = [(np.roll(height, 1, ax) - np.roll(height, -1, ax)) * 2.15 for ax in (1, 0)]
    nz = 1 / np.sqrt(dx*dx + dy*dy + 1)
    normal = np.stack((dx*nz, dy*nz, nz), -1)*.5 + .5

    patina = islands*.63 + _noise(rng, 17)*.41 + _noise(rng, 48)*.23
    tone = 1 + .15*patina + .085*fleck + .08*pores + .035*grain
    tone *= 1 - .49*thin - .55*fold + .084*lip - .16*cord
    ash = (1 - islands)*.5
    color = np.stack((88 - ash*9, 61 + ash, 43 + ash*9), -1)*tone[..., None]/255
    roughness = .33 + .22*thin + .21*fold - .079*lip + .073*cord + .06*pores
    orm = np.stack((np.ones_like(rim), roughness, np.zeros_like(rim)), -1)
    return color, orm, normal


def material():
    skin = bpy.data.materials.new('Aptyne | Creased umber hide')
    skin.use_nodes = True
    tree = skin.node_tree
    bsdf = tree.nodes.get('Principled BSDF')

    def texture(name, values, y, linear=True):
        image = bpy.data.images.new('Aptyne ' + name, SIZE, SIZE, alpha=False, is_data=linear)
        rgba = np.ones((SIZE, SIZE, 4), dtype='f')
        rgba[..., :3] = values.clip(0, 1)
        image.pixels.foreach_set(rgba.ravel())
        image.update()
        image.pack()
        node = tree.nodes.new('ShaderNodeTexImage')
        node.image = image
        node.location = (-900, y)
        return node.outputs['Color']

    color, orm, normal = _textures()
    tree.links.new(texture('Umber', color, 400, False), bsdf.inputs['Base Color'])
    separate = tree.nodes.new('ShaderNodeSeparateColor')
    separate.location = (-530, 0)
    tree.links.new(texture('Polish', orm, 0), separate.inputs['Color'])
    tree.links.new(separate.outputs['Green'], bsdf.inputs['Roughness'])
    relief = tree.nodes.new('ShaderNodeNormalMap')
    relief.location = (-530, -370)
    tree.links.new(texture('Grain', normal, -370), relief.inputs['Color'])
    tree.links.new(relief.outputs['Normal'], bsdf.inputs['Normal'])
    return skin


def _project(mesh, world):
    """Box projection on limbs. Keep the whole front of the head continuous."""
    indices = np.empty(len(mesh.loops), 'i')
    mesh.loops.foreach_get('vertex_index', indices)
    xyz = world[indices]
    uv = xyz[:, [0, 2]].copy()
    start = np.empty(len(mesh.polygons), 'i')
    mesh.polygons.foreach_get('loop_start', start)
    repeats = np.diff(np.r_[start, len(indices)])

    if mesh.name.startswith('Aptyne | Mask'):
        # Cylindrical wrap on the mask. A smoothed front keeps the pores
        # from folding back on themselves in the steep grooves of the face.
        x, y, z = xyz.T
        depth = -.04 - y
        blend = np.clip((depth - .04) / .048, 0, 1)
        front = .112 - 4 * x ** 2
        angle = np.arctan2(x, depth + blend * (front - depth))
        # Give the lower face longitudinal wrinkles. Concentrate the grain
        # along the feeding cleft without pinching the cheeks or nostril.
        jaw = np.exp(-((z - 1.834) / .086) ** 4)
        nose = np.exp(-((z - 1.905) / .041) ** 2 - (x/.023)**2)
        u = angle / (2 * np.pi) * 5
        u += .16 * np.sin(2*angle) * jaw + .052 * np.sin(6*angle) * nose
        uv[:, 1] -= .56 * .069 * np.tanh((z - 1.842) / .069) * np.exp(-(angle/1.44)**4)
        uv[:, 1] += np.clip((z - 1.97) * .28, 0, .035)
        # Correct the wrap for triangles crossing the back meridian.
        ref = np.repeat(u[start], repeats)
        uv[:, 0] = (u - 5 * np.rint((u - ref) / 5)) * TILE
        return uv / TILE

    # Dominant-axis charts preserve scale around ear rims, palms and soles.
    a, b, c = (xyz[start + i] for i in range(3))
    axis = np.abs(np.cross(b - a, c - a)).argmax(axis=1)
    chart = np.repeat(axis, repeats)
    uv[chart == 0, 0] = xyz[chart == 0, 1]
    uv[chart == 2, 1] = xyz[chart == 2, 1]
    # Coarser grain on the physique remains legible at full-body scale.
    return uv / (TILE * (1.85 if world[:, 2].min() < 1.72 else 1.0))


def finish(skin):
    """Project only the surfaces assigned the shared skin material."""
    bpy.context.view_layer.update()
    done = set()
    for obj in bpy.context.scene.objects:
        if obj.type != 'MESH' or obj.data in done:
            continue
        mesh = obj.data
        mask = mesh.name.startswith('Aptyne | Mask')
        if not mask and skin.name not in mesh.materials:
            continue
        done.add(mesh)
        xyz = np.empty((len(mesh.vertices), 3), 'f')
        mesh.vertices.foreach_get('co', xyz.ravel())
        mat = np.asarray(obj.matrix_world, dtype='f')
        uv = _project(mesh, xyz @ mat[:3, :3].T + mat[:3, 3])
        layer = mesh.uv_layers.active or mesh.uv_layers.new(name='Hide')
        if not mask and len(mesh.materials) > 1:
            old = np.empty_like(uv)
            layer.data.foreach_get('uv', old.ravel())
            for poly in mesh.polygons:
                if mesh.materials[poly.material_index] != skin:
                    loops = slice(poly.loop_start, poly.loop_start + poly.loop_total)
                    uv[loops] = old[loops]
        layer.data.foreach_set('uv', np.ascontiguousarray(uv).ravel())
        mesh.update()
