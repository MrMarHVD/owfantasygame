"""A roaring red dragon. Both jaws are lofted from anatomical sections in flight pose."""
from math import cos, sin, pi, tau

from kit import Batch, V, sample
from mathutils import Matrix, Euler
from mathutils.bvhtree import BVHTree


MOUNT = (Matrix.Translation((1.14, -5.86, 5.13))
         @ Euler((.314, -.095, .413)).to_matrix().to_4x4()
         @ Matrix.Translation((0, 1.65, -5.55)))


class HeadBatch(Batch):
    """Keep rigid tooth and horn patches with their parent despite overlapping jaws."""
    def __init__(self):
        super().__init__()
        self.regions = []

    def mark(self, region):
        self.regions.append((len(self.points), region))


def _sections(nodes, divisions):
    # Catmull-Rom interpolates section dimensions as well as the spine.
    control = list(map(V, nodes))
    for i in range((len(control)-1)*divisions):
        yield sample(control, i/divisions)
    yield nodes[-1]


def _skull(b):
    # Station, upper jaw breadth, gum line, bridge height. A flattened
    # lower arc keeps the tooth row and roof of the mouth separate.
    skull = [
        (-3.048, .025, 5.65, 5.77), (-3.007, .165, 5.57, 5.86),
        (-2.903, .282, 5.56, 5.90), (-2.768, .336, 5.565, 5.88),
        (-2.583, .346, 5.55, 5.92), (-2.361, .37, 5.575, 5.99),
        (-2.186, .427, 5.57, 6.07), (-1.989, .506, 5.53, 6.116),
        (-1.833, .56, 5.418, 6.125), (-1.682, .605, 5.18, 6.10),
        (-1.415, .559, 5.097, 6.045), (-1.187, .433, 5.16, 5.974),
        (-1.015, .254, 5.225, 5.804), (-.94, .02, 5.48, 5.57),
    ]
    rows = []
    for y, width, floor, roof in _sections(skull, 3):
        row = []
        for j in range(41):
            t = tau * j / 40
            h = (.21 + .79*sin(t)) if j < 20 else .21 * (1 + sin(t))
            x = width * cos(t) * (1 - .052 * sin(5 * t))
            row.append((x, y, floor + (roof - floor) * h))
        rows.append(row)
    b.grid("skin", rows, uv=(2.25, 2.1), flip=True, caps=True)

    b.mark("Jaw")
    # The mandible is U-shaped in section, leaving a deep channel for the tongue.
    chin = [
        (-2.599, .019, 4.446, 4.505), (-2.556, .147, 4.281, 4.50),
        (-2.45, .235, 4.226, 4.461), (-2.304, .262, 4.30, 4.57),
        (-2.137, .292, 4.524, 4.81), (-1.961, .372, 4.73, 5.054),
        (-1.776, .461, 4.905, 5.311), (-1.592, .509, 5.021, 5.505),
        (-1.383, .412, 5.178, 5.574), (-1.229, .19, 5.312, 5.522),
    ]
    rows = []
    for y, width, floor, lip in _sections(chin, 3):
        row = []
        for j in range(33):
            t = tau*j/32
            x = width * cos(t)
            h = .67 + .33*sin(t) - .29*sin(t)**6 if j < 16 else .67 * (1 + sin(t))
            row.append((x, y, floor + (lip - floor) * h))
        rows.append(row)
    b.grid("skin", rows, uv=(1.6, 1.65), flip=True, caps=True)

    b.mark("Head")
    # Keratin rostrum, hooked over the incisors and recurved above the muzzle.
    b.tube("plate", [(0,-2.929,5.547), (0,-3.005,5.586), (0,-3.042,5.72),
                     (0,-3.037,5.883), (0,-2.972,6.015), (0,-2.92,6.088)],
           [(.052,.023),(.117,.072),(.111,.079),(.075,.058),(.04,.025),.003], 16)
    b.tube("plate", [(0,-3.075,5.63),(0,-3.115,5.76),(0,-3.074,5.922),(0,-2.92,6.088)],
           [.005,.022,.017,.001], 8)
    for i in range(6):
        y = -2.8 + .155 * i
        z = [5.87,5.89,5.932,5.99,6.034,6.086][i]
        w = .075 + .013 * i
        b.tube("plate", [(0,y-.079,z-.034), (0,y,z+.021), (0,y+.093,z+.064), (0,y+.149,z+.115)],
               [(.036,.023), (w,.055), (w*.61,.037),.002], 10, 2)
    b.mark("Jaw")
    # Beard cluster, with recurved middle blade.
    b.tube("horn", [(0,-2.406,4.319),(0,-2.346,4.132),(0,-2.32,3.972),(0,-2.421,3.726)],
           [(.097,.116),(.083,.086),(.047,.06),.002], 12, 4)
    for s in (-1, 1):
        b.tube("horn", [(.117*s,-2.461,4.312),(.141*s,-2.428,4.168),(.198*s,-2.46,3.945)],
               [.072,.056,.002], 10)
        b.tube("plate", [(.125*s,-2.231,4.492),(.138*s,-2.17,4.295),(.199*s,-2.21,4.031)],
               [.095,.061,.001], 9)


