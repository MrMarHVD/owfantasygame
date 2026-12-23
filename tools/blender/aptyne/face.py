"""Aptyne's feeding mask. Dimensions in mm until the final mesh conversion."""
import bpy
import numpy as np
from numpy import sin, cos, exp, sqrt

# Height, half-width, depth to face, depth to occiput and coronal plane.
_SKULL = np.array([
    (1765, 0, 0, 0, -91), (1767, 18, 26, 23, -91),
    (1773, 34, 54, 42, -82), (1787, 52, 78, 62, -68),
    (1810, 74, 99, 73, -53), (1844, 81, 104, 94, -48),
    (1870, 98, 108, 105, -44), (1892, 109, 111, 111, -42),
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
    return _surface(name, coords, faces, material)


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


def _fold(u, z, points, width):
    """Smooth relief along a folded shelf, even where it turns back on itself."""
    path = np.array(points, dtype=float)
    margin = width*3
    lo, hi = path.min(axis=0)-margin, path.max(axis=0)+margin
    select = (u>lo[0]) & (u<hi[0]) & (z>lo[1]) & (z<hi[1])
    x, y = u[select], z[select]
    dist = np.full_like(x, 1e6)
    curve = _cubic(path, np.linspace(0, len(points)-1, 8*len(points)))
    for a, b in zip(curve[:-1], curve[1:]):
        dx, dy = b-a
        rx, ry = x-a[0], y-a[1]
        t = np.clip((rx*dx+ry*dy)/(dx*dx+dy*dy), 0, 1)
        dist = np.minimum(dist, (rx-dx*t)**2 + (ry-dy*t)**2)
    ridge = np.zeros_like(u)
    ridge[select] = exp(-dist/(width*width))
    return ridge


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

    # Annular eye sockets. Pull the bony rim up and away from the nose
    # and hollow out the orbit almost to the underside of the heavy lid.
    rise = z - 1914 - .072*(u-39)
    # Broaden the bridge near the inner sepal and bring the lower lid up
    # beneath the flower. Keep most of the socket depth at the outer rim.
    width = .91 + .19*_oval((u-9)/21)
    orbit = sqrt(((u-39)*width)**2 + (rise*(1.0 + .18*_oval((rise+31)/23)))**2)
    h -= 23/(1 + exp(np.clip((orbit-32)/2.9, -40, 40)))
    h -= 6.5*_oval((u-39)/22)*_oval((rise-30)/6)
    h += 5.3*_oval((orbit-39)/7)
    h += 5.3*_oval((u-8)/5.1)*_oval((z-1911)/27)

    # The upper roll curves over the corolla. A channel breaks its upper
    # surface, then tapers into a thinner series of furrows at the temple.
    arch = 1957.5 - .020*(u-40)**2 + .065*(u-40)
    bank = z-arch
    span = exp(-((u-41)/33)**4)
    h += span*(12*_oval((bank+1.6)/8) + 3.1*_oval((bank+5.3)/3.7)
               - 6*_oval((bank-5.8)/1.6) + 4.7*_oval((bank-8.9)/5.1))
    for i, weight in enumerate((2.4, 3.4, 1.8)):
        fold = 1953 + 6.6*i - (.013-i*.002)*(u-47-2*i)**2 + .56*sin(.21*u+i)
        h += weight*_crease(z-fold, 1.45)*_oval((u-57)/29)
    h += 5.6*_fold(u, z, [(5,1932), (10,1949), (19,1961), (38,1973), (64,1978)], 4)
    h -= 3.6*_fold(u, z, [(5,1940), (9,1953), (17,1964), (38,1976)], 1.8)
    h += 1.8*_fold(u, z, [(2,1944), (7,1954), (15,1966), (33,1976)], 1.8)
    # Leave a seat for the inner petal in the high point of the brow.
    h -= 7.4*_oval((u-18)/9)*_oval((z-1952)/12)
    h -= 4.5*_oval((u-60)/9)*_oval((z-1963)/12)

    # Low, folded cushion over the cheekbone, tapering into the inner
    # canthus. The trough beneath separates the cheek from the jowl.
    malar = z - (1874.0 + .012*(u-38)**2 + .06*(u-38))
    cheek = exp(-((u-48)/29)**4)
    h += cheek * (8.2*_oval(malar/8.7) - 6.6*_oval((malar+8.6)/4.1))
    for offset, amount in [(-6,2.2), (-1.5,3.2), (3.6,3.5), (8.1,2.7)]:
        h += amount*_crease(malar-offset+.61*sin(.22*u+offset), 1.45)*cheek

    # The third lid forms an almond with a thin shaded cleft, interrupted
    # by two little ripples in the raised upper lip.
    lip = z-1983-.48*cos(.09*u) - .28*sin(.23*x + .08*z)
    fade = exp(-(u/31)**4)
    lid = .67+7.2*_oval(u/15)
    h += 7.2*_oval(lip/13)*_oval(u/27)
    h += fade*(4.3*_oval((lip-.5*lid)/4.3) + 2.4*_oval((lip+.4*lid)/2.9) - 5.1*_oval(lip/1.36)
               + 1.42*_crease(lip-lid, 1.4) + 1.4*_crease(lip+.92*lid, 1.48))
    for s in [1995, 2004, 2013]:
        h += 1.15*_crease(z-s+.002*x*x+.8*sin(.17*x+s), 1.25)*_oval(x/56)
    h += 2.0*_crease(z-1970-.012*u*u, 1.4)*_oval(u/21)
    h += 1.9*_crease(z-1966-.014*u*u, 1.4)*_oval(u/18)
    h += 1.7*_crease(z-1962-.014*u*u, 1.4)*_oval(u/16)

    # Hollow between two long ridges rising from the brows and descending
    # to meet the upper median barb at the very lip of the feeding slit.
    h += 4.0*_oval(x/9)*_oval((z-1894)/36)
    h += 5.6*_fold(u, z, [(6,1952), (3,1921), (4,1902), (6,1885), (1,1870)], 3.6)
    h -= 3.1*_fold(u, z, [(8,1940), (7,1910), (10,1884), (5,1867)], 1.7)
    h += 3.1*_fold(u, z, [(7,1914), (10,1899), (13,1882), (10,1869)], 2.4)
    h += 4.5*_oval(x/3.4)*_oval((z-1910)/35)

    h -= 4.8*_fold(u, z, [(7,1880), (6,1875), (7,1871), (10,1876)], 1.9)
    h += 2.6*_fold(u, z, [(9,1891), (13,1881), (12,1874), (9,1868)], 2.2)

    # The cleft contracts at its waist and fans into fine flutes on the chin.
    v = (z-1835)/37
    edge = 8.55 + 4.2*v*v + .43*sin(6*v)
    lip_dist = ((u/edge)**4 + abs(v)**4)**.25
    h -= 26/(1+exp(np.clip((lip_dist-1)*11, -40, 40)))
    h += 1.45*_oval((lip_dist-1.39)/.31)*sin(1.12*z+.45*x+sin(.41*z))*_oval(v/.95)
    h += .68*_oval((lip_dist-1.47)/.31)*sin(.92*z-.41*x)

    # Contiguous doubled lip running into the curve underneath the cheek.
    # Successive flutes tighten towards the centre as they turn under it.
    banks = [(13,1884), (16,1866), (13,1835), (16,1818), (23,1807),
             (33,1800), (41,1805), (46,1818), (54,1834), (67,1857)]
    drift = [3.6, 3.8, 3.9, 3.8, 2.6, .3, -1.6, -2.4, -2.6, -3.0]
    for i, amplitude in enumerate([7.3, 5.3, 3.3, 2.4]):
        outer = [(x+d*i, y+3.7*i) for (x, y),d in zip(banks, drift)]
        h += amplitude*_fold(u, z, outer, 3.75-i*.28) * _oval((u-18)/37)
        crease = [(x+d*.48, y+1.77) for (x, y),d in zip(outer, drift)]
        h -= (3.2-i*.42)*_fold(u, z, crease, 1.6)*_oval((u-18)/37)
    h += 3.7*_fold(u, z, [(16,1896), (23,1872), (31,1850), (35,1819)], 4)
    h += 2.2*_fold(u, z, [(20,1899), (28,1870), (38,1855), (39,1843)], 3)
    h -= 3.0*_fold(u, z, [(9,1814), (16,1804), (31,1796), (42,1799), (67,1826)], 2)
    h += 4.6*_fold(u, z, [(34,1806), (44,1829), (54,1856), (73,1871)], 4.7)
    h += 2.6*_fold(u, z, [(33,1812), (42,1844), (65,1877)], 3.2)
    h -= 2.9*_fold(u, z, [(18,1849), (24,1866), (30,1877)], 2.6)
    h += 1.35*sin(.8*u+.24*z+sin(.1*z))*_oval((u-37)/20)*_oval((z-1824)/35)
    # Narrow fan of wrinkled, raised lobes flanking the lower hooks.
    for i in range(3):
        line = [(4+5*i,1811), (7+6*i,1797), (14+8*i,1787), (23+9*i,1783+4*i)]
        h += (4.6-i*.8)*_fold(u, z, line, 3.1)
        h -= (2.4-i*.5)*_fold(u, z, [(x+3,y+1.8) for x,y in line], 1.5)
    h += 4.1*_fold(u, z, [(0,1810), (1.5,1790), (6,1776)], 3.1)
    h += 2.5*_fold(u, z, [(2,1808), (7,1793), (15,1784), (27,1780)], 3.3)
    h += 2.6*_fold(u, z, [(18,1800), (28,1793), (39,1792), (51,1799)], 3.1)
    h += 3.2*_oval((u-5)/3.1)*_oval((z-1797)/21)
    h += .6*sin(1.3*x+.2*sin(.3*z))*_oval((z-1912)/47)*_oval(u/8)
    # The cheek pouches hang on either side of the slit. Separate their
    # undersides from the chin and draw the jaw in behind each lobe.
    h -= 13.5*_oval((u-62-.35*(z-1848))/17)*_oval((z-1848)/38)
    h += 9.0*_oval((u-33-.17*(z-1835))/14)*_oval((z-1835)/37)
    h += 6.4*_oval((u-41)/18)*_oval((z-1813)/14)
    h -= 5.8*_fold(u, z, [(18,1804),(28,1792),(40,1795),(53,1810),(58,1830),(73,1855)], 3.5)
    h += 5.5*_fold(u, z, [(17,1814),(21,1805),(31,1798),(40,1800),(49,1813),(60,1847)], 3.3)
    h += 5.7*_fold(u, z, [(4,1814),(5,1797),(12,1784),(22,1779)], 4.6)
    h -= 4.6*_fold(u, z, [(0,1810),(1,1795),(0,1781)], 1.95)
    h += 3.0*_fold(u, z, [(13,1888),(19,1860),(20,1837),(23,1816),(30,1809)], 2.7)
    h += 4.5*_fold(u, z, [(9,1856),(12,1834),(11,1820),(17,1800),(30,1788)], 2.2)
    # Long, bifurcating ridges run from the orbital shelf into the tapered
    # mandible. Each splits into short tributaries as it meets a cheek fold.
    for j in range(6):
        line = [(19+5*j,1883+1.6*j), (25+5*j,1863+3*j), (29+4.9*j,1848+4*j),
                (32+3.6*j,1824+3*j), (33+2.6*j,1810+2.6*j)]
        h += (1.55+.42*sin(j*7))*_fold(u,z,line,1.65)
        h -= 1.3*_fold(u,z,[(a+1.9,b) for a,b in line],1.2)
    h += 1.9*_fold(u,z,[(19,1880),(32,1872),(49,1871),(63,1879),(75,1895)], 2.9)
    h -= 3.7*_fold(u,z,[(23,1874),(42,1867),(54,1869),(68,1880)],2.4)
    return h


def _head(skin):
    # Concentrate samples around the muzzle and brow.
    count = [6, 12, 25, 50, 71, 56, 42, 39, 74, 81, 26, 14, 8, 5]
    t = np.concatenate([i+np.arange(n)/n for i, n in enumerate(count)])[1:]
    z, width, front, back, mid = _cubic(_SKULL, t).T[:, :, None]
    f = np.arange(-184, 184)/184
    a = np.pi/2 * np.r_[.45*f+.55*f**3, 1+np.arange(48)/24][None, :]
    x = width*sin(a)
    y = mid - np.where(cos(a)>0, front*(1+.46*sin(a)**2), back)*cos(a)
    h = _features(x, z)
    y -= h * np.clip(cos(a)*2.3, 0, 1)
    rings = np.stack([x, y, z+0*x], axis=-1)
    head = _loft('Aptyne | Mask', rings, (0,-91,1765), (0,-30,2065), skin)
    head.data.materials[0] = _patina(head.data, x, y, z, a, skin)


def _patina(mesh, x, y, z, angle, skin):
    # Bake cavity shading into the head alone. Probe both sides of each
    # fold at several radii so creases darken without staining convex skin.
    occlusion = np.zeros_like(x)
    for axis in [0, 1]:
        for step, strength in [(2, .13), (6, .18), (13, .16)]:
            hollow = 2*y - np.roll(y, step, axis) - np.roll(y, -step, axis)
            occlusion += strength * np.clip(hollow / (.85*step), 0, 1)
    u = np.abs(x)
    orbit = ((u-40)/38)**2 + ((z-1914)/36)**2
    shadow = .88*exp(-orbit**2) + .34*_oval((u-54)/17)*_oval((z-1846)/29)
    shadow += .55*_oval(x/17)*_oval((z-1836)/28)
    front = np.clip(2*cos(angle), 0, 1) * np.clip((z-1767)/12,0,1)
    intensity = 1-front * (1-(1-.93*occlusion)*np.clip(1-shadow,.12,1))
    rgba = np.ones((len(mesh.vertices),4), dtype=np.float32)
    rgba[:-2,:3] = intensity.reshape(-1,1)
    layer = mesh.color_attributes.new(name='Furrows', type='FLOAT_COLOR', domain='POINT')
    layer.data.foreach_set('color', rgba.ravel())
    material = skin.copy()
    material.name = 'Aptyne | Orbital folds'
    tree = material.node_tree
    target = tree.nodes.get('Principled BSDF').inputs['Base Color']
    color = target.links[0].from_socket
    tint = tree.nodes.new('ShaderNodeVertexColor')
    tint.layer_name = layer.name
    tint.location = (-900, 650)
    mix = tree.nodes.new('ShaderNodeMixRGB')
    mix.blend_type = 'MULTIPLY'
    mix.location = (-480, 450)
    mix.inputs[0].default_value = 1.0
    tree.links.new(color, mix.inputs[1])
    tree.links.new(tint.outputs['Color'], mix.inputs[2])
    tree.links.new(mix.outputs[0], target)
    return material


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
    _loft('Aptyne | Pinna', full, (110*side,-43,1913), (110*side,-33,1913), skin)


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
    _loft('Aptyne | Lamella', rings, path[0, :3], path[-1, :3], material)


def _proboscis(skin):
    _spur(skin, [
        (0, -151, 1907, 0, 0), (0, -156, 1894, 4, 6),
        (0, -161, 1880, 6, 7), (0, -159, 1866, 4, 6),
        (.4, -158, 1858, 2.6, 4), (.2, -155, 1849, 0, 0),
    ])
    _spur(skin, [
        (0, -138, 1779, 0, 0), (0, -146, 1790, 4, 6),
        (-.7, -149, 1798, 4, 7), (-.7, -151, 1811, 2.3, 4),
        (0, -150, 1820, 0, 0),
    ])
    for s in [-1, 1]:
        _spur(skin, [
            (9*s, -151, 1892, 0, 0), (9*s, -159, 1877, 4.6, 5),
            (7*s, -157, 1868, 3.5, 5.5), (6*s, -156, 1858, 1.6, 2.8),
            (6.4*s, -154, 1851+s, 0, 0),
        ])
        _spur(skin, [
            (13*s, -152, 1877, 0, 0), (12*s, -158, 1869, 3.2, 4.5),
            (11*s, -155, 1861, 2, 3), (10*s, -153, 1855-s, 0, 0),
        ])
        _spur(skin, [
            (10*s, -141, 1785, 0, 0), (7*s, -148, 1794, 4.2, 5.6),
            (6*s, -150, 1800, 3.8, 5), (5*s, -149, 1809, 1.8, 2.9),
            (6*s, -148, 1819+s, 0, 0),
        ])


def _lumen():
    shadow = bpy.data.materials.new('Aptyne | Cleft')
    shadow.diffuse_color = (.0005, .0001, .0001, 1)
    shadow.use_nodes = True
    shader = shadow.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = shadow.diffuse_color
    shader.inputs['Roughness'].default_value = .32
    shader.inputs['Specular IOR Level'].default_value = .075
    # Smooth inset lining allows a true silhouette against the dark aperture
    # even from the side. It terminates inside the raised rims of the cleft.
    profile = np.array([
        (0, -133, 1793, 0, 0), (0, -137, 1804, 14, 8.1),
        (0, -136, 1821, 15, 8.7), (0, -136, 1841, 17, 9.3),
        (0, -141, 1854, 18, 9.4), (0, -142, 1869, 13, 9),
        (0, -138, 1881, 0, 0),
    ])
    # Corrugated mucosa catches fine threads of light inside the slit.
    u, v, z, width, depth = _cubic(profile, np.arange(1, 72)/12).T[:, :, None]
    a = np.arange(120)[None, :] * (np.pi/60)
    cilia = .47*cos(23*a + .05*z) + .22*cos(17*a-.12*z)
    ridge = 1 + cilia*.085
    p = np.stack([u+width*sin(a)*ridge, v-depth*cos(a)*ridge, z+0*a], axis=-1)
    _loft('Aptyne | Feeding slit', p, profile[0, :3], profile[-1, :3], shadow)

    # Glossy pleats bridge the two rows of hooks. The outer pair sink
    # into deep gullies that curve past the cheeks on the way to the chin.
    film = bpy.data.materials.new('Aptyne | Fluted membrane')
    film.diffuse_color = (.005, .001, .0008, 1)
    film.use_nodes = True
    wet = film.node_tree.nodes.get('Principled BSDF')
    wet.inputs['Base Color'].default_value = film.diffuse_color
    wet.inputs['Roughness'].default_value = .29
    for i in (-3, -2, -1, 0, 1, 2, 3):
        edge = abs(i)
        tuck = .9*edge + .48*sin(4*i)
        bend = .32*cos(3*i)
        _spur(film, [
            (8*i, -138, 1787+edge, 0, 0), (6.45*i, -147+tuck, 1798, 1.7, 2.8),
            (3.7*i, -147+tuck, 1813, 1.34, 2.8), (2.48*i+bend, -146, 1824, .76, 2),
            (2.6*i-bend, -146+tuck, 1836, .74, 2.15),
            (2.97*i+bend, -149+tuck, 1850, 1.12, 2.6), (3.7*i, -153, 1864, 1.65, 3.7),
            (4*i, -144, 1881, 0, 0),
        ])


def build(skin):
    _head(skin)
    _lumen()
    _proboscis(skin)
    for side in [-1, 1]:
        _ear(skin, side)
