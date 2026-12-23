"""Rebuild the queen from the project's red dragon sculpt. Blender 5.3, background only."""
import importlib.util
from math import pi, tau
from pathlib import Path
import sys

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector as V

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "red_dragon"
ROOT = HERE.parents[2]
sys.path[:0] = [str(HERE), str(SOURCE)]

import body
import heads
import hides
import jaw_motion
import kit
import leg_motion
import limbs
import rig
import spine_motion
import wing_motion
import wings

# Linear albedo multipliers over a common set of weathered scutes. Keep the
# scales' own normal and wear maps, and separate horn, sclera and oral tissues.
#            scales             dorsal             ventral             fire
PALETTE = {
    "Black": ((.031,.039,.054), (.012,.014,.021), (.165,.123,.09), (.69,1.,.047)),
    "Blue":  ((.045,.24,.67), (.011,.051,.207), (.83,.53,.22), (.084,.49,1.)),
    "Green": ((.174,.46,.052), (.033,.105,.02), (.70,.61,.16), (.43,1.,.074)),
    "White": ((.87,.94,1.), (.49,.61,.75), (.96,.93,.88), (.32,.82,1.)),
}

# Station 0 lies inside the skull, 1–9 are cervical joints, 10 is inside the
# shoulder. The high necks leave at a steeper angle before bending forward.
HIGH = [(2.37,-4.96,7.03),(2.27,-4.53,7.11),(2.19,-3.80,7.24),
        (2.13,-3.08,7.17),(2.04,-2.34,6.82),(1.88,-1.77,6.15),
        (1.62,-1.32,5.38),(1.28,-1.02,4.72),(.92,-.78,4.13),
        (.57,-.48,3.57),(.18,-.17,3.15)]
LOW = [(3.47,-5.64,3.33),(3.40,-5.26,3.43),(3.27,-4.67,3.65),
       (3.07,-4.02,3.81),(2.82,-3.40,3.79),(2.49,-2.83,3.61),
       (2.07,-2.32,3.34),(1.61,-1.90,3.08),(1.15,-1.49,2.94),
       (.71,-1.01,2.92),(.22,-.46,3.04)]


def enamel(name, rgb, roughness, emission=0.):
    m = bpy.data.materials.new("Tiamat | " + name)
    m.use_nodes = True
    surf = m.node_tree.nodes["Principled BSDF"]
    surf.inputs["Base Color"].default_value = (*rgb,1)
    surf.inputs["Roughness"].default_value = roughness
    if emission:
        surf.inputs["Emission Color"].default_value = (*rgb,1)
        surf.inputs["Emission Strength"].default_value = emission
    return m


def materials():
    kit.MATS.update(hides.generate())
    kit.MATS.update(
        tooth=enamel("Enamel",(.79,.58,.318),.34),
        black=enamel("Pupil",(.005,.0012,.001),.29),
        iris=enamel("Iris",(1.,.41,.014),.20,5.2),
        mouth=enamel("Palate",(.083,.004,.006),.33),
        tongue=enamel("Tongue",(.31,.013,.02),.28),
        fire=enamel("Embers",(1.,.14,.007),.33,9.0),
    )
    image = bpy.data.images.get
    scales = image("Dragon Scales")
    rgb = np.empty(scales.size[0]*scales.size[1]*4,dtype='f')
    scales.pixels.foreach_get(rgb)
    neutral = rgb.reshape(scales.size[1],scales.size[0],4)[:,:,0:1]
    grey = hides._pack("Slate", np.repeat(neutral,3,axis=2)*1.16,False)
    return ((grey,image("Dragon Scales Relief"),image("Dragon Scales Wear")),
            (image("Dragon Scute"),image("Dragon Scute Relief"),image("Dragon Scute Wear")))


def dye(name, scales, plates):
    skin, ridge, under, flame = PALETTE[name]
    mat = hides._material
    kit.MATS.update(
        skin=mat(name + " scales",scales,skin),
        plate=mat(name + " armor",plates,skin),
        belly=mat(name + " throat",plates,under),
        ridge=mat(name + " crest",plates,ridge),
        fire=enamel(name + " glow",flame,.33,7.2),
        iris=enamel(name + " eyes",flame,.21,4.8),
    )
    kit.MATS["web"] = kit.MATS["ridge"]


def cervical_skin(name, points):
    # Each sweep needs its own cached arclength frames. Reuse the axial
    # sculpt's profile, serrated sails, scutes and asymmetrical tendons.
    spec = importlib.util.spec_from_file_location("neck", SOURCE/"body.py")
    neck = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(neck)
    neck.centers = points
    neck.radii = [V((w,h)) for w,h in [(.29,.28),(.413,.431),(.36,.397),(.36,.401),
                   (.377,.427),(.401,.441),(.425,.498),(.47,.51),(.52,.549),(.55,.574),(.37,.41)]]
    neck.arc = [0.]
    prev = points[0]
    for i in range(1,121):
        point = kit.sample(points,i / 12)
        neck.arc.append(neck.arc[-1]+(point-prev).length)
        prev = point
    neck.length = neck.arc[-1]
    skin = kit.Batch()
    skin.grid("skin", [[neck.shell(i*neck.length/100, pi+tau*j/32) for j in range(33)]
                       for i in range(101)], uv=(2.44,neck.length/1.1),flip=True,caps=True)
    neck.armor(skin)
    neck.crest(skin)
    return skin.finish(name + " cervical armor")


