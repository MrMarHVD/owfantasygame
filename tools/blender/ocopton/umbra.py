"""Ocopton's shadow mantle. Opaque, twisting cores shed translucent curls of smoke.

The wide, high plumes sit behind the shoulders. The lower pair roll around the
hem in front, so the ivory cloth disappears into the shadow in three dimensions.
All density and colour maps travel with the mesh and are embedded in the GLB.
"""
from math import cos, sin, pi, tau
from random import Random

import bpy
from mathutils import Vector
import numpy as np


# Centre and spread in metres, flowing from the folds of the cloak outwards.
PLUMES = (
    # Rising hook above the left shoulder.
    ((-.08, .08, 1.32, .070), (-.22, .26, 1.49, .10), (-.45, .34, 1.55, .128),
     (-.60, .33, 1.68, .090), (-.57, .28, 1.83, .076), (-.48, .30, 1.96, .057),
     (-.54, .39, 2.067, .045), (-.68, .48, 2.07, .024), (-.73, .49, 2.0, .011),
     (-.68, .45, 1.958, .000)),
    # Higher, narrower echo turning away into the distance.
    ((.08, .09, 1.24, .083), (.27, .34, 1.41, .128), (.36, .43, 1.63, .095),
     (.55, .51, 1.78, .084), (.58, .45, 1.91, .060), (.48, .39, 2.00, .046),
     (.48, .34, 2.084, .022), (.56, .34, 2.112, .012), (.62, .43, 2.085, .0)),
    # Reaching out and curling towards the viewer.
    ((.03, .14, .89, .082), (.30, .41, 1.01, .118), (.62, .42, 1.16, .145),
     (.74, .25, 1.31, .113), (.80, .12, 1.56, .093), (.943, -.06, 1.61, .066),
     (1.038, -.25, 1.49, .039), (1.014, -.41, 1.36, .026),
     (.936, -.46, 1.31, .012), (.921, -.46, 1.226, .0)),
    # Split between cloak tails on the opposite side.
    ((-.09, .11, 1.33, .06), (-.30, .26, 1.30, .110), (-.63, .22, 1.44, .108),
     (-.78, .05, 1.45, .078), (-.88, -.08, 1.36, .058), (-.945, -.14, 1.24, .044),
     (-1.053, -.21, 1.23, .028), (-1.103, -.27, 1.32, .015), (-1.076, -.28, 1.39, .0)),
    # Rear wake.
    ((-.1, .15, .59, .12), (-.21, .48, .67, .142), (-.30, .68, .90, .115),
     (-.49, .77, .97, .088), (-.70, .78, .91, .074), (-.81, .69, .99, .047),
     (-.86, .63, 1.12, .025), (-.98, .59, 1.15, .0)),
    ((.06, .17, .47, .124), (.27, .53, .73, .139), (.55, .65, .77, .114),
     (.74, .72, .67, .085), (.91, .70, .66, .06), (1.063, .56, .74, .039),
     (1.064, .41, .875, .019), (.97, .38, .923, .0)),
    # Low grasping limbs, each turning in a different plane.
    ((-.14, .08, .44, .097), (-.40, .18, .63, .135), (-.55, .04, .65, .118),
     (-.74, -.07, .55, .088), (-.95, -.14, .59, .067), (-1.00, -.27, .73, .052),
     (-.94, -.42, .828, .035), (-.85, -.50, .808, .02), (-.798, -.55, .747, .008),
     (-.719, -.53, .732, .0)),
    ((.12, .12, .67, .11), (.37, .16, .51, .121), (.48, .005, .37, .131),
     (.65, -.225, .364, .093), (.815, -.39, .486, .068), (.94, -.45, .523, .057),
     (1.023, -.54, .459, .04), (1.062, -.598, .361, .022), (1.024, -.65, .28, .0)),
    # A bank of shadow catches and climbs the lower folds in front.
    ((.215, -.04, .424, .05), (.298, -.10, .30, .067), (.227, -.18, .21, .064),
     (.036, -.175, .173, .056), (-.17, -.173, .209, .047), (-.32, -.167, .33, .041),
     (-.29, -.221, .496, .027), (-.156, -.272, .609, .014), (-.117, -.249, .757, .0)),
    ((-.12, -.03, .29, .06), (-.255, -.16, .31, .075), (-.39, -.16, .26, .071),
     (-.46, -.22, .194, .051), (-.548, -.31, .16, .036), (-.664, -.43, .20, .019),
     (-.68, -.54, .299, .0)),
)


