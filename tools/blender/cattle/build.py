"""Blender -b --factory-startup --python tools/blender/cattle/build.py [-- portrait]."""
import bpy
import math
import random
import sys
from pathlib import Path
from math import sin, cos, pi
from mathutils import Vector
from mathutils.noise import noise

random.seed(842)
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


def strand(points, thickness, name, sides=5):
    verts,faces=[],[]
    path = [point(*p) for p in points]
    for i,c in enumerate(path):
        axis = (path[min(len(path)-1,i+1)]-path[max(0,i-1)]).normalized()
        a = axis.cross(Vector((0,1,0)) if abs(axis.x)>.95 else Vector((1,0,0))).normalized()
        b = axis.cross(a)
        for j in range(sides):
            ang = 2*pi*j/sides
            verts.append(c+thickness[i]*(a*cos(ang)+b*sin(ang)))
            if i:
                k = i*sides+j
                m = i*sides+(j+1)%sides
                faces.append((k-sides,m-sides,m,k))
    return mesh(name,verts,faces)


def ramp(a,b,t):
    f = min(1,max(0,(t-a)/(b-a)))
    return f*f*(3-2*f)


def material(name,col,rough=.60):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Roughness'].default_value=rough
    p.inputs['Base Color'].default_value=(*col,1)
    return m


# Adult pasture cow. Sections run from the pin bones to the brisket.
loft([(0,y,(a+b)*.5,w,(b-a)*.5) for y,w,a,b in [
    (-1.09,.08,.91,1.22),(-1.04,.231,.79,1.29),(-.95,.31,.663,1.329),
    (-.82,.352,.62,1.362),(-.65,.36,.613,1.39),(-.49,.332,.58,1.355),
    (-.32,.37,.548,1.35),(-.11,.407,.519,1.335),(.12,.418,.511,1.343),
    (.32,.389,.529,1.375),(.48,.346,.529,1.396),(.64,.312,.554,1.348),
    (.77,.26,.593,1.298),(.86,.194,.711,1.211),(.92,.088,.85,1.091)]], 'length',64)

def profile(x, rows):
    loft([(x,y,z,w,d) for z,y,w,d in rows],steps=20)

# Muscular neck, loose brisket folds and dewlap.
loft([(0,y,z,w,d) for y,z,w,d in [
    (.46,1.04,.27,.325),(.65,1.027,.287,.322),(.78,1.057,.247,.302),
    (.92,1.126,.196,.275),(1.035,1.229,.171,.229),(1.17,1.306,.129,.163)]],'length',28)
profile(0,[(.554,.773,.027,.071),(.644,.827,.048,.118),(.763,.918,.05,.106),
           (.921,1.009,.057,.127),(1.037,1.067,.07,.111),(1.159,1.137,.098,.1)])
# Broad poll, tapered nasal bridge, jaw.
profile(0,[(.925,1.385,.062,.071),(.969,1.385,.113,.115),(1.031,1.369,.128,.136),
           (1.102,1.326,.115,.144),(1.159,1.266,.132,.178),(1.263,1.197,.176,.199),
           (1.366,1.174,.194,.178),(1.433,1.157,.19,.156),(1.529,1.135,.173,.129),
           (1.581,1.122,.145,.095),(1.606,1.119,.043,.039)])
oval((0,-.565,.582),(.199,.246,.143))
for s in (-1,1):
    oval((s*.106,1.199,1.241),(.083,.126,.126),-25)
    oval((s*.149,1.27,1.423),(.072,.093,.041),-24)
    oval((s*.196,.567,.956),(.136,.259,.366),-21)
    oval((s*.137,.716,.808),(.108,.145,.234),25)
    profile(s*.211,[(.052,.625,.054,.072),(.155,.589,.068,.07),(.211,.581,.049,.054),
        (.355,.587,.045,.054),(.432,.59,.064,.083),(.492,.587,.065,.072),(.62,.525,.087,.116),
        (.78,.479,.128,.152),(.94,.572,.124,.159),(1.14,.582,.106,.157)])
    oval((s*.206,-.807,.983),(.162,.272,.357),6)
    profile(s*.218,[(.05,-.804,.059,.067),(.16,-.838,.065,.078),(.254,-.86,.047,.055),
        (.365,-.878,.052,.059),(.458,-.864,.06,.098),(.514,-.811,.067,.117),
        (.589,-.772,.098,.158),(.712,-.749,.128,.237),(.84,-.795,.142,.252),
        (1.046,-.81,.142,.227),(1.22,-.765,.128,.19)])
    for y in (-.653,-.495):
        profile(s*.077,[(.366,y,.012,.013),(.38,y,.019,.019),(.479,y,.029,.03)])
