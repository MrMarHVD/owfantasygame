"""Blender -b --factory-startup --python tools/blender/horse/build.py [-- portrait]."""
import bpy
import math
import random
import sys
from pathlib import Path
from math import sin, cos, pi
from mathutils import Vector
from mathutils.noise import noise

random.seed(164)
root = Path(__file__).resolve().parents[3]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
parts = []


def point(x, forward, height):
    return Vector((x, -forward, height))


def activate(o):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = o
    o.select_set(True)


def mesh(name, verts, faces):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    parts.append(obj)
    return obj


def loft(rows, axis='height', steps=16, name='Coat'):
    # Elliptical sections, varying width and side profile independently.
    verts, faces = [], []
    for x, y, z, width, depth in rows:
        for i in range(steps):
            a = 2*pi*i/steps
            d = depth*sin(a)
            verts.append(point(x+width*cos(a), y+(d if axis=='height' else 0),
                               z+(d if axis=='length' else 0)))
    for i in range(len(rows)-1):
        for j in range(steps):
            a = i*steps+j
            b = i*steps+(j+1)%steps
            faces.append((a,b,b+steps,a+steps))
    faces.extend([tuple(reversed(range(steps))), tuple(range(len(verts)-steps, len(verts)))])
    o = mesh(name, verts, faces)
    activate(o)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    return o


def oval(center, radius, angle=0, name='Coat'):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, location=point(*center))
    o = bpy.context.object
    o.name = name
    o.scale = radius
    o.rotation_euler[0] = -math.radians(angle)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    parts.append(o)
    return o


def join(objects):
    activate(objects[0])
    for o in objects:
        o.select_set(True)
    bpy.ops.object.join()
    return objects[0]


# Barrel, ribcage, loin and croup, from dock to brisket.
loft([(0,y,(hi+lo)/2,w,(hi-lo)/2) for y,w,lo,hi in [
    (-.942,.07,1.20,1.30),(-.91,.16,1.08,1.39),(-.85,.238,1.03,1.46),
    (-.72,.298,.99,1.52),(-.55,.319,.957,1.55),(-.40,.301,.945,1.516),
    (-.24,.311,.866,1.483),(-.06,.351,.803,1.464),(.13,.369,.785,1.48),
    (.29,.355,.78,1.523),(.46,.309,.766,1.586),(.6,.301,.784,1.54),
    (.726,.265,.85,1.397),(.82,.19,.976,1.30),(.86,.08,1.08,1.235)]], 'length', 32)

# Sloping neck with a narrow throatlatch.
loft([(0,y,z,w,d) for z,y,w,d in [
    (1.04,.559,.21,.23),(1.2,.585,.27,.305),(1.395,.647,.246,.314),
    (1.50,.698,.208,.303),(1.595,.774,.18,.263),(1.69,.815,.156,.23),
    (1.78,.865,.136,.213),(1.86,.95,.116,.176),(1.926,1.015,.100,.119),
    (1.96,1.033,.084,.085),(1.98,1.045,.04,.05)]],steps=28)

# Face from muzzle to poll. Cheeks are fuller than the nasal bridge.
loft([(0,y,z,w,d) for z,y,w,d in [
    (1.337,1.356,.047,.058),(1.357,1.369,.074,.095),(1.4,1.371,.095,.113),
    (1.456,1.352,.109,.13),(1.52,1.31,.088,.12),(1.61,1.242,.088,.13),
    (1.695,1.17,.109,.147),(1.765,1.136,.135,.149),(1.83,1.123,.133,.125),
    (1.89,1.088,.118,.123),(1.95,1.053,.091,.101),(1.98,1.048,.043,.058)]],steps=24)

