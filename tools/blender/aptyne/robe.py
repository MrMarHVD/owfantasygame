"""Build the Aptyne's Eclipse vestments from the project root in Blender -b.
Append '-- proof' to also render front, side and rear views with a game body.
"""
from math import pi, sin, cos, exp, sqrt
from pathlib import Path
import random
import sys

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
ROOT = Path.cwd()
MODELS = ROOT / 'assets/models/characters'
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
sys.path.insert(0, str(HERE))
TAU = 2 * pi
TILE = .36
rng = random.Random(3786)


def ramp(x, a, b):
    u = min(1., max(0., (x - a) / (b - a)))
    return u * u * (3 - 2 * u)


def bell(x, a, width):
    return exp(-((x - a) / width) ** 2)


def profile(z, keys):
    # Catmull-Rom interpolation with uneven spacing.
    i = 0
    while i < len(keys)-2 and z > keys[i+1][0]:
        i += 1
    a, b, c, d = keys[max(0, i-1)], keys[i], keys[i+1], keys[min(i+2, len(keys)-1)]
    h = c[0] - b[0]
    t = min(1., max(0., (z - b[0])/h))
    s = t*t*(3-2*t)
    return tuple(b[k]*(1-s) + c[k]*s + h*t*(1-t) * (
        (c[k]-a[k])/(c[0]-a[0])*(1-t) - (d[k]-b[k])/(d[0]-b[0])*t)
        for k in range(1, len(a)))


# z, half width, half depth, front offset, pleat depth.
GOWN = (
    (0., .462, .382, -.074, .038),
    (.085, .423, .346, -.058, .034),
    (.30, .370, .302, -.042, .031),
    (.68, .298, .234, -.017, .027),
    (.99, .232, .185, .004, .021),
    (1.18, .187, .150, .012, .015),
    (1.265, .162, .130, .017, .006),
    (1.322, .179, .143, .021, .016),
    (1.465, .211, .165, .024, .012),
    (1.557, .227, .157, .032, .009),
    (1.638, .233, .142, .024, .011),
    (1.705, .169, .113, .025, .008),
    (1.741, .079, .073, .026, .005),
)


def surface(theta, z):
    w, d, shift, amount = profile(z, GOWN)
    # Broad box pleat framing the appliqué. The bias twist below the sash
    # prevents identical vertical fluting along the full length of the gown.
    coverage = abs(sin(theta)) * w if cos(theta) > 0 else 1
    free = ramp(coverage, .076, .158)
    neck = ramp(z, 1.23, 1.50)
    a = theta + .09*sin(theta*3.0 + z*3.1) + .031*cos(theta*7 + z*1.3)
    a += .043*cos(theta*2 - z*4.0) + neck*.25*sin(2*theta)
    fold = .70*sin(15*a) + .32*cos(28*a-.2) + .18*sin(37*a+z*6)
    fold += .15*sin(47*theta + z*4.3) + .09*cos(58*theta-z*5.6)
    gather = .006*sin(72*z + 4*sin(5*theta) - 4*cos(theta))*bell(z, 1.31, .126)
    pinch = amount*fold*(.13 + .87*free) + gather + .003*cos(25*theta+8*z)
    pinch += .006*bell(coverage, .113, .009)
    return Vector(((w+pinch)*sin(theta), -shift-(d+pinch)*cos(theta), z))


