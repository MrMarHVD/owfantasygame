"""Shared area-sampled skinned locks. Blender units are metres, -Y faces forward."""
import random
import bpy
from math import sqrt, sin
from mathutils import Vector


def stroke(species, p, normal, rng):
    x, f, z = p.x, -p.y, p.z
    if z < .095:
        return
    flow = Vector((0, 1, -.59))
    lift = .33
    if species == 'hair':
        length, lift = .009, .45
        flow = Vector((x*.5, .76, .52 if z > .6 else -1.6))
    elif species == 'sheep':
        length, lift = .020, .76
        flow = Vector((x * .81, .39, -1))
    elif species == 'bear':
        # Shaggy, clumped mane, finer cuffs and short nap on the face.
        eye = ((abs(x)-.111)/.032)**2 + ((z-1.062)/.022)**2
        if f > 1.38 or (f > 1.08 and eye < 1):
            return
        length, lift = .105, .25
        flow = Vector((x*.61, .68, -.87 + .31*sin(f*17 + z*11)))
        if f > 1.03:
            length = .037 if f < 1.15 else .014
            flow = Vector((x*6, .81, .19 if z > 1.06 else -.46))
            if eye < 4:
                length *= .44
        elif f > .84 and z > .69:
            length = .039 if z > 1.18 else .099
            flow = Vector((x*4, .69, -.74 if z < 1.12 else .26))
        elif z < .59:
            flow = Vector((x*.42, .23, -1))
            length = min(.114, z*.19)
        elif f > .22:
            length, lift = .139, .236
            flow.z = -1.24
        if rng.random() < .18:
            length *= 1.21
    elif species == 'wolf':
        if f > .77 or z < .14:
            return
        length, lift = .037, .46
        if f > .57 and z > .77:
            length = .010 if f > .65 else .018
            flow = Vector((x*6, .9, -.36))
        elif f < -.49:
            length = .057
            flow = Vector((x*2, .54, -1))
        elif z < .4:
            length = .013
        elif f > .18:
            length = .049
            flow.z = -1.35
        if rng.random() < .18:
            length *= 1.26
    else:
        horse = species == 'horse'
        if f > (1.34 if horse else 1.39):
            return
        # Broad, overlapping fans of short hair. A small secondary population
        # of lifted tips breaks the silhouette at the crest and belly.
        outer = rng.random() < .23
        length = .041 if horse else .049
        lift = .34 if horse else .49
        if outer:
            length *= 1.18
            lift += .32
        if z < .83 or z > 1.33:
            lift += .07
        if f < -.46:
            flow.z -= .45
        if .24 < f < .72:
            flow.z -= .29
        flow.z += .14*sin(16*f + z*11)
        if f > 1:
            length *= .55
            flow.z = .56
        if z < .77:
            flow = Vector((0, .32, -1))
            if z < .18:
                length *= 1.05
        if z > 1.4 and f > .38:
            flow = Vector((x, .61, -.69))
        elif abs(x) > .25:
            # Whorls on the barrel.
            flow.z += .5 * sin(f * 6 + z * 9)
    length *= rng.uniform(.65, 1.27)
    side = normal.cross(flow).normalized()
    if side.length_squared < .01:
        return
    drift = rng.uniform(-.5, .5) if species == 'sheep' else rng.uniform(-.25, .25)
    direction = (side.cross(normal) + side * drift + normal * lift).normalized()
    span = length * rng.uniform(.13, .27)
    if species in ('horse','cattle'):
        span *= 1.35 if outer else 2.12
        if z < .52:
            span *= .64
    if species == 'bear':
        span *= rng.uniform(.12, .55) if z > .26 and f < .85 else rng.uniform(.43, 1)
    return direction * length, side * span


