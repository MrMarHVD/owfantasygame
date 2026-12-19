"""Blender -b --factory-startup --python tools/blender/bear/build.py [-- portrait].

An adult brown bear. Dimensions in metres, sketches use (lateral, forward,
height), and the exported rig faces +Z like the wolf.

Profile and weight-bearing stance references:
https://www.jhadleyphoto.com/bear-identification
https://www.doi.gov/sites/default/files/content_images/uploads/katmai-np-nps-photo-l.-pastweka-bear-503_0.jpg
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
from bear import pelt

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


# A mature coastal male in summer coat. The pelvis stands below the paired
# scapulae. Its broad rear and hanging flank narrow at the last rib.
profile([(-1.100,.059,.765,.954),(-1.064,.195,.583,1.12),
         (-.984,.312,.494,1.207),(-.867,.388,.432,1.277),
         (-.703,.437,.362,1.315),(-.555,.453,.329,1.324),
         (-.378,.45,.31,1.307),(-.209,.439,.322,1.296),
         (-.058,.436,.345,1.294),(.112,.442,.383,1.32),
         (.246,.439,.419,1.365),(.36,.413,.446,1.405),
         (.454,.383,.445,1.416),(.569,.351,.481,1.392),
         (.679,.314,.545,1.321),(.77,.276,.63,1.247),
         (.876,.214,.694,1.186),(.936,.142,.775,1.117)])
# Nuchal ridge and masseter. The skull narrows quickly below the zygomatic
# arches. The bridge dips beneath the brow and widens into two whisker pads.
profile([(.53,.20,.652,1.282),(.629,.301,.655,1.288),
         (.74,.329,.681,1.257),(.835,.309,.699,1.251),
         (.928,.303,.718,1.254),(.995,.276,.737,1.225),
         (1.055,.226,.758,1.176),(1.098,.19,.788,1.118),
         (1.129,.143,.797,1.06),(1.163,.109,.811,1.031),
         (1.215,.097,.82,1.019),(1.277,.091,.827,1.016),
         (1.322,.087,.833,1.011),(1.359,.076,.842,.995),
         (1.382,.044,.874,.967)])
for s in (-1,1):
    oval(s*.156,.936,.972,.128,.169,.174,pitch=.25)
    oval(s*.05,1.256,.888,.052,.115,.085,pitch=.04)
    # Paired shoulder blades stand proud of the rib cage. The outside
    # ridge resolves into the triceps and a pronounced rearward elbow.
    oval(s*.284,.405,.991,.186,.262,.339,pitch=-.38)
    oval(s*.134,.415,1.235,.17,.255,.177,pitch=.05)
    oval(s*.159,.592,.738,.185,.193,.294,pitch=-.38)
    loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.058,.201,.591,.105,.117),(.145,.207,.562,.105,.108),
        (.248,.222,.536,.107,.119),(.338,.234,.513,.119,.149),
        (.433,.243,.481,.138,.176),(.521,.254,.443,.157,.186),
        (.614,.262,.435,.17,.21),(.717,.265,.455,.181,.251),
        (.85,.262,.499,.193,.274),(.992,.243,.485,.193,.278),
        (1.119,.207,.44,.184,.254),(1.246,.169,.402,.156,.218),
        (1.35,.103,.4,.081,.124)]])
    # Long haunch drawn down behind the stifle into a short, angular hock.
    oval(s*.289,-.63,.817,.185,.343,.389,pitch=.23)
    loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.05,.217,-.689,.103,.135),(.123,.217,-.717,.108,.131),
        (.205,.224,-.716,.111,.133),(.279,.235,-.692,.115,.146),
        (.355,.246,-.638,.129,.183),(.433,.252,-.584,.157,.226),
        (.526,.254,-.558,.174,.283),(.623,.259,-.574,.185,.328),
        (.758,.245,-.623,.205,.343),(.88,.219,-.627,.222,.35),
        (1.026,.192,-.634,.222,.322),(1.208,.149,-.637,.142,.209)]])
    for front in (True,False):
        # A flat heel, a longer hind sole and an asymmetric fan of toes.
        x = .205 if front else .218
        f = .572 if front else -.667
        oval(s*x,f,.074,.112,.143 if front else .169,.081)
        oval(s*x,f+.065,.063,.128,.099,.073)
        for toe in range(-2,3):
            tx = s*(x+.047*toe)
            tf = f+.131-.0065*toe**2+.003*toe
            oval(tx,tf,.052,.031,.069,.054,pitch=-.11)
            oval(tx,tf-.025,.081,.029,.051,.041,pitch=-.21)

body = join(parts)
parts = [body]
body.name = 'Bear'
body.data.remesh_voxel_size = .0055
bpy.ops.object.voxel_remesh()
for kind, settings in [('SMOOTH',dict(factor=.76,iterations=8)),
                       ('DECIMATE',dict(ratio=66000/len(body.data.polygons)/2))]:
    mod = body.modifiers.new(kind,kind)
    for key,value in settings.items():
        setattr(mod,key,value)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def bell(t):
    return math.exp(-t*t)


# Sculpt the recesses after remeshing so the smoothing pass cannot erase
# the socket rims, the cleft of the brow or the fold behind the forelimb.
normals = [v.normal.copy() for v in body.data.vertices]
for v in body.data.vertices:
    x,f,z = abs(v.co.x),-v.co.y,v.co.z
    weight = ramp(.95,.7,f)*ramp(.14,.39,z)
    outer = ramp(.24,.39,x)
    crease = .125+.26*(z-.84)**2+.054*sin(z*7)
    offset = -.032*bell((f-crease)/.051)*outer*bell((z-.83)/.397)
    offset -= .019*bell((f+.322+.21*(z-.66))/.073)*outer*bell((z-.62)/.27)
    offset -= .021*bell((f-.759-.16*(z-1))/.051)*ramp(.72,.98,z)
    offset -= .012*bell(x/.058)*bell((f-.397)/.25)*ramp(1.2,1.39,z)
    offset += weight*(.011*noise(Vector((x*18,f*12+z*5,z*6))) +
                      .006*noise(Vector((x*31,f*34+z*19,z*13))))
    if f>1.0:
        eye = ((x-.097)/.051)**2 + ((z-1.048)/.031)**2
        offset -= .014*math.exp(-eye)*ramp(1.0,1.082,f)
        offset += .011*bell((z-1.083-.10*x)/.036)*bell((x-.103)/.095)
        offset -= .007*bell(x/.016)*bell((z-1.132)/.086)
        offset += .006*bell((x-.074)/.022)*bell((z-1.011)/.025)
    v.co += normals[v.index] * offset
    if z < .025:
        v.co.z = max(.002,z*.74)
body.data.update()
bpy.context.view_layer.update()

tail = oval(0,-1.042,.795,.073,.075,.115,pitch=.28)
ears = []
for s in (-1,1):
    # An open cup, with a rolled outer helix and a low fold across its root.
    # The opening tilts outward so the ear rim is visible in side views.
    segments = 36
    rings = [(.015,-.052),(.49,-.046),(.85,-.028),(1,.003),
             (.94,.033),(.78,.048),(.59,.038),(.46,.017),(.16,.002)]
    verts, faces = [], []
    for ring,(r,depth) in enumerate(rings):
        for j in range(segments):
            a = j*2*pi/segments
            u = r*cos(a)*.076
            h = r*sin(a)*.086
            verts.append(point(s*(.223+u*.89+depth*.46+.16*h),
                               .912+depth*.89-u*.46-.13*h,1.203+h-.13*u))
            if ring:
                k = (ring-1)*segments+j
                m = (ring-1)*segments+(j+1)%segments
                quad = (k,m,m+segments,k+segments)
                faces.append(quad if s>0 else quad[::-1])
    ears.append(mesh(verts,faces,'Coat'))
    ears.append(oval(s*.226,.929,1.207,.036,.013,.041,'Inner'))
    # Five sheathed claws. The underside is darker and opens into the pad.
    for front in (True,False):
        for toe in range(-2,3):
            x = s*((.205 if front else .218)+toe*.047)
            y = (.572 if front else -.667)+.16-.0065*toe**2+.003*toe
            reach = (.103 if front else .069) - .004*toe**2
            strand([(x+s*(toe*.006-.005)*t,y+reach*t,.067-.058*t**1.74,r)
                    for t,r in [(0,.014),(.27,.012),(.59,.009),(.84,.005),(1,.001)]],
                   'Horn',12)
            oval(x,y-.024,.009,.024,.042,.009,'Lip')

# Build the nasal leather from a rounded triangular section. A ridge at the
# upper edge of each nostril drops into an actual depression in the pad.
pad = loft([(0,f,z,w,h) for f,z,w,h in [
    (1.333,.947,.061,.046),(1.368,.935,.075,.054),
    (1.393,.936,.074,.052),(1.403,.936,.067,.046),
    (1.409,.938,.059,.04),(1.412,.939,.05,.033),
    (1.414,.94,.041,.027),(1.415,.94,.032,.021),
    (1.416,.94,.022,.015),(1.416,.94,.011,.007),
    (1.416,.94,.002,.002)]],True,'Leather',64)
for v in pad.data.vertices:
    x,f,z = abs(v.co.x),-v.co.y,v.co.z
    v.co.x *= .64+.45*ramp(.876,.959,z)
    x = abs(v.co.x)
    v.co.y -= .15*(z-.934)*ramp(1.35,1.394,f)
    v.co.y += .007*bell(x/.005)*ramp(.946,.905,z)
    r = math.hypot((x-.034)/.021,(z-.934-.19*(x-.034))/.014)
    v.co.y += ramp(1.378,1.402,f)*(.019*bell(r/.81)-.003*bell((r-1.24)/.28))
    v.co.y += .0006*noise(v.co*208)
strand([(0,1.414,.948,.0008),(0,1.407,.914,.0017),(0,1.391,.888,.0009)],'Lip')
for s in (-1,1):
    oval(s*.034,1.400,.934,.017,.006,.011,'Black')
    # The lid rims hug the cornea. Place the iris on the surface facing
    # diagonally forward, within the socket carved in the primary mesh.
    hit,loc,normal,_ = body.ray_cast(point(s*.097,1.55,1.048),Vector((0,1,0)))
    assert hit
    f = -loc.y
    oval(s*.097,f-.005,1.048,.019,.016,.016,'Black')
    oval(s*.097,f+.008,1.048,.011,.004,.011,'Hazel')
    oval(s*.097,f+.011,1.048,.0065,.002,.0075,'Black')
    oval(s*.093,f+.013,1.053,.0019,.001,.0016,'Glint')
    for top in (True,False):
        line = []
        for j in range(21):
            t = j/10-1
            rise = (1-t*t)**.69
            x = .097+.020*t
            z = 1.048+.0015*t+rise*(.014 if top else -.011)
            line.append((s*x,f-.008+.014*rise-.007*t,z,.001+.0015*rise))
        strand(line,'Lip',9)
    for i in range(19):
        forward = random.uniform(1.197,1.326)
        z = random.uniform(.852,.919)
        hit,loc,_,_ = body.ray_cast(point(.21,forward,z),Vector((-1,0,0)))
        if not hit:
            continue
        length = random.uniform(.029,.075)
        drop = random.uniform(.013,.046)
        strand([(s*(loc.x+length*t),forward-length*t*t*.615,z-drop*t*t,
                 .00069*(1-.91*t)) for t in (0,.35,.68,1)],'Horn',4)
jaw_start = len(parts)
profile([(.936,.117,.745,.861),(1.039,.135,.73,.852),
         (1.135,.116,.742,.83),(1.229,.09,.757,.813),
         (1.301,.076,.775,.819),(1.325,.055,.789,.837),
         (1.337,.032,.801,.838),(1.34,.009,.815,.834)])
oval(0,1.217,.819,.085,.117,.014,'Lip')
oval(0,1.187,.82,.066,.103,.012,'Tongue')
jaw = parts[jaw_start:]


def paint(v):
    x, f, z = abs(v.x), -v.y, v.z
    n = .095*noise(v*8)+.067*noise(v*22)+.035*noise(v*49)
    sepia = Vector((.058,.033,.021))
    chestnut = Vector((.116,.068,.041))
    honey = Vector((.267,.169,.10))
    black = Vector((.018,.011,.008))
    coat = sepia.lerp(chestnut, ramp(.58,1.19,z+n))
    crest = ramp(.78,1.41,z+n)*ramp(-.25,.45,f)
    coat = coat.lerp(honey, .59*crest)
    # Pale, wind-worn saddle and a distinct darker collar behind the jaw.
    coat = coat.lerp(honey,.28*bell((f-.27+.06*n)/.103)*ramp(.62,1.08,z+n))
    coat = coat.lerp(black,.36*bell((f-.73)/.105)*ramp(.54,.855,z))
    coat = coat.lerp(black,.89*ramp(.76,.17,z+n))
    if f>.75 and z>.665:
        face = sepia.lerp(chestnut,ramp(.94,1.25,z+n))
        eye = math.hypot((x-.097)*.85,z-1.048)
        face = face.lerp(black,ramp(.084,.019,eye)*ramp(.96,1.11,f))
        muzzle = ramp(1.045,1.192,f)*ramp(.11,.063,x+n*.12)
        blaze = ramp(1.014,1.13,f)*ramp(.098,.021,x+n*.065)
        face = face.lerp(honey,max(muzzle,blaze*.69))
        face = face.lerp(black,.83*ramp(.923,.821,z+n*.12))
        face = face.lerp(honey,.17*bell((z-1.15)/.086)*ramp(.93,1.08,f))
        # Sun-bleached edges on the pinnae, kept clear of the dark canals.
        rim = ramp(.168,.23,x)*ramp(1.185,1.258,z)
        face = face.lerp(honey,.81*rim)
        coat = coat.lerp(face,ramp(.75,.932,f))
    return coat*max(.31, (1+3.75*n)*random.uniform(.66,1.29))*.79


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
materials['Leather'] = material('Leather',(.012,.009,.007),.52)
materials['Black'] = material('Black',(.001,.001,.001),.34)
materials['Hazel'] = material('Hazel',(.084,.041,.012),.19)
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
    bone('Ear'+side,s*.223,.912,1.203,'Head')
    bone('Front'+side,s*.24,.54,.91)
    bone('Elbow'+side,s*.25,.42,.54,'Front'+side)
    bone('Wrist'+side,s*.205,.562,.18,'Elbow'+side)
    bone('Hind'+side,s*.24,-.56,.91)
    bone('Stifle'+side,s*.25,-.43,.56,'Hind'+side)
    bone('Hock'+side,s*.218,-.70,.21,'Stifle'+side)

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
# Wrap the pebbled skin around the sides of the nose in bind space.
for face in bear.data.polygons:
    if bear.data.materials[face.material_index] == materials['Leather']:
        for index in face.loop_indices:
            x,y,z = bear.data.vertices[bear.data.loops[index].vertex_index].co
            uv.data[index].uv = (.5+.065*math.atan2(x,-y-1.344),1-z)
activate(bear)
rig.select_set(True)
nap = pelt.grow(bear)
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
