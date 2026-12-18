"""The Sunwell. See README.md for the reproducible game bake and viewing notes."""
import json
import random
import sys
from collections import defaultdict
from math import sin, cos, pi, sqrt, tau
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

ROOT = Path.cwd()
OUT = ROOT / 'screenshots/realism'
MODELS = ROOT / 'assets/models/realism'
sys.path.insert(0, str(Path(__file__).resolve().parent))
DRAFT = 'draft' in sys.argv
BAKE = 'bake' in sys.argv
ATLAS = dict(fern=(2,0,252,1024), sorrel=(258,0,252,256), fallen=(258,256,252,512),
             fallen2=(258,768,252,256), plantain=(514,0,252,512), bramble=(514,512,508,512))
LEAVES = ['hazel','oak','ash','birch','conifer','shrub']
TINTS = dict(rock=(.72,.8,.8), stone=(1,.96,.87), slate=(.42,.51,.55),
             bark=(.73,.67,.55), bark_dark=(.55,.5,.43), bark_light=(1,.95,.86),
             moss=(.7,.78,.55), soil=(.68,.57,.47),
             leaf=(.06,.19,.012), leaf_dark=(.018,.074,.014), leaf_light=(.29,.48,.034),
             cream=(.87,.72,.44), red=(.64,.031,.01), lilac=(.39,.12,.66),
             gold=(.55,.28,.055), amber=(1,.24,.016), blue=(.02,.72,1))
UVS = ((0,0),(1,0),(1,1),(0,1))


def config(name):
    texture = normal = ''
    if name in ATLAS:
        texture = 'vegetation/forest_flora.png'
    if name in LEAVES:
        texture = 'vegetation/leaf_cluster_' + name + '.png'
        normal = texture[:-4] + '_normal.png'
    if name.startswith('bark'):
        code = dict(bark='001', bark_dark='012', bark_light='007')[name]
        texture = f'vegetation/Bark{code}_1K-JPG_Color.jpg'
        normal = texture.replace('Color','NormalGL')
    if name in ['rock','stone','slate','moss','soil']:
        code = dict(soil='forest_ground_04', moss='leafy_grass').get(name,'mossy_rock')
        texture = f'terrain/{code}_diff_2k.jpg'
        normal = texture.replace('diff','nor_gl')
    return dict(name=name, color=TINTS.get(name,(1,1,1)), texture=texture, normal=normal,
                roughness=.35 if name=='gold' else .7, metal=.8 if name=='gold' else 0.,
                emit=6. if name in ('amber','blue') else 0.,cutout=name in ATLAS or name in LEAVES)


def material(info):
    mat = bpy.data.materials.new(info['name'])
    mat.use_nodes = True
    tree = mat.node_tree
    shader = tree.nodes['Principled BSDF']
    def link(inp,out):
        tree.links.new(out,inp)
    def image(path, normal=False):
        node = tree.nodes.new('ShaderNodeTexImage')
        node.image = bpy.data.images.load(str(ROOT/'assets/textures'/path),check_existing=True)
        if normal:
            node.image.colorspace_settings.name = 'Non-Color'
        return node
    for prop,key in [('Roughness','roughness'),('Metallic','metal'),('Emission Strength','emit')]:
        shader.inputs[prop].default_value = info[key]
    color = (*info['color'],1.)
    shader.inputs['Base Color'].default_value = color
    shader.inputs['Emission Color'].default_value = color
    if info['texture']:
        tex = image(info['texture'])
        mix = tree.nodes.new('ShaderNodeMixRGB')
        mix.blend_type='MULTIPLY'
        mix.inputs[0].default_value=1
        mix.inputs[1].default_value=color
        link(mix.inputs[2],tex.outputs[0])
        link(shader.inputs['Base Color'],mix.outputs[0])
        if info['cutout']:
            clip = tree.nodes.new('ShaderNodeMath')
            clip.operation='GREATER_THAN'
            clip.inputs[1].default_value=.4
            link(clip.inputs[0],tex.outputs[1])
            link(shader.inputs['Alpha'],clip.outputs[0])
    if info['normal']:
        tex = image(info['normal'],True)
        normal = tree.nodes.new('ShaderNodeNormalMap')
        link(normal.inputs['Color'],tex.outputs[0])
        link(shader.inputs['Normal'],normal.outputs[0])
    return mat