def grow(body, species):
    rng = random.Random(3186)
    count = dict(horse=24000, cattle=22500, sheep=15500, wolf=14500, bear=37200)[species]
    mesh = body.data
    mesh.calc_loop_triangles()
    # Ignore the wolf's existing isolated single-triangle guard hairs.
    neighbors = [0] * len(mesh.vertices)
    for loop in mesh.loops:
        neighbors[loop.vertex_index] += 1
    faces = [t for t in mesh.loop_triangles if t.material_index == 0 and neighbors[t.vertices[0]] > 1]
    roots = rng.choices(faces, weights=[t.area for t in faces], k=count)
    if species == 'bear':
        # Denser, shorter nap along the brow, cheeks and cuffs.
        detail = [t for t in faces if -t.center.y > .89 or t.center.z < .24]
        roots += rng.choices(detail, weights=[t.area for t in detail], k=14800)
    if species == 'sheep':
        short = [t for t in mesh.loop_triangles if mesh.materials[t.material_index].name == 'Hair']
        roots += rng.choices(short, weights=[t.area for t in short], k=5200)
    colors = mesh.color_attributes[0].data
    verts, normals, coords, weights, pigments = [], [], [], [], []
    for t in roots:
        a = sqrt(rng.random())
        b = a * rng.random()
        p, n, col = Vector(), Vector(), Vector()
        uv = Vector((0, 0))
        skin = {}
        for i, loop, weight in zip(t.vertices, t.loops, (1-a, a-b, b)):
            v = mesh.vertices[i]
            p += v.co * weight
            n += v.normal * weight
            col += Vector(colors[i].color[:3]) * weight
            uv += mesh.uv_layers[0].data[loop].uv * weight
            for g in v.groups:
                skin[g.group] = skin.get(g.group, 0) + g.weight * weight
        n.normalize()
        fleece = species == 'sheep' and t.material_index == 0
        zone = 'hair' if species == 'sheep' and not fleece else species
        if zone == 'hair':
            col = Vector((.035,.024,.019))
        result = stroke(zone, p, n, rng)
        if not result:
            continue
        d, w = result
        short = species in ('horse', 'cattle')
        r = p - n * (.00045 if short else .0009)
        verts.extend((r+w, r-w, p+d))
        normals.extend([n]*3)
        column = 3 if fleece else rng.randrange(3)
        coords.extend((uv, ((column+x)/4, y)) for x,y in [(.008,.002),(.992,.002),(.5,.996)])
        col *= rng.uniform(.68, 1.06) if short else rng.uniform(.75, 1.12)
        tip = col * (1.52 if short else 1.24)
        pigments.extend([(*col, 1), (*col, 1), (*tip, 1)])
        weights.append(skin)
    groom = bpy.data.meshes.new('Groom')
    groom.from_pydata(verts, [], [(i,i+1,i+2) for i in range(0,len(verts),3)])
    obj = bpy.data.objects.new('Groom', groom)
    bpy.context.scene.collection.objects.link(obj)
    obj.visible_shadow = False
    obj.parent = body.parent
    obj.modifiers.new('Skin','ARMATURE').object = body.parent
    for g in body.vertex_groups:
        obj.vertex_groups.new(name=g.name)
    for i, skin in enumerate(weights):
        for group, value in skin.items():
            obj.vertex_groups[group].add([3*i, 3*i+1, 3*i+2], value, 'REPLACE')
    for axis, name in enumerate(('Hide','Locks')):
        layer = groom.uv_layers.new(name=name)
        for i, coord in enumerate(coords):
            layer.data[i].uv = coord[axis]
    tint = groom.color_attributes.new(name='Nap', type='FLOAT_COLOR', domain='POINT')
    for i, pigment in enumerate(pigments):
        tint.data[i].color = pigment
    for poly in groom.polygons:
        poly.use_smooth = True
    groom.normals_split_custom_set_from_vertices(normals)
    mat = bpy.data.materials.new('Groom')
    mat.use_nodes = True
    mat['short'] = species in ('horse', 'cattle')
    groom.materials.append(mat)
    obj.select_set(True)
    print('Groom locks:',len(weights))
    return mat


def preview(mat, root):
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    shader = nodes['Principled BSDF']
    attr = nodes.new('ShaderNodeVertexColor')
    attr.layer_name = 'Nap'
    uv = nodes.new('ShaderNodeUVMap')
    uv.uv_map = 'Locks'
    tex = nodes.new('ShaderNodeTexImage')
    atlas = 'short_locks.png' if mat['short'] else 'coat_locks.png'
    tex.image = bpy.data.images.load(str(root/'assets/shaders'/atlas))
    link(uv.outputs[0], tex.inputs[0])
    link(attr.outputs[0], shader.inputs['Base Color'])
    link(tex.outputs['Alpha'], shader.inputs['Alpha'])
    shader.inputs['Roughness'].default_value = .73
    shader.inputs['Sheen Weight'].default_value = .16


def closeup(scene, species, root):
    center, offset = {
        'horse': ((0, -1.02, 1.65), (-1.84, -1.01, .20)),
        'cattle': ((0, -1.01, 1.30), (-1.97, -1.3, .22)),
        'wolf': ((0, -.49, .79), (-.95, -.92, .09)),
        'sheep': ((0, -.53, .78), (-.97, -.68, .12)),
    }[species]
    camera = scene.camera
    camera.location = Vector(center) + Vector(offset)
    camera.rotation_euler = (-Vector(offset)).to_track_quat('-Z','Y').to_euler()
    camera.data.lens = 50
    camera.data.dof.focus_distance = Vector(offset).length - .14
    camera.data.dof.aperture_fstop = 8
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 920
    scene.render.filepath = str(root/f'screenshots/characters/{species}_detail.png')
    bpy.ops.render.render(write_still=True)