def _mouth(b):
    b.mark("Hinge")
    # Soft palate and flexing glottis. The ember is recessed into the throat.
    b.tube("mouth", [(0,-3.0,5.593),(0,-2.772,5.583),(0,-2.373,5.60),(0,-2.106,5.589),
                     (0,-1.905,5.514),(0,-1.814,5.339),(0,-1.903,5.117),(0,-2.168,4.715),(0,-2.486,4.396)],
           [(.09,.052),(.263,.05),(.311,.058),(.377,.069),(.379,.079),(.367,.127),
            (.294,.105), (.23,.102),(.121,.024)], 18)
    # Folded throat. The fire shows through fissures in the folds, leaving a
    # darker hollow in the center. Each slit runs along the path of a tendon.
    b.tube("mouth", [(0,-1.866,5.414),(0,-1.904,5.292),(0,-1.916,5.16)],
           [(.187,.075),(.251,.068),(.177,.062)], 16)
    for s in [-1,1]:
        for j in range(5):
            h = 5.079 + .073*j
            w = .118 + .017*j
            b.mark("Hinge")
            b.tube("tongue", [(s*.317,-1.812,h+.125), (s*(w+.033),-1.96,h+.082),
                              (s*w,-2.03,h+.027),(s*(w-.028),-2.062,h-.017)],
                   [.071,.046,.031,.002], 9)
            b.mark("Ember")
            b.tube("fire", [(s*(w+.091),-1.952,h+.075), (s*(w+.046),-1.973,h+.046),
                            (s*(w-.007),-2.022,h-.004),(s*(w-.073),-2.02,h-.034)],
                   [.002,.011,.019,.002], 7)
        for i in range(3):
            x = s * (.012 + i*.028)
            h = 5.206 + .045 * (2-i)
            b.tube("fire", [(x,-2.044,5.149),(x+.009,-2.021,h-.024),(x-.013,-1.996,h+.014),
                            (x+.017,-1.982,h+.088)], [.009,.019,.011,.001], 7)
    b.mark("Hinge")
    b.tube("mouth", [(-.248,-2.014,5.318),(-.164,-2.014,5.412),(0,-2.011,5.456),
                     (.164,-2.014,5.412),(.248,-2.014,5.318)], [.035,.067,.081,.067,.035],10)
    b.mark("Ember")
    b.tube("fire", [(-.174,-2.058,5.393),(0,-2.059,5.429),(.174,-2.058,5.393)],
           [.003,.013,.003],7)
    b.mark("Head")
    for i in range(5):
        y = -2.654 + .134*i
        w = .23 + .024*i
        b.tube("tongue", [(-w,y,5.595),(-w*.7,y+.038,5.54),(0,y+.089,5.538),(w*.7,y+.038,5.54),(w,y,5.595)],
               [.012,.022,.025,.022,.012], 7, 2)
    b.mark("Tongue")
    # Broad arched tongue, lifted and splitting at the tip.
    tongue = [
        (-1.844,5.146,.146,.054),(-1.983,5.103,.19,.119),
        (-2.125,4.883,.157,.101),(-2.248,4.74,.141,.08),
        (-2.401,4.715,.112,.063),(-2.494,4.791,.068,.046),
        (-2.523,4.88,.046,.024),(-2.518,4.91,.024,.009),
    ]
    sections = list(_sections(tongue,4))
    rows = []
    for i,(y,z,width,depth) in enumerate(sections):
        p = V((0,y,z))
        t = V((0,*sections[min(i+1,len(sections)-1)][:2])) - V((0,*sections[max(i-1,0)][:2]))
        up = t.normalized().cross(V((1,0,0)))
        row = []
        for j in range(25):
            k = j*tau/24
            groove = .32 * max(0,sin(k))**38
            h = depth*(sin(k) - groove + .02*sin(3*i))
            row.append(p + up*h + V((width*cos(k),0,0)))
        rows.append(row)
    b.grid("tongue", rows, uv=(.64,1.03), caps=True)
    for s in (-1,1):
        b.mark("Tongue")
        b.tube("tongue", [(s*.016,-2.526,4.861),(s*.037,-2.538,4.933),(s*.089,-2.521,4.98)],
               [.037,.022,.001], 8)
        upper = [
            (0,-3.007,5.648),(.151,-2.96,5.615),(.246,-2.84,5.597),(.293,-2.694,5.60),
            (.312,-2.496,5.601),(.347,-2.32,5.619),(.405,-2.107,5.6),(.451,-1.976,5.573),
            (.474,-1.812,5.454),(.474,-1.669,5.342)
        ]
        lower = [
            (0,-2.56,4.441),(.105,-2.511,4.446),(.183,-2.421,4.456),(.211,-2.274,4.584),
            (.231,-2.162,4.762),(.26,-2.037,4.916),(.31,-1.906,5.09),(.376,-1.807,5.247),
            (.464,-1.677,5.371)
        ]
        for lower_jaw, path in enumerate([upper, lower]):
            b.mark("Jaw" if lower_jaw else "Head")
            points = [V((s*x, y, z)) for x,y,z in path]
            b.tube("mouth", points, [.061 for p in points], 9)
            sign = 1 if lower_jaw else -1
            outer = [p + V((s*.037,0,-sign*.052)) for p in points]
            b.tube("plate", outer, [.052]*len(points), 10)
            positions = list(_sections(points, 2))
            for i, pos in enumerate(positions[:13 if lower_jaw else 15]):
                base = V(pos)
                if i == 0 and s < 0:
                    continue
                # A pair of enlarged canines stands out against the smaller teeth.
                length = ([.108,.124,.193,.134,.112,.149,.135,.14,.157,.127,.119,.109,.098]
                          if lower_jaw else [.169,.197,.178,.16,.305,.141,.113,.135,.176,.145,.233,.135,.119,.155,.121])[i]
                base.x -= s*.007 if lower_jaw else s*.013
                length *= 1.26 + .118*sin(4.71*i + .967*s)
                canine = (not lower_jaw and i in (4,10)) or (lower_jaw and i in (2,7))
                if canine:
                    length *= 1.175
                r = .016 + .107 * length
                fang = V((.026*s,-.58 if lower_jaw else .08,sign)).normalized()
                tip = base + (fang + V((-.045*s if lower_jaw else -.12*s,.21,0))) * length
                b.tube("tooth", [base, base + (fang - V((0,.101,0)))*length*.37,
                                 base + (fang + V((0,.042,0)))*length*.722, tip],
                       [r*1.16,r*.827,r*.443,.0016], 9 if canine else 7, 2 if canine else 1)
                if canine:
                    b.tube("mouth", [base - fang*.018, base+fang*.042,base+fang*.08],
                           [r*1.21,r*1.19,r], 9, 2)
                tip = base + V((s*.074,.092,-.101 * sign))
                b.tube("skin" if i % 3 else "plate", [base + V((s*.016,0,-.017*sign)),
                       base + V((s*.069,.015,-.041*sign)), tip],
                       [.033,.049,.003], 7, 2)
        b.mark("Hinge")
        # Flexible skin bridging each corner of the open bite.
        b.grid("tongue", [[(s*.322,-1.951,5.57),(s*.412,-1.831,5.515),(s*.421,-1.66,5.375)],
                          [(s*.289,-1.907,5.289),(s*.398,-1.76,5.31),(s*.42,-1.65,5.34)],
                          [(s*.269,-1.967,4.991),(s*.303,-1.873,5.126),(s*.406,-1.722,5.259)]],
               flip=s > 0, uv=(.4,.4))