body=join(parts)
body.name='Cow'
body.data.remesh_voxel_size=.008
bpy.ops.object.voxel_remesh()
for kind, settings in [('SMOOTH',dict(factor=.8,iterations=14)),('DECIMATE',dict(ratio=13500/len(body.data.polygons)))]:
    modifier=body.modifiers.new(kind,kind)
    for k,v in settings.items():
        setattr(modifier,k,v)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
parts=[body]

# Muzzle pad, chin and lip line.
def nose_surface(x, z):
    # Front intersection of the tilted muzzle ellipsoid.
    a = math.radians(15)
    dz = z-1.017
    c, s = cos(a), sin(a)
    A = (c/.116)**2 + (s/.085)**2
    B = dz*c*s*(1/.085**2 - 1/.116**2)
    C = (x/.142)**2 + (s*dz/.116)**2 + (c*dz/.085)**2 - 1
    return 1.443 + (math.sqrt(B*B-A*C)-B)/A


oval((0,1.443,1.017),(.142,.116,.085),-15,'Nose')
oval((0,1.421,.953),(.116,.096,.04),-7,'Chin')
for s in (-1,1):
    nostril = oval((0,0,0),(.031,.004,.015),0,'Dark')
    for v in nostril.data.vertices:
        x = .078 + v.co.x
        z = 1.032 + v.co.z + v.co.x*.25
        v.co = point(s*x,nose_surface(x,z)+.0001-v.co.y,z)
    if s < 0:
        nostril.data.flip_normals()
    # The upper alar fold catches light over a dark, tapered nostril.
    fold = []
    thickness = []
    for i in range(19):
        t = pi * (i / 12 - .16)
        x = .078 + .031*cos(t)
        z = 1.032+.018*sin(t)+.008*cos(t)
        fold.append((s*x,nose_surface(x,z)-.001,z))
        thickness.append(.001+.006*sin(pi*i/18))
    strand(fold, thickness,'Nose',8)
    strand([(s*x,y,z) for x,y,z in [(0,1.54,.966),(.05,1.531,.97),(.101,1.486,.966),
            (.123,1.425,.971),(.122,1.376,.987)]],[.003,.005,.006,.005,.001],'Dark')
    oval((s*.189,1.277,1.382),(.031,.057,.034),-12,'Lid')
    oval((s*.202,1.281,1.381),(.026,.043,.024),-12,'Eye')
    oval((s*.222,1.293,1.384),(.008,.025,.011),-12,'Dark')
    oval((s*.229,1.304,1.393),(.003,.005,.003),0,'Ivory')
    for j in range(16):
        f=1.248+j*.004
        z=1.398+.008*sin(j*.21)
        strand([(s*.209,f,z),(s*.227,f,z+.005),(s*.236,f,z+.018)],
               [.0016,.0009,.0001],'Dark',3)
        f=1.472+j*.003
        x=.126-.041*(j/15)**2
        z=.996+.012*sin(j*2.7)
        strand([(s*x,f,z),(s*(x+.016),f+.008,z-.002),(s*(x+.036+.009*cos(j)),f+.018+.013*sin(j),z-.01+.012*sin(j*2.2))],
               [.00065,.00036,.00008],'Ivory',3)
    # Elliptical leaf ears, dark inner surface, pale curved horns.
    for inner in (False,True):
        verts,faces=[],[]
        for i in range(13):
            t=i/12
            w=(.002+.076*sin(pi*t)**.7)*(1 if not inner else .73)
            for j in range(12):
                a=j*pi/6
                verts.append(point(s*(.139+.274*t),1.121+(.026*cos(a)+int(inner)*.021)*sin(pi*t)**.55-.065*t,
                                   1.422+.033*sin(pi*t)-.072*t+w*sin(a)))
                if i:
                    k=i*12+j
                    n=i*12+(j+1)%12
                    faces.append((k-12,n-12,n,k)[::s])
        mesh('Ear' if inner else 'Chestnut',verts,faces)
    horn = [(s*x,y,z) for x,y,z in [(.123,1.122,1.527),(.203,1.115,1.557),(.271,1.128,1.578),
            (.339,1.157,1.598),(.396,1.196,1.644),(.428,1.235,1.704),(.439,1.263,1.774)]]
    strand(horn,[.057,.052,.044,.036,.029,.018,.001],'Horn',16)

    for x,y in [(.211,.63),(.218,-.792)]:
        for toe in [-1,1]:
            loft([(x*s+toe*d,y+b,z,w,h) for z,d,b,w,h in [
                (.0,.042,.024,.037,.089),(.018,.041,.022,.04,.087),
                (.064,.037,0,.036,.075),(.098,.027,-.02,.027,.059)]],name='Hoof')

