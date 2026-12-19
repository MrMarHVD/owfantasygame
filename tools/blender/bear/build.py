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
profile([(-.991,.072,.68,1.03),(-.945,.229,.492,1.161),(-.831,.358,.415,1.283),
         (-.657,.406,.394,1.333),(-.474,.421,.391,1.338),(-.28,.425,.345,1.298),
         (-.09,.44,.327,1.288),(.095,.431,.335,1.318),(.26,.401,.38,1.365),
         (.425,.382,.391,1.398),(.531,.37,.395,1.392),(.644,.342,.432,1.354),
         (.76,.298,.57,1.277),(.85,.241,.66,1.225),(.908,.166,.778,1.14)])
# Full jowls, sloping forehead and a dip at the root of the nose.
profile([(.619,.226,.596,1.272),(.756,.324,.641,1.25),(.851,.311,.69,1.254),
         (.924,.296,.707,1.26),(.998,.273,.733,1.235),(1.07,.218,.752,1.181),
         (1.121,.176,.796,1.125),(1.157,.146,.815,1.037),(1.211,.125,.809,1.012),
         (1.261,.114,.809,.998),(1.331,.091,.831,.989),(1.365,.061,.874,.972)])
for s in (-1,1):
    oval(s*.18,.965,.94,.117,.166,.182,pitch=.22)
    oval(s*.121,1.029,1.111,.093,.084,.063,pitch=.14)
    oval(s*.062,1.239,.89,.071,.106,.079,pitch=.07)
    # Wide scapulae, back-swept elbows, plantigrade wrists.
    loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.049,.24,.59,.119,.109),(.18,.24,.56,.126,.123),
        (.27,.248,.539,.14,.151),(.395,.25,.493,.159,.196),
        (.544,.249,.447,.178,.223),(.673,.246,.464,.192,.251),
        (.829,.221,.513,.214,.283),(.966,.213,.515,.218,.283),
        (1.1,.203,.458,.205,.263),(1.239,.168,.40,.161,.209),
        (1.33,.11,.389,.082,.129)]])
    loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.045,.24,-.658,.105,.131),(.146,.243,-.683,.121,.147),
        (.221,.25,-.68,.128,.157),(.30,.256,-.634,.141,.198),
        (.442,.252,-.557,.181,.26),(.585,.231,-.489,.197,.296),
        (.714,.219,-.556,.223,.332),(.861,.202,-.565,.229,.34),
        (1.016,.18,-.593,.213,.289),(1.224,.14,-.619,.129,.20)]])
    for f in (.588,-.645):
        oval(s*.24,f,.089,.151,.184,.096)
        for toe in range(-2,3):
            x = s*(.24+toe*.055)
            y = f+.128-.008*toe**2
            oval(x,y,.056,.042,.079,.059,pitch=-.18)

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

tail = oval(0,-.962,.877,.083,.078,.119,pitch=.37)
ears = []
for s in (-1,1):
    # Recessed ears, folded buff margins with almost black canals.
    ears.append(oval(s*.186,.907,1.222,.078,.057,.081))
    ears.append(oval(s*.193,.94,1.222,.051,.021,.05,'Inner'))
    arc = []
    for i in range(23):
        a = i*.27 - 1.1
        arc.append((s*(.19+.057*cos(a)),.96-.016*cos(a),1.218+.059*sin(a),
                    .021+.008*sin(a)))
    ears.append(strand(arc,'Coat',12))
    # Long, nearly straight foreclaws are half hidden beneath the toes.
    for f in (.588,-.645):
        for toe in range(-2,3):
            x = s*(.24+toe*.055)
            y = f+.175-.008*toe**2
            reach = (.081 if f>0 else .057) - .0025*toe**2
            strand([(x+s*toe*.004*t,y+reach*t,.063-.055*t**1.43,r) for t,r in
                    [(0,.013),(.29,.011),(.55,.009),(.83,.006),(1,.0015)]],'Horn',10)