class Tailor:
    """Pack cloth, selvedges, seam piping and fraying in one mesh per part."""

    def __init__(self):
        self.verts, self.faces, self.uvs, self.slots = [], [], [], []

    def panel(self, rows, material='cloth', reverse=False, closed=True):
        start = len(self.verts)
        n = len(rows[0])
        height = [0.] * n
        # Preserve straight warp lines at folds. Take the mean width per strip
        # so that the back seam does not receive all the bias distortion.
        width = [0.]
        for i in range(n):
            width.append(width[-1] + sum((r[(i+1)%n]-r[i]).length for r in rows) / len(rows))
        for j, row in enumerate(rows):
            self.verts.extend(row)
            if j:
                v = [height[i] + (row[i]-rows[j-1][i]).length for i in range(n)]
                for i in range(n if closed else n-1):
                    k = (i+1)%n
                    a, b = start+(j-1)*n+i, start+(j-1)*n+k
                    corners = (a, b, b+n, a+n)
                    coords = ((width[i], height[i]), (width[i+1], height[k]),
                              (width[i+1], v[k]), (width[i], v[i]))
                    self.faces.append(corners[::-1] if reverse else corners)
                    self.uvs.extend(coords[::-1] if reverse else coords)
                    self.slots.append(material)
                height = v


    def cord(self, points, r=.002, mat='hem', sides=5):
        rings = []
        side = Vector((1, 0, 0))
        for i, p in enumerate(points):
            direction = (points[min(i+1, len(points)-1)] - points[max(i-1, 0)]).normalized()
            if abs(side.dot(direction)) > .99:
                side = direction.orthogonal()
            up = direction.cross(side).normalized()
            side = up.cross(direction)
            rings.append([p+r*(side*cos(TAU*j/sides)+up*sin(TAU*j/sides)) for j in range(sides)])
        self.panel(rings, mat)

    def bind(self, rows, size=.003, ragged=.01):
        edge = rows[0]
        inside = rows[1]
        self.cord(edge+[edge[0]], size, 'hem', 4)
        # Intermittent tangles of coarse warp ends, torn just past the piping.
        for i, p in enumerate(edge):
            if rng.random() < .11:
                continue
            t = (edge[(i+1)%len(edge)]-p).normalized()
            for _ in range(rng.randint(2, 4)):
                p0 = p + t*rng.uniform(-.011, .011)
                fall = ((p-inside[i]).normalized() + Vector((0,0,-.8)) + t*rng.uniform(-.4,.4))
                tip = p0 + fall.normalized()*rng.uniform(.002, ragged)
                self.panel([[p0-t*.0022, p0+t*.0022], [tip, tip+t*.00025]], 'frayed', closed=False)

    def finish(self, name, materials):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mats = list(dict.fromkeys(self.slots))
        for key in mats:
            mesh.materials.append(materials[key])
        uv = mesh.uv_layers.new(name='Weave')
        uv.data.foreach_set('uv', [v/TILE for pair in self.uvs for v in pair])
        for index, poly in enumerate(mesh.polygons):
            poly.material_index = mats.index(self.slots[index])
            poly.use_smooth = True
        mesh.update()
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        return ob


def gown(cut):
    sections = [0, .04, .05, .06, .08, .105, .135, .17, .22, .29, .37, .46, .55, .64, .73,
                .82, .91, .99, 1.055, 1.11, 1.15] + [1.17+.017*j for j in range(28)]
    sections += [1.645, 1.669, 1.69, 1.712, 1.73, 1.741]
    rows = [[] for _ in sections]
    for i in range(160):
        a = TAU*i/160
        hem = .047 + .018*cos(a)+.007*cos(12*a)+.005*sin(29*a)+rng.uniform(-.006,.006)
        for j, h in enumerate(sections):
            z = hem + .002 if j == 0 else h + ramp(h, .22, .04)*(hem-.035)
            rows[j].append(surface(a,z))
    cut.panel(rows)
    cut.bind(rows, .0025, .018)
    cut.cord(rows[3]+[rows[3][0]], .0014, 'lining', 4)


def sleeve(cut, side):
    # The dropped bell cuff is short at the palm, with the bias pointing back.
    rows = []
    for t in [0., .006, .017, .03, .05, .08, .12, .18, .25, .32, .39, .46,
              .53, .60, .67, .72, .76, .80, .84, .87, .90, .93, .96, .985, 1.]:
        row = []
        for i in range(56):
            a = TAU*i/56
            drop = (.5-.5*cos(a-.27))**.70
            low = 1.043 - .402*drop + .023*sin(3*a+side) + .008*cos(10*a)
            h = low + (1.59-low)*t + (rng.uniform(-.011,.011) if t == 0 else 0)
            w, d, x, y = profile(h, [
                (.67, .112, .199, .349, -.014), (.95,.112,.183,.342,.049),
                (1.13,.098,.135,.320,.065), (1.32,.084,.100,.281,.028),
                (1.45,.080,.095,.259,-.002), (1.55,.074,.095,.238,-.005),
                (1.59,.055,.065,.236,-.002)])
            wave = .012*sin(8*a+.45*sin(a*3+h*5)+side) + .006*sin(14*a-1.4*h)
            wave += .007*bell(h,1.32,.11)*sin(80*h+2*sin(a*3))
            wave *= .8 + .55*(1-t)
            # Let the inward-facing thumb clear the edge of the open cuff.
            w += .023 * bell(h, .941, .075) * max(0., -sin(a))
            row.append(Vector((side*(x + (w+wave)*sin(a)), -y-(d+wave)*cos(a), h)))
        rows.append(row)
    cut.panel(rows, reverse=side<0)
    cut.bind(rows, .0024, .018)
    cut.cord(rows[3]+[rows[3][0]], .0014, 'lining', 4)
    # The darker, fitted undersleeve seals the narrowing interior at the wrist.
    rows = []
    for j in range(11):
        t = j/10
        row = []
        for i in range(36):
            a = TAU*i/36
            h = .981 + t*.28 + .009*cos(2*a)
            d = .062 + t*.002 + .004*sin(t*24+cos(4*a)) + .003*cos(9*a)
            row.append(Vector((side*(.33-.038*t + d*sin(a)), -.108+.069*t-d*cos(a), h)))
        rows.append(row)
    cut.panel(rows, 'lining', reverse=side<0)
    cut.bind(rows, .0022, .008)


