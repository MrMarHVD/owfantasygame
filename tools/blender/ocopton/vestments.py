"""Ocopton's figured silk, wrapped collar, open train and lace. Blender metres."""
from math import sin, cos, tau, pi
from random import Random

import bpy
from mathutils import Vector
import numpy as np

from robe import Tailor, ramp, profile, bell
import fabric

rng = Random(901)
UP = Vector((0, 0, 1))
WRIST = Vector((-.253, -.512, 1.468))
ELBOW = Vector((-.304, -.228, 1.437))
SHOULDER = Vector((-.232, -.015, 1.56))


def materials():
    # Weave a paired-leaf ogive into the Aptyne's linen, with a more delicate
    # thread and a relief line around each folded leaf.
    base, normal = fabric._yarn(False)
    n = len(base)
    u = np.arange(n, dtype='f') / n
    x, y = np.meshgrid(u * 4, u * 2)
    leaf, border = 0., 0.
    for offset in (0., .5):
        a, b = abs((x+offset+.5) % 1 - .5), (y+offset+.5) % 1 - .5
        def stripe(v, width):
            return np.exp(-np.square(v/width))
        rib = a - (.25+.16*np.sin(tau*b))*np.cos(pi*b)
        border += stripe(rib,.016) + .5*stripe(rib+.039,.008)
        for sign in (1,-1):
            for i in range(3):
                t = (sign*b+.08-i*.116)/.185
                vein = a-(.018+.12*t+.07*np.sin(2.6*t))*(1-i*.17)
                leaf += stripe(vein, .004+.034*np.maximum(0,np.sin(pi*t))) * (t>0)*(t<1)
        leaf += stripe(a,.007)*stripe(b,.32)
    pat = -.136*border + .088*leaf
    color = .80 + (base-.57)*.48 + pat[...,None]
    normal[...,:2] = .5 + (normal[...,:2]-.5)*.46
    normal[...,2] = .5 + np.sqrt(.25-((normal[...,:2]-.5)**2).sum(axis=2))
    for axis in range(2):
        normal[...,axis] += .88*(np.roll(pat,1,1-axis)-np.roll(pat,-1,1-axis))
    for image, data in zip(fabric._swatch(False), (color,normal)):
        pixels = np.ones((n,n,4), dtype='f')
        pixels[:,:,:3] = data.clip(0,1)
        image.pixels.foreach_set(pixels.ravel())
        image.update()
        image.pack()
    result = {}
    for key, tint, rough, metal in [
            ('cloth', (.94,.962,1), .63, .04), ('lining', (.30,.36,.44), .79, .13),
            ('pearl', (.75,.78,.80), .51, .07), ('ash', (.13,.156,.19), .82,.04),
            ('hem', (.67,.462,.24), .40,.76), ('frayed', (.91,.86,.76), .66,.09),
            ('silver', (.87,.79,.62), .32,.64)]:
        mat = fabric.material("cloth").copy()
        mat.name = "Ocopton | " + key
        for node in mat.node_tree.nodes:
            if node.type == 'MIX':
                node.inputs[7].default_value = (*tint,1)
        surf = mat.node_tree.nodes['Principled BSDF']
        surf.inputs['Roughness'].default_value = rough
        surf.inputs['Metallic'].default_value = metal
        result[key] = mat
    return result


# Width, depth, centre, amplitude of the pleats. The bias swings away from
# the ankles as the layers trail behind the hovering figure.
PROFILE = [(0.,.128,.111,.17,.02), (.15,.226,.205,.10,.023),
           (.40,.274,.221,.041,.027), (.76,.249,.206,.009,.023),
           (.97,.205,.168,-.008,.017), (1.094,.167,.134,-.012,.011),
           (1.126,.161,.121,-.012,.003), (1.182,.16,.119,-.011,.003),
           (1.24,.168,.14,-.019,.013), (1.47,.224,.167,-.025,.012),
           (1.57,.243,.151,-.028,.012), (1.64,.223,.131,-.032,.008),
           (1.708,.145,.108,-.032,.005), (1.758,.076,.08,-.034,.004)]


