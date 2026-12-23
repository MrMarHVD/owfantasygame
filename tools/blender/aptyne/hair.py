"""Centre-parted groom for the Aptyne sculpt. All guide coordinates in mm."""
from math import sin, cos, pi, exp
from random import Random

import bpy
from mathutils import Vector


# Corresponding stations across the part, temple, ear opening, nape and back.
# The two outside locks cross *in front* of the cowl. The remainder falls
# behind the ears, then follows the shoulder blades.
GUIDES = [
    [(0,-124,2015),(12,-140,2023),(40,-149,2030),(66,-149,2021),
     (84,-148,1997),(95,-146,1967),(100,-149,1920),(98,-148,1860),
     (91,-154,1810),(88,-163,1750),(108,-169,1680),(106,-179,1600),
     (97,-180,1530),(103,-183,1450)],
    [(0,-117,2028),(12,-132,2040),(41,-137,2049),(72,-136,2036),
     (99,-125,2010),(111,-121,1966),(116,-115,1918),(119,-118,1855),
     (112,-124,1811),(114,-144,1750),(121,-161,1680),(124,-157,1600),
     (114,-164,1530),(122,-166,1450)],
    [(0,-99,2044),(13,-109,2059),(40,-108,2064),(75,-106,2051),
     (102,-101,2018),(117,-95,1968),(123,-90,1913),(126,-93,1851),
     (122,-88,1811),(125,-90,1750),(132,-109,1680),(148,-133,1600),
     (152,-151,1530),(151,-137,1450)],
    [(0,-75,2054),(14,-79,2070),(44,-78,2072),(78,-77,2056),
     (105,-70,2022),(121,-64,1974),(126,-61,1912),(128,-63,1850),
     (126,-58,1805),(137,-60,1750),(149,-88,1680),(168,-126,1600),
     (172,-131,1530),(175,-135,1450)],
    [(0,-46,2060),(14,-47,2078),(41,-46,2079),(74,-40,2060),
     (103,-35,2027),(120,-11,1983),(125,0,1917),(126,10,1850),
     (131,35,1800),(130,64,1750),(141,93,1680),(153,117,1600),
     (141,127,1530),(149,153,1450)],
    [(0,-15,2060),(13,-14,2079),(41,-10,2078),(73,-4,2060),
     (101,8,2024),(117,25,1983),(120,37,1910),(116,45,1850),
     (115,64,1800),(111,88,1750),(115,109,1680),(128,138,1600),
     (120,154,1530),(109,157,1450)],
    [(0,16,2054),(12,19,2072),(37,23,2072),(71,29,2051),
     (91,43,2017),(98,59,1972),(101,67,1915),(97,75,1850),
     (90,83,1800),(84,103,1750),(87,120,1680),(90,148,1600),
     (83,155,1530),(73,158,1450)],
    [(0,46,2039),(11,51,2059),(27,54,2058),(47,61,2045),
     (63,74,2013),(66,82,1964),(68,89,1915),(65,93,1850),
     (61,101,1800),(59,119,1750),(56,131,1680),(58,155,1600),
     (63,160,1530),(56,157,1450)],
    [(0,61,2020),(6,74,2034),(10,82,2031),(14,86,2016),
     (16,91,1990),(18,93,1956),(17,95,1915),(19,99,1850),
     (17,104,1800),(12,120,1750),(9,136,1680),(11,154,1600),
     (14,166,1530),(10,154,1450)],
    [(0,68,1995),(1,80,2006),(2,87,2004),(2,91,1994),
     (1,95,1978),(0,97,1953),(0,97,1915),(1,98,1850),
     (1,107,1800),(0,124,1750),(0,139,1680),(1,156,1600),
     (0,167,1530),(1,156,1450)],
]
GUIDES = [[Vector(p) for p in guide] for guide in GUIDES]


def _spline(points, t):
    if t < 0:
        return points[0].lerp(points[1], t)
    i = min(int(t), len(points)-2)
    f = t-i
    a, b = points[max(i-1, 0)], points[i]
    c, d = points[i+1], points[min(i+2, len(points)-1)]
    return b + .5*f*((c-a) + f*((2*a-5*b+4*c-d) + f*(3*(b-c)+d-a)))