def _smoke():
    """Domain-warped periodic turbulence. Dense ridges trail off into thin veils."""
    rng = np.random.default_rng(831)
    width, height = 1024, 512
    x, y = np.meshgrid(np.arange(width) / width, np.arange(height) / height)

    def noise(nx, ny, u=x, v=y):
        grid = rng.uniform(-1, 1, (ny, nx))
        xx, yy = u*nx, v*ny
        i, j = np.floor(xx).astype(int), np.floor(yy).astype(int)
        f, g = xx-i, yy-j
        f, g = f*f*(3-2*f), g*g*(3-2*g)
        a = (1-f)*grid[j % ny, i % nx] + f*grid[j % ny, (i+1) % nx]
        b = (1-f)*grid[(j+1) % ny, i % nx] + f*grid[(j+1) % ny, (i+1) % nx]
        return a + (b-a)*g

    u = x + .054*noise(6, 5) + .013*noise(14, 11)
    v = y + .15*noise(5, 4) + .026*noise(14, 12)
    u += .019*noise(11, 8, u, v) + .003*noise(36, 27)
    v += .054*noise(12, 10, u, v) + .009*noise(31, 26)
    billow = noise(5, 7, u, v)
    fold = noise(16, 15, u, v) + .34*noise(39, 35, u, v) + .12*noise(93, 77, u, v)
    thread = np.exp(-35*(fold+.2*billow)**2)
    ash = noise(135, 108, u, v)
    edge = np.maximum(0, 1-(2*y-1)**2)
    density = np.clip(edge**2 * (.57+.48*billow+.58*fold+.24*thread+.1*ash), 0, .92)
    tone = .003+.004*(1+fold)+.014*thread+.001*ash
    rgba = np.stack((tone*.61, tone*.82, tone*1.13, density), axis=2)
    image = bpy.data.images.new("Ocopton • smoke", width, height, alpha=True)
    image.pixels.foreach_set(rgba.astype('f').ravel())
    image.update()
    image.pack()
    return image


def _material(label, smoke=False):
    mat = bpy.data.materials.new("Ocopton | " + label)
    mat.use_nodes = True
    tree = mat.node_tree
    shader = tree.nodes['Principled BSDF']
    shader.inputs['Base Color'].default_value = (.0022, .0032, .0054, 1)
    shader.inputs['Roughness'].default_value = .81 if smoke else .63
    shader.inputs['Specular IOR Level'].default_value = .08 if smoke else .16
    if smoke:
        mat.use_backface_culling = False
        mat.surface_render_method = 'BLENDED'
        texture = tree.nodes.new('ShaderNodeTexImage')
        texture.location = (-580, 240)
        texture.image = _smoke()
        for out, slot in [('Color', 'Base Color'), ('Alpha', 'Alpha')]:
            tree.links.new(texture.outputs[out], shader.inputs[slot])
    return mat


class _Mesh:
    """Combine filaments into a single draw per material."""
    def __init__(self):
        self.points, self.faces, self.uvs = [], [], []

    def strip(self, rows, closed=False, uv_start=0., uv_len=1., veil=False):
        start = len(self.points)
        n = len(rows[0])
        # The soft veil samples only the low-density edge of the texture,
        # mirrored down its spine, so the embroidery remains visible through it.
        vs = [0., .138, 0.] if veil else [k/(n-1) for k in range(n)]
        for i, row in enumerate(rows):
            self.points.extend(row)
            if not closed:
                self.uvs.extend((uv_start + uv_len*i/(len(rows)-1), v) for v in vs)
            if i:
                for j in range(n if closed else n-1):
                    a = start + (i-1)*n
                    b, c = a+j, a+(j+1)%n
                    self.faces.append((b, c, c+n, b+n))

    def finish(self, name, mat):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.materials.append(mat)
        if self.uvs:
            uv = mesh.uv_layers.new(name='Smoke')
            coords = np.asarray(self.uvs, dtype='f')
            corners = np.empty(len(mesh.loops), dtype='i')
            mesh.loops.foreach_get('vertex_index', corners)
            uv.data.foreach_set('uv', coords[corners].ravel())
        mesh.polygons.foreach_set('use_smooth', np.ones(len(self.faces), dtype=bool))
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)


