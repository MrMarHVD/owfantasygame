"""Studio lighting for a render of the exported geometry."""

import bpy
from mathutils import Vector as V
import math


def render(scene, root, draft):
    def lamp(name, p, c, power, size, aim=(0, 0, 1.36), kind="AREA"):
        d = bpy.data.lights.new(name, kind)
        d.color = c
        d.energy = power
        if kind == "AREA":
            d.shape = "DISK"
            d.size = size
        else:
            d.shadow_soft_size = size
        o = bpy.data.objects.new(name, d)
        scene.collection.objects.link(o)
        o.location = p
        o.rotation_euler = (V(aim) - o.location).to_track_quat("-Z", "Y").to_euler()

    scene.world = bpy.data.worlds.new("Studio")
    scene.world.color = (0.036, 0.056, 0.094)
    lamp("Ice", (-2, -2.4, 4.4), (0.71, 0.8, 1), 133, 2.2)
    lamp("Rim", (0.76, 1.4, 3), (0.66, 0.76, 1), 198, 1.4)
    lamp("Fill", (2.5, -2, 1.7), (0.89, 0.67, 1), 55, 2)
    lamp("Bounce", (-2, 1, 1.9), (0.64, 0.8, 0.91), 75, 1.3)
    lamp("Eye", (0, -0.207, 2.229), (0.61, 0.03, 1), 0.055, 0.03, kind="POINT")
    lamp("Portrait", (-0.35, -1.2, 2.48), (0.86, 0.91, 1), 11, 0.58, (0, -0.12, 2.2))
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 5 if draft else 12
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 3
    bpy.ops.mesh.primitive_plane_add(size=200)
    floor = bpy.context.object
    m = bpy.data.materials.new("Ash")
    m.use_nodes = True
    nt = m.node_tree
    surf = nt.nodes["Principled BSDF"]
    surf.inputs["Base Color"].default_value = (0.015, 0.018, 0.023, 1)
    surf.inputs["Roughness"].default_value = 0.44
    coords = nt.nodes.new("ShaderNodeTexCoord")
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 12
    tex.inputs["Roughness"].default_value = 0.63
    tex.inputs["Detail"].default_value = 6
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.67
    bump.inputs["Distance"].default_value = 0.033
    nt.links.new(coords.outputs["Object"], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], surf.inputs["Normal"])
    floor.data.materials.append(m)

    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    cam.location = (0.94, -6.5, 1.36)
    aim = V((-0.161, 0, 1.224))
    cam.rotation_euler = (aim - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 78
    scene.render.resolution_x = 770 if draft else 1480
    scene.render.resolution_y = 850 if draft else 1630
    scene.render.resolution_percentage = 100
    scene.view_settings.look = "AgX - Medium High Contrast"

    # An illuminated, marbled cyclorama in the distance.
    bpy.ops.mesh.primitive_plane_add(size=30, location=(-1.1, 4, 2.45), rotation=(math.pi / 2, 0, 0.23))
    bg = bpy.context.object
    m = bpy.data.materials.new("Haze")
    m.use_nodes = True
    nt = m.node_tree
    n = nt.nodes.new
    link = nt.links.new
    pos = n("ShaderNodeTexCoord").outputs["Object"]
    tex = n("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 1.03
    tex.inputs["Roughness"].default_value = 0.65
    tex.inputs["Detail"].default_value = 6
    link(pos, tex.inputs["Vector"])
    length = n("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    link(pos, length.inputs[0])
    value = n("ShaderNodeMath")
    value.operation = "MULTIPLY_ADD"
    link(length.outputs[1], value.inputs[0])
    value.inputs[1].default_value = -0.38
    value.inputs[2].default_value = 0.35
    add = n("ShaderNodeMath")
    add.operation = "ADD"
    link(tex.outputs["Fac"], add.inputs[0])
    link(value.outputs[0], add.inputs[1])
    ramp = n("ShaderNodeValToRGB")
    link(add.outputs[0], ramp.inputs["Fac"])
    ramp.color_ramp.elements[0].color = (0.017, 0.025, 0.042, 1)
    ramp.color_ramp.elements[1].color = (0.72, 0.74, 0.7, 1)
    ramp.color_ramp.elements.new(0.41).color = (0.115, 0.157, 0.218, 1)
    emission = n("ShaderNodeEmission")
    link(ramp.outputs[0], emission.inputs[0])
    link(emission.outputs[0], nt.nodes["Material Output"].inputs["Surface"])
    bg.data.materials.append(m)
    bg.visible_diffuse = False

    # Low mist catches the backlight and softens the floor transition.
    bpy.ops.mesh.primitive_cube_add(location=(0, 2.25, 0.28), scale=(5, 1.74, 0.44))
    fog = bpy.context.object
    m = bpy.data.materials.new("Ground mist")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.remove(nt.nodes["Principled BSDF"])
    n = nt.nodes.new
    link = nt.links.new
    tex = n("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 7
    tex.inputs["Detail"].default_value = 4
    coords = n("ShaderNodeTexCoord")
    link(coords.outputs["Generated"], tex.inputs["Vector"])
    z = n("ShaderNodeSeparateXYZ")
    link(coords.outputs["Generated"], z.inputs[0])
    sub = n("ShaderNodeMath")
    sub.operation = "SUBTRACT"
    sub.use_clamp = True
    link(tex.outputs["Fac"], sub.inputs[0])
    link(z.outputs[2], sub.inputs[1])
    density = n("ShaderNodeMath")
    density.operation = "MULTIPLY"
    density.inputs[1].default_value = 1.3
    link(sub.outputs[0], density.inputs[0])
    vol = n("ShaderNodeVolumeScatter")
    link(density.outputs[0], vol.inputs["Density"])
    link(vol.outputs[0], nt.nodes["Material Output"].inputs["Volume"])
    fog.data.materials.append(m)
    # In-camera sensor bloom for emissive eyes.
    tree = bpy.data.node_groups.new("Bloom", "CompositorNodeTree")
    scene.compositing_node_group = tree
    tree.interface.new_socket(name="Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    source = tree.nodes.new("CompositorNodeRLayers")
    glare = tree.nodes.new("CompositorNodeGlare")
    glare.inputs["Type"].default_value = "Fog Glow"
    glare.inputs["Size"].default_value = 0.74
    glare.inputs["Threshold"].default_value = 2
    glare.inputs["Strength"].default_value = 2.8
    tree.links.new(source.outputs[0], glare.inputs[0])
    sink = tree.nodes.new("NodeGroupOutput")
    tree.links.new(glare.outputs[0], sink.inputs[0])
    scene.render.filepath = str(root / "screenshots/croncle/croncle.png")
    bpy.ops.render.render(write_still=True)

    cam.location = (-0.13, -1.66, 2.237)
    cam.rotation_euler = (V((0, -0.07, 2.174)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 84
    scene.render.resolution_x = 640 if draft else 1180
    scene.render.resolution_y = 754 if draft else 1390
    glare.inputs["Size"].default_value = 0.61
    glare.inputs["Strength"].default_value = 1.2
    scene.render.filepath = str(root / "screenshots/croncle/portrait.png")
    bpy.ops.render.render(write_still=True)
