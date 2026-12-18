"""Vesper's feeding mask. Dimensions in mm until the final mesh conversion."""
import bpy
import numpy as np
from numpy import sin, cos, exp, sqrt

# Height, half-width, depth to face, depth to occiput and coronal plane.
_SKULL = np.array([
    (1765, 0, 0, 0, -91), (1767, 23, 24, 24, -91),
    (1773, 42, 46, 45, -82), (1787, 60, 73, 61, -68),
    (1810, 78, 99, 73, -53), (1844, 92, 106, 94, -48),
    (1870, 103, 110, 105, -44), (1892, 109, 111, 111, -42),
    (1914, 109, 112, 115, -40), (1950, 112, 113, 116, -40),
    (1995, 105, 110, 111, -36), (2030, 90, 92, 97, -32),
    (2055, 57, 54, 55, -30), (2063, 26, 25, 25, -30),
    (2065, 0, 0, 0, -30),
], dtype=float)


def _surface(name, coords, faces, material):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata((np.asarray(coords) * .001).tolist(), [], faces)
    mesh.materials.append(material)
    mesh.polygons.foreach_set('use_smooth', np.ones(len(faces), dtype=bool))
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def _loft(name, rings, first, last, material):
    """Join rings with quads, close each pole with a triangle fan."""
    n, m, _ = rings.shape
    k = np.arange((n - 1) * m).reshape(n - 1, m)
    j = np.roll(k, -1, axis=1)
    faces = np.stack([k, j, j+m, k+m], axis=-1).reshape(-1, 4).tolist()
    for i in range(m):
        a, b = i, (i + 1) % m
        faces.append((b, a, n*m))
        faces.append((a+(n-1)*m, b+(n-1)*m, n*m+1))
    coords = np.vstack([rings.reshape(-1, 3), first, last])
    _surface(name, coords, faces, material)


def _cubic(controls, t):
    """Interpolating Catmull-Rom with repeated end points."""
    t = np.minimum(t, len(controls)-1.000001)
    i = t.astype(int)
    points = np.pad(controls, ((1, 1), (0, 0)), mode='edge')
    a, b, c, d = (points[i+j] for j in range(4))
    u = (t-i)[:, None]
    return b + .5*u*(c-a + u*(2*a-5*b+4*c-d + u*(3*(b-c)+d-a)))


def _oval(x):
    return exp(-x*x)


def _crease(x, width):
    # Sculpt a furrow with a swollen lip on its upper bank.
    t = x / width
    return .58*_oval((t-1.45)/1.7) - _oval(t)