def _features(b, s):
    # Convex almond-shaped aperture on a swept-back face plane.
    normal = V((s*.872,-.483,.079)).normalized()
    along = V((s*.483,.872,.476)).normalized()
    vertical = s * normal.cross(along).normalized()
    center = V((s*.465,-2.055,5.805))

    def eye(x, y, depth):
        return center + along*x + vertical*y + normal*depth

    b.mark("Eye")
    for surface, width, height, low, rise in [
        ("black",.216,.1,.005,.041),("iris",.131,.046,.051,.031),
        ("black",.012,.048,.078,.011),
    ]:
        rows = []
        for j in range(8):
            v = j/7*2-1
            row = []
            for i in range(15):
                u = i/7-1
                a = (1 - u*u) if surface == "iris" else (1 - u*u)**.72
                row.append(eye(u*width, v*(a+.003)*height, low + rise*(1-v*v)*(1-u*u)))
            rows.append(row)
        b.grid(surface, rows, flip=s < 0)
    b.ball("tooth", eye(-.035,.024,.081), (.010,.010,.010), 7, 5)
    b.mark("Head")
    for j in [-1,1]:
        rim = [eye(u*.207,(.06 if j>0 else -.084)*(1-u*u),.044) for u in [-1,-.6,0,.63,1]]
        b.tube("ridge", rim, [.011,.027,.024,.028,.011], 9)
    # Deep, overhanging orbital shelf with overlapping armored ridges.
    b.tube("ridge", [eye(-.235,.042,-.001), eye(-.159,.039,.043),eye(-.04,.075,.065),
           eye(.104,.074,.079),eye(.166,.04,.082),eye(.214,-.012,.046)],
           [.016,.04,.036,.042,.041,.001], 10, 3)
    b.tube("plate", [(s*.285,-2.414,5.826), eye(-.168,.104,.052),eye(-.071,.122,.069),
           eye(.071,.153,.095),eye(.225,.122,.119), (s*.741,-1.433,6.022)],
           [.038,.09,.097,.116,.098,.001], 12)
    for i in range(6):
        t = i / 5
        p = eye(-.142+.342*t,.094+.042*t,.109+.092*t)
        b.tube("ridge", [p - V((s*.067,.037,.017)),p,p+V((s*.039,.143,.071))],
               [.034,.041,.001],8,2)
        b.tube("plate", [p - V((s*.048,.056,.005)),p+V((.007*s,0,.012)),
                         p+V((s*.069,.187,.092))],[.039,.034,.002],8,2)
    b.tube("plate", [eye(-.178,-.024,-.011),eye(-.084,-.095,.014),eye(.075,-.139,.011),
                     eye(.248,-.152,.04), (s*.677,-1.464,5.842)],
           [.021,.043,.061,.042,.002], 9)
    for i in range(5):
        t = i / 4
        p = V((s*(.324+.182*t),-2.46+.338*t,5.768-.134*t))
        b.tube("plate" if i%2 else "skin", [p-V((s*.034,.081,.026)),p,p + V((s*.064,.114,-.068))],
               [.036,.063,.002], 8, 2)
    # The ridge over the nose breaks up into smaller chipped osteoderms.
    for i in range(6):
        t = i/5
        p = V((s*(.221+.074*t),-2.783+.44*t,5.856+.078*t))
        b.tube("skin", [p + V((-s*.014,-.094,-.085)),p - V((s*.015,0,.037)),
                        p + V((-s*.038,.103,-.002))],
               [.037,(.067,.052),.005], 8, 2)
        b.tube("plate", [p-V((.046*s,.029,.057)),p + V((0,.023,-.027)),
                         p + V((s*.016,.134,.042 if i % 2 == 0 else .006))],
               [.039,.032,.002], 8, 2)
    # Nostril flange and dark inner lip follow the turn of the snout.
    n = V((s*.671,-.62,.41)).normalized()
    a = V((s*.544,.78,.24)).normalized()
    h = s*n.cross(a)
    c = V((s*.219,-2.932,5.787))
    rim = [c + a*.09*cos(tau*j/12) + h*.057*sin(tau*j/12) for j in range(13)]
    b.tube("plate", rim, [.027+.011*sin(tau*j/12) for j in range(13)], 7, 2, n)
    b.grid("black", [[c+(p-c)*k + n*.012 for p in rim] for k in [1,.02]], flip=s < 0, caps=True)
    b.tube("plate", [c + h*.014,c + h*.062 + a*.027,c + h*.088 + a*.119,c + h*.093+a*.172],
           [.006,.031,.028,.002], 9, 2)

    for i in range(4):
        p = V((s*(.496+.024*i),-1.922+.145*i,5.75+.036*i))
        b.tube("skin", [p + V((-.043*s,-.102,-.024)),p,
                        p + V((.023*s,.074,.028)),p+V((s*.085,.22,.025))],
               [.047,.107,.091,.002],10,2)
    b.mark("Hinge")
    # Masseter and hinged cheek guard, swept forward down the jawbone.
    b.tube("ridge", [(s*.364,-1.914,4.943),(s*.441,-1.804,5.152),(s*.503,-1.718,5.352),
                     (s*.515,-1.531,5.444),(s*.523,-1.303,5.452)],
           [.047,(.084,.147),(.119,.157),(.075,.108),.003], 12)
    for i in range(4):
        t = i/3
        p = V((s*(.443+.102*t), -1.835+.255*t,5.136+.249*t))
        b.tube("plate" if i==3 else "skin", [p+V((-s*.059,-.091,-.072)), p,
               p+V((s*.039,.131,.035)),p+V((s*.067,.285,.03-.106*t))],
               [.035,(.092,.107),(.066,.076),.003], 10, 2)
    b.mark("Jaw")
    for i in range(3):
        base = V((s*(.301+.06*i),-1.874+i*.13,4.902+.095*i))
        b.tube("horn", [base,base+V((s*.068,.119,-.124)),base+V((s*.152,.31+.032*i,-.267))],
               [.097,.065,.002], 9)