def mantle(cut, short):
    # The pair of radially cut mantles open over the chest. Their hanging points
    # sit in front of the upper arm, much lower than the head of the shoulder.
    rows = []
    for t in [0., .012, .036, .080, .15, .23, .33, .44, .55, .65, .74, .82, .89, .95, 1.]:
        row = []
        for i in range(129):
            s = i/128
            start = (.81 if short else .645) * (1-t**2.8) + .015
            a = start + (TAU-2*start)*s
            outer = abs(sin(a))
            inner = cos(a)
            tip = exp(-min(s, 1-s)*27)
            low = (1.626 if short else 1.50) - (.043 if short else .117)*tip
            low -= (.122 if short else .165)*max(-inner,0)
            low += .008*sin(9*a+1) + (.008*sin(17*a) + rng.uniform(-.006,.006))*(1-t)**4
            h = low + (1.730-low)*(1-(1-t)**1.36)
            ease = t**1.32
            w = (.334 if short else .374)*(1-ease) + .109*ease
            d = (.221 if short else .204)*(1-t**1.8) + .117*t**1.8
            folds = (.011*sin(13*a+2*t)+.006*cos(21*a+5*t)+.005*sin(29*a))*(1-t*.65)
            folds += .018*bell(t,.65,.20)*outer
            row.append(Vector(((w+folds)*sin(a), -.026-(d+folds)*inner, h+(.008 if short else 0))))
        rows.append(row)
    cut.panel(rows, closed=False)
    # Break the edging at the front split.
    for j in (0, -1):
        cut.cord([row[j] for row in rows], .0021)
    cut.cord(rows[0], .0024)
    cut.cord(rows[3], .0014, 'lining', 4)
    for p in rows[0]:
        end = p+Vector((.004*sin(p.x*40), .003, rng.uniform(-.011,-.003)))
        cut.panel([[p, p+Vector((.004,.002,0))],[end, end+Vector((.0005,.0003,0))]],
                  'frayed', closed=False)


def hood(cut):
    # Cross sections perpendicular to the line of sight. The opening begins in
    # a forward peak and softens over the cranium into a pointed dorsal seam.
    rows = []
    for t in [0., .006, .014, .025, .045, .075, .11, .16, .22, .30, .39, .48,
              .57, .66, .74, .81, .87, .92, .96, .982, .995, 1.]:
        row = []
        for i in range(112):
            a = TAU*i/112
            lateral = abs(sin(a))
            top = cos(a)
            rise = max(0., top)
            # Spreading lower folds and an outward rolled edge.
            w = .145 + .055*bell(t,.39,.32) + .015*bell(t,.04,.035)
            w -= .056*rise + .005*min(0.,top)
            x = w*sin(a)*(1-.32*min(top,0))
            front = -.271 + .015*sin(3*a)**2 + .036*lateral**2 + .111*max(0.,-top)**2
            y = front*(1-t) + .194*t
            z = 1.877 + top*(.137+.150*bell(t,.418,.360)) - .081*lateral*rise
            z += .012*bell(t,.025,.021)*top
            # Prevent opposite edge from drooping below the shoulders.
            z += max(0.,-top)*(.100*bell(t,.42,.35) + .010*sin(7*a) - .040*(1-t))
            fold = (.007*sin(a*11+t*8)+.004*cos(a*17-t*6)+.002*sin(a*27+t*3))
            fold *= (1.05-.72*rise)*(.44+.56*bell(t,.4,.38))
            x += fold*sin(a)
            z += fold*top
            x += .008*sin(4*t)*rise
            if t == 0:
                z += rng.uniform(-.0025,.0025)
            closing = sqrt(max(.0001,1-ramp(t,.645,1.)))
            row.append(Vector((x*closing, y, 1.902+(z-1.902)*closing)))
        rows.append(row)
    cut.panel(rows)
    cut.bind(rows, .0027, .008)
    cut.cord(rows[4]+[rows[4][0]], .0017, 'lining', 4)
    cut.cord([r[0] for r in rows], .0027)
    # Fold the front corners onto the split collar and cover the fastening.
    fold_rows = []
    for i in range(10):
        t = i/9
        row = []
        for j in range(41):
            a = j/20-1
            h = 1.652 + .074*t - .053*abs(a) + .008*cos(a*8+5*t)
            row.append(Vector((.155*a, -.179+.038*a*a-.007*sin(t*9+3*a), h)))
        fold_rows.append(row)
    cut.panel(fold_rows, closed=False)
    cut.cord(fold_rows[0],.0028)
    # Shadowed inner cowl framing the eyes and concealing the back of the mask.
    lining = [rows[0]]
    for j in range(1, 6):
        f = j/5
        ring = []
        for p, q in zip(rows[0], rows[5]):
            drape = p.lerp(q, f*.5)
            drape.y += .085*f
            drape.z += .012*sin(pi*f) + f*(1.87-p.z)*.25
            drape.x *= 1-.18*f
            ring.append(drape)
        lining.append(ring)
    cut.panel(lining, 'lining', reverse=True)


