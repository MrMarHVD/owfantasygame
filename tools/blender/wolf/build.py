"""Blender -b --factory-startup --python tools/blender/wolf/build.py [-- portrait]."""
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


def profile(rows, name='Coat'):
    loft([(0,f,(hi+lo)/2,w,(hi-lo)/2) for f,w,lo,hi in rows], 'length', 24, name)


# Long lumbar region, deep ribcage, tucked flank, thick winter ruff.
profile([(-.49,.045,.58,.67),(-.45,.113,.509,.741),(-.36,.149,.488,.789),
         (-.26,.138,.495,.803),(-.164,.12,.512,.793),(-.062,.129,.474,.785),
         (.072,.154,.419,.791),(.20,.163,.389,.812),(.302,.143,.397,.821),
         (.386,.118,.433,.809),(.435,.082,.515,.779),(.454,.035,.568,.704)])
loft([(0,f,z,w,d) for z,f,w,d in [
    (.485,.333,.077,.063),(.56,.327,.134,.14),(.688,.342,.166,.178),
    (.78,.385,.169,.186),(.844,.44,.144,.171),(.902,.485,.127,.143),
    (.94,.547,.103,.124),(.952,.57,.086,.084)]])
# Cranium and sloping nasal bridge.
profile([(.487,.06,.773,.922),(.533,.111,.747,.959),(.59,.133,.744,.975),
         (.644,.115,.757,.965),(.68,.093,.775,.934),(.71,.078,.782,.893),
         (.746,.066,.78,.872),(.813,.057,.781,.862),(.848,.044,.791,.852),
         (.856,.028,.804,.84)])
for s in [-1,1]:
    oval((s*.092,.578,.836),(.057,.082,.069),27)
    oval((s*.056,.682,.912),(.034,.033,.014),-16)
    oval((s*.033,.79,.808),(.033,.06,.028),1)
    # Shoulder, elbow, carpus and pastern.
    loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.022,.091,.286,.043,.045),(.073,.092,.271,.039,.043),
        (.141,.096,.257,.032,.031),(.182,.097,.249,.036,.038),
        (.229,.098,.253,.03,.032),(.308,.104,.25,.036,.043),
        (.398,.108,.237,.048,.066),(.454,.112,.223,.053,.077),
        (.525,.108,.263,.069,.094),(.609,.092,.296,.077,.107),
        (.713,.091,.267,.075,.112),(.794,.081,.217,.049,.062)]])
    # Heavy haunch tapering into forward stifle and angular rear hock.
    loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.025,.094,-.364,.039,.04),(.081,.095,-.392,.033,.036),
        (.161,.098,-.426,.028,.029),(.21,.10,-.44,.036,.044),
        (.244,.104,-.429,.04,.052),(.324,.11,-.36,.048,.076),
        (.417,.115,-.293,.062,.105),(.491,.107,-.293,.076,.129),
        (.591,.096,-.332,.079,.153),(.689,.089,-.345,.075,.137),
        (.748,.073,-.348,.056,.091),(.78,.069,-.331,.035,.052)]])
    for f in [.29,-.36]:
        oval((s*.093,f,.049),(.054,.064,.043))
        for i in [-1.5,-.5,.5,1.5]:
            oval((s*.093+i*.028,f+.06-.017*abs(i),.03),(.018,.04,.03),-11)

body = join(parts)
body.name = 'Wolf'
body.data.remesh_voxel_size = .004
bpy.ops.object.voxel_remesh()
for kind, settings in [('SMOOTH',dict(factor=.78,iterations=6)),('DECIMATE',dict(ratio=34000/len(body.data.polygons)/2))]:
    modifier = body.modifiers.new(kind,kind)
    for k,v in settings.items():
        setattr(modifier,k,v)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
parts = [body]
tail = loft([(0,f,z,w,d) for z,f,w,d in [
    (.194,-.719,.009,.012),(.225,-.691,.038,.045),(.288,-.661,.062,.064),
    (.362,-.645,.075,.078),(.429,-.613,.078,.092),(.546,-.557,.076,.102),
    (.626,-.489,.065,.091),(.699,-.425,.047,.067),(.723,-.403,.03,.041)]])