class Mesh:
    def __init__(self):
        self.batches=defaultdict(lambda: ([],[],[]))
        self.boxes=[]
        self.rng=random.Random(119)

    @staticmethod
    def h(x,y):
        bank=max(0,abs(x+.42)-1.55)
        hump = min(1, bank*.55 + abs(y)*.032)
        return (.048*sin(2*x+y) + .027*sin(5*x-.78*y) + .02*cos(7*y)
                + hump*(.175*sin(x*.92+y*.4)+.13*cos(y*1.8-x)) + bank*.107
                + max(0,sqrt(x*x+y*y)-9)*(.32+.15*sin(x*.2)+.12*sin(y*.6)))

    def collider(self,center,size,angle=0):
        x,y,z=center
        w,d,h=size
        self.boxes.append((x,z,-y,w,h,d,angle))

    def polygon(self,pts,mat,uv):
        vertices,uvs,indices=self.batches[mat]
        if uv is None:
            a,b,c=map(Vector,pts[:3])
            n=(b-a).cross(c-a)
            if abs(n.z)>max(abs(n.x),abs(n.y)):
                uv=[(p[0]*.5,p[1]*.5) for p in pts]
            else:
                k=int(abs(n.x)>abs(n.y))
                uv=[(p[k]*.5,p[2]*.5) for p in pts]
        i=len(vertices)
        vertices.extend(pts)
        uvs.extend(uv)
        indices.append((i,i+1,i+2))
        if len(pts)==4:
            indices.append((i,i+2,i+3))

    def quad(self,a,b,c,d,mat,uv=None):
        self.polygon((a,b,c,d),mat,uv)

    def tri(self,a,b,c,mat,uv=None):
        self.polygon((a,b,c),mat,uv)

    def card(self,a,b,c,d,mat):
        self.quad(a,b,c,d,mat,UVS)

    def tube(self,a,b,r0,r1,mat,sides=8):
        a,b=Vector(a),Vector(b)
        direction=b-a
        axis=direction.normalized()
        x=axis.orthogonal().normalized()
        y=axis.cross(x)
        p,q=a+x*r0,b+x*r1
        height=direction.length/1.75
        for i in range(1,sides+1):
            angle=tau*i/sides
            v=x*cos(angle)+y*sin(angle)
            s,t=a+v*r0,b+v*r1
            self.quad(p,s,t,q,mat,(((i-1)/sides,0),(i/sides,0),(i/sides,height),((i-1)/sides,height)))
            p,q=s,t

    def ball(self,center,radii,mat,sides=8,rings=5):
        center,radii=Vector(center),Vector(radii)
        prev=[]
        for j in range(rings+1):
            v=pi*(j/rings-.5)
            row=[center+Vector((cos(i*tau/sides)*cos(v),sin(i*tau/sides)*cos(v),sin(v)))*radii for i in range(sides)]
            for i in range(sides):
                if j==1:
                    self.tri(prev[0],row[i],row[i-1],mat)
                elif j==rings:
                    self.tri(prev[i-1],prev[i],row[0],mat)
                elif j>1:
                    self.quad(prev[i-1],prev[i],row[i],row[i-1],mat)
            prev=row

    def block(self,center,size,mat,angle=0,bevel=.04,rough=.012):
        # Clip each rectangular corner into three points, then bridge the
        # resulting bevels. Small correlated offsets make unique chipped edges.
        half=Vector(size)*.5
        bevel=min(bevel,min(size)*.28)
        points={}
        for i in range(8):
            sign=[1 if i&(1<<j) else -1 for j in range(3)]
            corner=[s*(h+self.rng.uniform(-rough,rough)) for h,s in zip(half,sign)]
            for j in range(3):
                p=corner.copy()
                p[j]-=sign[j]*bevel*self.rng.uniform(.6,1.38)
                x,y,z=p
                points[i,j]=Vector(center)+Vector((x*cos(angle)-y*sin(angle),x*sin(angle)+y*cos(angle),z))
        for j in range(3):
            k,l=(j+1)%3,(j+2)%3
            for bit in [0,1<<j]:
                corners=[bit,bit|1<<k,bit|1<<k|1<<l,bit|1<<l]
                if not bit:
                    corners.reverse()
                self.quad(*(points[i,j] for i in corners),mat)
            for bit in [0,1<<k,1<<l,1<<k|1<<l]:
                nxt=bit|(1<<j)
                quad=[points[bit,k],points[bit,l],points[nxt,l],points[nxt,k]]
                if bit in [0,1<<k|1<<l]:
                    quad.reverse()
                self.quad(*quad,mat)
        for i in range(8):
            order=(0,1,2) if i.bit_count()%2 else (0,2,1)
            self.tri(*(points[i,j] for j in order),mat)

    def finish(self):
        manifest=[]
        for name,(verts,coords,faces) in self.batches.items():
            info=config(name)
            v=np.asarray(verts,dtype='<f4')
            u=np.asarray(coords,dtype='<f4')
            f=np.asarray(faces,dtype='<i4')
            if name in ATLAS:
                x,y,w,h=ATLAS[name]
                u[:,0]=(x+u[:,0]*w)/1024
                u[:,1]=1-(y+(1-u[:,1])*h)/1024
            if BAKE:
                pos=v[:,[0,2,1]].copy()
                pos[:,2]*=-1
                norms=np.zeros_like(pos)
                n=np.cross(pos[f[:,1]]-pos[f[:,0]],pos[f[:,2]]-pos[f[:,0]])
                for col in f.T:
                    np.add.at(norms,col,n)
                lengths=np.linalg.norm(norms,axis=1)
                norms[lengths<1e-12]=[0,1,0]
                norms/=np.linalg.norm(norms,axis=1)[:,None]
                flipped=u.copy()
                flipped[:,1]=1-flipped[:,1]
                info.update(file=name+'.bin',count=len(v),indices=f.size)
                with (OUT/info['file']).open('wb') as file:
                    for arr in (pos,norms,flipped,f[:,::-1]):
                        arr.tofile(file)
                manifest.append(info)
            data=bpy.data.meshes.new(name)
            data.vertices.add(len(v))
            data.vertices.foreach_set('co',v.ravel())
            data.loops.add(f.size)
            data.loops.foreach_set('vertex_index',f.ravel())
            data.polygons.add(len(f))
            data.polygons.foreach_set('loop_start',np.arange(0,f.size,3,dtype=np.int32))
            data.uv_layers.new().data.foreach_set('uv',u[f].ravel())
            data.materials.append(material(info))
            data.update(calc_edges=True)
            bpy.context.collection.objects.link(bpy.data.objects.new(name,data))
            print(name,len(f),flush=True)
        if BAKE:
            (OUT/'bake.json').write_text(json.dumps(manifest))
            (MODELS/'collision.json').write_text(json.dumps(dict(boxes=self.boxes),separators=(',',':')))


