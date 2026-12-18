"""Blender -b --factory-startup --python tools/blender/sheep/build.py [-- portrait]."""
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


def loft(rows, axis='height', steps=16, name='Fleece'):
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


def oval(center, radius, angle=0, name='Fleece'):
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


def fuse(name, size, budget):
    obj = join(parts)
    parts[:] = [obj]
    obj.name = name
    obj.data.remesh_voxel_size = size
    bpy.ops.object.voxel_remesh()
    for kind, attrs in [('SMOOTH', dict(factor=.86, iterations=6)),
                        ('DECIMATE',dict(ratio=min(1,budget/len(obj.data.polygons)/2)))]:
        mod = obj.modifiers.new(kind, kind)
        for k, v in attrs.items():
            setattr(mod, k, v)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    parts.clear()
    return obj


# Broad low brisket, heavy flanks and raised withers. Tuck at the hind leg.
loft([(0,y,(hi+lo)/2,w,(hi-lo)/2) for y,w,lo,hi in [
    (-.59,.05,.56,.63),(-.56,.16,.43,.75),(-.48,.23,.36,.817),
    (-.37,.25,.325,.832),(-.24,.249,.325,.816),(-.105,.262,.275,.81),
    (.06,.268,.268,.819),(.20,.246,.278,.83),(.31,.237,.29,.855),
    (.42,.198,.32,.827),(.5,.126,.435,.727),(.525,.08,.54,.67)]], 'length', 32)
loft([(0,y,z,w,d) for z,y,w,d in [
    (.416,.31,.16,.165),(.55,.335,.207,.19),(.73,.375,.193,.18),
    (.82,.413,.162,.168),(.91,.462,.134,.125),(.968,.506,.102,.107),
    (1.004,.564,.08,.076),(1.016,.583,.039,.037)]],steps=28)
for sign in [-1,1]:
    oval((sign*.115,-.408,.469),(.117,.157,.204),-16)
    oval((sign*.112,.309,.467),(.105,.127,.191),15)
wool = fuse('Fleece',.007,23500)
from mathutils.noise import voronoi

# Displace and darken grooves between locks, with shorter nap on the neck.
fleece_colours = []
offsets = []
for v in wool.data.vertices:
    p = v.co
    tuft = p*19 + Vector((noise(p*6),noise(p*10),noise(p*7)))*.65
    d = voronoi(tuft)[0]
    valley = ramp(.01,.32,d[1]-d[0])
    nap = .58*noise(p*53)+.22*noise(p*117)
    length = (.003+valley*.009+.013*nap+.017*noise(p*12))*ramp(1.13,.77,p.z)
    offsets.append(v.normal*length)
    tone = (.69+.2*valley+.28*nap+.24*noise(p*6))*(.55+.45*ramp(.28,.78,p.z))
    fleece_colours.append((tone,tone*.872,tone*.64,1))
for v, off in zip(wool.data.vertices,offsets):
    v.co += off

# Forehead, cheeks and arched bridge down to a narrow split upper lip.
loft([(0,y,z,w,d) for y,z,w,d in [
    (.494,.87,.052,.056),(.545,.888,.091,.111),(.59,.884,.105,.117),
    (.64,.875,.103,.119),(.696,.85,.085,.104),(.731,.825,.066,.088),
    (.779,.796,.058,.072),(.818,.766,.056,.055),(.851,.753,.049,.043),
    (.869,.751,.027,.028)]], 'length', 26)
for s in [-1,1]:
    oval((s*.083,.667,.909),(.027,.047,.021),-11)
    oval((s*.055,.617,.841),(.054,.072,.062),-12)