# Pinnae have recessed pink-grey bowls under a folded rim.
ears = []
for s in [-1,1]:
    ears.append(loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.916,.075,.579,.055,.05),(.962,.083,.573,.053,.041),
        (1.01,.094,.576,.036,.023),(1.067,.109,.588,.012,.008),
        (1.075,.111,.59,.004,.004)]]))
    ears.append(loft([(s*x,f,z,w,d) for z,x,f,w,d in [
        (.952,.085,.607,.029,.009),(.976,.083,.607,.033,.008),
        (1.01,.094,.597,.023,.005),(1.057,.107,.594,.003,.002)]],name='Inner'))
    for f in [.29,-.36]:
        for i in [-1.5,-.5,.5,1.5]:
            x = s*.093+i*.028
            y = f+.092-.017*abs(i)
            strand([(x,y,.026),(x,y+.011,.019),(x,y+.016,.009)],[.006,.005,.0005],'Leather')

# Black lips, nose pad, nares, eyes, dark canthi and eyelids.
oval((0,.846,.835),(.044,.029,.026),-9,'Leather')
oval((0,.743,.788),(.064,.101,.012),0,'Lip')
for s in [-1,1]:
    oval((s*.022,.871,.837),(.01,.004,.006),16,'Black')
    for j in range(8):
        f=.677+j*.003
        z=.899+.004*sin(j*.46)
        strand([(s*.076,f,z),(s*.089,f,z+.004),(s*.101,f-.009,z+.02)],
               [.001,.0006,.0001],'Lip',3)
    oval((s*.073,.696,.887),(.022,.017,.013),-15,'Lip')
    oval((s*.074,.699,.887),(.016,.016,.012),0,'Black')
    oval((s*.08,.711,.887),(.01,.006,.009),0,'Amber')
    oval((s*.082,.715,.887),(.0045,.0035,.006),0,'Black')
    oval((s*.08,.718,.891),(.0017,.001,.0016),0,'Glint')
    strand([(s*x,y,z) for x,y,z in [(.053,.716,.879),(.074,.718,.895),(.088,.71,.898),(.099,.686,.898)]],
           [.003,.004,.004,.001],'Lip')
    strand([(s*x,y,z) for x,y,z in [(.083,.65,.802),(.067,.706,.782),(.063,.782,.781),(.05,.817,.786),(.014,.847,.79)]],
           [.002,.006,.005,.004,.003],'Lip')
    for j in range(5):
        f = .75+.014*j
        strand([(s*.061,f,.8),(s*.093,f-.008,.795),(s*.125,f-.04,.777+.006*j)],
               [.0009,.0006,.0001],'Leather',3)
    for j in range(6):
        f = .806-.018*j
        r = .008 if j==0 else .005
        strand([(s*.044,f,.788),(s*.043,f,.781),(s*.033,f-.006,.773 if j==0 else .775)],
               [r,r,r*.06],'Ivory',8)
jaw_start = len(parts)
profile([(.596,.039,.756,.805),(.65,.077,.732,.805),(.704,.062,.734,.789),
         (.758,.049,.742,.782),(.811,.042,.75,.784),(.838,.025,.767,.78)])
oval((0,.745,.779),(.058,.096,.011),0,'Lip')
oval((0,.749,.787),(.046,.089,.009),0,'Gum')
oval((0,.745,.79),(.033,.074,.011),0,'Tongue')
for s in [-1,1]:
    for j in range(6):
        f = .82-.018*j
        r = .006 if j==0 else .004
        strand([(s*.034,f,.781),(s*.035,f,.788),(s*.037,f-.005,.807 if j==0 else .794)],
               [r,r,r*.06],'Ivory',8)
jaw = parts[jaw_start:]


