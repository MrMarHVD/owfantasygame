"""Make the studio reel from the exported GLB. Requires headless Blender and ffmpeg."""

import math
from pathlib import Path
import subprocess
import sys
import tempfile

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
MODEL = ROOT / "assets/models/characters/red_dragon.glb"
OUTPUT = ROOT / "screenshots/dragon_motion"
FPS = 24
LENGTH = 15
CAMERA_DISTANCE = 75.0
SKY_DEPTH = 46.0
STUDIO_DIR = ROOT / "tools/blender/red_dragon"


def sun(scene, name, direction, rgb, power, shadow=False):
    data = bpy.data.lights.new(name, "SUN")
    data.color = rgb
    data.energy = power
    data.angle = math.radians(1.5)
    data.use_shadow = shadow
    lamp = bpy.data.objects.new(name, data)
    scene.collection.objects.link(lamp)
    lamp.rotation_euler = (-Vector(direction)).to_track_quat("-Z", "Y").to_euler()


def ash_floor(clouds):
    # Project the sky onto the far edge of the ground to hide the horizon seam.
    bpy.ops.mesh.primitive_plane_add(size=540)
    material = clouds.active_material.copy()
    material.name = "Ash"
    bpy.context.object.data.materials.append(material)
    tree = material.node_tree
    new, link = tree.nodes.new, tree.links.new
    coord = next(node for node in tree.nodes if node.type == "TEX_COORD")
    coord.object = clouds
    sky = new("ShaderNodeVectorMath")
    sky.operation = "MULTIPLY"
    sky.inputs[1].default_value = (1, 1, 0)
    for connection in list(coord.outputs["Object"].links):
        link(sky.outputs[0], connection.to_socket)
    z = new("ShaderNodeSeparateXYZ")
    link(coord.outputs["Object"], z.inputs[0])
    depth = new("ShaderNodeMath")
    depth.operation = "SUBTRACT"
    depth.inputs[0].default_value = SKY_DEPTH + CAMERA_DISTANCE
    link(z.outputs["Z"], depth.inputs[1])
    project = new("ShaderNodeMath")
    project.operation = "DIVIDE"
    project.inputs[0].default_value = SKY_DEPTH + CAMERA_DISTANCE
    link(depth.outputs[0], project.inputs[1])
    scale = new("ShaderNodeVectorMath")
    scale.operation = "SCALE"
    link(coord.outputs["Object"], scale.inputs[0])
    link(project.outputs[0], scale.inputs["Scale"])
    link(scale.outputs[0], sky.inputs[0])

    fog = new("ShaderNodeMapRange")
    fog.interpolation_type = "SMOOTHERSTEP"
    fog.inputs["From Min"].default_value = 2
    fog.inputs["From Max"].default_value = SKY_DEPTH
    link(z.outputs["Z"], fog.inputs[0])
    mix = new("ShaderNodeMixShader")
    link(fog.outputs[0], mix.inputs[0])
    link(next(node for node in tree.nodes if node.type == "EMISSION").outputs[0], mix.inputs[1])
    surface = tree.nodes["Principled BSDF"]
    link(surface.outputs[0], mix.inputs[2])
    link(mix.outputs[0], tree.nodes["Material Output"].inputs[0])

    noise = new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = .39
    noise.inputs["Detail"].default_value = 6
    noise.inputs["Roughness"].default_value = .67
    link(new("ShaderNodeTexCoord").outputs["Object"], noise.inputs["Vector"])
    ramp = new("ShaderNodeValToRGB")
    stones = ramp.color_ramp.elements
    stones[0].color = (.016, .022, .035, 1)
    stones[0].position = .33
    stones[1].color = (.093, .135, .156, 1)
    stones[1].position = .68
    stones.new(.58).color = (.042, .053, .070, 1)
    link(noise.outputs[0], ramp.inputs[0])
    link(ramp.outputs[0], surface.inputs["Base Color"])
    surface.inputs["Roughness"].default_value = .91
    bump = new("ShaderNodeBump")
    bump.inputs["Distance"].default_value = .1
    bump.inputs["Strength"].default_value = .45
    link(noise.outputs[0], bump.inputs["Height"])
    link(bump.outputs[0], surface.inputs["Normal"])
    return bpy.context.object


