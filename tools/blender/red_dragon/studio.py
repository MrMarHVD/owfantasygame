"""Lighting and cameras for the dragon study. Nothing here enters the GLB."""

from mathutils import Vector as V
import bpy

scene = bpy.context.scene
SCALE = 1.55


def lamp(name, p, color, power, size, target=(0,0,4)):
    data = bpy.data.lights.new(name, "AREA")
    data.color = color
    data.energy = power * SCALE**2
    data.shape = "DISK"
    data.size = size * SCALE
    o = bpy.data.objects.new(name, data)
    scene.collection.objects.link(o)
    o.location = V(p)*SCALE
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
    tex.inputs["Scale"].default_value = .094
    tex.inputs["Roughness"].default_value = .63
    tex.inputs["Detail"].default_value = 6.5
    link(pos, tex.inputs["Vector"])
    length = n("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    link(pos, length.inputs[0])
    add = n("ShaderNodeMath")
    add.operation = "MULTIPLY_ADD"
    add.inputs[1].default_value = -.014
    link(length.outputs[1], add.inputs[0])
    link(tex.outputs[0], add.inputs[2])
    ramp = n("ShaderNodeValToRGB")
    link(add.outputs[0], ramp.inputs[0])
    ramp.color_ramp.elements[0].position = -.0
    ramp.color_ramp.elements[0].color = (.016, .020, .032, 1)
    ramp.color_ramp.elements[1].position = .76
    ramp.color_ramp.elements[1].color = (1.64, 1.03, .617, 1)
    ramp.color_ramp.elements.new(.22).color = (.090,.102,.149,1)
    ramp.color_ramp.elements.new(.46).color = (.38,.31,.276,1)
    emit = n("ShaderNodeEmission")
    link(ramp.outputs[0], emit.inputs[0])
    link(emit.outputs[0], tree.nodes["Material Output"].inputs[0])
    clouds.data.materials.append(m)
    clouds.visible_diffuse = clouds.visible_glossy = clouds.visible_shadow = False
    return clouds


def render(root, draft):
    dragon = next(obj for obj in scene.objects if obj.type == "ARMATURE")
    strike = bpy.data.actions["air_breath"]
    dragon.animation_data_create()
    dragon.animation_data.action = strike
    dragon.animation_data.action_slot = strike.slots[0]
    scene.frame_set(round(strike.frame_range.y * .5))
    scene.world = bpy.data.worlds.new("Sky")
    scene.world.color = (.083, .108, .16)
    lamp("Sunset", (9,-7,15), (1,.74,.51), 2920, 4)
    lamp("Penumbra", (-11,-11,9), (.42,.57,1), 1900, 5)
    lamp("Crown", (-3,7,15), (1,.52,.21), 5700, 4.5)
    lamp("Furnace rim", (-3,-10,9), (1,.42,.15), 990, 2.8, (1,-5,5))
    lamp("Tail", (1,16,10), (1,.49,.20), 2940, 4.5, (3,13,.78))
    lamp("Tail edge", (10,11,3), (.52,.68,1), 760, 3, (3,10,.06))
    lamp("Cool rim", (7,7,5), (.49,.65,1), 1100, 5.7)
    lamp("Sand", (1,-5,-2.7), (1,.55,.32), 960, 5)
    lamp("Gaze", (4,-8,7.6), (1,.78,.51), 126, 1.9, (1,-6,5))
    light = bpy.data.lights.new("Furnace", "POINT")
    light.color = (1,.21,.017)
    light.energy = 46
    light.shadow_soft_size = .29
    flame = bpy.data.objects.new("Furnace", light)
    scene.collection.objects.link(flame)
    flame.location = dragon.matrix_world @ dragon.pose.bones["Ember"].head

    scene.render.engine = "CYCLES"
    scene.cycles.samples = 3 if draft else 14
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.view_settings.exposure = -.45
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.resolution_percentage = 52 if draft else 100
    # Fit the physical silhouettes (including talons and wing tips) instead
    # of the axis-aligned object boxes, which vary widely with this pose.
    depsgraph = bpy.context.evaluated_depsgraph_get()
    geometry = {o.name: [o.matrix_world @ v.co for v in o.evaluated_get(depsgraph).data.vertices]
                for o in scene.objects if o.type == "MESH"}
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    clouds = backdrop()
    path = root / 'screenshots' / 'red_dragon'
    path.mkdir(parents=True, exist_ok=True)

    def shot(name, target, axis, distance, width, height):
        axis = V(axis).normalized()
        center = V(target)*SCALE
        cam.location = center+axis*distance*SCALE
        cam.rotation_euler = (-axis).to_track_quat("-Z","Y").to_euler()
        camera = cam.rotation_euler.to_matrix().transposed()
        projected = []
        for part, vertices in geometry.items():
            if name != 'head' or 'Head' in part:
                projected.extend(camera @ (p - cam.location) for p in vertices)
        xs = [p.x / -p.z for p in projected]
        ys = [p.y / -p.z for p in projected]
        focal = .88 / max(max(xs) - min(xs), (max(ys) - min(ys))*width/height)
        cam.data.lens = focal * cam.data.sensor_width
        cam.data.shift_x = (max(xs) + min(xs)) * .5 * focal
        cam.data.shift_y = (max(ys) + min(ys)) * .5 * focal
        clouds.location = center - axis*25*SCALE
        clouds.rotation_euler = cam.rotation_euler
        scene.render.resolution_x, scene.render.resolution_y = width, height
        scene.render.filepath = str(path / (name + ".png"))
        bpy.ops.render.render(write_still=True)

    shot('flight',(1.1,3.9,5.86),(1.,-.67,.06),44,2600,1410)
    shot('head',(0.,-6.5,3.85),(1.,-.26,.02),9.3,1850,1320)
    shot('profile',(0,5.3,5.18),(1.,-.10,.13),46,2480,1450)
    shot('reverse', (-.3,3.6,5.),(-.78,1.,.62),48,2250,1460)