def surface(theta, z):
    w, d, y, amount = profile(z, PROFILE)
    bias = ramp(z,1.13,.15)
    a = theta + .038*sin(5*theta+4*z)+.026*cos(8*theta-3*z)+bias*(.54+.17*cos(4*theta+z))
    a += ramp(z,1.16,1.66)*.225*sin(theta*2+.42)
    pleat = .63*sin(18*a)+.33*cos(33*a+z*3)+.19*sin(47*a-z*3)+.093*sin(64*theta+z*6)
    pinch = amount*pleat + .006*bell(z,1.25,.075)*sin(83*z+5*sin(3*theta)+2*sin(7*theta))
    return Vector(((w+pinch)*sin(theta)+.045*bias, y-(d+pinch)*cos(theta),z))


def cord(cut, points, r=.0016, mat='hem'):
    cut.cord(points, r, mat, 4)


def edge(cut, points, inward, scallop=.013, lace=True):
    """Interlocking bullion loops with the occasional dropped thread."""
    cord(cut, points)
    guides = [(q-p).normalized() for p,q in zip(points,inward)]
    cord(cut, [p+d*.021 for p,d in zip(points,guides)], .00095, 'silver')
    length = 0.
    path, inside = [], []
    for i,(p,d) in enumerate(zip(points,guides)):
        if i:
            step = (p-points[i-1]).length
            count = max(1,round(step/.004))
            for j in range(1,count+1):
                k = j/count
                v = points[i-1].lerp(p,k)
                g = guides[i-1].lerp(d,k)
                phase = (length+step*k)*tau/.039
                path.append(v+g*(.010+.009*cos(phase)))
                inside.append(v+g*(.010-.009*cos(phase)))
            length += step
    for line in [path,inside]:
        cord(cut,line,.00105)
    if not lace:
        return
    for i in range(0,len(points)-1,2):
        k = min(i+2,len(points)-1)
        p,q = points[i],points[k]
        if rng.random()<.08:
            continue
        d = guides[i].lerp(guides[k],.5)
        drop = scallop*rng.uniform(.65,1.43)
        arch = [p.lerp(q,j/6)-d*(drop*sin(j*pi/6)) for j in range(7)]
        cord(cut,arch,.00098,'silver')
        if rng.random()<.36:
            tip = arch[3]-d*.007-UP*rng.uniform(.006,.044)
            cord(cut,[arch[3],(arch[3]+tip)*.5+Vector((.003,0,0)),tip],.00058,'frayed')


def dress(cut):
    for level in range(3):
        rows = []
        for j in range(88 if not level else 49):
            t = j / (87 if not level else 48)
            row = []
            for i in range(193):
                a = tau*i/192
                if level:
                    a += (.76 if level==1 else -.58)*(1-t)**1.5
                hem = .096+.049*cos(3*a)+.029*sin(8*a)+.012*sin(26*a+2)
                if level:
                    hem += .145*level+.125*sin(2*a+level*2)+.051*cos(5*a+level)
                hem += (.008*sin(61*a)+.006*cos(83*a))
                z = hem + t*((1.752 if not level else 1.147)-hem)
                p = surface(a,z)
                if level:
                    delta = (1-t**3)*(.033*level+.018*sin(11*a+4*t+level)+.008*sin(23*a+level))
                    p += Vector((sin(a),-cos(a),0))*delta
                row.append(p)
            rows.append(row)
        cut.panel(rows, ('pearl','pearl','cloth')[level],closed=False)
        if level == 2:
            for i in (6, 19, 173, 186):
                inset(cut,rows,i,3.6,8)
        edge(cut,rows[0],rows[1],.021 if level<2 else .013)