def _features(x, z):
    # Work in a slightly asymmetric, displaced coordinate field so the
    # wrinkles wander over the face instead of falling on circular arcs.
    x = x + .26*sin(.26*z + .07*x) + .22*cos(.39*x - .11*z)
    z = z + .37*sin(.23*x + .08*z) + .13*cos(.52*z - .17*x)
    u = sqrt(x*x+.08)
    # Temples, zygomatic arch, hollow beneath and masseter.
    h = -5*_oval((u-88)/17)*_oval((z-1926)/22)
    h += 7*_oval((u-63)/31)*_oval((z-1892-.33*(u-60))/16)
    h -= 9*_oval((u-62)/21)*_oval((z-1852-.55*(u-60))/34)
    h += 3*_oval((u-79)/13)*_oval((z-1843)/35)
    h += 4*_oval((u-24)/30)*_oval((z-1799)/24)

    # Annular eye sockets and nested supraorbital folds.
    d = sqrt((u-39)**2 + ((z-1914)*.94)**2)
    h -= 13*_oval(d/21)
    h += 4.6*_oval((d-30)/9)
    h += 2.4*_crease(d-37, 1.7) + 1.4*_crease(d-42, 1.3)
    brow = 1955 - .009*(u-48)**2
    h += 6.0*_oval((z-brow)/12)*_oval((u-47)/42)
    for off, strength in [(5, 2.2), (10, 1.7), (17, .82)]:
        h += strength*_crease(z-brow-off, 1.4)*_oval((u-47)/41)
    h += 4*_oval((u-8)/4)*_oval((z-1943)/22)

    # Sealed median eye. Edges converge at the canthi.
    lip = z-1982+.0006*u*u-1.23*_oval((u-19)/10)
    fade = exp(-(u/30)**4)
    lid = 1.6+6.5*_oval(u/18)
    h += 6.4*_oval(lip/9)*_oval(u/33)
    h += fade*(3.5*_oval((lip-.5*lid)/3.9) + 1.4*_oval((lip+.4*lid)/2.5) - 6.1*_oval(lip/1.36)
               + 1.85*_crease(lip-lid, 1.35) + 1.6*_crease(lip+.92*lid, 1.35))
    for s in [1995, 2004, 2013]:
        h += .86*_crease(z-s+.002*x*x+.8*sin(.17*x+s), 1.25)*_oval(x/56)

    # The feeding cleft is an invagination of the face, not an overlay.
    # Rounded rectangular lumen pinches at both ends. The central barbs
    # descend from the bridge and rise from the chin.
    v = (z-1835)/34
    edge = 11.6 + 1.45*sin(4*v+.1) + .8*v
    lip_dist = ((u/edge)**3.5 + abs(v)**3.5)**(1/3.5)
    opening = 1/(1+exp(np.clip((lip_dist-1)*10, -40, 40)))
    h -= 24*opening
    h += 6*_oval((lip_dist-1.36)/.30)
    h += 2.3*_crease(lip_dist-1.79, .13)*_oval((z-1837)/39)
    h += .98*_oval((lip_dist-1.39)/.36)*sin(1.18*z+.35*x+sin(.3*z))*_oval(v/.95)
    h += .44*_oval((lip_dist-1.44)/.29)*sin(.92*z-.47*x)
    h += 3.1*_oval((u-6)/2.3)*_oval((z-1797)/21)
    h += 7.8*_oval(x/12)*_oval((z-1884)/31)
    nose = u-7-.14*(z-1882)
    h += 2.4*_oval(nose/3.1)*_oval((z-1890)/22)
    h += 1.8*_crease(nose-4, 1.3)*_oval((z-1890)/24)
    # Nasolabial folds divide the cheeks into swept, hanging lobes.
    fold = u - 21.0 - .10*(z-1833) + .0052*(z-1833)**2
    h += 4.0*_oval(fold/6.0)*_oval((z-1838)/37)
    for i, width in enumerate([1.65, 1.6, 1.25, 1.2]):
        g = fold-5-i*4.9 - i*.10*(z-1833)
        h += (2.65-.46*i)*_crease(g, width)*_oval((z-1831)/37)
    jowl = z-1803 - .032*(u-45)**2 - .23*(u-46) + 2*sin(.08*u+.04*z)
    for i in range(4):
        h += (2.4-i*.35)*_crease(jowl-i*7, 1.7)*_oval((u-54)/26)
    h += 1.45*_crease(sqrt((x*.88)**2+(z-1840)**2)-54, 1.6)*_oval(x/29)*_oval((z-1790)/18)
    h += 1.2*_crease(sqrt((x*.91)**2+(z-1840)**2)-60, 1.75)*_oval(x/35)*_oval((z-1782)/13)
    # Fibrous vertical folds between the curved upper and lower ridges.
    h += .87*sin(.98*fold+.32*sin(.3*z))*_oval((z-1832)/42)*_oval((u-36)/25)
    h += .72*sin(1.22*x+.2*sin(.3*z))*_oval((z-1912)/47)*_oval(u/8)
    h += 5.2*_oval(x/4.2)*_oval((z-1914)/44)
    h += 1.3*_crease(u-5.7, 1.3)*_oval((z-1914)/31)
    h += 2.5*_crease(u-7.8-.28*(z-1941), 1.6)*_oval((z-1955)/12)
    h += 1.45*_crease(u-5-.45*(z-1949), 1.33)*_oval((z-1959)/13)
    h += 2*_oval(x/13)*_oval((z-1945)/12)
    return h


def _head(skin):
    # Concentrate samples around the muzzle and brow.
    count = [5, 9, 19, 33, 45, 34, 25, 23, 38, 51, 22, 14, 8, 5]
    t = np.concatenate([i+np.arange(n)/n for i, n in enumerate(count)])[1:]
    z, width, front, back, mid = _cubic(_SKULL, t).T[:, :, None]
    f = np.arange(-112, 112)/112
    a = np.pi/2 * np.r_[.45*f+.55*f**3, 1+np.arange(48)/24][None, :]
    x = width*sin(a)
    y = mid - np.where(cos(a)>0, front*(1+.46*sin(a)**2), back)*cos(a)
    h = _features(x, z)
    y -= h * np.clip(cos(a)*2.3, 0, 1)
    rings = np.stack([x, y, z+0*x], axis=-1)
    _loft('Vesper | Mask', rings, (0,-91,1765), (0,-30,2065), skin)


def _ear(skin, side):
    # Contour in elevation. Loft the raised helix onto the cartilage bowl.
    profile = np.array([(93, 1894), (104, 1883), (114, 1894), (132, 1911),
                        (138, 1934), (150, 1951), (127, 1945), (107, 1935),
                        (95, 1924), (90, 1909)], dtype=float)
    profile = np.vstack([profile[-1], profile, profile[:2]])
    t = np.arange(100)/10 + 1
    outline = _cubic(profile, t)
    x, z = (outline - (110, 1913)).T
    r = np.linspace(.025, 1, 40)[:, None]
    u = 110+r*x
    v = 1913+r*z
    # Tilt outward at the tip. Fold back the upper rim and split the antihelix.
    base = -40+(u-110)*.57 + (v-1913)*.06
    depth = 3+8*_oval((r-.92)/.085) + 2*_oval((r-.68)/.075)
    depth = depth + 4*_oval((u-113-.17*(v-1913))/2.4)*_oval((v-1913)/17)
    depth += 5*_oval((v-1905)/3)*_oval((u-109)/4)
    face = np.stack([u, base-depth, v], axis=-1)
    back = np.stack([u, base+5+2*_oval(r/.85), v], axis=-1)
    # Roll the rim around the outside instead of closing with a straight wall.
    angle = np.arange(1, 9)[:, None] * np.pi/9
    lip = (face[-1]+back[-1])*.5
    rounded = (1 + .087*sin(angle))[:, :, None]
    folded = np.stack([x, np.zeros_like(x), z], axis=-1) * (rounded-1)
    rolled = lip + folded + .5*(face[-1]-back[-1])*cos(angle)[:, :, None]
    full = np.concatenate([face, rolled, back[::-1]])
    full[:, :, 0] *= side
    if side > 0:
        full = full[:, ::-1]
    _loft('Vesper | Pinna', full, (110*side,-43,1913), (110*side,-33,1913), skin)