def _temple_horn(b, s):
    b.mark("Head")
    # Helical fluting around recurved horn cores. Annular rings compress near the tips.
    path = [
        (.244,-2.264,5.918,.071),(.4,-2.008,6.017,.151),
        (.545,-1.665,6.12,.179),(.659,-1.29,6.11,.166),
        (.74,-.887,6.027,.154),(.811,-.566,6.09,.133),
        (.824,-.303,6.234,.119),(.854,-.091,6.277,.094),
        (.979,.148,6.297,.057),(1.037,.322,6.438,.024),(.987,.444,6.583,.002)
    ]
    samples = list(_sections(path, 12))
    # Old fracture high on one horn, with a slanting splintered edge.
    if s < 0:
        samples = samples[:-33]
    points = [V((s*x,y,z)) for x,y,z,r in samples]
    rows = []
    for i, (p, section) in enumerate(zip(points, samples)):
        t = i/(len(points)-1)
        direction = (points[min(i+1,len(points)-1)] - points[max(0,i-1)]).normalized()
        up = (V((1,0,0)) - direction*direction.x).normalized()
        across = direction.cross(up)
        row = []
        for j in range(21):
            a = j*tau/20
            ring = 22*t + .23*sin(a+.54) + .061*sin(3*a + 5*t) + .21*sin(17*t)
            flute = cos(6*a+s*15*t)
            wear = .651+.349*cos(t*pi)
            radius = section[3] * (1 + wear*(.083*flute + .17*sin(tau*ring) + .033*sin(17*a + 9*t)))
            fracture = 0
            if s < 0:
                fracture = max(0,1-(1-t)*22) * (.097*cos(a)+.043*sin(5*a)+.026*cos(9*a))
            row.append(p + radius*(up*cos(a) + across*sin(a)) + direction*fracture)
        rows.append(row)
    b.grid("horn",rows,caps=True)
    # Laminae along the brow anchor the horn roots into the temple.
    for i in range(6):
        t = i/5
        p = V((s*(.354+.305*t), -2.192+.631*t, 5.944+.135*t))
        b.tube("plate", [p+V((-s*.093,-.131,-.017)), p, p+V((s*.062,.107,.075))],
               [.038,.083,.002], 9, 2)


