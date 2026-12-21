"""Static Ocopton study. Run from repository root with Blender 5.3 in background."""
from pathlib import Path
import sys
from math import radians, sin, cos, tau
import bpy
import bmesh
import numpy as np

from mathutils.bvhtree import BVHTree
from mathutils import Vector, Quaternion

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parent), str(HERE.parent / 'aptyne'), str(HERE)]
from aptyne import face, hide
from aptyne.build import studio, softbox, aim
from ocopton import vestments, groom, regalia, umbra

ROOT = Path.cwd()
OUT = ROOT / 'screenshots/ocopton'
MODELS = ROOT / 'assets/models/characters'
MODEL = MODELS / 'ocopton.glb'
ARGS = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []


def ash_skin():
    """Restore the full Aptyne sculpt, including its split cheek and jaw ridges."""
    bpy.data.objects.remove(bpy.data.objects['Face'], do_unlink=True)
    skin = hide.material()
    skin.name = 'Ocopton | Ash hide'
    # Retain the cellular folds, capillaries and wet pores in the Aptyne maps.
    # Use neutral midtones, cool crevices and warmer chalky raised lips.
    bsdf = skin.node_tree.nodes['Principled BSDF']
    image = bsdf.inputs['Base Color'].links[0].from_node.image
    image.name = 'Ocopton | Calcified hide'
    rgba = np.empty((hide.SIZE,hide.SIZE,4),dtype='f')
    image.pixels.foreach_get(rgba.ravel())
    tone = rgba[:,:,1] * (255/62)
    high = np.clip(tone-.60,0,1)
    rgba[:,:,0] = tone*(.408+.075*high)
    rgba[:,:,1] = tone*(.456+.044*high)
    rgba[:,:,2] = tone*(.492+.013*high)
    image.pixels.foreach_set(rgba.clip(0,1).ravel())
    image.update()
    image.pack()
    for label in ('Hand_L','Hand_R','Skin'):
        bpy.data.objects[label].data.materials[0] = skin
    face._head(skin)
    head = bpy.data.objects['Aptyne | Mask']
    head.name = 'Face'
    head.data.materials[0].name = 'Ocopton | Orbital folds'
    hide.finish(skin)


def anatomy():
    bpy.ops.import_scene.gltf(filepath=str(MODELS / 'aptyne_game.glb'))
    for obj in list(bpy.context.scene.objects):
        if obj.name.startswith('Base_') or obj.name == 'Hair':
            bpy.data.objects.remove(obj,do_unlink=True)
        elif obj.name in ('Skin','Detail'):
            # Retain the head, throat and facial lamellae. The train tapers
            # into shadow below the shins instead of exposing bare feet.
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.z<1.69],context='VERTS')
            bm.to_mesh(obj.data)
            bm.free()
        elif obj.name in ('Hand_R','Nails_R'):
            if obj.name == 'Hand_R':
                # Stop inside the cuff. The original forearm extends back
                # past the bend in the new sleeve when the palm turns.
                bm = bmesh.new()
                bm.from_mesh(obj.data)
                bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.z>1.085],context='VERTS')
                bm.to_mesh(obj.data)
                bm.free()
            rest = Vector((-.353,-.089,1.032))
            axis = (vestments.WRIST-vestments.ELBOW).normalized()
            bend = (rest-Vector((-.282,-.026,1.315))).rotation_difference(axis)
            palm = Quaternion(Vector((0,0,1)),radians(-19)) @ Quaternion(axis,radians(67)) @ bend
            for v in obj.data.vertices:
                v.co = vestments.WRIST + palm @ (v.co-rest)
            obj.data.update()
        elif obj.name in ('Hand_L', 'Nails_L'):
            for v in obj.data.vertices:
                v.co.y -= .08*min(1.,max(0.,(1.095-v.co.z)/.23))
            obj.data.update()
    ash_skin()
    for obj in bpy.context.scene.objects:
        if obj.name.startswith('Calyx'):
            for attr in obj.data.color_attributes:
                for item in attr.data:
                    r,g,b,a = item.color
                    item.color = (.78*r,1.52*g,1.03*b,a)
    for name, strength in [('Amber sensory buds',1.8),('Noctilucent iris',60.),('Phosphor flecks',2.)]:
        surf = bpy.data.materials[name].node_tree.nodes['Principled BSDF']
        surf.inputs['Emission Strength'].default_value = strength
        if name == 'Amber sensory buds':
            for key in ['Base Color','Emission Color']:
                surf.inputs[key].default_value = (.10,.51,1,1)


def diadem():
    """Fit the brow wires against the original mask, clear of the rosettes."""
    face = bpy.data.objects['Face']
    tree = BVHTree.FromObject(face, bpy.context.evaluated_depsgraph_get())
    metal = regalia.Metalwork('Crown wire', (.49,.38,.227),.80,.36)
    cabochon = regalia.Metalwork('Crown stone', (.012,.118,.23),.43,.19)

    def fit(x,z):
        point, _, _, _ = tree.ray_cast(Vector((x,-.4,z)),Vector((0,1,0)))
        return point + regalia.FRONT*.0017

    for side in (-1,1):
        for k in (0,1):
            wire = []
            for j in range(52):
                t = j/51
                x = side*(.002+.086*t)
                z = 1.979+.028*t**.7+.004*sin(t*9+k*2)+k*.005
                wire.append(fit(x,z))
            metal.wire(wire,.001)
            for p in wire[3::6]:
                metal.stud(p,.0018)
    loop = [fit(.010*sin(j*tau/36),1.98+.015*cos(j*tau/36)) for j in range(37)]
    metal.wire(loop,.0018,7)
    cabochon.lathe(fit(0,1.98),[(-.006,.008),(.003,.009),(.008,.005),(.01,.0001)],
                   10,regalia.FRONT)
    metal.finish()
    cabochon.finish(False)