def skin_weights(r, obj, joints, bones):
    # Cubic weights project the overlapping plate rows onto a shared center
    # line. The base blends directly into Chest, without moving the forelegs.
    vertices = np.empty(3*len(obj.data.vertices),dtype='f')
    obj.data.vertices.foreach_get('co',vertices)
    vertices = vertices.reshape(-1,3)
    nearest = np.full(len(vertices),np.inf)
    along = np.zeros(len(vertices))
    for i,step in enumerate(np.diff(np.array(joints),axis=0)):
        delta = vertices - joints[i]
        f = np.clip((delta*step).sum(1)/np.dot(step,step),0.,1.)
        dist = ((delta-f[:,None]*step)**2).sum(1)
        mask = dist < nearest
        nearest[mask] = dist[mask]
        along[mask] = i+f[mask]
    for index,t in enumerate(along.tolist()):
        i = int(t)
        f = t-i
        weights = {}
        for k,w in enumerate([(1-f)**3,4-6*f*f+3*f**3,1+3*f+3*f*f-3*f**3,f**3]):
            bone = bones[min(10,max(1,i+k-1))]
            weights[bone] = weights.get(bone,0)+w
        r.weight(obj,index,weights)


class Mount:
    """Adapt the shared jaw binder while retaining all tooth and gum weights."""

    def __init__(self, r, name, transform):
        self.r, self.name, self.transform = r, name, transform

    def bone(self, key, parent, a, b):
        self.r.bone(self.name+key, self.name+parent, self.transform@a, self.transform@b)

    def weight(self, obj, i, weights):
        self.r.weight(obj, i, {self.name+k:v for k,v in weights.items()})


def branch(r, name):
    high = name in ("Green","Blue")
    side = -1 if name in ("Green","Black") else 1
    points = [V((side*x,y,z)) for x,y,z in (HIGH if high else LOW)]
    for i, point in enumerate(points):
        point.z += (1-i/10)**2 * {"Blue":.39,"Black":-.17,"White":.06,"Green":-.15}[name]
    bones = [name+f"Neck{10-i:02d}" for i in range(10)] + ["Chest"]
    for i in range(1,10):
        r.bone(bones[i],bones[i+1],points[i],points[i-1])
    skin_weights(r, cervical_skin(name, points), points, bones)
    pivot = points[1].lerp(points[0],.5)
    pitch = .25 if high else .16
    yaw = side*(.21 if high else .165)
    extent = {"Black":1.115, "Blue":1., "Green":1.08, "White":.98}[name]
    breadth = {"Black":.8, "Blue":.91, "Green":.74, "White":.94}[name]
    shape = Matrix.Diagonal((breadth,extent,.86,1.))
    attitude = Euler((pitch,.051*side,yaw)).to_matrix().to_4x4()
    transform = (Matrix.Translation(pivot) @ attitude @ shape @
                 spine_motion.SKULL @ Matrix.Translation(-spine_motion.POLL))
    r.bone(name+"Head",bones[1],pivot,pivot+attitude.to_3x3() @ V((0,-.7,0)))
    skull = heads.skull(name)
    jaw_motion.setup(Mount(r,name,transform))
    skull.data.transform(transform)
    skull.name = skull.data.name = name + " Head"


def stinger(r):
    """Fluted tail barb aligned with the terminal vertebra, with two torn side hooks."""
    b = kit.Batch()
    tip = body.centers[-1]
    axis = (tip-body.centers[-2]).normalized()
    side = axis.cross(V((0,0,1))).normalized()
    dorsal = side.cross(axis)

    def point(t, x, h):
        return tip + axis*t + side*x + dorsal*h

    b.tube("ridge",[point(-.48,0,0),point(-.29,0,0),tip,point(.22,0,.03)],
           [.058,.124,.147,.081],16,4,side)
    b.tube("horn",[point(-.14,0,0),point(.09,0,.005),point(.36,0,.105),
                   point(.59,0,.278),point(.82,0,.54)],
           [(.097,.106),(.121,.134),(.067,.101),(.037,.057),.001],18,4,side)
    for s in (-1,1):
        b.tube("plate",[point(.16,0,0),point(.06,s*.111,.04),point(-.14,s*.21,.07),
                        point(-.34,s*.219,.17)],[.036,.079,.054,.002],10,3,dorsal)
        b.tube("horn",[point(-.19,s*.04,0),point(-.27,s*.144,-.04),point(-.54,s*.19,-.12)],
               [.068,.059,.002],10,3,dorsal)
    obj = b.finish("Tail barb")
    for v in obj.data.vertices:
        blend = rig.ramp(-.48,0.,(v.co-tip).dot(axis))
        r.weight(obj,v.index,{"Tail17":1.-blend,"Tail18":blend})


def animate():
    r = rig.Rig([spine_motion, wing_motion, leg_motion, jaw_motion])
    bpy.data.objects["Dragon | Head"].name = "Red Head"
    stinger(r)
    original = r.bones.copy()
    for name in PALETTE:
        dye(name,*maps)
        branch(r,name)
    r.bind()
    r.arm.name = r.arm.data.name = "Tiamat"
    # Only bake locomotion and the original red head. The extra chains
    # inherit Chest and are posed from independent targets in Godot.
    r.bones = original
    for name,seconds in rig.DURATIONS.items():
        r.action(name,seconds)
    r.arm.animation_data.action = bpy.data.actions["idle"]
    bpy.context.scene.frame_set(0)


bpy.ops.wm.read_factory_settings(use_empty=True)
maps = materials()
for part in (body,wings,limbs):
    part.build()
heads.red()
animate()
model = ROOT / "assets/models/characters/tiamat.glb"
bpy.ops.export_scene.gltf(filepath=str(model), export_format="GLB", export_yup=True,
                          export_tangents=True, export_animation_mode="ACTIONS",
                          export_animations=True, export_force_sampling=False)