def paint(v):
    x,f,z=abs(v.x),-v.y,v.z
    n=.08*noise(v*14)+.042*noise(v*47)+.023*noise(v*98)
    ash=Vector((.139,.119,.1))
    gold=Vector((.273,.191,.122))
    cream=Vector((.64,.558,.437))
    dark=Vector((.035,.029,.028))
    coat=gold.lerp(ash,ramp(.38,.731,z+n))
    saddle=ramp(.581,.77,z+n-.38*max(0,f-.17))
    coat=coat.lerp(dark,saddle)
    belly=ramp(.57,.426,z+n*.37)*ramp(.44,.235,f)*ramp(-.32,-.11,f)*ramp(.134,.07,x)
    bib=ramp(.39,.46,f+n*.35)*ramp(.77,.643,z)
    coat=coat.lerp(cream,max(belly,bib,ramp(.39,.16,z+n)))
    if f<-.48 or (f<-.42 and z>.55):
        coat=coat.lerp(dark,max(ramp(.379,.236,z+n),ramp(.57,.67,z+n)))
    if f>.369 and z>.607:
        mask=ramp(.419,.593,f)
        eye=math.hypot((f-.697)*.85,(z-.889))
        bridge=ramp(.071,.022,x+n*.15)*ramp(.82,.886,z)
        cheek=ramp(.885,.817,z+n*.35-.36*(x-.06))*ramp(.048,.116,x)
        muzzle=ramp(.682,.761,f)*ramp(.864,.813,z)
        face=gold.lerp(ash,ramp(.834,.92,z+n)).lerp(dark,ramp(.877,.953,z+n*.46)*.74)
        face=face.lerp(dark,max(bridge*.79,ramp(.051,.023,eye)))
        brow=ramp(.034,.009,math.hypot(f-.679,z-.922))
        face=face.lerp(cream,max(cheek,muzzle,brow*.52,ramp(.79,.74,z+n)))
        face=face.lerp(dark,ramp(.959,1.079,z+n*.3)*.8)
        coat=coat.lerp(face,mask)
    return coat*max(.35,(1+3*n)*random.uniform(.76,1.22))


# Projecting tapered guard hairs break the silhouette at the ruff, flanks and brush.
def guard_hairs(source,count):
    verts,faces=[],[]
    polys=list(source.data.polygons)
    for p in random.choices(polys,weights=[p.area for p in polys],k=count):
        a,b,c=[source.data.vertices[i].co for i in p.vertices[:3]]
        root=a.lerp(b,random.random()).lerp(c,random.random()**1.5)
        f,z=-root.y,root.z
        if source==body and (z<.255 or f>.681):
            continue
        ruff=ramp(.20,.46,f)*ramp(.708,.576,f)
        length=(.03+.023*ruff)*random.uniform(.46,1.18)
        if source==tail:
            length=.067
        elif z<.44 or f>.615:
            length*=.52
        n=p.normal
        flow=point(0,-.96,-.54-ruff*.76) if source==body else point(0,-.33,-1)
        tangent=n.cross(flow).normalized()
        direction=(flow-n*flow.dot(n)+n*.36+tangent*random.uniform(-.31,.31)).normalized()
        span=tangent*length*random.uniform(.033,.137)
        k=len(verts)
        verts.extend([root-n*.004-span,root-n*.004+span,root+direction*length])
        faces.append((k+1,k,k+2))
    return mesh('Coat',verts,faces)


brush=guard_hairs(tail,960)
guard_hairs(body,11500)
materials={n:material(n,col) for n,col in {
    'Coat':(1,1,1),'Inner':(.09,.059,.046),'Leather':(.012,.009,.009),
    'Lip':(.018,.012,.011),'Ivory':(.78,.667,.43),'Gum':(.213,.043,.039),
    'Tongue':(.389,.104,.096),'Glint':(.98,.97,.94)}.items()}
materials['Black']=material('Black',(.002,.001,.001),.11)
materials['Amber']=material('Amber',(.578,.231,.039),.21)
for o in parts:
    name='Coat' if o==body else o.name.split('.')[0]
    o.data.materials.append(materials[name])
    if name=='Coat':
        colors=o.data.color_attributes.new(name='CoatColor',type='FLOAT_COLOR',domain='POINT')
        for v in o.data.vertices:
            colors.data[v.index].color=(*paint(v.co),1)
    for p in o.data.polygons:
        p.use_smooth=True
    if o in jaw or o in ears or o in [tail,brush]:
        tag='Jaw' if o in jaw else 'Pinna' if o in ears else 'Brush'
        o.vertex_groups.new(name=tag).add(list(range(len(o.data.vertices))),1,'REPLACE')
wolf=join(parts)
for p in wolf.data.polygons:
    if p.material_index != 0:
        for index in p.vertices:
            wolf.data.color_attributes['CoatColor'].data[index].color=(1,1,1,1)
arm=bpy.data.armatures.new('WolfRig')
rig=bpy.data.objects.new('WolfRig',arm)
scene.collection.objects.link(rig)
activate(rig)
bpy.ops.object.mode_set(mode='EDIT')