def _guide(knots):
    # Carry a transverse frame down each path without flipping at inflections.
    points = [Vector(knot) for knot in knots]
    frames = []
    side = Vector((1, 0, 0))
    path = []
    for i in range(len(knots)-1):
        a, b, c, d = [points[max(0, min(len(points)-1, j))] for j in range(i-1, i+3)]
        for k in range(12):
            t = k / 12
            path.append(b.lerp(c, t*t*(3-2*t)) + .5*t*(1-t)*((1-t)*(c-a)-t*(d-b)))
    path.append(points[-1])
    for i, p in enumerate(path):
        tangent = (path[min(len(path)-1, i+1)] - path[max(0, i-1)]).xyz.normalized()
        up = tangent.cross(side).normalized()
        side = up.cross(tangent)
        center = p.xyz
        r = max(.0005, p.w)
        shift = .095*sin(i*.39) + .024*cos(i*1.6)
        center += r * (side*shift + up*(.108*sin(i*.33)+.042*sin(i*.91)))
        frames.append((center, r, side, up))
    return frames


def _plume(rng, frames, cores, mist):
    rows = []
    for i, (p, r, a, b) in enumerate(frames):
        ring = []
        for j in range(12):
            t = tau*j/12
            rad = r*(.50+.075*cos(i*.22)+.066*sin(3*t+i*.42)+rng.uniform(-.062,.062))
            # The dense spine dissolves before the ghostly tips do.
            fade = min(1., (len(frames)-i)/(12 + 14*sin(.17*len(frames))**2))
            ring.append(p + fade*rad*(a*cos(t)+b*sin(t)))
        rows.append(ring)
    cores.strip(rows, closed=True)

    # Fine eddies lift away from the last bend instead of uniformly pinching
    # to a point. Keep them nearly weightless next to the dense ink below.
    for j in range(23):
        length = rng.randint(14, 34)
        phase = rng.random()*tau
        angle = rng.uniform(-.13, .13)
        speed = rng.uniform(.014, .073)
        drift_axis = (frames[-1][0] - frames[-6][0]).normalized()
        travel = .071*sin(phase*7) - .028
        strands = []
        for i, (p, r, a, b) in enumerate(frames[-length:]):
            h = i/(length-1)
            t = phase + angle*i + .18*sin(i*.71)
            drift = a*cos(t) + b*sin(t)
            offset = (r*.64 + speed*h) * (1 + .05*sin(i*1.27+phase))
            q = p + offset*drift + drift_axis*(h*h*travel)
            width = max(.0001, (.012+.16*r)*sin(h*pi)**.73)
            span = (a*cos(t+.6)+b*sin(t+.6))*width
            strands.append([q-span, q, q+span])
        mist.strip(strands, uv_start=rng.random(), uv_len=rng.uniform(.33, .86))

    # Folding cross-sections overlap around an opaque spine. Each face has
    # transparent selvages so even end-on views read as torn drifting smoke.
    for j in range(5):
        rows = []
        phase = j*pi/5 + rng.random()
        for i, (p, r, a, b) in enumerate(frames):
            t = phase + .052*i + .24*sin(.23*i+phase)
            span = a*cos(t) + b*sin(t)
            depth = b*cos(t) - a*sin(t)
            w = r*(1.65+.30*sin(.25*i+phase)+rng.uniform(-.08,.08))
            rows.append([p + w*(f*span+(.20*cos(3*f+i*.21+phase))*depth)
                         for f in [-1, -.5, 0, .5, 1]])
        mist.strip(rows, uv_start=rng.random(), uv_len=rng.uniform(1.4, 2.5))

    # Peel away curls of smoke in stages. Some leave a black filament inside
    # the billow, others fade completely as the surrounding air breaks them up.
    for j in range(52):
        start = rng.randrange(len(frames)-12)
        length = min(len(frames)-start, rng.randint(13, 41))
        phase, rate = rng.random()*tau, rng.uniform(-.17, .17)
        lift, width = rng.uniform(.4, 1.47), rng.uniform(.15, .66)
        wire, vapor = [], []
        for k, (p, r, a, b) in enumerate(frames[start:start+length]):
            h = k/(length-1)
            t = phase + rate*k + .28*sin(k*.39+phase)
            radial = a*cos(t)+b*sin(t)
            cross = b*cos(t)-a*sin(t)
            spread = (.33 + lift*sin(h*2.3)+.11*sin(k*.74+phase)+rng.uniform(-.045,.045))
            q = p + r*spread*radial
            w = r*width*max(.002, sin(h*pi)**.69)
            d = radial*cos(k*.24) + cross*sin(k*.24)
            vapor.append([q-d*w, q, q+d*w])
            if j < 19:
                strand = min(.006, w*.13)*(.89+.25*sin(.88*k+phase))
                wire.append([q+strand*(radial*cos(ang)+cross*sin(ang)) for ang in (0,tau/3,-tau/3)])
        mist.strip(vapor, uv_start=rng.random(), uv_len=rng.uniform(.34, .95))
        if wire:
            cores.strip(wire, closed=True)