def assemble():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    anatomy()
    diadem()
    gown = vestments.build()
    regalia.build(vestments.surface, gown)
    groom.build()
    umbra.build()
    bpy.context.view_layer.update()
    print('Triangles',sum(len(o.data.loop_triangles) for o in bpy.context.scene.objects if o.type=='MESH'),flush=True)


def stage(scene):
    studio(scene)
    scene.cycles.samples = 3 if 'draft' in ARGS else 6
    scene.cycles.transparent_max_bounces = 28
    scene.view_settings.exposure = -.78
    for ob in scene.objects:
        if ob.type != 'LIGHT':
            continue
        if ob.name.startswith('Iris aura'):
            ob.data.energy = .14
            ob.data.color = (.013,.095,1)
        elif ob.name in ('Hands','Footlight','Edge on legs'):
            ob.data.energy *= .38
        elif ob.name == 'Amber key':
            ob.data.color = (1,.919,.84)
            ob.location = (-1.46,-.98,3.15)
    softbox('Cheeks', (.42,-1.07,2.17),(0,-.15,1.87),.34,13,(1,.92,.83))
    softbox('Vault', (0,1.22,3.28),(0,0,1.52),1.28,138,(.79,.89,1))
    softbox('West wall', (2,-2.1,1.7),(3.7,-4.8,1.5),3.,410,(.68,.8,1))
    softbox('Backdrop', (0,2.1,1.73),(0,6,1.4),3.2,625,(.81,.84,.86))
    scene.compositing_node_group.nodes.get('Glare').inputs['Strength'].default_value = 1.55
    softbox('North wall', (2.3,.4,1.4),(6,.5,1.45),3.1,560,(.72,.79,.92))
    slate()


def slate():
    tree = bpy.data.materials['Slate'].node_tree
    surface = tree.nodes['Principled BSDF']
    tex = tree.nodes.new('ShaderNodeTexNoise')
    tex.inputs['Scale'].default_value = 9
    tex.inputs['Detail'].default_value = 6
    dye = tree.nodes.new('ShaderNodeValToRGB')
    dye.color_ramp.elements[0].position = .20
    dye.color_ramp.elements[0].color = (.024,.031,.043,1)
    dye.color_ramp.elements[1].position = .79
    dye.color_ramp.elements[1].color = (.076,.084,.10,1)
    tree.links.new(tex.outputs['Fac'],dye.inputs['Fac'])
    tree.links.new(dye.outputs['Color'],surface.inputs['Base Color'])
    bump = tree.nodes.new('ShaderNodeBump')
    bump.inputs['Distance'].default_value = .062
    tree.links.new(tex.outputs['Fac'],bump.inputs['Height'])
    tree.links.new(bump.outputs['Normal'],surface.inputs['Normal'])
    bpy.data.objects['Slate'].location.z -= .19


def shot(scene, label, pos, center, height, w, h):
    camera = scene.camera
    camera.location = pos
    camera.data.lens = camera.data.sensor_height * (Vector(pos)-Vector(center)).length/height
    aim(camera,center)
    scene.render.resolution_x,scene.render.resolution_y = w,h
    scene.render.resolution_percentage = 44 if 'draft' in ARGS else 100
    scene.render.filepath = str(OUT / (label+'.png'))
    bpy.ops.render.render(write_still=True)


def main():
    OUT.mkdir(exist_ok=True,parents=True)
    (OUT/'.gdignore').touch()
    if 'proof' in ARGS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(MODEL))
    else:
        assemble()
        if 'draft' not in ARGS:
            bpy.ops.export_scene.gltf(filepath=str(MODEL),export_format='GLB',
                export_animations=False,export_apply=True,export_yup=True,
                export_vertex_color='ACTIVE',export_image_format='AUTO',
                export_cameras=False,export_lights=False)
    if 'export' in ARGS:
        return
    scene = bpy.context.scene
    stage(scene)
    if 'draft' not in ARGS and 'proof' not in ARGS:
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Ocopton.blend'),compress=True)
    if 'side' in ARGS:
        shot(scene,'profile',(-4.5,-.62,1.48),(0,0,1.06),2.57,1320,1620)
        shot(scene,'study',(2.78,-4.48,1.22),(0,0,1.05),2.65,1840,1800)
        return
    shot(scene,'portrait',(.26,-1.62,1.96),(0,-.1,1.902),.48,1220,1210)
    shot(scene,'front',(-.29,-5.4,1.11),(0,0,1.02),2.62,1690,1600)
    shot(scene,'detail',(-1.00,-3.2,1.82),(0,-.04,1.66),1.145,1440,1280)
    shot(scene,'reverse',(-3.25,4.25,1.62),(0,.07,1.00),2.74,1260,1200)


if __name__ == '__main__':
    main()
