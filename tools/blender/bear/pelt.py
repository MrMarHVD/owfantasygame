"""A skinned, two-layer brown bear pelt. Units are metres, forward is -Y.

Folded ribbons carry the shared filament atlas. The outer hairs grow in
coherent swirls above shorter, darker down and pale towards their ends.
"""
import random
from math import sqrt

import bpy
from mathutils import Vector
from mathutils.noise import noise


def smooth(a, b, v):
    t = min(1, max(0, (v-a)/(b-a)))
    return t*t*(3-2*t)


def comb(p, n, rng):
    """Project anatomical growth fields onto the local hide in bind pose."""
    x, f, z = p.x, -p.y, p.z
    if z < .054 or f > 1.365:
        return
    eye = ((abs(x)-.097)/.037)**2 + ((z-1.048)/.028)**2
    if f > 1.04 and eye < .59:
        return
    # Anisotropic whorls wind down the forequarters and under the chin.
    mantle = smooth(.15, .56, f) * smooth(.84, .65, f) * smooth(.41, .70, z)
    rump = smooth(-.54, -.88, f)
    skirt = smooth(.83, .36, z)
    ridge = smooth(1., 1.34, z)
    face = smooth(.79, 1.135, f)
    cuffs = smooth(.42, .11, z)
    swirl = noise(p*6.4)
    tuft = noise(Vector((x*18, f*17-z*11, z*9)))
    flow = Vector((x*.8, .81-.57*skirt-.38*mantle, -.84+.53*ridge-.61*rump+swirl*.46))
    # The hair lies flatter at the dorsal ridge. Follow the silhouette
    # instead of continuing the shoulder's long locks above the withers.
    ridge *= smooth(.12, .87, n.z)
    flow.y += .49*ridge
    length = .088 + .03*mantle + .017*skirt - .046*ridge
    length *= 1-.73*cuffs
    if f > .81:
        # Part along the bridge, round the brow and turn out over the jowls.
        flow = flow.lerp(Vector((x*4.8, 1.35, -1.48+1.89*smooth(.95, 1.14, z))), face)
        length *= 1-.57*face
        length *= 1-.68*smooth(1.10, 1.3, f)
        length *= 1-.65*smooth(1.11, 1.25, z)*smooth(.127, .206, abs(x))
        # Buff cheek ruffs sweep away from the eyes.
        length += .009*face*smooth(.16,.25,abs(x))*smooth(1.165,1.07,z)
        if f > 1.04:
            length *= .18+.82*smooth(.59, 4.8, eye)
    side = n.cross(flow).normalized()
    if side.length_squared < .1:
        return
    outer = rng.random() < .32
    length *= (1.41 if outer else .87)*rng.uniform(.77, 1.23)*(1+.4*tuft)
    length = min(length, z*.68)
    drift = .49*tuft + .24*swirl + rng.uniform(-.16, .16)
    along = (side.cross(n) + side*drift).normalized()
    side = n.cross(along)
    lift = rng.uniform(.19, .36) if outer else rng.uniform(.11, .21)
    # The tip settles back under gravity. The small twist exposes strands
    # at grazing angles without making a spiked outline over the shoulders.
    width = min(.011, length*(.045 if outer else .13))*rng.uniform(.61, 1.23)
    width = max(.0024, width)
    bend = rng.uniform(-.08, .08) + .096*tuft
    twist = rng.uniform(-.45, .45)
    arc = along*length
    half = p + arc*.48 + n*(length*lift*.72) + side*(length*bend)
    tip = p + arc + n*(length*lift)
    tip.z -= length*(.11+.19*mantle)*(1-.74*ridge)
    edge = (side + n*twist)*width
    strips = [(p-n*.0006, side*width, .012),
              (half, edge, .46), (tip, (side-n*twist)*width*.64, .996)]
    # Buff tips occur in patches. Keep the paws and the mask dark.
    frost = (1-face)*(1-cuffs)*smooth(.44, 1.31, z)*smooth(-.66,.43,swirl+.73*tuft)
    tone = rng.uniform(.68, 1.14)*(1+.42*tuft)
    glint = frost*rng.uniform(.65, 1.8) if outer else .12*frost
    return strips, tone, glint


def grow(body):
    """Bake per-root bone weights, coat coordinates and curved hair cards."""
    rng = random.Random(3186)
    mesh = body.data
    mesh.calc_loop_triangles()
    triangles = [t for t in mesh.loop_triangles if t.material_index == 0]
    detail = [t for t in triangles if -t.center.y > .89 or t.center.z < .24]
    roots = rng.choices(triangles, weights=[t.area for t in triangles], k=38800)
    roots += rng.choices(detail, weights=[t.area for t in detail], k=16000)
    colors = mesh.color_attributes[0].data
    verts, faces, normals, pigment, coords, weights = [], [], [], [], [], []
    for tri in roots:
        a = sqrt(rng.random())
        b = a*rng.random()
        p, n, col = Vector(), Vector(), Vector()
        uv = Vector((0, 0))
        skin = {}
        for i, loop, w in zip(tri.vertices, tri.loops, (1-a, a-b, b)):
            v = mesh.vertices[i]
            p += v.co*w
            n += v.normal*w
            col += Vector(colors[i].color[:3])*w
            uv += mesh.uv_layers[0].data[loop].uv*w
            for g in v.groups:
                skin[g.group] = skin.get(g.group, 0) + g.weight*w
        n.normalize()
        lock = comb(p, n, rng)
        if not lock:
            continue
        strips, shade, glint = lock
        start = len(verts)
        column = rng.randrange(3)
        for center, edge, t in strips:
            color = col*(shade*(.74 + .68*t))
            color += Vector((.125, .093, .064))*(glint*t*t)
            for sign in (-1, 1):
                verts.append(center + edge*sign)
                normals.append((n + edge.normalized()*(.14*sign)).normalized())
                pigment.append((*color, 1))
                coords.append((uv, ((column+.5+sign*(.49-.12*t))/4, t)))
        for i in (start, start+2):
            faces.append((i, i+2, i+3, i+1))
        strongest = sorted(skin.items(), key=lambda v: -v[1])[:4]
        total = sum(w for _, w in strongest)
        weights.append([(g, w/total) for g, w in strongest])

    hair = bpy.data.meshes.new('Groom')
    hair.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new('Groom', hair)
    bpy.context.scene.collection.objects.link(obj)
    obj.visible_shadow = False
    obj.parent = body.parent
    obj.modifiers.new('Skin','ARMATURE').object = body.parent
    for g in body.vertex_groups:
        obj.vertex_groups.new(name=g.name)
    for i, skin in enumerate(weights):
        indices = list(range(i*6, i*6+6))
        for group, value in skin:
            obj.vertex_groups[group].add(indices, value, 'REPLACE')
    for axis, name in enumerate(('Hide', 'Locks')):
        layer = hair.uv_layers.new(name=name)
        for loop in hair.loops:
            layer.data[loop.index].uv = coords[loop.vertex_index][axis]
    tint = hair.color_attributes.new(name='Nap', type='FLOAT_COLOR', domain='POINT')
    for i, color in enumerate(pigment):
        tint.data[i].color = color
    for poly in hair.polygons:
        poly.use_smooth = True
    hair.normals_split_custom_set_from_vertices(normals)
    mat = bpy.data.materials.new('Groom')
    mat.use_nodes = True
    mat['short'] = False
    hair.materials.append(mat)
    obj.select_set(True)
    print('Groom locks:', len(weights), 'vertices:', len(verts))
    return mat