for side in [-1,1]:
    def section(x, rows, **kwargs):
        return loft([(side*x,y,z,w,d) for z,y,w,d in rows], **kwargs)

    oval((side*.065,1.108,1.718),(.086,.145,.143),-29)
    oval((side*.104,1.196,1.812),(.049,.064,.035),-18)
    oval((side*.076,1.407,1.453),(.046,.060,.045),-25)
    section(.069,[(1.905,1.04,.045,.065),(2.01,1.024,.047,.053),
                  (2.095,1.046,.028,.041),(2.15,1.09,.009,.012)])

    # Chest, shoulder cap, triceps, elbow and tapered forearm.
    oval((side*.202,.492,1.185),(.147,.229,.345),-31)
    oval((side*.126,.711,1.078),(.115,.145,.22),-14)
    section(.202,[(.023,.565,.046,.054),(.082,.55,.055,.064),
                  (.164,.511,.047,.046),(.205,.492,.059,.063),
                  (.257,.505,.042,.049),(.405,.523,.036,.044),
                  (.494,.530,.046,.053),(.544,.524,.057,.069),
                  (.602,.518,.052,.059),(.715,.488,.071,.093),
                  (.808,.461,.097,.128),(.942,.445,.113,.154),
                  (1.051,.543,.121,.162),(1.189,.593,.121,.175),
                  (1.314,.535,.114,.143),(1.42,.482,.082,.099)])
    # Haunch and stifle, gaskin sweeping back to a defined hock.
    oval((side*.169,-.655,1.198),(.171,.287,.311),13)
    oval((side*.211,-.629,1.045),(.127,.192,.305),-32)
    section(.201,[(.026,-.661,.051,.056),(.084,-.677,.049,.053),
                  (.17,-.721,.045,.044),(.209,-.737,.059,.063),
                  (.285,-.742,.041,.046),(.421,-.747,.04,.045),
                  (.522,-.752,.051,.062),(.588,-.747,.058,.086),
                  (.63,-.713,.064,.088),(.735,-.645,.079,.114),
                  (.837,-.58,.108,.142),(.951,-.566,.124,.181),
                  (1.048,-.599,.141,.233),(1.178,-.681,.134,.218),
                  (1.293,-.712,.101,.153)])

body = join(parts)
body.name = 'Horse'
body.data.remesh_voxel_size = .008
bpy.ops.object.voxel_remesh()
for kind, settings in [('SMOOTH',dict(factor=.86,iterations=9)),('DECIMATE',dict(ratio=37000/len(body.data.polygons)/2))]:
    modifier = body.modifiers.new(kind,kind)
    for k,v in settings.items():
        setattr(modifier,k,v)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
parts = [body]

def strand(points, thickness, name, sides=5):
    verts,faces=[],[]
    path = [point(*p) for p in points]
    for i,c in enumerate(path):
        axis = (path[min(len(path)-1,i+1)]-path[max(0,i-1)]).normalized()
        a = axis.cross(Vector((1,0,0))).normalized()
        b = axis.cross(a)
        for j in range(sides):
            ang = 2*pi*j/sides
            verts.append(c+thickness[i]*(a*cos(ang)+b*sin(ang)))
            if i:
                k = i*sides+j
                m = i*sides+(j+1)%sides
                faces.append((k-sides,m-sides,m,k))
    return mesh(name,verts,faces)


