"""Blender -b --factory-startup --python tools/blender/bear/build.py [-- portrait].

An adult brown bear. Dimensions in metres, sketches use (lateral, forward,
height), and the exported rig faces +Z like the wolf.
"""
import math
import random
import sys
from math import cos, sin, pi
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.noise import noise

root = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / 'tools/blender'))
import groom

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
random.seed(790)
parts = []


def point(x, f, z):
    return Vector((x, -f, z))


def activate(obj):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)


def mesh(verts, faces, material):
    data = bpy.data.meshes.new(material)
    data.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(material, data)
    scene.collection.objects.link(obj)
    parts.append(obj)
    return obj


def join(objects):
    activate(objects[0])
    for obj in objects:
        obj.select_set(True)
    bpy.ops.object.join()
    return objects[0]


def loft(rows, lengthwise=False, material='Coat', steps=24):
    verts, faces = [], []
    for x, f, z, width, radius in rows:
        for i in range(steps):
            a = 2*pi*i/steps
            d = radius*sin(a)
            verts.append(point(x+width*cos(a), f if lengthwise else f-d,
                               z+d if lengthwise else z))
    for i in range(len(rows)-1):
        for j in range(steps):
            a = i*steps+j
            b = i*steps+(j+1) % steps
            faces.append((a, b, b+steps, a+steps))
    faces.extend([tuple(reversed(range(steps))), tuple(range(len(verts)-steps, len(verts)))])
    return mesh(verts, faces, material)


def profile(rows, material='Coat'):
    return loft([(0, f, (hi+lo)/2, w, (hi-lo)/2) for f,w,lo,hi in rows], True, material)


def oval(x, f, z, width, depth, height, material='Coat', pitch=0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, location=point(x, f, z))
    obj = bpy.context.object
    obj.name = material
    obj.scale = (width, depth, height)
    obj.rotation_euler[0] = -pitch
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    parts.append(obj)
    return obj


def strand(path, material, sides=8):
    verts, faces = [], []
    centers = [point(*p[:3]) for p in path]
    for i, c in enumerate(centers):
        axis = (centers[min(len(path)-1,i+1)]-centers[max(0,i-1)]).normalized()
        a = axis.cross(Vector((1,0,0))).normalized()
        b = axis.cross(a)
        for j in range(sides):
            ang = 2*pi*j/sides
            verts.append(c+path[i][3]*(a*cos(ang)+b*sin(ang)))
            if i:
                k = i*sides+j
                m = i*sides+(j+1) % sides
                faces.append((k-sides,m-sides,m,k))
    return mesh(verts, faces, material)


def ramp(a,b,t):
    f = min(1,max(0,(t-a)/(b-a)))
    return f*f*(3-2*f)


# Rib cage with a shoulder crest above the rounded hindquarters.
profile([(-.936,.055,.74,.9),(-.89,.226,.53,1.057),(-.79,.331,.434,1.17),
         (-.64,.371,.436,1.243),(-.49,.379,.439,1.26),(-.28,.38,.385,1.211),
         (-.09,.39,.367,1.21),(.116,.396,.357,1.256),(.26,.377,.416,1.315),
         (.41,.354,.411,1.407),(.517,.338,.409,1.42),(.622,.307,.445,1.36),
         (.76,.274,.594,1.245),(.847,.21,.75,1.18),(.886,.16,.812,1.12)])
# Thick throat and cheek discs taper to the dished bridge.
profile([(.61,.186,.604,1.262),(.754,.295,.674,1.248),(.84,.285,.764,1.241),
         (.924,.265,.79,1.26),(.995,.235,.823,1.248),(1.065,.198,.854,1.191),
         (1.127,.151,.864,1.114),(1.174,.117,.864,1.041),(1.26,.105,.86,1.02),
         (1.347,.102,.869,1.002),(1.394,.067,.903,.981)])
