"""The vertebral chain drives both suspended weight and changes of gait."""
from math import pi, tau, sin, cos, atan2
from mathutils import Euler, Matrix, Vector as V
import numpy as np
import bpy

from body import centers
from head import MOUNT
from rig import ramp

N = len(centers)
CHEST, HIPS = 10, 16
POLL = V((1.14, -5.86, 5.13))
SKULL = MOUNT.to_quaternion().inverted().to_matrix().to_4x4()
T = Matrix.Translation


def bone(i):
    if i == CHEST:
        return "Chest"
    if i == HIPS:
        return "Hips"
    if i < CHEST:
        return f"Neck{CHEST-i:02d}"
    if i < HIPS:
        return f"Back{i-CHEST:02d}"
    return f"Tail{i-HIPS:02d}"


def setup(rig):
    rig.bone("Head",bone(1),POLL,POLL+V((0,-.7,0)))
    for i in range(1,N):
        parent = None if i == CHEST else bone(i+1 if i<CHEST else i-1)
        end = centers[i-1] if i<CHEST else centers[i+1] if i<N-1 else centers[i]*2-centers[i-1]
        rig.bone(bone(i),parent,centers[i],end)
    # Project the skin, spines and all overlapping plates onto the same
    # spine. Cubic basis weights give continuous derivatives at the joints.
    obj = bpy.data.objects["Dragon | Spine and ventral shields"]
    xyz = np.empty(len(obj.data.vertices)*3, dtype=np.float32)
    obj.data.vertices.foreach_get('co',xyz)
    points = xyz.reshape(-1,3)
    nodes = np.array(centers)
    nearest = np.full(len(points),np.inf)
    along = np.zeros(len(points))
    for i,step in enumerate(np.diff(nodes,axis=0)):
        v = points - nodes[i]
        a = np.clip((v*step).sum(1)/np.dot(step,step),0.,1.)
        d = ((v-a[:,None]*step)**2).sum(1)
        mask = d < nearest
        nearest[mask] = d[mask]
        along[mask] = i+a[mask]
    for j,t in enumerate(along.tolist()):
        i = int(t)
        f = t-i
        w = [(1-f)**3,4-6*f*f+3*f**3,1+3*f+3*f*f-3*f**3,f**3]
        weights = {}
        for k,value in enumerate(w):
            name = bone(min(N-1,max(1,i+k-1)))
            weights[name] = weights.get(name,0)+value
        rig.weight(obj,j,weights)


def _frame(tangent):
    y = tangent.normalized()
    x = y.cross(V((0,0,1))).normalized()
    return Matrix((x,y,x.cross(y))).transposed()


def pose(s,m):
    time = tau*s.t
    walk = float(s.clip == 'walk')
    grounded = 1-s.air
    # A slow inhalation underneath the two-beat rise of the ribcage. Settle
    # over the stance diagonal as each pair of legs takes the load.
    sway = walk*sin(time)
    bob = walk*cos(2*time)
    inhale = sin(time)*(.045+.06*s.air)
    wave = -s.air*.20*sin(s.phase-.36)
    brace = s.crouch
    fire = s.fire
    chest = V((.115*sway+.042*sin(time),0,
              -.74*grounded+inhale+wave-.076*bob-.32*brace-.055*fire))
    hip = V((.103*walk*cos(time),0,
            .32*grounded+.35*inhale+wave*.57+.072*bob-.255*brace))
    points = [V() for i in range(N)]
    for i in range(CHEST,HIPS+1):
        k = (i-CHEST)/(HIPS-CHEST)
        points[i] = centers[i]+chest.lerp(hip,k)
    # Neck arches on the preparatory intake, then thrusts forward. Bring
    # the last cervical joint over the centre line as the jaws lock on.
    draw = float(s.clip in ('breath','air_breath'))*ramp(0,.39,s.time)*ramp(.95,.39,s.time)
    for i in range(CHEST):
        u = 1.-i/CHEST
        reach = ramp(0,1,u)
        curve = sin(pi*u)
        offset = chest*(1.-reach)
        offset.x += -centers[i].x*(.81+.19*fire)
        offset.x += (.48*sin(time-.9*u)+.23*sway)*reach*(1.-fire)
        offset.y += ((.52-.31*s.air+.20*sin(time))* (1.-fire)-.415*fire+.42*draw)*reach
        offset.z += ((-.18-.10*s.air+.16*sin(time-.72)+.19*sway)*(1-fire)
                     +.38*draw-1.095*fire+.38*wave-.49*brace)*reach
        offset.z += (.28*grounded-.55*fire)*curve
        points[i] = centers[i]+offset
    # Revolve links of fixed length. The tail clears the ground in every
    # phase, with delayed pitch pulses and side-to-side travelling waves.
    for i in range(HIPS+1,N):
        u = (i-HIPS)/(N-1-HIPS)
        v = centers[i]-centers[i-1]
        heading = atan2(v.x,v.y)*.53+.29*sin(1.45*pi*u+.7)+(.16+.21*u)*sin(time-6*u)
        heading += .13*walk*sin(time*2-5*u)
        pitch = -.36*(1-u)**2-.04+.115*cos(6*u-time)*u
        pitch += s.air*(.14*cos(7*u-s.phase)+.20*u)
        # Keep the last curl clear while the body flares before touch-down.
        if s.clip == 'landing':
            pitch += .12*u*ramp(.83,1.5,s.time)*ramp(2.45,1.77,s.time)
        dx = v.length*sin(pitch)
        height = max(.51+.14*sin(8*u-time)+.26*(1-u),points[i-1].z+dx)
        dx = height-points[i-1].z
        length = max(.001,v.length**2-dx**2)**.5
        points[i] = points[i-1]+V((length*sin(heading),length*cos(heading),dx))

    for i in range(1,N):
        j = min(N-1,i+1)
        roll = (.045*walk+.028*s.air)*sin(time-.27*i)+.024*sin(time+1.4)*grounded
        if i in (CHEST,HIPS):
            # Keep the limb roots and wing stays stable.
            rot = Euler((.028*sin(time)+.044*brace,roll,.025*sway)).to_matrix()
        else:
            rot = _frame(points[j]-points[i-1]) @ Matrix.Rotation(roll,3,'Y') @ _frame(centers[j]-centers[i-1]).transposed()
        m[bone(i)] = T(points[i]) @ rot.to_4x4() @ T(-centers[i])

    tilt = (.21+.16*s.air+.065*sin(time-.45)+.035*bob-.21*draw)*(1-fire)
    tilt += (.349+.436*s.air+.014*sin(time*2))*fire
    yaw = (.104+.135*sin(time-.9))*(1-fire)+.042*sin(time*2)*fire
    attitude = Euler((tilt,.038*sin(time-.8)*(1-fire),yaw)).to_matrix().to_4x4()
    m['Head'] = T(m[bone(1)] @ POLL) @ attitude @ SKULL @ T(-POLL)