head = fuse('Hair',.003,4900)
parts[:] = [wool, head]
oval((0,.833,.732),(.05,.037,.019),-17,'Hair')
oval((0,.853,.76),(.052,.026,.029),-23,'Nose')
for s in [-1,1]:
    x = s*.126
    # Haunch, pronounced hock, pastern and two separate toes.
    for front in [True,False]:
        f = .323 if front else -.398
        rows = [(.027,.008,.024,.027),(.074,-.012,.025,.025),(.102,-.017,.026,.026),
                (.144,-.01,.018,.021),(.209,0,.02,.025),(.253,.001,.025,.032),
                (.29,-.008,.026,.033),(.37,-.037,.044,.055),(.49,-.047,.063,.078)] if front else [
                (.024,.003,.025,.028),(.071,-.021,.025,.024),(.106,-.031,.026,.027),
                (.151,-.032,.021,.022),(.202,-.044,.022,.025),(.237,-.049,.03,.041),
                (.257,-.041,.033,.039),(.325,.014,.042,.065),(.4,.062,.064,.094),(.49,.04,.08,.1)]
        loft([(x,f+df,z,w,d) for z,df,w,d in rows],name='Hair')
        for side in [-1,1]:
            loft([(x+side*.015,f+.019,0,.014,.042),(x+side*.015,f+.019,.012,.014,.041),
                  (x+side*.012,f+.005,.042,.013,.028),(x+side*.008,f+.003,.049,.01,.023)],
                  steps=10,name='Hoof')
    # Laterally extended auricles with a curled rim and warm inner pinna.
    for inner in [False,True]:
        verts, faces = [],[]
        for i in range(13):
            t = i/12
            radius = .003+.039*sin(pi*t)**.65
            for j in range(16):
                a = 2*pi*j/16
                dy = .018*sin(a) + .019*cos(a)**2
                if inner:
                    dy = .008+.014*sin(a)+.012*cos(a)**2
                verts.append(point(s*(.069+.197*t),.55-.039*t+dy*(1-t**6),
                                   .934+.018*sin(4*t)+radius*cos(a)*(.70 if inner else 1)))
                if i:
                    k = i*16+j
                    l = i*16+(j+1)%16
                    faces.append((k-16,l-16,l,k) if s>0 else (k,l,l-16,k-16))
        mesh('Ear' if inner else 'Hair',verts,faces)
    oval((s*.102,.668,.894),(.011,.026,.016),-20,'Lid')
    oval((s*.109,.673,.895),(.007,.020,.011),-15,'Iris')
    oval((s*.114,.675,.895),(.003,.017,.005),-11,'Pupil')
    oval((s*.116,.68,.899),(.0014,.002,.0016),0,'Glint')
    for j in range(12):
        f=.656+j*.003
        z=.904+.004*sin(j*.29)
        strand([(s*.105,f,z),(s*.114,f,z+.003),(s*.122,f,z+.011)],
               [.001,.00065,.0001],'Lid',3)
        x=.045-.012*(j/11)**2
        f=.838+j*.002
        z=.748+.005*sin(j*2.63)
        strand([(s*x,f,z),(s*(x+.011),f+.007,z),(s*(x+.024+.004*cos(j)),f+.014+.008*sin(j),z-.007+.006*sin(j*2.7))],
               [.00055,.00036,.00008],'Hair',3)
    oval((s*.032,.872,.763),(.012,.003,.006),-28,'Lid')
    strand([(0,.876,.74),(s*.028,.866,.736),(s*.047,.847,.734),
           (s*.052,.824,.733),(s*.053,.802,.743)], [.002,.002,.003,.002,.0008],'Lid')
strand([(0,.877,.74),(0,.88,.758),(0,.875,.769)],[.0018,.0018,.0006],'Lid')
oval((0,-.565,.528),(.056,.067,.135),-13,'Tail')
palette = {'Fleece':(1,1,1),'Hair':(.027,.018,.014),'Ear':(.135,.064,.049),
           'Lid':(.006,.004,.003),'Iris':(.124,.060,.019),'Pupil':(.004,.002,.001),
           'Glint':(.92,.9,.82),'Nose':(.017,.014,.012),'Hoof':(.043,.034,.028),'Tail':(.57,.48,.34)}
mats = {k:material(k,c,.14 if k in ['Iris','Pupil'] else .77) for k,c in palette.items()}
for obj in parts:
    obj.data.materials.append(mats['Fleece' if obj.name=='Tail' else obj.name.split('.')[0]])
    for p in obj.data.polygons:
        p.use_smooth=True
sheep=join(parts)
sheep.name='Sheep'
colors=sheep.data.color_attributes.new(name='Nap',type='FLOAT_COLOR',domain='POINT')
for v in sheep.data.vertices:
    colors.data[v.index].color = fleece_colours[v.index] if v.index<len(fleece_colours) else ((.58,.48,.34,1) if -v.co.y < -.502 else (1,1,1,1))
uv=sheep.data.uv_layers.new(name='Wool')
for loop in sheep.data.loops:
    x,y,z=sheep.data.vertices[loop.vertex_index].co
    uv.data[loop.index].uv=(.5-y+.44*x,1-z-.25*x)

arm = bpy.data.armatures.new('EweRig')
rig = bpy.data.objects.new('EweRig',arm)
scene.collection.objects.link(rig)
activate(rig)
bpy.ops.object.mode_set(mode='EDIT')


def bone(name,x,f,z,parent='Body'):
    b=arm.edit_bones.new(name)
    b.head=point(x,f,z)
    b.tail=b.head+Vector((0,0,.07))
    if parent:
        b.parent=arm.edit_bones[parent]
    sheep.vertex_groups.new(name=name)


bone('Body',0,0,.55,None)
bone('Neck',0,.29,.60)
bone('Head',0,.59,.9,'Neck')
bone('Tail',0,-.53,.653)
for s,side in [(1,'L'),(-1,'R')]:
    bone('Ear'+side,s*.076,.55,.934,'Head')
    bone('Arm'+side,s*.126,.323,.479)
    bone('Knee'+side,s*.126,.323,.25,'Arm'+side)
    bone('Hip'+side,s*.126,-.398,.472)
    bone('Hock'+side,s*.126,-.446,.242,'Hip'+side)