def _frills(b, s):
    # Gills fan rearward, with recurved tips rising free of the membranes.
    spars = [
        [(.49,-1.81,5.733),(.666,-1.306,5.81),(.711,-.79,5.907),(.787,-.475,5.914),(.906,-.322,5.99)],
        [(.515,-1.759,5.669),(.69,-1.298,5.691),(.792,-.876,5.711),(.87,-.509,5.635),(.893,-.31,5.489)],
        [(.537,-1.745,5.562),(.664,-1.323,5.522),(.793,-.889,5.444),(.881,-.628,5.344),(.922,-.507,5.136)],
        [(.539,-1.71,5.466),(.688,-1.397,5.397),(.766,-1.063,5.204),(.818,-.824,5.075),(.833,-.708,4.918)],
        [(.477,-1.736,5.305),(.637,-1.518,5.18),(.686,-1.302,4.983),(.737,-1.167,4.809),(.777,-1.139,4.68)]
    ]
    crown = [
        [(.125,-2.154,5.986),(.189,-1.8,6.166),(.272,-1.433,6.432),(.295,-1.007,6.628),(.341,-.707,6.671)],
        [(.19,-1.945,5.931),(.266,-1.485,6.056),(.345,-1.089,6.238),(.416,-.635,6.357),(.445,-.311,6.333)],
        [(.28,-1.763,5.896),(.36,-1.384,5.949),(.424,-1.051,6.028),(.475,-.696,6.104),(.581,-.44,6.041)]
    ]
    for high, rods in enumerate([spars,crown]):
        b.mark("Head" if high else "Frill")
        last = None
        for index, rod in enumerate(rods):
            line = [V((s*x,y,z)) for x,y,z in rod]
            # Long, exposed spines project well beyond the scalloped membrane.
            extra = (.294 if high else .151) * (1.0 - .11*index)
            line[3].y += extra * .51
            line[-1].y += extra * 1.62
            line[-1].z += (.123 if high else -.071)
            if high and s < 0 and index == 1:
                line[-1] = line[-2].lerp(line[-1],.45)
            if last:
                rows = []
                for j in range(13):
                    t = j/12
                    bow = sin(pi*t)
                    samples = list(_sections([a.lerp(d,t) for a,d in zip(last,line)],4))
                    row = []
                    for k in range(16):
                        weight = k/15
                        slide = (2.76 + .13*sin(21*t + 3*index)) * bow * weight**2
                        p = V(samples[k-int(slide)]).lerp(V(samples[max(0,k-int(slide)-1)]), slide%1)
                        p.x += s*bow*(.092 if high else .066)*sin(weight*pi)
                        row.append(p)
                    rows.append(row)
                b.grid("web",rows,uv=(1.25,.56),flip=s>0)
            b.tube("plate" if high else "skin",line,[.098,.078,.054,.025,.002],10,4)
            b.tube("ridge", [line[0],line[1]+V((.058*s,0,0)),line[2]+V((.043*s,0,0)),line[3]],
                   [.022,.032,.022,.003],8,2)
            end = line[-1]
            b.tube("horn", [line[3].lerp(end,.26),line[3].lerp(end,.59),end,
                            end+V((s*.036,.127,.051 if high else -.078))],
                   [.025,.021,.011,.002], 8, 2)
            last = line