strand([(0,-1.014,1.311),(0,-1.095,1.24),(0,-1.126,.987),(.019,-1.127,.701),
        (.052,-1.128,.48)],[.045,.038,.028,.022,.023],'Chestnut',10)
for _ in range(90):
    x=random.uniform(-.041,.041)
    y=random.uniform(-.027,.027)
    strand([(.032,-1.121,.593),(.045+x,-1.13+y,.483),(.063+x,-1.14+y,.376),
            (.084+x,-1.147+y,random.uniform(.235,.344))],[.008,.012,.011,.0005],'Lid',4)
for _ in range(140):
    x=random.uniform(-.128,.128)
    h = random.uniform(-.024,.018)
    width = random.uniform(.002,.008)
    strand([(x,1.126,1.543),(x,1.155,1.587-abs(x)*.20+h),(x+.009,1.206,1.601-abs(x)*.27+h),
            (x+.024+h,1.25+h,1.535+random.uniform(-.03,.03))],[.008,width,width*.8,.0003],'Ivory',4)

def paint(v):
    x,y,z=v.x,-v.y,v.z
    n=.32*noise(v*8)+.22*noise(v*26)+.08*noise(v*62)
    shade=(.56+.51*ramp(.45,1.34,z))*(1+n)
    if -.737<y<-.349 and abs(x)<.155 and z<.49:
        return Vector((.45,.218,.14))*shade
    white=max(ramp(1.012,1.042,y+n*.19),ramp(.3,.248,z+n*.3),
              ramp(.66,.592,z+abs(x)*.56+n*.43),ramp(1.315,1.345,z-abs(x)*.86+n*.22)*ramp(.07,.53,y))
    return Vector((.181,.041,.014)).lerp(Vector((.793,.729,.574)),white)*shade

materials={n:material(n,col) for n,col in {
    'Coat':(1,1,1),'Lid':(.074,.029,.017),'Ear':(.27,.105,.069),'Ivory':(.77,.706,.57),
    'Horn':(.58,.467,.301),'Dark':(.008,.005,.004),
    'Chestnut':(.173,.033,.012),'Hoof':(.061,.049,.035),'Chin':(.42,.212,.148)}.items()}
materials['Eye']=material('Eye',(.029,.01,.006),.09)
materials['Nose']=material('Nose',(.385,.172,.12),.34)
colors = body.data.color_attributes.new(name="CoatColor",type='FLOAT_COLOR',domain='POINT')
for v in body.data.vertices:
    colors.data[v.index].color = (*paint(v.co),1)
for o in parts:
    o.data.materials.append(materials['Coat' if o==body else o.name.split('.')[0]])
    for p in o.data.polygons:
        p.use_smooth=True
cow = join(parts)

# Skeleton pivots use parallel local axes. Drive these in cattle_model.gd.
for polygon in cow.data.polygons:
    if polygon.material_index != 0:
        for index in polygon.vertices:
            cow.data.color_attributes['CoatColor'].data[index].color = (1,1,1,1)

arm = bpy.data.armatures.new("CattleRig")
rig = bpy.data.objects.new("CattleRig",arm)
scene.collection.objects.link(rig)
activate(rig)
bpy.ops.object.mode_set(mode='EDIT')


def bone(name, x, f, z, parent='Body'):
    b = arm.edit_bones.new(name)
    b.head = point(x,f,z)
    b.tail = b.head + Vector((0,0,.1))
    if parent:
        b.parent = arm.edit_bones[parent]
    cow.vertex_groups.new(name=name)



bone('Body',0,0,1.01,None)
bone('Neck',0,.53,1.08)
bone('Head',0,1.15,1.35,'Neck')
bone('Tail',0,-1.035,1.31)
for sign, side in [(1,'L'),(-1,'R')]:
    bone('Front'+side,.211*sign,.565,.91)
    bone('Knee'+side,.211*sign,.59,.444,'Front'+side)
    bone('Hind'+side,.218*sign,-.751,.914)
    bone('Hock'+side,.218*sign,-.862,.462,'Hind'+side)

