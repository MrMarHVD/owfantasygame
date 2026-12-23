"""Ocopton's loose silver hair. Share the Aptyne's scalp guide locations (mm)."""
from math import sin, cos, tau, exp
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from aptyne.hair import GUIDES, _spline

SCALP = list(zip(*GUIDES))[:7]


def _blend(x):
    x = min(1, max(0, x))
    return x * x * (3 - 2 * x)


def _guide(u, side, lift, phase):
    """Fan the temple locks into the wind. The inner locks spill over the collar."""
    p = [_spline(row, u) for row in SCALP]
    p[0].x += 1.3 * sin(u*3.4) * side
    for i, v in enumerate(p):
        v.z += 5*sin(i*.64) + 1.4*sin(u*3.1 + i*.8)
        if i > 3:
            v.x += _blend((i-3)/3) * (12 + 20 * exp(-((u-4.3)/.95)**2))
    if u < 2.45:
        w = u / 2.45
        tail = [(112+35*w, -161+36*w, 1855), (115+52*w, -181+23*w, 1804),
                (124+70*w, -201+24*w, 1750), (120+88*w, -214+32*w, 1686),
                (105+112*w, -224+44*w, 1620), (108+131*w, -237+42*w, 1550),
                (122+126*w, -241+42*w, 1480), (135+139*w, -223+48*w, 1404),
                (129+147*w, -231+40*w, 1330)]
    elif u < 5.15:
        w = (u-2.45)/2.7
        # Thin, wind-lifted fans on either side of the heavy curtain.
        span = (1.13 if side > 0 else .83) * (.81 + .41*lift)
        slope = lift - .53 - .58*w*w
        tail = [(172, -70+151*w, 1865), (215, -46+182*w, 1820),
                (267, -34+220*w, 1795), (335, -13+250*w, 1781),
                (404, 26+277*w, 1754), (462, 66+301*w, 1703),
                (510, 124+303*w, 1650), (566, 176+282*w, 1610),
                (594, 250+245*w, 1602)]
        tail = [(150+(x-150)*span, y, z+slope*min(355, (i+.34)*57))
                for i, (x,y,z) in enumerate(tail)]
    else:
        w = (9-u)/3.85
        tail = [(138*w, 128-36*w, 1854), (154*w, 172-26*w, 1799),
                (180*w, 205-8*w, 1735), (207*w, 237, 1644),
                (230*w, 264+18*w, 1555), (244*w, 318+34*w, 1465),
                (266*w, 391+55*w, 1380), (277*w, 472+56*w, 1289),
                (318*w, 525+67*w, 1196)]
        tail = [(x+side*i*i*2.6, y, z+(lift-.5)*i*42)
                for i, (x,y,z) in enumerate(tail)]
    for i,(x,y,z) in enumerate(tail):
        amp = min(i+1, 6)
        p.append(Vector((x + amp*4*sin(phase+i*.97), y + amp*3*cos(phase+i*1.17),
                         z + amp*4*sin(phase+i*1.26))))
    return p


def build():
    rng = Random(328577)
    rand = rng.uniform
    verts, faces, colors = [], [], []

    def strand(path, side, across, depth, width, thick, length, steps, sides, value, frizz, fan=False):
        phase, spin = rand(0,tau), rand(-.15,.15)
        basis = Vector((0, 1, 0))
        for j in range(steps+1):
            f = j / steps
            t = length * (.64*f + .36*f*f)
            p = _spline(path, t)
            tangent = (_spline(path, t+.01) - _spline(path, max(0,t-.01))).normalized()
            outer = tangent.cross(basis).normalized()
            basis = outer.cross(tangent)
            turn = spin * t
            a = cos(turn)*basis + sin(turn)*outer
            b = tangent.cross(a)
            fade = _blend(t/1.6)
            drift = 1 + _blend((t-5)/8)*4
            p += a * (across*(1+f*f) + fade*frizz*drift*sin(1.78*t+phase))
            p += b * (depth*fade + fade*frizz*drift*cos(2.03*t+phase))
            radius = (.31+.69*fade) * (1-.29*f) * max(.012, 1-f**5)
            if fan and width >= .75:
                radius *= 1 - .66*_blend((t-4.5)/4.5)
            light = value * (.36+.64*fade) * (.96+.05*sin(phase+t*1.8))
            start = len(verts)
            for k in range(sides):
                angle = tau*k/sides
                v = p + radius * (a * (width*cos(angle)) + b * (thick*sin(angle)))
                verts.append((side*v.x*.001, v.y*.001, v.z*.001))
                c = light * (.90+.10*sin(angle))
                colors.append((.91*c,.962*c,c,1))
                if j:
                    left, right = start+k, start+(k+1)%sides
                    face = (left-sides, right-sides, right, left)
                    faces.append(face if side > 0 else face[::-1])

    for side in (-1, 1):
        for i in range(42):
            u = (i+.35)*9/42
            phase = 1.67*u + .5*side + rand(-.52,.52)
            lift = .47+.27*sin(u*5.2+side)+rand(-.18,.18)
            path = _guide(u, side, lift, phase)
            end = rand(12.1,15)
            # Taper the dense underlayer sooner, leaving loose tapered ends.
            width = 6 if i==0 else rand(10,14)
            fan = 2.45 <= u < 5.15
            strand(path, side, 0,-3,width,7,end-.95,36,6,rand(.26,.54),.69,fan)
            for d in (-1, 1):
                strand(path,side,d*width*.41,3,rand(2.2,5.1),2.9,end,34,5,rand(.41,.79),1.15,fan)
            for k in range(6):
                r = rand(.18,.53) if k else rand(.75,1.5)
                strand(path,side,rand(-width,width),rand(5,10),r,r,rand(9.5,15),
                       31,3,rand(.56,.98),rand(.89,3.8),fan)
        for i in range(62):
            u = rand(-.26,.47) if i<29 else rand(2.5,5)
            path = _guide(u,side,rand(.23,1.30),rand(0,tau))
            if u < .3:
                for j in range(4,11):
                    w = exp(-((j-7.9)/1.69)**2)
                    path[j].x -= rand(14,45)*w
                    path[j].y -= 26*w
            r = rand(.16,.42)
            strand(path,side,rand(-6,6),rand(2,13),r,r,rand(7,15),39,3,rand(.55,1),rand(1.5,5.5))

    # Shorter, cooler strands soften the edge against the forehead.
    for side in (-1, 1):
        for i in range(14):
            path = _guide(rand(-.35,.03), side, 0, rand(0,tau))
            for j in range(5):
                path[j].z -= 4+rand(0,4)
                path[j].y -= 8
            strand(path,side,rand(-6,1),1,.38,.28,rand(5,8),22,3,rand(.29,.62),1.65)

    mat = bpy.data.materials.new('Cold silver • hair')
    mat.use_nodes = True
    tree = mat.node_tree
    shader = tree.nodes['Principled BSDF']
    shader.inputs['Roughness'].default_value = .42
    pigment = tree.nodes.new('ShaderNodeVertexColor')
    pigment.layer_name = 'Silver'
    tree.links.new(pigment.outputs['Color'], shader.inputs['Base Color'])
    mesh = bpy.data.meshes.new('Ocopton | windblown silver')
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    tint = mesh.color_attributes.new(name='Silver',type='FLOAT_COLOR',domain='POINT')
    tint.data.foreach_set('color', [v for color in colors for v in color])
    mesh.polygons.foreach_set('use_smooth', [True]*len(faces))
    mesh.update()
    ob = bpy.data.objects.new(mesh.name, mesh)
    bpy.context.collection.objects.link(ob)
    return ob