for side in [-1,1]:
    section(.202,[(0,.571,.067,.083),(.017,.57,.07,.086),(.084,.545,.055,.063),
                  (.094,.541,.049,.054)],name='Hoof')
    section(.201,[(0,-.644,.064,.08),(.014,-.644,.067,.081),(.086,-.681,.05,.058),
                  (.092,-.682,.047,.05)],name='Hoof')
    oval((side*.142,1.202,1.789),(.021,.036,.023),-11,'Lid')
    oval((side*.15,1.208,1.79),(.016,.029,.018),-12,'Eye')
    oval((side*.165,1.21,1.79),(.003,.019,.006),-11,'Nostril')
    oval((side*.168,1.22,1.797),(.002,.003,.002),0,'Glint')
    for j in range(13):
        f=1.18+j*.004
        z=1.804+.005*sin(j*.26)
        strand([(side*.154,f,z),(side*.168,f,z+.002),(side*.178,f-.002,z+.01)],
               [.0013,.0009,.0001],'Hair',3)
        f=1.39+j*.006
        z=1.412+.008*sin(j*2.7)
        x=.093-.039*(j/12)**2
        strand([(side*x,f,z),(side*(x+.021),f+.009,z-.004),(side*(x+.04),f+.015,z-.023)],
               [.0009,.0005,.0001],'Hair',3)
    oval((side*.073,1.081,2.046),(.029,.012,.077),16,'Ear')
    oval((side*.098,1.436,1.453),(.008,.041,.027),-42,'Lid')
    oval((side*.108,1.446,1.453),(.005,.030,.018),-42,'Nostril')
    strand([(side*x,y,z) for x,y,z in [(0,1.476,1.387),(.05,1.462,1.385),
          (.086,1.418,1.389),(.097,1.369,1.412),(.095,1.322,1.441)]],
          [.003,.004,.004,.003,.001],'Nostril')

# Layered tapered locks. Outer tips vary independently of the dense core.
for i in range(480):
    t = random.random()
    f = .437+.601*t
    h = 1.57+.408*t+.035*sin(t*pi)
    side = -1 if i%7 else 1
    spread = .91+random.random()*.23
    length = random.uniform(.23,.41)*(1-.55*t)
    width = random.uniform(.002,.006) if i>270 else random.uniform(.007,.019)
    def lock(x,dy,dz):
        return (side*x*spread*(1-.35*t),f+dy,h+dz)
    strand([lock(.002,0,-.043), lock(.034,.009,.042+(.033*random.random() if i>270 else 0)), lock(.099,.012,.028),
            lock(.175,-.005,-.066), lock(.232,-.051,-length*.72),
            lock(.283,-.083-random.random()*.032,-length)], [width*q for q in (1,1,1.05,1,.65,.025)],
            'Highlight' if i%5==1 else 'Hair',4)

# Fine, uneven wisps breaking up the crest and trailing locks.
for i in range(130):
    t = random.random()
    f = .44+.60*t
    z = 1.57+.408*t+.035*sin(t*pi)
    drop = random.uniform(.13,.41)*(1-.55*t)
    spread = random.uniform(.93,1.19)*(1-.35*t)
    strand([(0,f,z),(-.037*spread,f+.012,z+.059),(-.108*spread,f+.017,z+.035),
            (-.18*spread,f,z-.056),(-.244*spread,f-.048,z-.74*drop),
            (-.299*spread,f-random.uniform(.064,.167),z-drop)],
           [.002,.0017,.00145,.0013,.0009,.0002],'Highlight' if i%4==0 else 'Hair',3)

for i in range(60):
    x = random.uniform(-.041,.041)
    spread = random.uniform(-.025,.025)
    width = random.uniform(.002,.008)
    strand([(x,1.047,1.95),(x,1.10,1.978+spread),(x,1.148+spread,1.941),
            (x+.014,1.199+spread,1.89),(x+.022+spread,1.254+spread,1.78+random.random()*.104)],
           [.008,width,width,width*.76,.0003],'Hair',4)

for i in range(170):
    a = random.random()*pi*2
    r = random.random()**.5
    x = cos(a)*(1.23 if i>110 else r)
    y = sin(a)*(1.2 if i>110 else r)
    w = random.uniform(.001,.004) if i>110 else random.uniform(.009,.024)
    strand([(x*.042,-.823,1.429), (x*.06,-.955+.045*y,1.404),
            (x*.069,-1.021+.075*y,1.288), (x*.073,-1.058+.072*y,1.079),
            (x*.075+.02,-1.104+.091*y,.854), (x*.089+.023,-1.111+.09*y,.605),
            (x*.081,-1.144+.097*y,.417), (x*.078-.026,-1.174+.115*y,.19+random.random()*.18)],
            [w*q for q in (1,1,1,1,.96,.89,.53,.01)], 'Highlight' if i%7==1 else 'Hair',4)