for s in (-1,1):
    oval(s*.158,.944,.968,.114,.16,.16,pitch=.25)
    oval(s*.104,1.054,1.111,.074,.064,.054,pitch=.135)
    oval(s*.055,1.279,.921,.064,.103,.065)
    # Wide scapulae, back-swept elbows, plantigrade wrists.
    loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.051,.24,.59,.108,.099),(.18,.24,.56,.115,.109),
        (.27,.248,.539,.12,.125),(.395,.25,.493,.136,.158),
        (.544,.249,.428,.146,.178),(.673,.246,.464,.158,.205),
        (.829,.221,.523,.198,.25),(.966,.213,.515,.201,.25),
        (1.1,.203,.458,.18,.237),(1.239,.168,.40,.13,.189),
        (1.33,.11,.389,.076,.106)]])
    loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.045,.24,-.658,.095,.115),(.146,.243,-.683,.109,.125),
        (.221,.25,-.68,.109,.135),(.30,.256,-.634,.113,.163),
        (.442,.252,-.557,.147,.206),(.585,.231,-.489,.166,.259),
        (.714,.219,-.528,.19,.289),(.861,.202,-.565,.201,.298),
        (1.016,.18,-.593,.178,.251),(1.198,.14,-.619,.091,.169)]])
    for f in (.588,-.645):
        oval(s*.24,f,.078,.137,.17,.086)
        for toe in range(-2,3):
            x = s*(.24+toe*.05)
            y = f+.119-.009*toe**2
            oval(x,y,.057,.041,.079,.058,pitch=-.18)

body = join(parts)
parts = [body]
body.name = 'Bear'
body.data.remesh_voxel_size = .007
bpy.ops.object.voxel_remesh()
for kind, settings in [('SMOOTH',dict(factor=.79,iterations=7)),
                       ('DECIMATE',dict(ratio=42000/len(body.data.polygons)/2))]:
    mod = body.modifiers.new(kind,kind)
    for key,value in settings.items():
        setattr(mod,key,value)
    bpy.ops.object.modifier_apply(modifier=mod.name)

# A rippled undercoat gives the flanks shape even beyond the close groom.
for v in body.data.vertices:
    x,y,z = v.co
    weight = ramp(.915,.71,-y)*ramp(.16,.37,z)
    v.co += v.normal * weight * (.014*noise(Vector((x*19,y*14+z*5,z*6))) +
                                .009*noise(Vector((x*31,y*35+z*19,z*9))))

tail = oval(0,-.915,.868,.09,.086,.143,pitch=.37)
ears = []
for s in (-1,1):
    # Recessed ears, folded buff margins with almost black canals.
    ears.append(oval(s*.172,.924,1.226,.084,.057,.087))
    ears.append(oval(s*.179,.957,1.226,.053,.024,.054,'Inner'))
    arc = []
    for i in range(23):
        a = i*.27 - 1.1
        arc.append((s*(.176+.061*cos(a)),.977-.016*cos(a),1.22+.063*sin(a),
                    .021+.008*sin(a)))
    ears.append(strand(arc,'Coat',12))
    # Five long, pale, hooked foreclaws and shorter rear claws.
    for f in (.588,-.645):
        for toe in range(-2,3):
            x = s*(.24+toe*.05)
            y = f+.174-.009*toe**2
            reach = .073 if f>0 else .048
            strand([(x+s*toe*.003*t,y+reach*t,.071-.062*t**1.7,r) for t,r in
                    [(0,.018),(.22,.017),(.51,.014),(.82,.008),(1,.001)]],'Horn',10)

profile([(1.32,.069,.932,1.003),(1.369,.095,.904,1.012),
         (1.405,.089,.9,1.008),(1.427,.065,.918,.991),(1.433,.03,.928,.973)],'Leather')