# Short nose pad: a flat top, sloped sides, paired recessed nares and cleft.
pad = profile([(1.316,.063,.916,.988),(1.351,.077,.889,.992),
               (1.381,.076,.879,.981),(1.396,.066,.882,.972),
               (1.402,.042,.894,.954),(1.404,.022,.912,.946)],'Leather')
for v in pad.data.vertices:
    x,f,z = abs(v.co.x),-v.co.y,v.co.z
    v.co.x *= .71+.35*ramp(.883,.95,z)
    v.co.y -= .21*(z-.934)*ramp(1.35,1.394,f)
    v.co.y += .009*ramp(.011,.0,x)*ramp(.951,.903,z)
strand([(0,1.401,.949,.001),(0,1.396,.914,.002),(0,1.38,.889,.001)],'Lip')
oval(0,1.215,.817,.083,.122,.009,'Lip')
for s in (-1,1):
    oval(s*.039,1.399,.933,.023,.006,.012,'Black',pitch=.12)
    strand([(s*x,f,z,r) for x,f,z,r in [(.023,1.405,.928,.001),(.029,1.406,.941,.002),
           (.041,1.405,.946,.003),(.059,1.398,.945,.003),(.071,1.385,.953,.001)]],'Leather')
    # Fit the eye into the remeshed skull, keeping only the cornea exposed.
    center = point(s*.111,1.55,1.062)
    hit,loc,normal,_ = body.ray_cast(center,Vector((0,1,0)))
    assert hit
    f = -loc.y + .002
    oval(s*.111,f-.013,1.062,.019,.018,.012,'Lip')
    oval(s*.111,f-.009,1.062,.014,.016,.012,'Black')
    oval(s*.114,f+.002,1.062,.009,.006,.008,'Hazel')
    oval(s*.114,f+.005,1.062,.006,.004,.006,'Black')
    oval(s*.111,f+.008,1.066,.0013,.001,.0013,'Glint')
    for i in range(8):
        forward = 1.226+random.uniform(0,.089)
        z = random.uniform(.853,.917)
        strand([(s*.102,forward,z,.0007),(s*.138,forward-.009,z-.01,.0004),
                (s*.166,forward-.034,z-.03,.0001)],'Horn',3)
jaw_start = len(parts)
profile([(.984,.121,.733,.885),(1.084,.139,.723,.876),
         (1.195,.106,.738,.832),(1.283,.081,.76,.828),(1.321,.049,.781,.838)])
oval(0,1.217,.816,.077,.093,.008,'Lip')
oval(0,1.187,.819,.066,.103,.012,'Tongue')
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
    if f>.75 and z>.665:
        face = sepia.lerp(chestnut,ramp(.94,1.25,z+n))
        eye = math.hypot((x-.111)*.89,z-1.062)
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
    'Coat':(1,1,1), 'Inner':(.019,.011,.008), 'Lip':(.006,.003,.003),
    'Horn':(.097,.072,.045), 'Tongue':(.212,.044,.039),
    'Glint':(.82,.86,.91)}.items()}
materials['Leather'] = material('Leather',(.014,.011,.009),.39)
materials['Black'] = material('Black',(.001,.001,.001),.17)
materials['Hazel'] = material('Hazel',(.044,.021,.008),.19)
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
        head = ramp(.781,.966,f)*ramp(.615,.725,z)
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
    rig.pose.bones['Head'].rotation_euler.x = .213
    rig.pose.bones['Neck'].rotation_euler.x = .11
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
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.cycles.transparent_max_bounces = 24
    scene.render.resolution_x = 1536
    scene.render.resolution_y = 1024
    scene.render.resolution_percentage = 100
    scene.render.filepath = str(root/'screenshots/characters/bear.png')
    bpy.ops.render.render(write_still=True)


if 'portrait' in sys.argv:
    portrait()