def terrain(m):
    rng=random.Random(82454)
    points=sorted(set([i/5 for i in range(-55,56)]+[i for i in range(-38,39) if abs(i)>11]))
    for i,x in enumerate(points[:-1]):
        for j,y in enumerate(points[:-1]):
            p,q=points[i+1],points[j+1]
            m.quad(*[(a,b,m.h(a,b)) for a,b in [(x,y),(p,y),(p,q),(x,q)]],'soil')
    for row in range(32):
        y=-9.3+row*.49
        if y>3.5:continue
        mid=-.8*max(0,min(1,(y+7)/6))
        for k in range(-2,3):
            x=mid+(k+.43*(row%2))*.59
            if rng.random()<.18+abs(k)*.155:continue
            z=m.h(x,y)
            w=rng.uniform(.41,.57)
            m.block((x,y,z-.047),(w,.44,.123),rng.choice(('rock','rock','slate')),rng.uniform(-.11,.11),.043,.015)
    for i in range(1140):
        x,y=rng.uniform(-18,18),rng.uniform(-13,18)
        r=rng.uniform(.13,1.53) if abs(x)>4.3 else rng.uniform(.06,.32)
        if abs(x+.52)<1.25:continue
        z=m.h(x,y)
        m.ball((x,y,z-r*.32),(r,r*.82,r*.94),rng.choice(['rock','slate','rock','moss']),7,4)
        if r>.59:
            m.collider((x,y,z-r*.1),(r*1.6,r*1.4,r*1.32))
    for i in range(880):
        x,y=rng.gauss(-.5,1.6),rng.uniform(-9,4)
        r=rng.uniform(.014,.108)
        m.ball((x,y,m.h(x,y)+.001),(r*.68,r,r*.51),'rock',5,3)