def bone(name,x,f,z,parent='Body'):
    b=arm.edit_bones.new(name)
    b.head=point(x,f,z)
    b.tail=b.head+Vector((0,0,.1))
    if parent:
        b.parent=arm.edit_bones[parent]
    if not wolf.vertex_groups.get(name):
        wolf.vertex_groups.new(name=name)


bone('Body',0,0,.598,None)
bone('Neck',0,.245,.663)
bone('Head',0,.56,.854,'Neck')
bone('Jaw',0,.643,.796,'Head')
bone('Tail',0,-.423,.69)
bone('Tip',0,-.616,.42,'Tail')
for s,side in [(1,'L'),(-1,'R')]:
    bone('Ear'+side,s*.076,.575,.943,'Head')
    bone('Front'+side,s*.10,.277,.609)
    bone('Elbow'+side,s*.107,.226,.438,'Front'+side)
    bone('Wrist'+side,s*.097,.25,.171,'Elbow'+side)
    bone('Hind'+side,s*.10,-.337,.652)
    bone('Stifle'+side,s*.11,-.27,.438,'Hind'+side)
    bone('Hock'+side,s*.10,-.441,.211,'Stifle'+side)

bpy.ops.object.mode_set(mode='OBJECT')
wolf.parent=rig
wolf.modifiers.new('Skin','ARMATURE').object=rig
for v in wolf.data.vertices:
    x,f,z=v.co.x,-v.co.y,v.co.z
    side='L' if x>0 else 'R'
    tag=wolf.vertex_groups[v.groups[0].group].name if v.groups else ''
    if tag=='Jaw':
        continue
    if tag=='Pinna':
        weights={'Ear'+side:1}
    elif tag=='Brush':
        tip=ramp(.486,.341,z)
        weights={'Tail':1-tip,'Tip':tip}
    elif z>.568 and f>.134:
        head=ramp(.446,.595,f)
        neck=ramp(.274,.468,f+(z-.68)*.59)*ramp(.568,.664,z)
        weights={'Head':head,'Neck':neck*(1-head)}
    else:
        fore=f>0
        leg=ramp(.568,.409,z)*ramp(.108,.203,abs(f))
        mid=ramp(.509,.366,z)
        toe=ramp(.219,.121,z) if fore else ramp(.278,.158,z)
        names=('Front','Elbow','Wrist') if fore else ('Hind','Stifle','Hock')
        weights={name+side:leg*w for name,w in zip(names,(1-mid,mid-toe,toe))}
    weights['Body']=1-sum(weights.values())
    for name,w in weights.items():
        if w>0:
            wolf.vertex_groups[name].add([v.index],w,'REPLACE')
for tag in ['Pinna','Brush']:
    wolf.vertex_groups.remove(wolf.vertex_groups[tag])
uv=wolf.data.uv_layers.new(name='Fur')
for loop in wolf.data.loops:
    x,y,z=wolf.data.vertices[loop.vertex_index].co
    uv.data[loop.index].uv=(.5-.5*y+.31*x,1-z*.8)
activate(wolf)
rig.select_set(True)
sys.path.insert(0, str(root/'tools/blender'))
import groom
nap = groom.grow(wolf, 'wolf')
if 'preview-only' not in sys.argv:
    bpy.ops.export_scene.gltf(filepath=str(root/'assets/models/wolf/wolf.glb'),
        use_selection=True,export_animations=False,export_vertex_color='ACTIVE',
        export_active_vertex_color_when_no_material=True)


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
    rig.pose.bones["Head"].rotation_mode="XYZ"
    rig.pose.bones["Head"].rotation_euler.y=-.69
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
    bpy.ops.object.camera_add(location=(-2.58,-1.86,.847))
    camera=scene.camera=bpy.context.object
    camera.rotation_euler=(Vector((0,-.042,.535))-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.lens=50
    camera.data.dof.use_dof=True
    camera.data.dof.focus_distance=2.91
    camera.data.dof.aperture_fstop=2.8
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
    scene.render.resolution_y=960
    scene.render.resolution_percentage=100
    scene.render.filepath=str(root/'screenshots/characters/wolf.png')
    bpy.ops.render.render(write_still=True)
    if 'closeup' in sys.argv:
        groom.closeup(scene, 'wolf', root)

if "portrait" in sys.argv:
    portrait()