bpy.ops.object.mode_set(mode='OBJECT')
sheep.parent=rig
sheep.modifiers.new('Skin','ARMATURE').object=rig
for v in sheep.data.vertices:
    x,y,z=v.co.x,-v.co.y,v.co.z
    side='L' if x>0 else 'R'
    if z>.87 and abs(x)>.105 and .45<y<.59:
        w={'Ear'+side:1}
    elif y>.27 and z>.55:
        h=ramp(.48,.578,y)*ramp(.58,.751,z)
        n=ramp(.33,.56,y+.47*(z-.64))
        w={'Head':h,'Neck':n*(1-h)}
    elif z<.5:
        leg=ramp(.483,.29,z)*ramp(.125,.285,abs(y))
        knee=ramp(.29,.215,z)
        w={('Arm' if y>0 else 'Hip')+side:leg*(1-knee),
           ('Knee' if y>0 else 'Hock')+side:leg*knee}
    else:
        w={}
    if y<-.558 and z<.67:
        w={'Tail':ramp(-.55,-.59,y)}
    w['Body']=1-sum(w.values())
    for name,value in w.items():
        if value>0:
            sheep.vertex_groups[name].add([v.index],value,'REPLACE')
activate(sheep)
rig.select_set(True)
sys.path.insert(0, str(root/'tools/blender'))
import groom
nap = groom.grow(sheep, 'sheep')
bpy.ops.export_scene.gltf(filepath=str(root/'assets/models/sheep/sheep.glb'), use_selection=True,
                          export_animations=False, export_vertex_color='ACTIVE')


def portrait():
    groom.preview(nap, root)
    mat=mats['Fleece']
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    attr=nodes.new('ShaderNodeVertexColor')
    attr.layer_name='Nap'
    p=nodes['Principled BSDF']
    link(attr.outputs[0],p.inputs['Base Color'])
    p.inputs['Sheen Weight'].default_value=.31
    grain=nodes.new('ShaderNodeTexNoise')
    grain.inputs['Scale'].default_value=138
    bump=nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value=.68
    bump.inputs['Distance'].default_value=.007
    link(grain.outputs[0],bump.inputs['Height'])
    link(bump.outputs[0],p.inputs['Normal'])
    scene.world=bpy.data.worlds.new('Sky')
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes['Background']
    bg.inputs[0].default_value=(.48,.67,.91,1)
    bg.inputs[1].default_value=.65
    bpy.ops.mesh.primitive_plane_add(size=70,location=(0,0,-.002))
    bpy.context.object.data.materials.append(material('Sward',(.097,.135,.039)))
    verts,faces=[],[]
    for i in range(65000):
        a=random.uniform(0,2*pi)
        x,y=random.uniform(-1.6,3),random.uniform(-1.7,3)
        base=Vector((x,y,-.002))
        span=Vector((sin(a),cos(a),0))*.003
        h=random.uniform(.024,.112)*min(1,.32+x*x+y*y)
        tip=base+Vector((.29+.48*cos(a),.52*sin(a),1))*h
        j=len(verts)
        verts.extend([base-span,base+span,tip])
        faces.append((j,j+1,j+2))
    field=mesh('Grass',verts,faces)
    for c in [(.138,.218,.048),(.224,.27,.038),(.086,.163,.028),(.325,.321,.092)]:
        field.data.materials.append(material('Grass',c))
    for poly in field.data.polygons:
        poly.material_index=random.randrange(4)
    for row in range(3):
        m=material('Hill',[(.136,.206,.063),(.087,.157,.088),(.217,.304,.329)][row])
        for i in range(-4,5):
            pos=Vector((.8,.60,0))*(6+7*row)+Vector((-.60,.8,0))*i*3
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3,location=pos)
            hill=bpy.context.object
            hill.scale=(4,4,random.uniform(.32,.68)+.82*row)
            hill.data.materials.append(m)
            for p in hill.data.polygons:
                p.use_smooth=True
    bpy.ops.object.light_add(type='SUN',location=(-3,1,6))
    sun=bpy.context.object
    sun.data.energy=3.5
    sun.data.color=(1,.868,.69)
    sun.data.angle=.13
    sun.rotation_euler=Vector((.65,-.64,-1.2)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.light_add(type='AREA',location=(-.9,-1.7,1.8))
    key=bpy.context.object
    key.data.energy=59
    key.data.size=1.6
    key.rotation_euler=Vector((.9,1.3,-1.2)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add(location=(-2.17,-1.96,.79))
    camera=scene.camera=bpy.context.object
    target=Vector((0,-.13,.495))
    camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.lens=57
    camera.data.dof.use_dof=True
    camera.data.dof.focus_distance=(camera.location-target).length-.25
    camera.data.dof.aperture_fstop=3.8
    scene.render.engine='CYCLES'
    scene.cycles.samples=12
    scene.cycles.use_denoising=True
    scene.view_settings.look='AgX - Medium High Contrast'
    scene.render.resolution_x=1500
    scene.render.resolution_y=1100
    scene.render.resolution_percentage=100
    scene.render.filepath=str(root/'screenshots/characters/sheep.png')
    bpy.ops.render.render(write_still=True)
    if 'closeup' in sys.argv:
        groom.closeup(scene, 'sheep', root)


if 'portrait' in sys.argv:
    portrait()