def shrine(m):
    center=Vector((-.8,6,0))
    for i,(r,h) in enumerate(((1.42,.15),(1.17,.29),(.91,.42),(.77,.57),(.55,.73))):
        for k in range(16):
            a=tau*k/16
            p=center+Vector((cos(a)*r,sin(a)*r,h-.1))
            m.block(p,(.47,r*.37,.22),'rock' if i%2==0 else 'stone',a)
    m.collider((-.8,6,.33),(1.8,1.8,.82))
    m.ball((-.8,6,.58),(.61,.61,.24),'slate')
    for r,mat in [(1.26,'stone'),(1.11,'gold'),(.95,'slate')]:
        pts=[center+Vector((r*cos(a*tau/48),0,2.12+r*sin(a*tau/48))) for a in range(49)]
        for a,b in zip(pts[:-1],pts[1:]):
            m.tube(a,b,.057,.061,mat)
    for i in range(16):
        origin=center+Vector((0,-.15,2.12))
        axis=Vector((cos(tau*i/16),0,sin(tau*i/16)))
        m.tube(origin+axis*1.23,origin+axis*(1.79 if i%4==0 else 1.49),.071,.006,'gold')
    for s in [-1,1]:
        m.tube((-.8,6,2.12),(-.8,6,2.12+s*.58),.19,.006,'blue',6)


def studio():
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=3 if DRAFT else 14
    scene.cycles.max_bounces=3
    scene.cycles.transparent_max_bounces=16
    scene.cycles.use_denoising=True
    scene.cycles.volume_bounces=0
    scene.render.resolution_x,scene.render.resolution_y=1536,1024
    scene.render.resolution_percentage=45 if DRAFT else 100
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    scene.world=bpy.data.worlds.new('Mist')
    scene.world.color=(.58,.83,1.06)
    scene.view_settings.exposure=1.05
    bpy.ops.object.light_add(type='SUN',location=(-7,3,9))
    sun=bpy.context.object
    sun.rotation_euler=Vector((7,6,-9)).to_track_quat('-Z','Y').to_euler()
    sun.data.energy=5
    sun.data.angle=.07
    sun.data.color=(1,.78,.51)
    for pos in [(-3.73,-1.5,2.45),(2.13,-1.5,2.45),(-.8,5.6,2.8)]:
        bpy.ops.object.light_add(type='POINT',location=pos)
        light=bpy.context.object.data
        light.energy=80 if pos[1]<0 else 135
        light.shadow_soft_size=.23
        light.color=(1,.39,.08) if pos[1]<0 else (.08,.62,1)
    # Soft sky fill through the opening in front of the gate.
    bpy.ops.object.light_add(type='AREA',location=(-1,-6,5.7))
    fill=bpy.context.object
    fill.rotation_euler=Vector((1,4,-4)).to_track_quat('-Z','Y').to_euler()
    fill.data.energy=670
    fill.data.color=(.58,.78,1.)
    fill.data.shape='DISK'
    fill.data.size=5
    bpy.ops.mesh.primitive_cube_add(size=75,location=(0,0,5))
    fog=bpy.data.materials.new('Shafts')
    fog.use_nodes=True
    t=fog.node_tree
    t.nodes.remove(t.nodes['Principled BSDF'])
    scatter=t.nodes.new('ShaderNodeVolumeScatter')
    scatter.inputs['Color'].default_value=(.52,.77,.86,1)
    scatter.inputs['Density'].default_value=.018
    scatter.inputs['Anisotropy'].default_value=.43
    t.links.new(scatter.outputs[0],t.nodes['Material Output'].inputs['Volume'])
    bpy.context.object.data.materials.append(fog)
    bpy.ops.object.camera_add(location=(0,-8,1.68))
    camera=scene.camera=bpy.context.object
    camera.rotation_euler=(Vector((-.7,0,2.24))-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.lens=22.
    scene.render.filepath=str(OUT/('draft.png' if DRAFT else 'study.png'))
    bpy.ops.render.render(write_still=True)


def main():
    import trees, undergrowth, ruin, ivy
    OUT.mkdir(exist_ok=True,parents=True)
    MODELS.mkdir(exist_ok=True,parents=True)
    (OUT/'.gdignore').touch()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m=Mesh()
    terrain(m)
    shrine(m)
    for layer in (trees,undergrowth,ruin,ivy):
        print(layer.__name__,flush=True)
        layer.build(m)
    m.finish()
    studio()


if __name__=='__main__':
    main()