strand([(0,1.434,.962,.003),(0,1.426,.92,.004),(0,1.405,.898,.003)],'Lip')
oval(0,1.246,.864,.100,.126,.012,'Lip')
for s in (-1,1):
    oval(s*.046,1.423,.958,.029,.011,.016,'Black')
    strand([(s*x,f,z,r) for x,f,z,r in [(.022,1.438,.948,.002),(.028,1.436,.967,.005),
           (.052,1.432,.976,.006),(.071,1.427,.967,.005),(.08,1.416,.958,.002)]],'Leather')
    oval(s*.127,1.10,1.068,.029,.022,.018,'Lip')
    oval(s*.128,1.106,1.068,.022,.021,.017,'Black')
    oval(s*.133,1.12,1.068,.013,.009,.012,'Hazel')
    oval(s*.133,1.125,1.068,.008,.007,.009,'Black')
    oval(s*.127,1.131,1.074,.002,.002,.002,'Glint')
    strand([(s*x,f,z,r) for x,f,z,r in [(.099,1.124,1.057,.003),(.112,1.128,1.077,.005),
           (.135,1.121,1.082,.006),(.153,1.108,1.076,.004),(.176,1.086,1.078,.002)]],'Lip')

    for i in range(10):
        f = 1.235+random.uniform(0,.1)
        z = random.uniform(.895,.936)
        strand([(s*.105,f,z,.001),(s*.146,f-.011,z-.01,.0006),
                (s*.191,f-.053,z-.03,.0001)],'Horn',3)
    strand([(s*.074,1.312,.868,.013),(s*.07,1.313,.845,.009),
            (s*.071,1.305,.822,.001)],'Ivory')
jaw_start = len(parts)
profile([(.978,.105,.809,.905),(1.08,.133,.783,.894),
         (1.221,.095,.785,.863),(1.315,.081,.809,.868),(1.36,.058,.839,.868)])
oval(0,1.243,.851,.103,.127,.016,'Lip')
oval(0,1.221,.861,.081,.121,.015,'Tongue')
jaw = parts[jaw_start:]


def paint(v):
    x, f, z = abs(v.x), -v.y, v.z
    n = .095*noise(v*8)+.067*noise(v*22)+.035*noise(v*49)
    sepia = Vector((.069,.036,.022))
    chestnut = Vector((.119,.062,.031))
    honey = Vector((.187,.105,.062))
    black = Vector((.023,.015,.01))
    coat = sepia.lerp(chestnut, ramp(.58,1.19,z+n))
    crest = ramp(.78,1.41,z+n)*ramp(-.25,.45,f)
    coat = coat.lerp(honey, .81*crest)
    coat = coat.lerp(black,.89*ramp(.76,.17,z+n))
    if f>.75 and z>.68:
        face = sepia.lerp(chestnut,ramp(.94,1.25,z+n))
        eye = math.hypot((x-.127)*.89,z-1.062)
        face = face.lerp(black,ramp(.098,.021,eye)*ramp(.96,1.11,f))
        muzzle = ramp(1.071,1.24,f)*ramp(.142,.062,x+n*.13)
        blaze = ramp(1.051,1.12,f)*ramp(.069,.012,x+n*.1)
        face = face.lerp(honey,max(muzzle,blaze*.69))
        face = face.lerp(black,.58*ramp(.938,.846,z+n*.12))
        coat = coat.lerp(face,ramp(.75,.932,f))
    return coat*max(.31, (1+3.75*n)*random.uniform(.66,1.29))*.68


def material(name,color,rough=.67):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes['Principled BSDF']
    p.inputs['Roughness'].default_value = rough
    p.inputs['Base Color'].default_value = (*color,1)
    return m


materials = {name:material(name,c) for name,c in {
    'Coat':(1,1,1), 'Inner':(.019,.011,.008), 'Lip':(.014,.008,.007),
    'Horn':(.114,.089,.058), 'Ivory':(.65,.5,.28), 'Tongue':(.212,.044,.039),
    'Glint':(.82,.86,.91)}.items()}
materials['Leather'] = material('Leather',(.022,.016,.013),.47)
materials['Black'] = material('Black',(.001,.001,.001),.17)
materials['Hazel'] = material('Hazel',(.064,.031,.011),.19)
for obj in parts:
    name = 'Coat' if obj == body else obj.name.split('.')[0]
    obj.data.materials.append(materials[name])
    colors = obj.data.color_attributes.new(name='CoatColor',type='FLOAT_COLOR',domain='POINT')
    for v in obj.data.vertices:
        col = paint(v.co) if name=='Coat' else (1,1,1)
        colors.data[v.index].color = (*col,1)
    for p in obj.data.polygons:
        p.use_smooth = True
    if obj in jaw or obj in ears or obj == tail:
        tag = 'Jaw' if obj in jaw else 'Pinna' if obj in ears else 'Tail'
        obj.vertex_groups.new(name=tag).add(list(range(len(obj.data.vertices))),1,'REPLACE')