def ramp(a,b,t):
    f = min(1,max(0,(t-a)/(b-a)))
    return f*f*(3-2*f)


def paint(v):
    x,y,z=v.x,-v.y,v.z
    n = noise(v*9)*.35+noise(v*31)*.17
    shade = (.72+.45*ramp(.68,1.55,z))*(1+n)
    colour = Vector((.171,.036,.012))*shade
    black = max(ramp(.71,.34,z+n*.16), ramp(1.48,1.355,z)*ramp(1.12,1.34,y),ramp(1.98,2.12,z))
    colour = colour.lerp(Vector((.023,.013,.012)),black*.995)
    mask = (y>.93 and z>1.407 and z<1.90 and y+.71*z>2.456 and
            abs(x+.005*sin(21*z))<.021+n*.04+.028*ramp(1.78,1.86,z))
    if mask or (x<0 and z<(.24 if y>0 else .312)+n*.16):
        colour = Vector((.75,.697,.596))*shade
    return colour


def material(name,col,rough=.60):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Roughness'].default_value=rough
    p.inputs['Base Color'].default_value=(*col,1)
    return m


materials = {n:material(n,col) for n,col in {
    'Coat':(1,1,1),'Glint':(.98,.97,.94), 'Lid':(.031,.014,.009), 'Ear':(.103,.057,.032),
    'Nostril':(.005,.003,.003),'Hair':(.009,.005,.004),
    'Highlight':(.034,.017,.01),'Hoof':(.033,.026,.021)}.items()}
materials['Eye']=material('Eye',(.018,.006,.003),.07)
colors = body.data.color_attributes.new(name="CoatColor",type='FLOAT_COLOR',domain='POINT')
for v in body.data.vertices:
    colors.data[v.index].color = (*paint(v.co),1)
for o in parts:
    o.data.materials.append(materials['Coat' if o==body else o.name.split('.')[0]])
    for p in o.data.polygons:
        p.use_smooth=True
horse = join(parts)

# Skeleton pivots use parallel local axes. Drive these in horse_model.gd.
for polygon in horse.data.polygons:
    if polygon.material_index != 0:
        for index in polygon.vertices:
            horse.data.color_attributes['CoatColor'].data[index].color = (1,1,1,1)

arm = bpy.data.armatures.new("HorseRig")
rig = bpy.data.objects.new("HorseRig",arm)
scene.collection.objects.link(rig)
activate(rig)
bpy.ops.object.mode_set(mode='EDIT')


def bone(name, x, f, z, parent='Body'):
    b = arm.edit_bones.new(name)
    b.head = point(x,f,z)
    b.tail = b.head + Vector((0,0,.1))
    if parent:
        b.parent = arm.edit_bones[parent]
    horse.vertex_groups.new(name=name)


bone('Body',0,0,1.15,None)
bone('Neck',0,.45,1.215)
bone('Head',0,1.055,1.842,'Neck')
bone('Tail',0,-.884,1.412)
for sign, side in [(1,'L'),(-1,'R')]:
    bone('Front'+side,.20*sign,.55,1.085)
    bone('Knee'+side,.20*sign,.525,.543,'Front'+side)
    bone('Hind'+side,.20*sign,-.58,1.00)
    bone('Hock'+side,.20*sign,-.745,.59,'Hind'+side)