def shoes(cut):
    # Narrow instep and separate stitched welt. The character plants one foot
    # ten centimetres ahead of the other, with the toes splayed outwards.
    for side in (1, -1):
        rows = []
        for h, width, depth, bias in [
                (-.002,.062,.146,.021), (.003,.067,.152,.021), (.015,.067,.152,.021),
                (.019,.065,.150,.021), (.022,.063,.149,.021), (.040,.063,.146,.021),
                (.055,.061,.143,.021), (.069,.058,.136,.021), (.081,.053,.116,.008),
                (.094,.049,.097,-.014), (.125,.047,.080,-.032),
                (.139,.050,.082,-.036), (.18,.047,.079,-.041)]:
            row = []
            for i in range(32):
                a = TAU*i/32
                f = depth*cos(a)+bias+.010*max(cos(a),0.)*ramp(h,.11,.05)
                x = .178+.073*f+width*sin(a)*(1+.20*cos(a))
                row.append(Vector((x*side, -f-(.10 if side<0 else 0), h)))
            rows.append(row)
        center = sum(rows[0], Vector()) / len(rows[0])
        bottom = [center.lerp(p, .006) for p in rows[0]]
        cut.panel([bottom] + rows[:4], 'disc', reverse=side<0)
        cut.panel(rows[3:], 'lining', reverse=side<0)
        cut.cord(rows[3]+rows[3][:1], .002, 'lining')
        cut.cord(rows[7]+rows[7][:1], .001, 'hem')


def assemble():
    import fabric
    import embroidery
    materials = fabric.build()
    cut = Tailor()
    gown(cut)
    mantle(cut, False)
    mantle(cut, True)
    hood(cut)
    first_shoe = len(cut.verts)
    shoes(cut)
    robe = cut.finish('Eclipse vestments', materials)
    # The footwear shares stitched edges and lining materials with the hem.
    # UV2.x keeps rigid boots separate from the wind field, without extra draws.
    mesh = robe.data
    mask = mesh.uv_layers.new(name='Footwear', do_init=False)
    mask.data.foreach_set('uv', [v for loop in mesh.loops
                                 for v in (float(loop.vertex_index >= first_shoe), 0.)])
    for side, label in ((1, 'L'), (-1, 'R')):
        arm = Tailor()
        sleeve(arm, side)
        arm.finish('Sleeve_'+label, materials)
    embroidery.build(surface, materials)
    for ob in bpy.context.scene.objects:
        fabric.map_uv(ob)
    count = sum(len(o.data.loop_triangles) for o in bpy.context.scene.objects)
    print('Vestments triangles:', count, flush=True)


def proof(scene):
    import build
    build.OUT.mkdir(parents=True, exist_ok=True)
    (build.OUT / '.gdignore').touch()
    body = MODELS / 'aptyne_game.glb'
    bpy.ops.import_scene.gltf(filepath=str(body))
    for ob in scene.objects:
        if ob.name.startswith('Base_'):
            ob.hide_render = True
    build.studio(scene)
    scene.view_settings.exposure = -.13
    build.softbox('Mask light', (.28, -1.04, 1.94), (0,-.17,1.87), .31, 8, (1,.87,.72))
    build.shot(scene, 'robe', (0, -6, 1.33), (0, 0, 1.085), 2.35, 1420, 2100)
    build.shot(scene, 'robe_detail', (1.35,-2.23,1.84), (0,-.05,1.665), 1.12, 1600, 1620)
    build.shot(scene, 'robe_rear', (-2.6,4.86,1.31), (0,0,1.085), 2.35, 1160, 1740)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    assemble()
    bpy.ops.export_scene.gltf(filepath=str(MODELS / 'aptyne_robe.glb'),
                              export_animations=False, export_apply=True, export_yup=True,
                              export_image_format='AUTO', export_cameras=False, export_lights=False)
    if 'proof' in ARGS or 'draft' in ARGS:
        proof(bpy.context.scene)


if __name__ == '__main__':
    main()