def _spur(material, stations):
    # Tapering chitinous projections continuous with the fleshy lips.
    path = np.array(stations, dtype=float)
    if path[-1, 2] < path[0, 2]:
        path = path[::-1]
    t = np.arange(1, (len(path)-1)*8)/8
    x, y, z, width, depth = _cubic(path, t).T[:, :, None]
    a = np.arange(24)[None, :] * (np.pi/12)
    ridge = 1 + .071*cos(5*a) + .047*sin(8*a + .5*t[:, None]) + .031*sin(1.4*z+2*a)
    rings = np.stack([x+width*sin(a)*ridge, y-depth*cos(a)*ridge, z+0*a], axis=-1)
    _loft('Vesper | Lamella', rings, path[0, :3], path[-1, :3], material)


def _proboscis(skin):
    _spur(skin, [
        (0, -151, 1907, 0, 0), (0, -156, 1894, 4, 6),
        (0, -161, 1880, 6, 7), (0, -159, 1866, 4, 6),
        (.4, -157, 1859, 2.5, 4), (.2, -153, 1850, 0, 0),
    ])
    _spur(skin, [
        (0, -138, 1779, 0, 0), (0, -146, 1790, 4, 6),
        (-.7, -149, 1798, 4, 7), (-.7, -151, 1809, 2, 4),
        (0, -150, 1819, 0, 0),
    ])
    for s in [-1, 1]:
        _spur(skin, [
            (9*s, -151, 1892, 0, 0), (9*s, -159, 1877, 4.6, 5),
            (7*s, -157, 1868, 3.5, 5.5), (6*s, -154, 1859, 1.6, 2.8),
            (6.4*s, -152, 1852+s, 0, 0),
        ])
        _spur(skin, [
            (13*s, -152, 1877, 0, 0), (12*s, -158, 1869, 3.2, 4.5),
            (11*s, -153, 1861, 2, 3), (10*s, -150, 1857-s, 0, 0),
        ])
        _spur(skin, [
            (10*s, -141, 1785, 0, 0), (7*s, -148, 1794, 4.2, 5.6),
            (6*s, -150, 1800, 3.8, 5), (5*s, -149, 1809, 1.8, 2.9),
            (6*s, -148, 1815+s, 0, 0),
        ])
        # The irregular inner fringe frames the black feeding cleft.
        _spur(skin, [
            (15*s, -151, 1851, 0, 0), (12*s, -154, 1845, 2.8, 3.3),
            (10*s, -153, 1841, 1.3, 2), (9*s, -151, 1837+s, 0, 0),
        ])


def _lumen():
    shadow = bpy.data.materials.new('Vesper | Cleft')
    shadow.diffuse_color = (.004, .001, .001, 1)
    shadow.use_nodes = True
    shader = shadow.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = shadow.diffuse_color
    shader.inputs['Roughness'].default_value = .37
    shader.inputs['Specular IOR Level'].default_value = .17
    # Smooth inset lining allows a true silhouette against the dark aperture
    # even from the side. It terminates inside the raised rims of the cleft.
    profile = np.array([
        (0, -133, 1793, 0, 0), (0, -137, 1804, 14, 8.1),
        (0, -140, 1821, 15, 8.7), (0, -141, 1841, 17, 9.3),
        (0, -141, 1854, 18, 9.4), (0, -142, 1869, 13, 9),
        (0, -138, 1881, 0, 0),
    ])
    # Corrugated mucosa catches fine threads of light inside the slit.
    u, v, z, width, depth = _cubic(profile, np.arange(1, 72)/12).T[:, :, None]
    a = np.arange(120)[None, :] * (np.pi/60)
    cilia = .47*cos(23*a + .05*z) + .22*cos(17*a-.12*z)
    ridge = 1 + cilia*.085
    p = np.stack([u+width*sin(a)*ridge, v-depth*cos(a)*ridge, z+0*a], axis=-1)
    _loft('Vesper | Feeding slit', p, profile[0, :3], profile[-1, :3], shadow)


def build(skin):
    _head(skin)
    _lumen()
    _proboscis(skin)
    for side in [-1, 1]:
        _ear(skin, side)