bpy.ops.object.mode_set(mode='OBJECT')
horse.parent = rig
horse.modifiers.new('Skin','ARMATURE').object = rig
hair = {v for p in horse.data.polygons if horse.data.materials[p.material_index].name in ('Hair','Highlight') for v in p.vertices}
for v in horse.data.vertices:
    x,y,z = v.co.x,-v.co.y,v.co.z
    side = 'L' if x > 0 else 'R'
    if v.index in hair and y<0:
        weights = {'Tail':ramp(-.825,-.97,y)}
    elif z>1.3 and y>.36:
        head = ramp(.963,1.09,y+max(0,1.78-z)*.26)
        neck = ramp(.49,.935,y+.49*(z-1.42))
        weights = {'Neck':neck*(1-head),'Head':head}
    elif y>0:
        leg = ramp(1.19,.793,z)*ramp(.206,.382,y)
        knee = ramp(.615,.469,z)
        weights = {'Front'+side:leg*(1-knee),'Knee'+side:leg*knee}
    else:
        leg = ramp(1.185,.84,z)*ramp(-.175,-.365,y)
        hock = ramp(.666,.525,z)
        weights = {'Hind'+side:leg*(1-hock),'Hock'+side:leg*hock}
    weights['Body'] = 1-sum(weights.values())
    for name,w in weights.items():
        if w>0:
            horse.vertex_groups[name].add([v.index],w,'REPLACE')

# Stable hide coordinates for markings, including when grazing or walking.
uv=horse.data.uv_layers.new(name='Hide')
for loop in horse.data.loops:
    x,y,z = horse.data.vertices[loop.vertex_index].co
    uv.data[loop.index].uv = (.5-.25*y+.05*x,1-z*.4)

activate(horse)
rig.select_set(True)
sys.path.insert(0, str(root/'tools/blender'))
import groom
nap = groom.grow(horse, 'horse')
if 'preview-only' not in sys.argv:
    bpy.ops.export_scene.gltf(filepath=str(root/'assets/models/horse/horse.glb'),
                          use_selection=True, export_animations=False,
                          export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True)


def meadow():
    # Short foreground blades and a wildflower verge, all excluded from the GLB.
    random.seed(85)
    verts,faces,indices = [],[],[]
    for _ in range(98000):
        x,y = random.uniform(-2.2,5.5),random.uniform(-2.8,5.9)
        height = random.uniform(.046,.19)*min(1,max(.28,.22*(x*x+y*y)))
        index = random.choice([0,1,1,2,2,3])
        for blade in range(3):
            a=random.uniform(0,2*pi)
            origin=Vector((x+random.uniform(-.05,.05),y+random.uniform(-.05,.05),-.008))
            span=Vector((cos(a),sin(a),0))*random.uniform(.002,.006)
            lean=Vector((-sin(a)+.32,cos(a),0))*height*.68
            tip=origin+Vector((0,0,height*random.uniform(.56,1.22)))+lean
            mid=(tip+origin)*.5-lean*.28
            i=len(verts)
            verts.extend([origin-span,origin+span,mid+span*.6,mid-span*.6,tip])
            faces.extend([(i,i+1,i+2,i+3),(i+3,i+2,i+4)])
            indices.extend([index,index])
        if random.random()<.033 and x*x+y*y>1.8:
            i=len(verts)
            c = tip
            r=random.uniform(.008,.025)
            for k in range(6):
                a=k*pi/3
                verts.append(c+Vector((r*cos(a),r*sin(a),.007)))
            verts.append(c)
            for k in range(6):
                faces.append((i+k,i+(k+1)%6,i+6))
                indices.append(4 if index==0 else 5)
    grass=mesh("Meadow",verts,faces)
    for col in [(.127,.20,.034),(.11,.164,.036),(.237,.276,.063),
                (.35,.293,.07),(.92,.56,.11),(.89,.82,.71)]:
        grass.data.materials.append(material("Meadow",col))
    for poly,idx in zip(grass.data.polygons,indices):
        poly.material_index=idx

    for j in range(3):
        m=material('Ridge',[(.085,.134,.063),(.102,.155,.137),(.18,.246,.251)][j])
        for i in range(-9,10):
            distance=11+8*j
            pos=Vector((.841,.541,0))*distance+Vector((-.541,.841,0))*i*3
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3,location=pos)
            hill=bpy.context.object
            hill.scale=(8,7,random.uniform(.22,1.3)+1.55*j)
            hill.data.materials.append(m)
            for p in hill.data.polygons:
                p.use_smooth=True
    trees = []
    leaf_colors = [material("Grove",c) for c in [(.028,.063,.027),(.041,.085,.029),(.059,.095,.039),(.079,.111,.048)]]
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2)
    proto=bpy.context.object
    for v in proto.data.vertices:
        v.co *= random.uniform(.82,1.24)
    for c in leaf_colors:
        proto.data.materials.append(c)
    for poly in proto.data.polygons:
        poly.material_index=random.randrange(4)
    for _ in range(230):
        pos=Vector((.841,.541,0))*random.uniform(7,11)+Vector((-.541,.841,0))*random.uniform(-12,12)
        h=random.uniform(.35,2.9)
        if -5 < pos.x-pos.y*1.55 < 6:
            h*=.31
        core=proto.copy()
        scene.collection.objects.link(core)
        core.location=pos
        core.scale=(.43,.43,h*.78)
        for k in range(44):
            bush=proto.copy()
            scene.collection.objects.link(bush)
            bush.location=pos+Vector((random.uniform(-.44,.44),random.uniform(-.44,.44),random.random()*h*.88))
            bush.rotation_euler.z=random.random()*pi
            w = random.uniform(.15,.32)
            bush.scale=(w,w,.92*w)
    bpy.data.objects.remove(proto,do_unlink=True)