bear = join(parts)
# Voxel decimation can leave duplicate triangles. Drop those and the UV
# layer inherited from the eye spheres before projecting the complete coat.
bear.data.validate()
while bear.data.uv_layers:
    bear.data.uv_layers.remove(bear.data.uv_layers[0])
arm = bpy.data.armatures.new('BearRig')
rig = bpy.data.objects.new('BearRig',arm)
scene.collection.objects.link(rig)
activate(rig)
bpy.ops.object.mode_set(mode='EDIT')


def bone(name,x,f,z,parent='Body'):
    b = arm.edit_bones.new(name)
    b.head = point(x,f,z)
    b.tail = b.head+Vector((0,0,.1))
    if parent:
        b.parent = arm.edit_bones[parent]
    if not bear.vertex_groups.get(name):
        bear.vertex_groups.new(name=name)


bone('Body',0,0,.85,None)
bone('Neck',0,.48,1)
bone('Head',0,.94,1.03,'Neck')
bone('Jaw',0,1.02,.94,'Head')
bone('Tail',0,-.82,.93)
for s,side in [(1,'L'),(-1,'R')]:
    bone('Ear'+side,s*.17,.92,1.19,'Head')
    bone('Front'+side,s*.24,.54,.91)
    bone('Elbow'+side,s*.25,.42,.54,'Front'+side)
    bone('Wrist'+side,s*.24,.56,.18,'Elbow'+side)
    bone('Hind'+side,s*.24,-.56,.91)
    bone('Stifle'+side,s*.25,-.43,.56,'Hind'+side)
    bone('Hock'+side,s*.24,-.68,.21,'Stifle'+side)

bpy.ops.object.mode_set(mode='OBJECT')
bear.parent = rig
bear.modifiers.new('Skin','ARMATURE').object = rig
for v in bear.data.vertices:
    x,f,z = v.co.x,-v.co.y,v.co.z
    side = 'L' if x>0 else 'R'
    tag = bear.vertex_groups[v.groups[0].group].name if v.groups else ''
    if tag in ('Jaw','Tail'):
        continue
    if tag=='Pinna':
        weights = {'Ear'+side:1}
    else:
        head = ramp(.781,.966,f)*ramp(.64,.765,z)
        neck = ramp(.48,.81,f+.14*(z-1))*ramp(.62,.83,z)
        fore = f>0
        leg = ramp(1.03,.48,z)*ramp(.098,.316,abs(f))*ramp(.02,.135,abs(x))*(1-neck)*(1-head)
        mid = ramp(.68,.397,z)
        toe = ramp(.284,.11,z) if fore else ramp(.326,.133,z)
        names = ('Front','Elbow','Wrist') if fore else ('Hind','Stifle','Hock')
        weights = {name+side:leg*w for name,w in zip(names,(1-mid,mid-toe,toe))}
        weights['Head'] = head
        weights['Neck'] = neck*(1-head)
    weights['Body'] = 1-sum(weights.values())
    # Four normalized influences per vertex, matching the Godot importer.
    strongest = sorted(weights.items(),key=lambda pair: -pair[1])[:4]
    total = sum(w for _,w in strongest)
    for name,w in strongest:
        if w>0:
            bear.vertex_groups[name].add([v.index],w/total,'REPLACE')
bear.vertex_groups.remove(bear.vertex_groups['Pinna'])
uv = bear.data.uv_layers.new(name='Fur')
for loop in bear.data.loops:
    x,y,z = bear.data.vertices[loop.vertex_index].co
    uv.data[loop.index].uv = (.5-.5*y+.31*x,1-z*.8)