def _material(name, shade, rough):
    mat = bpy.data.materials.new('Hair | '+name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    mat.diffuse_color = (*shade, 1)
    shader.inputs['Base Color'].default_value = mat.diffuse_color
    shader.inputs['Roughness'].default_value = rough
    shader.inputs['Specular IOR Level'].default_value = .121 if shade[0] < .03 else .26
    return mat


def build(skin):
    """Use a dark inner mass, overlapping locks and separate tapered highlights."""
    rng = Random(88271)
    uniform = rng.uniform
    mats = [
        _material('Raven', (.002, .002, .003), .71),
        _material('Ink', (.004, .005, .006), .61),
        _material('Umber', (.009, .008, .008), .57),
        _material('Cinder', (.012, .014, .016), .56),
        _material('Pewter', (.031, .033, .037), .51),
        _material('Frost', (.077, .083, .091), .48),
        _material('Moonlight', (.224, .212, .198), .43),
    ]
    verts, faces, colors = [], [], []
    columns = list(zip(*GUIDES))

    def lock(u, side, phase, end, radius, height, layer, shade, sides, steps, frizz, wisp=0):
        if 3 < u < 4 and wisp != 1:
            # Open the hair around the ear, tapering to the root of the part.
            u = 3 + (.32*(u-3) if u < 3.45 else 1-.27*(4-u))
        path = [_spline(row, u) for row in columns]
        neighbour = [_spline(row, u+.04) for row in columns]
        drift = uniform(0, 2*pi)
        twist = uniform(.7, 1.4)
        rings = [Vector((cos(2*pi*j/sides), sin(2*pi*j/sides))) for j in range(sides)]
        for k in range(steps+1):
            f = k/steps
            # Denser sampling around the top of the head.
            t = end * (.59*f + .41*f*f)
            p = _spline(path, t)
            tangent = (_spline(path, t+.01)-_spline(path, max(t-.01, 0))).normalized()
            outer = tangent.cross(_spline(neighbour, t)-p).normalized()
            across = outer.cross(tangent)
            fade = min(t, 1)
            wave = sin(1.42*t + 1.9*u + .9*side) * 2.5 + sin(2.4*t + phase)*1.5
            curl = sin(twist*t*2.6+drift) + .63*sin(4.3*t+drift)
            p += outer * (wave + layer + frizz*curl)*fade
            p += across * (1.5*sin(1.4*t+phase)+frizz*sin(2.3*t+drift))*fade
            if t < 5:
                p.z += min(0.0,u) * 3 * sin(.628*t)
            if u < 0:
                p.y += 14 * u * fade
            p.x += 1.8*sin(4*u) * side + 1.5*sin(2.1*t+phase)*fade
            if t < 7.5 and u < 2 and frizz < 4:
                p.x = max(p.x, 96 - 4.4*(t-6)**2)
            if t < 2.2 and u < .4:
                # Scatter the roots across the leading edge rather than
                # collecting them in a single point.
                w = (1-t/2.2)**2
                p.x += 9 * w * (.36 + sin(drift))
                p.z += 4 * w * sin(phase)
                p.y += 2 * w * cos(drift)
            if t > 4 and u < 1.5 and radius > 1:
                p.x += 3 * min(1, t-4)
            if t > 2:
                arc = exp(-((t-6.1)/1.63)**2)
                if wisp == 1:
                    # Tuck the lower temple hair behind the ear.
                    p.y += 45 * exp(-((t-6.4)/1.22)**2)
                    p.x -= 7*arc
                elif .3 < u < 3.8:
                    p.x -= min(1.0, (u-.3)*.73) * 22 * arc
                    p.y -= min(1.0, (u-.3)*.73) * 23 * arc
                elif 3.8 < u < 5.4:
                    p.x += (21 if side > 0 else 25)*exp(-((t-6.5)/2.34)**2)
                    p.y += arc * 7
            if u < -.1 and t > 5.8:
                factor = min(1, (t-5.8)*.54)
                p.x += factor * (10 * sin(t+drift) - 10 + 12*phase/pi)
                p.y -= factor * (7 + 6*sin(1.7*t+drift))

            if t > 6 and u < 1:
                p.x += min(1, (t-6)*.5) * 7*sin(1.8*t + 1.9*u+side)

            if wisp == 2:
                # Stray silver locks drift across the cheeks below the eyes.
                sweep = exp(-((t-(8.1+.42*side))/1.44)**2)
                p.x -= sweep * (22 + 3*sin(phase*4))
                p.y -= sweep * 19
            if wisp == 3:
                # A wispy veil remains in front of the swept-back ears.
                p.x += (16+7*sin(phase)) * exp(-((t-6.1)/1.87)**2)
                p.y -= 12 * exp(-((t-5.9)/1.82)**2)
            if wisp == 4:
                # Let the temple strands separate at the helical rim.
                p.x += 12 * exp(-((t-6.1)/1.56)**2)
                p.y += 3 * exp(-((t-5.9)/1.44)**2)
            if u < .4:
                p.x -= min(1.0, (.4-u)*3) * 4.4 * exp(-((t-5)/1.8)**2)
            if t > 7:
                p.x += (t-7) * (2*sin(1.8*t + phase) + .9*sin(2.7*t+drift))
            scale = (.35 + .65*fade) * (1.0-.13*f) * max(.012, 1-f**4)
            start = len(verts)
            for v in rings:
                point = p + scale * (across*radius*v.x + outer*height*v.y)
                verts.append((side*point.x*.001, point.y*.001, point.z*.001))
            if k == 0:
                continue
            for j in range(sides):
                a, b = start+j, start+(j+1)%sides
                face = (a-sides, b-sides, b, a)
                faces.append(face if side > 0 else face[::-1])
                colors.append(shade)

    for side in [-1, 1]:
        for i in range(52):
            # Fine hairs describe the hairline and break the edge of the part.
            u = uniform(-.48, .11)
            phase = uniform(0, 2*pi)
            radius = uniform(.09, .29)
            length = uniform(5.3,12.7)
            shade = rng.choice([1, 1, 2, 2, 3, 4, 4, 5])
            lock(u, side, phase, length, radius, radius, uniform(-3,4),
                 shade, 3, 44, uniform(.5, 1.6))
        for i in range(32):
            u = (i+.45)*9/32
            phase = uniform(0, 2*pi)
            # Separate front and back curtains at the ear.
            limit = (uniform(10.4, 12.7) if u < 1.6 else uniform(8.2, 10.6)
                     if u < 3.87 else uniform(10.6, 13.0))
            lock(u, side, phase, limit, 13 if i else 6, 7, -4 if i else 0, rng.choice([0, 1]), 6, 36, .42)
            for n in range(2):
                v = u + uniform(-.10, .10)
                length = max(6, limit + uniform(-2.2, .1))
                shade = rng.choice([0, 1, 1, 2, 3])
                lock(v, side, phase, length, uniform(2,4.8), uniform(1.7, 3), 3, shade, 5, 36, .93)
            # A few silver clumps follow the dark mass, with loose flyaways.
            silver = u < 1.38 and rng.random() < .45
            for n in range(15 if u < 3.8 else 7):
                v = u + uniform(-.12, .12)
                length = max(4, limit + uniform(-4.2, .45))
                radius = uniform(.098, .31)
                shade = rng.choice([4, 5, 5, 6] if silver else [0, 1, 1, 2, 3, 3, 4, 5])
                lock(v, side, phase, length, radius, radius, uniform(4, 9),
                     shade, 3, 30, uniform(.7, 3.1) if n else 5.7)

        for i in range(100):
            # Wisps lift away from the temples and sweep round the ears.
            u = uniform(-.52, .35) if i < 55 else uniform(3.5, 5.25)
            phase = uniform(0, 2*pi)
            radius = uniform(.075, .19)
            shade = rng.choice([1, 1, 2, 3, 3, 4, 4, 5, 5, 6])
            lock(u, side, phase, uniform(7.3,12.5), radius, radius, uniform(4,11),
                 shade, 3, 47, uniform(1.5, 4.8))
        for i in range(24):
            u = uniform(3.03, 3.97)
            radius = uniform(.11, .39) if i>6 else uniform(2.2, 3.5)
            lock(u, side, uniform(0,2*pi), uniform(7.1, 8.2), radius, radius, -2.3,
                 rng.choice([0,1,1,2,3]), 4, 22, .66, 1)
        for i in range(30):
            radius = uniform(.1, .26) if i>6 else uniform(.33, .62)
            shade = rng.choice([1, 1, 2, 3, 4, 5, 6])
            lock(uniform(-.07, .01), side, uniform(1,2.1), uniform(8.4,11.4), radius, radius, 3.9,
                 shade, 3, 44, uniform(.7, 2.3), 2)
        for i in range(78):
            radius = uniform(.12, .31)
            shade = rng.choice([1, 2, 3, 4, 4, 5])
            lock(uniform(4.3,8.9), side, uniform(0,2*pi), uniform(8,12.2), radius, radius, 7.7,
                 shade, 3, 33, uniform(.8, 3.1))
        for i in range(116):
            u = uniform(-.36,.4)
            radius = uniform(.093, .228)
            shade = rng.choice([0,1,1,2,2,3,3,4,5,6])
            lock(u, side, uniform(0,2*pi), uniform(6.6,11.1), radius, radius, uniform(-5,3),
                 shade, 3, 38, uniform(.4, 1.9))
        for i in range(70):
            radius = uniform(.09, .23)
            shade = rng.choice([0,1,1,2,2,3,3,4,5])
            lock(uniform(1.5,3.4), side, uniform(0,2*pi), uniform(7.5,10.5), radius, radius, uniform(4,10),
                 shade, 3, 38, uniform(1.1, 4.2), 3)
        for i in range(53):
            radius = uniform(.11, .28) if i > 10 else uniform(.41, 1.6)
            shade = rng.choice([0,1,1,2,2,3,3,4,5]) if i > 10 else 0
            lock(uniform(2.65,3.42), side, uniform(0,2*pi), uniform(7.6,10.3), radius, radius,
                 uniform(1.1,5.8), shade, 4, 29, uniform(.6,2.0), 4)
    mesh = bpy.data.meshes.new('Aptyne | swept silver locks')
    mesh.from_pydata(verts, [], faces)
    for m in mats:
        mesh.materials.append(m)
    for poly, mat in zip(mesh.polygons, colors):
        poly.use_smooth = True
        poly.material_index = mat
    mesh.update()
    obj = bpy.data.objects.new('Aptyne | swept silver locks', mesh)
    bpy.context.collection.objects.link(obj)
    return obj