def portrait():
    groom.preview(nap, root)
    meadow()
    # Relaxed staggered stance at rest.
    for name,pitch in [('FrontL',-.092),('FrontR',.14),('HindL',-.012),('HindR',.12)]:
        rig.pose.bones[name].rotation_mode='XYZ'
        rig.pose.bones[name].rotation_euler.x=pitch
    mat = materials['Coat']
    attr = mat.node_tree.nodes.new('ShaderNodeVertexColor')
    attr.layer_name='CoatColor'
    mat.node_tree.links.new(attr.outputs[0],mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    scene.world=bpy.data.worlds.new('Sky')
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes['Background']
    bg.inputs[0].default_value=(.53,.70,.94,1)
    bg.inputs[1].default_value=.75
    bpy.ops.mesh.primitive_plane_add(size=70)
    ground=bpy.context.object
    ground.data.materials.append(material('grass',(.033,.043,.012)))
    bpy.ops.object.light_add(type='SUN',location=(-3,-3,6))
    sun=bpy.context.object
    sun.data.energy=3
    sun.data.color=(1,.831,.63)
    sun.data.angle=.14
    sun.rotation_euler=Vector((.85,.64,-1.2)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add(location=(-4.83,-2.82,1.21))
    camera=scene.camera=bpy.context.object
    camera.rotation_euler=(Vector((0,-.19,1.078))-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.lens=50
    camera.data.dof.use_dof=True
    camera.data.dof.focus_distance=5.62
    camera.data.dof.aperture_fstop=4.8
    scene.view_settings.look='AgX - Medium High Contrast'
    bpy.ops.object.light_add(type='AREA',location=(1,3,4))
    rim=bpy.context.object
    rim.data.energy=390
    rim.data.color=(1,.74,.43)
    rim.data.shape='DISK'
    rim.data.size=3.0
    rim.rotation_euler=Vector((-1,-3,-3)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.light_add(type='AREA',location=(-1.5,-2.5,2.4))
    glint=bpy.context.object
    glint.data.energy=28
    glint.data.shape='DISK'
    glint.data.size=.6
    glint.rotation_euler=Vector((1.45,1.3,-.6)).to_track_quat('-Z','Y').to_euler()
    scene.render.engine='CYCLES'
    scene.cycles.samples=16
    scene.cycles.use_denoising=True
    scene.render.resolution_x=1500
    scene.render.resolution_y=1100
    scene.render.resolution_percentage=100
    scene.render.filepath=str(root/'screenshots/characters/horse.png')
    bpy.ops.render.render(write_still=True)
    if 'closeup' in sys.argv:
        groom.closeup(scene, 'horse', root)

if "portrait" in sys.argv:
    portrait()