activate(bear)
rig.select_set(True)
nap = groom.grow(bear,'bear')
bpy.ops.export_scene.gltf(filepath=str(root/'assets/models/bear/bear.glb'),
    use_selection=True, export_animations=False, export_vertex_color='ACTIVE',
    export_active_vertex_color_when_no_material=True)


def portrait():
    groom.preview(nap, root)

    mat = materials['Coat']
    attr = mat.node_tree.nodes.new('ShaderNodeVertexColor')
    attr.layer_name = 'CoatColor'
    mat.node_tree.links.new(attr.outputs[0], mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    for name, angle in [('FrontL',.20), ('FrontR',-.158), ('HindL',-.151), ('HindR',.192)]:
        rig.pose.bones[name].rotation_mode = 'XYZ'
        rig.pose.bones[name].rotation_euler.x = angle
        paw = ('Wrist' if name.startswith('Front') else 'Hock') + name[-1]
        rig.pose.bones[paw].rotation_mode = 'XYZ'
        rig.pose.bones[paw].rotation_euler.x = -angle
        # Preserve ground contact in the portrait's staggered stance.
        bpy.context.view_layer.update()
        rise = (rig.pose.bones[paw].head - rig.pose.bones[paw].bone.head_local).z
        rig.pose.bones[paw].location.y = -rise
    for name, angle in [('Neck',.29),('Head',.675)]:
        rig.pose.bones[name].rotation_mode = 'XYZ'
        rig.pose.bones[name].rotation_euler.y = angle
    rig.pose.bones['Head'].rotation_euler.x = .305
    rig.pose.bones['Neck'].rotation_euler.x = .133
    scene.world = bpy.data.worlds.new('Sky')
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes['Background']
    bg.inputs[0].default_value = (.26,.28,.31,1)
    bg.inputs[1].default_value = .56
    # Recover some of the microscopic relief normally supplied by Godot.
    for name,scale,distance in [('Leather',370,.0012),('Coat',250,.005),('Horn',275,.002)]:
        tree = materials[name].node_tree
        tex = tree.nodes.new('ShaderNodeTexNoise')
        tex.inputs['Scale'].default_value = scale
        bump = tree.nodes.new('ShaderNodeBump')
        bump.inputs['Distance'].default_value = distance
        tree.links.new(tex.outputs['Fac'], bump.inputs['Height'])
        tree.links.new(bump.outputs['Normal'], tree.nodes['Principled BSDF'].inputs['Normal'])
    # A cyclorama keeps daylight off the horizon.
    wall = mesh([(x,y,z) for y,z in [(15,0),(-15,0),(-18,1),(-19,3),(-19,25)] for x in (-15,15)],
                [(i,i+1,i+3,i+2) for i in range(0,8,2)],'Slate')
    wall.rotation_euler.z = .87+pi
    activate(wall)
    wall.data.materials.append(material('Slate',(.048,.047,.042)))
    for xyz, color, energy, size in [
        ((-2,-3,4),(1,.82,.61),175,3),
        ((1.5,2,3),(1,.83,.69),235,2.5),
        ((2,-1.2,2.5),(.62,.78,1),37,1.8)]:
        bpy.ops.object.light_add(type='AREA',location=xyz)
        light = bpy.context.object
        light.data.energy = energy
        light.data.color = color
        light.data.shape = 'DISK'
        light.data.size = size
        light.rotation_euler = (Vector((0,0,.75))-light.location).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add(location=(3.49,-2.22,1.245))
    camera = scene.camera = bpy.context.object
    camera.rotation_euler = (Vector((0,-.138,.731))-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.lens = 50
    scene.view_settings.look = 'AgX - Medium High Contrast'
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 25
    scene.cycles.use_denoising = True
    scene.cycles.transparent_max_bounces = 24
    scene.render.resolution_x = 1536
    scene.render.resolution_y = 1024
    scene.render.resolution_percentage = 100
    scene.render.filepath = str(root/'screenshots/characters/bear.png')
    bpy.ops.render.render(write_still=True)


if 'portrait' in sys.argv:
    portrait()