def _scars(b):
    # Project a healed slash over the shell of the face. The path skips the
    # eyelids and separates where the claw crossed two scales at a steep step.
    surface = BVHTree.FromPolygons(b.points, b.faces)

    def slash(points, thickness):
        stroke = []

        def finish():
            if len(stroke) < 3:
                return
            radii = [thickness * (.23 + .77*max(0,sin(i*pi/(len(stroke)-1)))**.56)
                     for i in range(len(stroke))]
            b.tube("ridge", stroke, radii, 6, 1)
            edge = [p + V((.94*r,.35*r,0)) for p, r in zip(stroke,radii)]
            b.tube("belly", edge, [.33*r for r in radii], 5, 1)

        for y,z in _sections(points,5):
            p,normal,index,d = surface.ray_cast(V((1.2,y,z)),V((-1,0,0)))
            if not p or b.materials[index] in ("tooth","iris","black","mouth","horn"):
                finish()
                stroke.clear()
                continue
            if stroke and abs(stroke[-1].x-p.x) > .055:
                finish()
                stroke.clear()
            stroke.append(p)
        finish()

    slash([(-1.981,6.126),(-2.044,6.016),(-2.071,5.97),
           (-2.101,5.935),(-2.127,5.845),(-2.173,5.777)],.018)
    slash([(-2.185,5.706),(-2.21,5.672),(-2.215,5.642),(-2.251,5.591)],.012)
    slash([(-1.928,6.082),(-1.963,6.021),(-1.989,5.938),(-2.029,5.88)],.009)
    slash([(-2.538,5.924),(-2.594,5.897),(-2.665,5.765),(-2.731,5.653)],.011)
    b.mark("Hinge")
    slash([(-1.588,5.49),(-1.623,5.42),(-1.662,5.328),(-1.73,5.199),(-1.74,5.124)],.013)
    slash([(-1.581,5.378),(-1.606,5.31),(-1.649,5.18)],.007)


def build():
    b = HeadBatch()
    b.mark("Head")
    _skull(b)
    _mouth(b)
    for s in (-1, 1):
        _features(b, s)
        _temple_horn(b, s)
        _frills(b, s)
    _scars(b)
    # Stretch from the jaw pivot with all of the interlocking scales,
    # incisors and gums so they retain the same contact points.
    b.points = [(x, y + min(y+1.65,0)*.22, z) for x,y,z in b.points]
    obj = b.finish("Dragon | Head")
    obj["_starts"] = [i for i, _ in b.regions]
    obj["_regions"] = [name for _, name in b.regions]
    return obj
