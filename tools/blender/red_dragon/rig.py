"""Bind the dragon in sculpt coordinates. Bake world-space poses to local TRS actions."""
from math import cos, sin, pi, tau
import bpy
from mathutils import Matrix as M, Vector as V

SCALE = 1.55
FPS = 24
DURATIONS = {'idle':4, 'walk':2, 'takeoff':3, 'flight':4, 'air_breath':4, 'landing':3, 'breath':4}


def ramp(a, b, v):
    t = max(0., min(1., (v-a)/(b-a)))
    return t*t*(3.-2.*t)


class State:
    def __init__(self, clip, t):
        self.clip, self.t = clip, t
        self.time = t*DURATIONS[clip]
        self.air = float(clip in ('flight', 'air_breath'))
        self.phase = t*tau*2 if self.air else 0.
        self.step = tau*t if clip == 'walk' else 0.
        self.fire = 0.
        self.crouch = 0.
        if clip in ('breath', 'air_breath'):
            self.fire = ramp(.36, 1., self.time)*ramp(3.74, 3., self.time)
        if clip == 'takeoff':
            self.phase = (t-1)*3*pi
            self.air = ramp(.95,1.85,self.time)
            self.crouch = ramp(.08,.65,self.time)*ramp(.96,.65,self.time)
        if clip == 'landing':
            self.phase = t*3*pi
            self.air = ramp(1.95,1.,self.time)
            self.crouch = ramp(1.95,2.22,self.time)*ramp(2.94,2.22,self.time)


class Rig:
    # Subsystems pass an absolute deformation in the space of the mesh, before
    # scaling. Parent inversion here prevents twice applying ancestor motion.
    def __init__(self, parts):
        self.bones = {}
        self.groups = {}
        self.parts = parts
        for part in parts:
            part.setup(self)

    def bone(self, name, parent, head, tail):
        if name in self.bones:
            raise ValueError(name)
        self.bones[name] = parent, V(head), V(tail)

    def weight(self, obj, vertex_index, weights):
        total = sum(weights.values())
        if not total or len(weights)>4:
            raise ValueError((obj.name, vertex_index, weights))
        for bone, weight in weights.items():
            if weight<=0:
                continue
            key = (obj.name, bone)
            if key not in self.groups:
                self.groups[key] = obj.vertex_groups.new(name=bone)
            self.groups[key].add([vertex_index], weight/total, 'REPLACE')

    def bind(self):
        meshes = list(bpy.context.scene.objects)
        data = bpy.data.armatures.new('Red Dragon')
        arm = bpy.data.objects.new('Red Dragon', data)
        bpy.context.collection.objects.link(arm)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode='EDIT')
        for name, (_, a, b) in self.bones.items():
            bone = data.edit_bones.new(name)
            bone.head, bone.tail = a*SCALE, b*SCALE
        for name, (parent, _, _) in self.bones.items():
            if parent:
                data.edit_bones[name].parent = data.edit_bones[parent]
        bpy.ops.object.mode_set(mode='OBJECT')
        for obj in meshes:
            if any(not v.groups for v in obj.data.vertices):
                raise ValueError('Unbound vertex: '+obj.name)
            obj.data.transform(M.Scale(SCALE, 4))
            obj.parent = arm
            obj.modifiers.new('Skin', 'ARMATURE').object = arm
        for _, name in self.groups:
            if name not in data.bones:
                raise ValueError(name)
        self.arm = arm
        self.bind_matrix = {b.name: b.matrix_local.copy() for b in data.bones}
        arm.animation_data_create()
        bpy.context.scene.render.fps = FPS

    def matrices(self, state):
        m = {}
        for part in self.parts:
            part.pose(state, m)
        return m

    def action(self, name, seconds):
        samples = int(FPS*seconds)
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        self.arm.animation_data.action = action
        rows = {k:[] for k in self.bones}
        previous = {}
        for i in range(samples+1):
            m = self.matrices(State(name,i/samples))
            for key, (parent, _, _) in self.bones.items():
                rel = m[parent].inverted() @ m[key] if parent else m[key].copy()
                rel.translation *= SCALE
                rest = self.bind_matrix[key]
                loc, rot, size = (rest.inverted() @ rel @ rest).decompose()
                if i and previous[key].dot(rot) < 0:
                    rot.negate()
                previous[key] = rot
                rows[key].append((*loc,*rot,*size))
        for bone, frames in rows.items():
            fields = [('location',3),('rotation_quaternion',4),('scale',3)]
            channels = iter(zip(*frames))
            for field, count in fields:
                path = self.arm.pose.bones[bone].path_from_id(field)
                for j in range(count):
                    values = next(channels)
                    curve = action.fcurve_ensure_for_datablock(self.arm,path,index=j)
                    keys = curve.keyframe_points
                    keys.add(len(values))
                    keys.foreach_set('co',[x for i,v in enumerate(values) for x in (i,v)])
                    keys.foreach_set('interpolation',[1]*len(values))
                    curve.update()
        return action


def animate():
    import spine_motion, wing_motion, leg_motion, jaw_motion
    rig = Rig([spine_motion, wing_motion, leg_motion, jaw_motion])
    rig.bind()
    for name,seconds in DURATIONS.items():
        action = rig.action(name,seconds)
    rig.arm.animation_data.action = bpy.data.actions['idle']
    bpy.context.scene.frame_set(0)
    return rig