# The smoke clings to the hems before coming clear. A softer wrap behind
# each upper arm and over the train conceals where each limb leaves the silk.
BANKS = (
    ((-.58,-.13,.61,.035),(-.36,-.17,.69,.119),(-.28,-.22,.53,.126),
     (-.17,-.21,.33,.085),(.03,-.22,.227,.107),(.22,-.16,.33,.082),
     (.345,-.127,.49,.094),(.46,.03,.52,.051)),
    ((.42,-.09,.49,.009),(.326,-.157,.59,.089),(.234,-.226,.55,.067),
     (.161,-.249,.434,.068),(.098,-.224,.415,.039),(.024,-.21,.46,.0)),
    ((.53,-.19,.34,.022),(.33,-.123,.27,.096),(.083,-.134,.196,.087),
     (-.163,-.121,.196,.076),(-.288,-.03,.269,.10),(-.325,.162,.31,.072)),
    ((-.15,-.23,.23,.0),(-.279,-.264,.42,.057),(-.261,-.219,.574,.062),
     (-.186,-.277,.706,.042),(-.179,-.202,.79,.0)),
    ((-.22,.21,1.59,.02),(-.384,.152,1.49,.093),(-.452,.022,1.305,.123),
     (-.438,-.096,1.2,.109),(-.374,-.106,1.071,.081),(-.335,-.074,.919,.008)),
    ((.318,.286,1.62,.018),(.381,.119,1.492,.092),(.414,-.085,1.378,.079),
     (.438,-.142,1.26,.097),(.424,-.031,1.162,.082),(.53,.121,1.021,.041)),
    ((-.432,.12,.724,.013),(-.445,.446,.614,.112),(-.306,.661,.58,.115),
     (-.113,.863,.458,.131),(.175,.948,.432,.073),(.381,.822,.61,.125),
     (.595,.693,.81,.149),(.699,.473,.932,.043)),
    ((-.566,.338,1.45,.019),(-.383,.525,1.26,.147),(-.311,.682,.95,.137),
     (-.391,.617,.887,.107),(-.506,.398,.763,.104),(-.545,.316,.678,.022)),
)


def _bank(rng, frames, mist):
    """Cloudy shells fade out at the ends and leave a few loose eddies."""
    for j in range(22):
        span = len(frames) if j < 4 else rng.randint(12, len(frames)//2)
        start = rng.randint(0, len(frames)-span)
        phase = rng.random()*tau
        twist = rng.uniform(-.09,.09)
        size = 1.38 if j < 4 else rng.uniform(.31,.86)
        spread = .16 if j < 4 else rng.uniform(.42,1.26)
        rows = []
        for i,(p,r,a,b) in enumerate(frames[start:start+span]):
            h = i/(span-1)
            t = phase + i*twist + .19*sin(phase+i*.4)
            axis = a*cos(t) + b*sin(t)
            up = b*cos(t) - a*sin(t)
            q = p + r*spread*up*(.84+.16*cos(.58*i))
            w = r*size*max(.004, sin(pi*h)**.65)
            rows.append([q+w*(axis*u+.23*up*sin(phase+u*4+i*.25)) for u in (-1.,0.,1.)])
        mist.strip(rows, uv_start=rng.random(), uv_len=rng.uniform(.43,1.30), veil=True)


def build():
    rng = Random(2708)
    cores, mist = _Mesh(), _Mesh()
    for arc in PLUMES:
        _plume(rng, _guide(arc), cores, mist)
    for arc in BANKS:
        _bank(rng, _guide(arc), mist)
    cores.finish("Ocopton | Shadow tendrils", _material("Nightfall"))
    mist.finish("Ocopton | Drifting shroud", _material("Vapour", smoke=True))