def stage(scene):
    sys.path.insert(0, str(STUDIO_DIR))
    import studio

    scene.world = bpy.data.worlds.new("Sky")
    scene.world.color = (.083, .108, .16)
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 4
    scene.render.resolution_x = 1152
    scene.render.resolution_y = 648
    scene.render.resolution_percentage = 100
    scene.render.image_settings.compression = 8
    scene.render.use_persistent_data = True
    sun(scene, "Sun", (4, -3, 6), (1, .75, .56), 4.0, True)
    sun(scene, "Horizon", (-5, 1, 2), (1, .46, .22), 4.4)
    sun(scene, "Ice", (-3, -4, 3), (.43, .68, 1), 1.4)
    sun(scene, "Bounce", (1, 2, -3), (.92, .61, .38), .92)
    sun(scene, "Rim", (2, 4, 2), (.57, .73, 1), 1.0)
    clouds = studio.backdrop()
    # Move cloud detail gently past the camera, retaining a centered halo.
    tree = clouds.active_material.node_tree
    noise = next(node for node in tree.nodes if node.type == "TEX_NOISE")
    offset = tree.nodes.new("ShaderNodeVectorMath")
    offset.name = "Wind"
    offset.operation = "ADD"
    tree.links.new(noise.inputs[0].links[0].from_socket, offset.inputs[0])
    tree.links.new(offset.outputs[0], noise.inputs[0])
    floor = ash_floor(clouds)
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object
    return clouds, floor


def smooth(t):
    x = min(1, max(0, t))
    return x*x*(3 - 2*x)


def travel(t):
    # The GLB clips are in place. Use the gameplay timings for a straight
    # pass above the stage, preserving foot plant and liftoff timing.
    stride = 2.79
    cruise = 14
    if t < 4:
        return "walk", t % 2, stride*t, 0, 0
    if t < 7:
        elapsed = max(0, t - 4.95)
        fraction = elapsed / 2.05
        run = .5*cruise*elapsed*fraction
        return ("takeoff", t - 4, stride*4 + run, 12*fraction*(.80 + .40*fraction - .20*fraction**2),
                -.30*smooth(fraction/.75))
    run = stride*4 + .5*cruise*2.05
    if t < 11:
        phase = (t - 7)/4
        lift = math.sin(math.pi*phase)
        return ("flight", t - 7, run + cruise*(t - 7), 12 + 7*lift,
                -.30 + .49*smooth(phase))
    run += cruise*(4 + .5*1.95)
    if t < 14:
        phase = min(1, (t - 11)/1.95)
        left = 1 - phase
        return ("landing", t - 11, run - .5*cruise*1.95*left**2,
                12*left*(.5 + left - .5*left**2), .19*(1 - smooth((phase - .15)/.85) - math.sin(math.pi*phase)))
    return "idle", t - 14, run, 0, 0


def shoot(scene, root, arm, actions, set_pieces, t, filename):
    clip, seconds, run, altitude, pitch = travel(t)
    action = actions[clip]
    arm.animation_data.action = action
    arm.animation_data.action_slot = action.slots[0]
    scene.frame_set(round(seconds*FPS + action.frame_range[0]))
    root.location = (0, -run, altitude)
    root.rotation_euler.x = pitch

    # A close tracking angle for the weight shifts, then a wider lens for
    # the unfurling wings. Keep the same screen direction through every cut.
    if t < 4:
        direction = (1, -.65 + .12*t, .135)
        focus = (0, 1.5, 4.8)
        width = 27 + t
    elif t < 7:
        direction = (1, -.45 - .11*(t - 4), .11)
        focus = (0, 6.9, 6.2)
        width = 53
    elif t < 11:
        direction = (1, -1.55 + .32*(t - 7), -.04)
        focus = (0, 5.6, 5)
        width = 60
    else:
        direction = (1, -.17 - .1*(t - 11), .15)
        focus = (0, 7, 6)
        width = 53 - 4*smooth((t - 12)/3)
    axis = Vector(direction).normalized()
    center = root.location + Vector(focus)
    cam = scene.camera
    cam.location = center + axis*CAMERA_DISTANCE
    cam.rotation_euler = (-axis).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = CAMERA_DISTANCE*cam.data.sensor_width/width
    clouds, floor = set_pieces
    for layer in (clouds, floor):
        layer.active_material.node_tree.nodes["Wind"].inputs[1].default_value = (
            -run*.16 - t*.32, altitude*.16, t*.08)
    clouds.location = center - axis*SKY_DEPTH
    clouds.rotation_euler = cam.rotation_euler
    scene.render.filepath = str(filename)
    bpy.ops.render.render(write_still=True)


def render():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=str(MODEL))
    arm = next(obj for obj in scene.objects if obj.type == "ARMATURE")
    actions = {track.name: track.strips[0].action for track in arm.animation_data.nla_tracks}
    for track in arm.animation_data.nla_tracks:
        track.mute = True
    root = bpy.data.objects.new("Travel", None)
    scene.collection.objects.link(root)
    for obj in scene.objects:
        if obj != root and obj.parent is None:
            obj.parent = root
    set_pieces = stage(scene)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temp:
        for frame in range(LENGTH*FPS):
            path = Path(temp) / f"{frame:04d}.png"
            shoot(scene, root, arm, actions, set_pieces, frame/FPS, path)
        subprocess.run([
            "ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-framerate", str(FPS),
            "-i", str(Path(temp) / "%04d.png"), "-c:v", "libx264", "-crf", "16",
            "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(OUTPUT / "flight.mp4")
        ], check=True)


if __name__ == "__main__":
    render()
