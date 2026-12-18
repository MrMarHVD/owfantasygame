"""Lighting and cameras for the dragon study. Nothing here enters the GLB."""

from mathutils import Vector as V
import bpy

scene = bpy.context.scene


def lamp(name, p, color, power, size, target=(0,0,4)):
    data = bpy.data.lights.new(name, "AREA")
    data.color = color
    data.energy = power
    data.shape = "DISK"
    data.size = size
    o = bpy.data.objects.new(name, data)
    scene.collection.objects.link(o)
    o.location = p
    o.rotation_euler = (V(target) - V(p)).to_track_quat("-Z", "Y").to_euler()


def backdrop():
    bpy.ops.mesh.primitive_plane_add(size=150)
    clouds = bpy.context.object
    m = bpy.data.materials.new("Stormlight")
    m.use_nodes = True
    tree = m.node_tree
    n, link = tree.nodes.new, tree.links.new
    pos = n("ShaderNodeTexCoord").outputs["Object"]
    tex = n("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = .16
    tex.inputs["Roughness"].default_value = .63
    tex.inputs["Detail"].default_value = 6.5
    link(pos, tex.inputs["Vector"])
    length = n("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    link(pos, length.inputs[0])
    add = n("ShaderNodeMath")
    add.operation = "MULTIPLY_ADD"
    add.inputs[1].default_value = -.032
    link(length.outputs[1], add.inputs[0])
    link(tex.outputs[0], add.inputs[2])
    ramp = n("ShaderNodeValToRGB")
    link(add.outputs[0], ramp.inputs[0])
    ramp.color_ramp.elements[0].position = -.0
    ramp.color_ramp.elements[0].color = (.022, .037, .062, 1)
    ramp.color_ramp.elements[1].position = .76
    ramp.color_ramp.elements[1].color = (1.14, 1.09, .95, 1)
    ramp.color_ramp.elements.new(.22).color = (.104,.159,.212,1)
    ramp.color_ramp.elements.new(.46).color = (.42,.53,.60,1)
    emit = n("ShaderNodeEmission")
    link(ramp.outputs[0], emit.inputs[0])
    link(emit.outputs[0], tree.nodes["Material Output"].inputs[0])
    clouds.data.materials.append(m)
    clouds.visible_diffuse = clouds.visible_glossy = clouds.visible_shadow = False
    return clouds


def render(root, draft):
    scene.world = bpy.data.worlds.new("Sky")
    scene.world.color = (.14, .16, .23)
    lamp("Sunset", (6,-7,13), (1,.76,.55), 1620, 4)
    lamp("Penumbra", (-7,-4,8), (.50,.67,1), 1850, 6)
    lamp("Crown", (-2,7,12), (1,.64,.34), 4000, 4.5)
    lamp("Cool rim", (7,7,5), (.62,.79,1), 1100, 5.7)
    lamp("Sand", (1,-5,.1), (1,.59,.38), 490, 4)
    lamp("Gaze", (1,-4,6.8), (1,.84,.60), 44, 1.5, (0,-2,5.7))
    light = bpy.data.lights.new("Furnace", "POINT")
    light.color = (1,.25,.033)
    light.energy = 8
    light.shadow_soft_size = .16
    flame = bpy.data.objects.new("Furnace", light)
    scene.collection.objects.link(flame)
    flame.location = (0,-2.21,5.19)

    scene.render.engine = "CYCLES"
    scene.cycles.samples = 3 if draft else 14
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.view_settings.exposure = -.45
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.resolution_percentage = 52 if draft else 100
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    clouds = backdrop()
    path = root / 'screenshots' / 'red_dragon'
    path.mkdir(parents=True, exist_ok=True)

    def shot(name, target, axis, distance, lens, width, height):
        axis = V(axis).normalized()
        cam.location = V(target)+axis*distance
        cam.rotation_euler = (-axis).to_track_quat("-Z","Y").to_euler()
        cam.data.lens = lens
        clouds.location = V(target) - axis*13
        clouds.rotation_euler = cam.rotation_euler
        scene.render.resolution_x, scene.render.resolution_y = width, height
        scene.render.filepath = str(path / (name + ".png"))
        bpy.ops.render.render(write_still=True)

    shot('flight',(.92,1.95,5.54),(.70,-1.,.043),36,53,2250,1400)
    shot('head',(0,-1.59,5.21),(1.,-.67,.09),7.5,62,1600,1400)
    shot('reverse', (-.95,1.8,4.79),(-.52,1.,.42),37,48,2100,1380)
    shot('profile',(0,2.8,4.96),(1.,-.28,.10),31,61,1900,1600)