bpy.ops.object.mode_set(mode='OBJECT')
cow.parent = rig
cow.modifiers.new('Skin','ARMATURE').object = rig
details = {v for p in cow.data.polygons if p.material_index != 0 for v in p.vertices}
for v in cow.data.vertices:
    x,y,z = v.co.x,-v.co.y,v.co.z
    side = 'L' if x > 0 else 'R'
    if v.index in details and y<-.97:
        weights = {'Tail':ramp(-1.014,-1.092,y)}
    elif y>.745 or (z>.92 and y>.43):
        head = ramp(.986,1.122,y+.22*max(0,1.33-z))
        if v.index in details:
            head=1.
        neck = ramp(.536,.933,y+.1*(z-1.11))
        weights = {'Neck':neck*(1-head),'Head':head}
    elif y>0:
        leg = ramp(1.05,.562,z)*ramp(.285,.48,y)*ramp(.045,.146,abs(x))
        knee = ramp(.518,.358,z)
        weights = {'Front'+side:leg*(1-knee),'Knee'+side:leg*knee}
    else:
        leg = ramp(1.08,.61,z)*ramp(-.473,-.703,y)*ramp(.078,.173,abs(x))
        hock = ramp(.538,.392,z)
        weights = {'Hind'+side:leg*(1-hock),'Hock'+side:leg*hock}
    weights['Body'] = 1-sum(weights.values())
    for name,w in weights.items():
        if w>0:
            cow.vertex_groups[name].add([v.index],w,'REPLACE')

# Stable hide coordinates for markings, including when grazing or walking.
uv=cow.data.uv_layers.new(name='Hide')
for loop in cow.data.loops:
    x,y,z = cow.data.vertices[loop.vertex_index].co
    uv.data[loop.index].uv = (.5-.25*y+.05*x,1-z*.4)

# Batch all matte detail into one vertex-coloured draw.
detail = material('Detail', (1,1,1))
slots = [materials['Coat'], detail, materials['Eye'], materials['Nose']]
indices = []
for face in cow.data.polygons:
    mat = cow.data.materials[face.material_index]
    if mat not in slots:
        colour = mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value
        for index in face.vertices:
            v = cow.data.vertices[index].co
            if mat == materials['Horn']:
                ratio = ramp(1.619,1.77,v.z)
                rgb = Vector(colour[:3]).lerp(Vector((.058,.032,.01)),ratio)
                cow.data.color_attributes['CoatColor'].data[index].color = (*rgb,1)
            else:
                cow.data.color_attributes['CoatColor'].data[index].color = colour
        mat = detail
    indices.append(slots.index(mat))
cow.data.materials.clear()
for mat in slots:
    cow.data.materials.append(mat)
for face, idx in zip(cow.data.polygons, indices):
    face.material_index = idx
activate(cow)
rig.select_set(True)
sys.path.insert(0, str(root/'tools/blender'))
import groom
nap = groom.grow(cow, 'cattle')
if 'preview-only' not in sys.argv:
    bpy.ops.export_scene.gltf(filepath=str(root/'assets/models/cattle/cattle.glb'),
                          use_selection=True, export_animations=False,
                          export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True)


def meadow():
    # Short foreground blades and a wildflower verge, all excluded from the GLB.
    random.seed(85)
    verts,faces,indices = [],[],[]
    for _ in range(48000):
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
    for _ in range(140):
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
    rig.pose.bones['Tail'].rotation_mode='XYZ'
    rig.pose.bones['Tail'].rotation_euler.z=-.49
    for mat in [materials['Coat'], detail]:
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
    bpy.ops.object.camera_add(location=(-4.54,-3.28,1.19))
    camera=scene.camera=bpy.context.object
    camera.rotation_euler=(Vector((0,-.19,.895))-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.lens=54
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
    scene.cycles.samples=12
    scene.cycles.use_denoising=True
    scene.render.resolution_x=1500
    scene.render.resolution_y=1100
    scene.render.resolution_percentage=100
    scene.render.filepath=str(root/'screenshots/characters/cattle.png')
    bpy.ops.render.render(write_still=True)
    if 'closeup' in sys.argv:
        groom.closeup(scene, 'cattle', root)

if "portrait" in sys.argv:
    portrait()