def inset(cut, rows, column, span, cycles):
    # Raised goldwork follows the changing pleat normals, with a twisted
    # pair of threads sharing a common spine like the veins of a leaf.
    for direction in (-1,1):
        for narrow in (False, True):
            line = []
            for j in range(3*(len(rows)-1)+1):
                k = min(j//3,len(rows)-2)
                t = j/(3*(len(rows)-1))
                phase = t*tau*cycles
                offset = sin(phase)*(1 if not narrow else .52+.27*cos(phase*2))
                h = column+span*direction*offset
                a = int(h)
                p = rows[k][a].lerp(rows[k][a+1],h-a)
                q = rows[k+1][a].lerp(rows[k+1][a+1],h-a)
                pt = p.lerp(q,j/3-k)
                pt.y -= .0018
                line.append(pt)
            cord(cut,line,.00124 if narrow else .00155,'silver' if narrow else 'hem')
    for i in (-1,1):
        cord(cut,[r[column+i*int(span+1)] for r in rows],.00128,'hem')


def collar(cut):
    # Continuous silk with uneven rolling folds scalloped over the sternum.
    rows = []
    for j in range(99):
        t = j/98
        row = []
        for i in range(161):
            a = tau*i/160
            front = max(0,cos(a+.084*sin(t*11)))**2
            drop = (.315-.277*t)*front
            f = t*8.3+.21*cos(a*4+8*t)+.086*sin(a*9-10*t)+.56*sin(a*2+4*t)
            z = 1.639+.152*t-drop+.009*sin(6*a+10*t)-.009*sin(f*tau)
            r = .013*cos(f*tau)+.004*sin(2*tau*f+.4)+.004*cos(10*a+4*t)+.003*sin(23*a+4*t)
            w = .208-.105*t
            d = .154-.052*t+.032*front+.034*bell(t,.45,.24)
            row.append(Vector(((w+r)*sin(a),-.044-(d+r)*cos(a),z)))
        rows.append(row)
    cut.panel(rows,'pearl',closed=False)
    edge(cut,rows[0],rows[1],.009)
    cord(cut,rows[-1],.002,'silver')


def train(cut):
    # The mantle wraps around the shoulders, falls behind the arms and
    # spreads into a fluted fan. Separate front stoles lift in the same gust.
    for layer in (0,1):
        rows = []
        for j in range(73):
            t = j/72
            row = []
            for i in range(161):
                u = i/160
                opening = .52+.95*ramp(t,.07,.43)
                a = opening+(tau-2*opening)*u
                s = abs(sin(a))
                h = 1.737 - (.15+.045*(1-s))*ramp(t,0,.19)
                h -= (1.32-.30*layer-.46*s**4)*ramp(t,.105,1.)
                h += (.09*sin(9*a+layer*2)+.03*sin(32*a)+.012*cos(69*a))*t**3
                w = .111+.209*sin(min(1,t/.195)*pi/2)
                d = .114+.115*sin(min(1,t/.21)*pi/2)
                w += (.17+.068*layer)*t**1.3
                d += (.327+.133*layer)*t**1.3
                wave = (.012+.026*t)*sin(17*a+3*t+layer)+.009*sin(33*a-6*t)+.005*cos(52*a+3*t)
                r = wave + layer*(.016+.02*t)
                row.append(Vector(((w+r)*sin(a)+.12*t*t,-.027-(d+r)*cos(a)+.34*t*t,h+.014*layer)))
            rows.append(row)
        cut.panel(rows,'pearl' if not layer else 'cloth',reverse=True,closed=False)
        edge(cut,rows[-1],rows[-2])
        for i,other in ((0,1),(-1,-2)):
            edge(cut,[r[i] for r in rows],[r[other] for r in rows],.012,layer==1)


def stoles(cut, side):
    # Wind catches longer openwork strips at different heights.
    for k in range(4):
        rows = []
        for j in range(85):
            t = j/84
            row = []
            for i in range(19):
                u = i/18-.5
                wing = k>0
                phase = 1.1*k+side*.82
                free = ramp(t,.12,.95)
                if wing:
                    x = .242+.102*ramp(t,0,.29)+(.34+.053*k)*free
                    y = -.062+.33*free+.07*sin(7*t+phase)*free
                    z = 1.646-(1.45-.21*k)*t+.089*sin(9*t+phase)*free
                    roll = 1.17+2.78*t+.66*sin(8*t+phase)
                    width = .092+.057*sin(pi*t)
                else:
                    x = .129+.071*ramp(t,0,.27)-.015*bell(t,.36,.11)+.231*free**2
                    y = -.186+.026*cos(7*t+phase)+.35*free**2
                    z = 1.696-(1.30+.06*side)*t
                    roll = .74+.46*t+1.36*free+.49*sin(8*t+phase)
                    width = .107+.063*t
                z += (.063*sin(5*u+phase)+.009*cos(39*u)+.005*sin(68*u))*t**5
                width *= 1-.41*t**6
                lift = (.014*sin(9*u+5*t+phase)+.005*cos(19*u+7*t))
                x += u*width*cos(roll)+lift*sin(roll)
                y += u*width*sin(roll)-lift*cos(roll)
                row.append(Vector((side*x,y,z)))
            rows.append(row)
        cut.panel(rows,'cloth' if k!=1 else 'pearl',reverse=side>0,closed=False)
        edge(cut,rows[-1],rows[-2],.024)
        if k == 0:
            inset(cut,rows,9,4.8,11)
        for i,other in ((0,1),(-1,-2)):
            edge(cut,[r[i] for r in rows],[r[other] for r in rows],.015,not k or i==0)


def sleeves(cut, raised):
    # Over a narrower undersleeve, the bottom of each cuff hangs free.
    for outer in (False,True):
        rows = []
        for j in range(47):
            t = j/46
            row = []
            for i in range(89):
                a = tau*i/88
                crease = .008*sin(62*t+2*sin(3*a)+a)*bell(t,.49,.16)
                pleat = .009*sin(9*a+2*t)+.004*sin(17*a-6*t)+.002*sin(26*a+t)
                if raised:
                    p = SHOULDER.lerp(ELBOW,min(1,t*2)) if t<.5 else ELBOW.lerp(WRIST,(t-.5)*2)
                    down = (.5-.5*cos(a))**1.9
                    r = .075-.027*t+crease+.5*pleat
                    if outer:
                        r += .022+.029*t*t+pleat
                        p.z -= .445*down*t**1.8
                        p.y += .125*down*t**1.7+.044*t+.012*t**3*cos(a*4)
                    p += Vector((sin(a), .36*cos(a)*sin(3*t-1.5), cos(a)))*r
                else:
                    drop = (.5-.5*cos(a-.2))**.84
                    z = 1.594-.592*t
                    x = .236+.104*t
                    y = .008-.103*t**1.4-.029*t**4
                    r = .076-.027*t+crease+.41*pleat
                    if outer:
                        r += .023+.045*t**2+pleat
                        z += (.125-.395*drop+.013*sin(4*a))*t**2
                        x += .084*drop*t**2
                        y += .187*drop*t**2
                    p = Vector((x+r*sin(a),y-r*cos(a),z))
                row.append(p)
            rows.append(row)
        cut.panel(rows,'cloth' if outer else 'lining',reverse=not raised,closed=False)
        edge(cut,rows[-1],rows[-2],.017,outer)
        if outer:
            cord(cut, rows[-4], .002,'silver')
            for i in (8,21,72,81):
                inset(cut,rows,i,2.9,6)


def build():
    palette = materials()
    for part, function in [
            ('Bias cut skirts', dress), ('Wrapped collar',collar), ('Mantle', train),
            ('Right stole',lambda cut:stoles(cut,-1)), ('Left stole',lambda cut:stoles(cut,1)),
            ('Sleeve_R',lambda cut:sleeves(cut,True)), ('Sleeve_L',lambda cut:sleeves(cut,False))]:
        cut = Tailor()
        function(cut)
        obj = cut.finish(part,palette)
        if function is dress:
            gown = obj
    return gown
