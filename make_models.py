"""Makes the 3D models of Sticky Situation: the bomb, its parachute and what the plane gets. python make_models.py [--show] [name]

Metres, x to the right, y to the front, z up, the origin in the middle. A vertex has one of the 25 colours of a chart, no picture.
Writes models/<name>_<level>.npz; --show also draws them into models/<name>.png.
"""
import math, struct, sys
import numpy as np
from pathlib import Path

HERE = Path(__file__).parent
OUT = HERE / 'models'
# The chart: column, row -> name. The colours themselves are only for the pictures here, the game has its own.
CHART = dict(lightgrey=(0, 0), greygreen=(1, 0), brown=(2, 0), rust=(3, 0), teal=(4, 0), nearwhite=(0, 1), grey=(1, 1), green=(2, 1), slate=(3, 1),
             black=(4, 1), darkslate=(0, 2), bluegrey=(1, 2), brightgreen=(2, 2), blue=(3, 2), pink=(4, 2), charcoal=(0, 3), darkgreen=(1, 3),
             gold=(2, 3), plum=(3, 3), darkred=(4, 3), yellow=(0, 4), amber=(1, 4), white=(2, 4), sky=(3, 4), red=(4, 4))
LOOKS = dict(lightgrey='b9bab6', greygreen='7f8a78', brown='3f332b', rust='8a4a2c', teal='2f7a78', nearwhite='dcdcd8', grey='8a8a8a', green='3f7a3f',
             slate='4d5a66', black='1c1c1c', darkslate='2c343c', bluegrey='6c7c8c', brightgreen='58b04a', blue='2c4fa0', pink='c08a90', charcoal='2f2f31',
             darkgreen='34452f', gold='a5822f', plum='5a3550', darkred='6e1f1f', yellow='e3bd1f', amber='d98a1c', white='f2f2f0', sky='7fb4d8', red='c02a22')


class Mesh:
    def __init__(self):
        self.pos, self.nrm, self.col, self.tris = [], [], [], []

    def add(self, pos, nrm, tris, colour):
        k = len(self.pos)
        self.pos += [tuple(map(float, p)) for p in pos]
        self.nrm += [tuple(map(float, n)) for n in nrm]
        self.col += [CHART[colour]] * len(pos)
        self.tris += [(a + k, b + k, c + k) for a, b, c in tris]

    def face(self, pts, colour, want=None):    # a flat face with its corners in order; `want`: the side it shows
        p = np.array(pts, float)
        n = np.zeros(3)
        for i in range(len(p)): n += np.cross(p[i] - p[0], p[(i + 1) % len(p)] - p[0])
        if np.linalg.norm(n) < 1e-12: return
        n /= np.linalg.norm(n)
        if want is not None and n @ np.asarray(want, float) < 0: p, n = p[::-1], -n
        self.add(p, [n] * len(p), [(0, i, i + 1) for i in range(1, len(p) - 1)], colour)

    def arrays(self):
        return np.array(self.pos, np.float32), np.array(self.nrm, np.float32), np.array(self.col, np.int32), np.array(self.tris, np.int32)


def unit(v): return np.asarray(v, float) / np.linalg.norm(v)


def revolve(m, pts, segs):
    """Turns a line of (y, radius, colour up to the next point) around the y axis, front to back. An edge of more than 30 degrees stays sharp."""
    band = []
    for (y0, r0, c), (y1, r1, _) in zip(pts, pts[1:]):
        band.append(unit((r1 - r0, -(y1 - y0)))[::-1] if (y0, r0) != (y1, r1) else None)    # (out, along): along y the front is up
    # normal of a band going back (y falls): out = -dy, along = dr
    band = [unit((-(b[0] - a[0]), (b[1] - a[1]))) if (a[0], a[1]) != (b[0], b[1]) else np.array((1.0, 0.0)) for a, b in zip(pts, pts[1:])]
    ang = [2 * math.pi * k / segs for k in range(segs)]
    for i, ((y0, r0, c), (y1, r1, _)) in enumerate(zip(pts, pts[1:])):
        n0 = n1 = band[i]
        if i > 0 and band[i] @ band[i - 1] > math.cos(math.radians(30)): n0 = unit(band[i] + band[i - 1])
        if i + 1 < len(band) and band[i] @ band[i + 1] > math.cos(math.radians(30)): n1 = unit(band[i] + band[i + 1])
        pos, nrm, tris = [], [], []
        for (y, r, n) in ((y0, r0, n0), (y1, r1, n1)):
            for a in ang:
                pos.append((r * math.cos(a), y, r * math.sin(a)))
                nrm.append((n[0] * math.cos(a), n[1], n[0] * math.sin(a)))
        for k in range(segs):
            a, b, c2, d = k, (k + 1) % segs, segs + (k + 1) % segs, segs + k
            if r0 > 0: tris.append((a, b, c2) if r1 > 0 else (a, b, d))
            if r1 > 0: tris.append((a, c2, d) if r0 > 0 else (b, c2, d))
        m.add(pos, nrm, [facing(pos, nrm, t) for t in tris], c)


def facing(pos, nrm, t):    # the corners so that the face shows where its normals point
    a, b, c = (np.array(pos[i]) for i in t)
    n = sum(np.array(nrm[i]) for i in t)
    return t if np.cross(b - a, c - a) @ n >= 0 else (t[0], t[2], t[1])


def prism(m, base, lift, colour, side=None):    # a flat shape pushed along `lift`
    base, lift = np.array(base, float), np.array(lift, float)
    top, mid = base + lift, (base + lift / 2).mean(axis=0)
    m.face(base, colour, -lift)
    m.face(top, colour, lift)
    for i in range(len(base)):
        k = (i + 1) % len(base)
        q = [base[i], base[k], top[k], top[i]]
        m.face(q, side or colour, np.mean(q, axis=0) - mid)


def box(m, lo, hi, colour):
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    prism(m, [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)], (0, 0, z1 - z0), colour)


def spin(p, a):    # around the y axis
    x, y, z = p
    return (x * math.cos(a) - z * math.sin(a), y, x * math.sin(a) + z * math.cos(a))


def bolt(m, at, out, size, colour, sides=6):    # the head of a screw
    out = unit(out)
    u = unit(np.cross(out, (0, 1, 0) if abs(out[1]) < 0.9 else (1, 0, 0)))
    v = np.cross(out, u)
    ring = lambda r, h: [np.array(at) + out * h + (u * math.cos(2 * math.pi * k / sides) + v * math.sin(2 * math.pi * k / sides)) * r for k in range(sides)]
    a, b = ring(size, -0.002), ring(size * 0.8, size * 0.7)
    m.face(b, colour, out)
    for k in range(sides):
        q = [a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]]
        m.face(q, colour, np.mean(q, axis=0) - np.array(at))


def tube(m, line, r, colour, sides=8, cap=True):    # a pipe along a line of points
    line = [np.array(p, float) for p in line]
    rings = []
    for i, p in enumerate(line):
        d = unit(line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)])
        u = unit(np.cross(d, (0, 0, 1) if abs(d[2]) < 0.9 else (1, 0, 0)))
        v = np.cross(d, u)
        rings.append((p, [u * math.cos(2 * math.pi * k / sides) + v * math.sin(2 * math.pi * k / sides) for k in range(sides)], d))
    for (p, a, _), (q, b, _) in zip(rings, rings[1:]):
        pos = [p + r * n for n in a] + [q + r * n for n in b]
        nrm = a + b
        tris = []
        for k in range(sides):
            e, f, g, h = k, (k + 1) % sides, sides + (k + 1) % sides, sides + k
            tris += [facing(pos, nrm, (e, f, g)), facing(pos, nrm, (e, g, h))]
        m.add(pos, nrm, tris, colour)
    if cap:
        for (p, a, d), s in ((rings[0], -1), (rings[-1], 1)): m.face([p + r * n for n in a], colour, d * s)


# Shapes that lie on a surface: (around, along y) in metres, cut small enough to follow it.
def split(tris, longest, ways=1):    # ways: 1 = only the way around has to be short, 2 = both
    out, todo = [], list(tris)
    while todo:
        t = todo.pop()
        e = [math.dist(t[i][:ways], t[(i + 1) % 3][:ways]) for i in range(3)]
        k = max(range(3), key=lambda i: e[i])
        if e[k] <= longest: out.append(t); continue
        a, b, c = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
        mid = tuple((p + q) / 2 for p, q in zip(a, b))
        todo += [(a, mid, c), (mid, b, c)]
    return out


def drape(m, shapes, put, lift, colour, longest, ways=2):
    """Puts flat triangles on any surface: put(around, along y) is a point of it."""
    pos, nrm, tris, e = [], [], [], 0.02
    for t in split(shapes, longest, ways):
        i = len(pos)
        for u, v in t:
            n = unit(np.cross(put(u, v + e) - put(u, v - e), put(u + e, v) - put(u - e, v)))
            pos.append(put(u, v) + n * lift)
            nrm.append(n)
        tris.append(facing(pos, nrm, (i, i + 1, i + 2)))
    m.add(pos, nrm, tris, colour)


def lay(m, shapes, radius, at, y, lift, colour, longest=0.12):
    """The same on a body of revolution: `radius` is a number or a function of y, `at` the angle where the middle of the shapes lies."""
    r = radius if callable(radius) else (lambda _: radius)
    def put(s, l):
        a = at + s / r(y + l)
        return np.array((r(y + l) * math.cos(a), y + l, r(y + l) * math.sin(a)))
    drape(m, shapes, put, lift, colour, longest, 1)


def fan(pts): return [(pts[0], pts[i], pts[i + 1]) for i in range(1, len(pts) - 1)]
def ring_part(r0, r1, a0, a1, n):
    out = []
    for k in range(n):
        a, b = a0 + (a1 - a0) * k / n, a0 + (a1 - a0) * (k + 1) / n
        p = lambda r, t: (r * math.cos(t), r * math.sin(t))
        if r0 > 0: out += [(p(r0, a), p(r1, a), p(r1, b)), (p(r0, a), p(r1, b), p(r0, b))]
        else: out.append(((0.0, 0.0), p(r1, a), p(r1, b)))
    return out


def trefoil(draw, size, lift, n=36, down=-90):    # the sign for radiation; draw(shapes, lift, colour), `down`: where one of the three blades points
    r = size / 6.4
    draw(ring_part(0, size, 0, 2 * math.pi, n), lift, 'black')
    draw(ring_part(0, size * 0.93, 0, 2 * math.pi, n), 2 * lift, 'yellow')
    draw(ring_part(0, r, 0, 2 * math.pi, max(8, n // 2)), 3 * lift, 'black')
    for k in range(3):
        a = math.radians(down + 120 * k)
        draw(ring_part(1.5 * r, 5 * r, a - math.pi / 6, a + math.pi / 6, max(3, n // 6)), 3 * lift, 'black')


W = 0.62
STROKES = {
    'S': [[(W, 1), (0, 1), (0, .5), (W, .5), (W, 0), (0, 0)]], 'T': [[(0, 1), (W, 1)], [(W / 2, 1), (W / 2, 0)]], 'I': [[(W / 2, 0), (W / 2, 1)]],
    'C': [[(W, 1), (0, 1), (0, 0), (W, 0)]], 'K': [[(0, 0), (0, 1)], [(W, 1), (.12, .5), (W, 0)]], 'Y': [[(0, 1), (W / 2, .5), (W, 1)], [(W / 2, .5), (W / 2, 0)]],
    'U': [[(0, 1), (0, 0), (W, 0), (W, 1)]], 'A': [[(0, 0), (0, .72), (.17, 1), (W - .17, 1), (W, .72), (W, 0)], [(0, .42), (W, .42)]], 'O': [[(0, 0), (0, 1), (W, 1), (W, 0), (0, 0)]],
    'N': [[(0, 0), (0, 1), (W, 0), (W, 1)]], 'P': [[(0, 0), (0, 1), (W, 1), (W, .48), (0, .48)]],
    'B': [[(0, 0), (0, 1), (.46, 1), (W, .87), (W, .63), (.46, .5), (W, .37), (W, .13), (.46, 0), (0, 0)], [(0, .5), (.46, .5)]],
    '2': [[(0, 1), (W, 1), (W, .5), (0, .5), (0, 0), (W, 0)]], '1': [[(.12, .82), (W / 2, 1), (W / 2, 0)]], '-': [[(.08, .5), (W - .08, .5)]], ' ': []}


def text(words, height, thick=0.17):
    """Triangles of a line of letters, its middle at (0, 0): reads along +first, up is +second."""
    out, x = [], 0.0
    for c in words:
        for line in STROKES[c]:
            for a, b in zip(line, line[1:]):
                a, b = np.array(a, float), np.array(b, float)
                d = unit(b - a)
                n = np.array((-d[1], d[0])) * thick / 2
                a, b = a - d * thick / 2, b + d * thick / 2
                out += fan([tuple(p + (x, 0)) for p in (a + n, b + n, b - n, a - n)])
        x += (W if c not in 'I1' else W * 0.75) + 0.34
    x -= 0.34
    return [tuple(((p[0] - x / 2) * height, (p[1] - 0.5) * height) for p in t) for t in out]


def on_side(tris, right):    # letters that read along the body: on both sides they stand upright, the plane flies to +y
    s = 1 if right else -1
    return [tuple((p[1], s * p[0]) if right else (-p[1], s * p[0]) for p in t) for t in tris]


# The bomb ------------------------------------------------------------------------------------------
R, NOSE, TAIL = 1.05, 4.0, -4.0


def outline(y):    # the radius of the body at y
    if y > 1.9: return R * math.sqrt(max(0.0, 1 - ((y - 1.9) / (NOSE - 1.9)) ** 2.3))
    if y > -0.9: return R
    u = min(1.0, (-0.9 - y) / 2.0)
    return R - (R - 0.50) * (u * u * (3 - 2 * u) * 0.55 + u * 0.45)


def wear(m, detail):    # it has seen a depot or two: the paint is chipped at the seams and at the nose, and oil has run back from the screws
    rng, lift, few = np.random.default_rng(21), (0.005, 0.014)[detail], (1, 2)[detail]
    def chip(a, y, size, colour):
        corners = [2 * math.pi * (k + rng.uniform(-0.3, 0.3)) / 7 for k in range(7)]
        lay(m, fan([(size * rng.uniform(0.45, 1.2) * math.cos(t), 1.5 * size * rng.uniform(0.45, 1.2) * math.sin(t)) for t in corners]), outline, a, y, lift, colour)
    for y, count, spread in (3.45, 34, 0.09), (1.9, 26, 0.06), (0.95, 20, 0.05), (-0.9, 26, 0.06), (3.0, 16, 0.25), (-1.8, 16, 0.5):
        for k in range(count // few):
            a, at, size = rng.uniform(0, 2 * math.pi), y + rng.normal(0, spread), rng.uniform(0.012, 0.05)
            chip(a, at, 1.35 * size, 'black'); chip(a, at, size, 'grey' if rng.random() < 0.75 else 'lightgrey')
    for y, count in (1.88, 16), (0.93, 14), (-0.92, 20):
        for k in range(count // few):
            a, long, wide = rng.uniform(0, 2 * math.pi), rng.uniform(0.2, 0.85), rng.uniform(0.008, 0.026)
            for i in range(5):    # in five pieces, so it follows the taper of the tail, and thinner from one to the next
                p, q = wide * (1 - i / 5), wide * (1 - (i + 1) / 5)
                lay(m, fan([(-p, 0), (p, 0), (q, -long / 5), (-q, -long / 5)]), outline, a, y - i * long / 5, lift, 'black')


def bomb(detail):    # detail: 0 near ... 3 far away
    m = Mesh()
    segs, step = (72, 40, 20, 10)[detail], (14, 9, 5, 3)[detail]
    skin, groove = 'darkgreen', 'black'
    pts = []
    def go(y, colour): pts.append((y, outline(y), colour))
    def seam(y, colour):    # a groove around the body
        if detail < 2: pts.extend([(y + 0.02, outline(y + 0.02), groove), (y + 0.014, outline(y) - 0.016, groove), (y - 0.014, outline(y) - 0.016, groove), (y - 0.02, outline(y - 0.02), colour)])
        else: go(y, colour)
    for k in range(step):    # the nose: red up to 3.45, then the skin and a yellow band
        go(NOSE - (NOSE - 3.45) * (k / step) ** 1.6, 'red')
    seam(3.45, skin)
    for k in range(1, max(2, step // 3)): go(3.45 - 0.85 * k / max(2, step // 3), skin)
    go(2.60, 'yellow'); go(2.38, skin); go(2.14, skin)
    seam(1.9, skin)
    seam(0.95, skin)
    go(-0.52, skin)
    seam(-0.9, skin)
    n = max(3, step // 2)
    for k in range(1, n): go(-0.9 - 1.95 * k / n, skin)
    seam(-2.88, 'charcoal')
    pts += [(-3.72, 0.50, 'charcoal'), (-3.72, 0.40, 'black'), (-3.60, 0.36, 'black'), (-3.60, 0.0, 'black')]
    revolve(m, pts, segs)
    # The tail: four fins in an X and a ring around them.
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        t = 0.035 if detail < 2 else 0.05
        fin = [(0.62, -1.95), (1.06, -2.72), (1.06, -3.72), (0.42, -3.72), (0.42, -2.6)]
        prism(m, [spin((r, y, -t), a) for r, y in fin], np.array(spin((0, 0, 2 * t), a)) - np.array(spin((0, 0, 0), a)), 'charcoal')
        if detail < 1:
            for r, y in ((0.70, -2.35), (0.80, -2.6), (0.92, -2.85), (0.92, -3.15), (0.92, -3.45)):
                for s in (-1, 1): bolt(m, spin((r, y, s * t), a), np.array(spin((0, 0, s), a)), 0.022, 'grey')
    revolve(m, [(-2.86, 1.075, 'yellow'), (-3.08, 1.075, 'charcoal'), (-3.84, 1.075, 'charcoal'), (-3.84, 1.025, 'black'), (-2.86, 1.025, 'yellow'), (-2.86, 1.075, 'yellow')], segs)
    # Stripes against careless loaders around the rear of the body.
    if detail < 3:
        wide, tall, count, lift = 2 * math.pi * R, 0.34, 22, (0.004, 0.012, 0.03)[detail]
        revolve(m, [(-0.53, R + lift, 'yellow'), (-0.53 - tall, R + lift, 'yellow')], segs)
        for k in range(count):
            s, w = wide * k / count, wide / count / 2
            lay(m, fan([(s, 0), (s + w, 0), (s + w + tall * 0.7, tall), (s + tall * 0.7, tall)]), R, 0, -0.53 - tall, 2 * lift, 'black')
    # Signs and letters: one of each on both sides, a sign below as well, for that is what one sees from the ground.
    lift = (0.004, 0.012, 0.03, 0.05)[detail]
    if detail < 3:
        for a, y, size in ((0, 1.43, 0.41), (math.pi, 1.43, 0.41), (-math.pi / 2, 0.22, 0.60)):
            trefoil(lambda shapes, l, c: lay(m, shapes, R, a, y, l, c), size, lift, (40, 24, 14)[detail])
    if detail < 2:
        for right in (True, False):
            a = 0 if right else math.pi
            for words, tall, thick, below, y in ('BP-21', 0.30, 0.17, 0, 0.22), ('STICKY', 0.24, 0.2, 0.43, 0.22), ('SITUATION', 0.24, 0.2, 0.77, 0.56):
                lay(m, [tuple((p[0] - below * (1 if right else -1), p[1]) for p in t) for t in on_side(text(words, tall, thick), right)], R, a, y, lift, 'white')
    if detail < 2: wear(m, detail)
    if detail < 2:
        for y, n in ((1.9, 24), (0.95, 24), (-0.9, 24)):    # screws along the seams
            for k in range(n):
                for s in (-0.075, 0.075) if detail < 1 else ():
                    a = 2 * math.pi * (k + 0.5) / n
                    r = outline(y + s)
                    bolt(m, (r * math.cos(a), y + s, r * math.sin(a)), (math.cos(a), 0, math.sin(a)), 0.02, 'grey')
        # On top: what it hangs on, and a pipe for the cables.
        for y in (0.75, -0.25):
            box(m, (-0.13, y - 0.16, R - 0.03), (0.13, y + 0.16, R + 0.07), 'charcoal')
            for x in (-0.09, 0.09): box(m, (x - 0.03, y - 0.10, R + 0.07), (x + 0.03, y + 0.10, R + 0.21), 'grey')
        spine = [(0.24, y, math.sqrt(max(0, (outline(y) + 0.03) ** 2 - 0.24 ** 2))) for y in np.linspace(1.7, -2.7, 12 if detail < 1 else 7)]
        tube(m, spine, 0.035, 'charcoal', 8 if detail < 1 else 5)
        # At the nose: four feelers that tell it how high it is.
        for k in range(4):
            a = math.pi / 4 + k * math.pi / 2
            r = outline(3.1)
            tube(m, [spin((r - 0.03, 3.1, 0), a), spin((r + 0.16, 3.22, 0), a), spin((r + 0.18, 4.05, 0), a)], 0.017, 'grey', 6 if detail < 1 else 4)
        # Two hatches.
        if detail < 1:
            for a in (math.radians(38), math.radians(142)):
                lay(m, fan([(-0.21, -0.17), (0.21, -0.17), (0.21, 0.17), (-0.21, 0.17)]), R, a, -0.2, 0.012, 'greygreen')
                for s in (-0.17, 0.17):
                    for l in (-0.13, 0.13): bolt(m, (((R + 0.012) * math.cos(a + s / R)), -0.2 + l, (R + 0.012) * math.sin(a + s / R)), (math.cos(a), 0, math.sin(a)), 0.014, 'black')
    return m


# The parachute --------------------------------------------------------------------------------------
# It brakes the bomb, so that the plane gets away and the bomb comes down steeply, between the houses. Rings of cloth with gaps between them, as
# on real bombs. The origin is where its lines meet, at the tail of the bomb, so it opens from there when the game draws it larger and larger.
def chute(detail):    # detail: 0 near ... 3 far away
    m = Mesh()
    gores, across, wide, tall, skirt = 16, (6, 3, 2, 1)[detail], 5.6, 4.4, -11.5
    def at(a, u, out=0.0):    # a: around, in gores; u: 0 = edge, 1 = top. The cloth stands out between the lines, and its edge is drawn up there
        s, q = abs(math.sin(math.pi * a)), math.radians(84) * u
        r = wide * math.cos(q) * (1 + 0.07 * s * (1 - u)) + out * math.cos(q)
        return np.array((r * math.cos(2 * math.pi * a / gores), skirt - tall * math.sin(q) - 0.35 * s * (1 - u) ** 4 - out * math.sin(q), r * math.sin(2 * math.pi * a / gores)))
    def across_and_up(a, u): return at(a + 1e-3, u) - at(a - 1e-3, u), at(a, min(1, u + 1e-3)) - at(a, max(0, u - 1e-3))
    rings = 9 if detail < 3 else 1
    for ring in range(rings):
        u0, u1 = ring / rings, (ring + (0.87 if detail < 3 else 1)) / rings
        rows = (2, 1, 1, 4)[detail]
        for g in range(gores):
            colour = 'amber' if g % 2 else 'nearwhite'
            for side in (1, -1):    # the outside and the inside
                pos, nrm, tris = [], [], []
                for i in range(rows + 1):
                    for k in range(across + 1):
                        a, u = g + min(max(k / across, 1e-3), 1 - 1e-3), u0 + (u1 - u0) * i / rows
                        e, f = across_and_up(a, u)
                        n = np.cross(e, f)
                        n = unit(n if n @ np.array((math.cos(2 * math.pi * a / gores), -0.5, math.sin(2 * math.pi * a / gores))) > 0 else -n)
                        pos.append(at(a, u, 0.0 if side > 0 else -0.03)); nrm.append(side * n)
                for i in range(rows):
                    for k in range(across):
                        c = i * (across + 1) + k
                        tris += [facing(pos, nrm, (c, c + 1, c + across + 2)), facing(pos, nrm, (c, c + across + 2, c + across + 1))]
                m.add(pos, nrm, tris, colour)
    if detail < 3:
        for g in range(0, gores, 1 if detail < 2 else 2):
            end = at(g, 0)
            tube(m, [(0.3 * end[0] / wide, 0.0, 0.3 * end[2] / wide), end], (0.04, 0.05, 0.07)[detail], 'nearwhite', (6, 4, 3)[detail], False)
    revolve(m, [(0.35, 0.0, 'charcoal'), (0.35, 0.33, 'charcoal'), (-0.12, 0.33, 'charcoal'), (-0.12, 0.0, 'charcoal')], (24, 16, 10, 6)[detail])
    return m


# The plane -----------------------------------------------------------------------------------------
# What the game's Böttcher 020 gets: letters, signs, a striped band and an open bomb bay. All of it is one model that hangs on the plane; the plane
# itself stays the game's. HULL is its skin: centimetres from the line z = -3.8, one row for every 15 degrees from below to above, at HULL_Y.
HULL_Y = (-14, -12, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28)
HULL = ((305, 336, 394, 394, 413, 394, 391, 376, 370, 365, 357, 351, 344),
        (299, 330, 453, 407, 407, 407, 405, 381, 364, 359, 354, 347, 338),
        (303, 337, 444, 448, 448, 448, 445, 415, 356, 349, 343, 336, 325),
        (316, 343, 465, 467, 467, 466, 462, 436, 347, 340, 334, 326, 314),
        (314, 335, 471, 381, 462, 435, 464, 384, 337, 333, 326, 317, 304),
        (319, 337, 341, 340, 339, 339, 339, 336, 332, 326, 318, 308, 294),
        (310, 321, 341, 341, 340, 338, 337, 335, 332, 327, 318, 307, 291),
        (307, 318, 346, 349, 352, 352, 350, 346, 343, 338, 328, 318, 300),
        (309, 318, 350, 356, 361, 363, 362, 361, 360, 353, 345, 337, 317),
        (316, 323, 356, 369, 377, 382, 384, 384, 382, 378, 372, 363, 347),
        (320, 324, 359, 375, 388, 395, 399, 399, 399, 396, 393, 387, 375),
        (320, 322, 359, 375, 390, 400, 404, 406, 407, 405, 404, 401, 392),
        (321, 321, 360, 378, 393, 404, 409, 411, 412, 414, 411, 409, 398))
BAY, BELLY = (4.5, 14.5), -7.72    # the bomb bay along y, and the height of the flat belly there


def skin(at, y):    # the hull for drape: the way around starts at the angle `at` (0 = right, 90 degrees = up), the way along at y
    def put(s, l):
        a = at + s / 3.5
        r = np.interp(math.degrees(math.asin(math.sin(a))), range(-90, 91, 15), [np.interp(y + l, HULL_Y, row) for row in HULL]) / 100
        return np.array((r * math.cos(a), y + l, r * math.sin(a) - 3.8))
    return put


def fin(side):    # its fin around y = -30, z = 4, side: 1 = right, -1 = left; the way around goes up on the right and down on the left, as on the hull
    def put(s, l):
        u = s * side
        return np.array((side * (0.1937 + 0.0293 * l + 0.0019 * u - 0.0079 * l * l - 0.0114 * l * u - 0.0043 * u * u), l - 30, u + 4))
    return put


def plane(detail):    # detail: 0 near ... 3 far away
    m = Mesh()
    lift, long, n = (0.02, 0.04, 0.09, 0.18)[detail], (0.5, 0.9, 1.6, 2.5)[detail], (40, 28, 18, 12)[detail]
    on = lambda put: lambda shapes, l, c: drape(m, shapes, put, l, c, long)
    for right in (True, False):
        side, up = (1, math.radians(31)) if right else (-1, math.radians(149))
        drape(m, on_side(text('STICKY SITUATION', 1.25, 0.2), right), skin(up, 17.6), lift + 0.02, 'yellow', long)
        trefoil(on(fin(side)), 2.2, lift + 0.01, n, 180 if right else 0)
    trefoil(on(skin(-math.pi / 2, 23.0)), 1.7, lift, n)
    # A striped band around the tail.
    wide, tall, count = 2 * math.pi * 3.5, 1.2, 14
    band = skin(0, -13.7)
    drape(m, fan([(0, 0), (wide, 0), (wide, tall), (0, tall)]), band, lift + 0.02, 'yellow', long)
    for k in range(count):
        s, w = wide * k / count, wide / count / 2
        drape(m, fan([(s, 0), (s + w, 0), (s + w + tall * 0.7, tall), (s + tall * 0.7, tall)]), band, 2 * lift + 0.02, 'black', long)
    # The bomb bay: a dark opening in a frame, two doors that hang open, and the beam that holds the bomb.
    y0, y1, wall = *BAY, 1.5
    box(m, (-wall, y0, BELLY - 0.08), (wall, y1, BELLY + 0.2), 'black')
    for s in (-1, 1):
        box(m, (s * wall - 0.07, y0 - 0.14, BELLY - 0.14), (s * wall + 0.07, y1 + 0.14, BELLY + 0.2), 'charcoal')
        box(m, (-wall, (y0, y1)[s > 0] - 0.07, BELLY - 0.14), (wall, (y0, y1)[s > 0] + 0.07, BELLY + 0.2), 'charcoal')
        a = math.radians(15)
        down, out = np.array((s * math.sin(a), 0, -math.cos(a))), np.array((s * math.cos(a), 0, math.sin(a)))
        hinge = np.array((s * (wall + 0.02), 0, BELLY - 0.1))
        leaf = lambda d0, d1, l0, l1: [hinge + down * d + (0, l, 0) for d, l in ((d0, l0), (d1, l0), (d1, l1), (d0, l1))]
        prism(m, leaf(0, 1.45, y0 + 0.05, y1 - 0.05), out * 0.07, 'darkgreen')
        prism(m, leaf(0.02, 1.43, y0 + 0.07, y1 - 0.07), out * -0.02, 'grey')
        if detail < 3:
            prism(m, leaf(1.25, 1.45, y0 + 0.05, y1 - 0.05), out * -0.04, 'yellow')
            for k in range(20): prism(m, leaf(1.24, 1.455, y0 + 0.05 + k * 0.495, y0 + 0.30 + k * 0.495), out * -0.05, 'black')
        if detail < 2:
            for k in range(9): prism(m, leaf(0.05, 1.22, y0 + 0.5 + k * 1.12, y0 + 0.62 + k * 1.12), out * -0.12, 'lightgrey')
            prism(m, leaf(0.55, 0.65, y0 + 0.1, y1 - 0.1), out * -0.09, 'lightgrey')
            for y in (y0 + 1.2, (y0 + y1) / 2, y1 - 1.2):    # what opens the door
                tube(m, [(s * 1.2, y, BELLY - 0.08), tuple(hinge + down * 0.8 + (0, y, 0) - out * 0.05)], 0.045, 'nearwhite', 8 if detail < 1 else 5)
    box(m, (-0.32, 7.0, BELLY - 0.30), (0.32, 12.2, BELLY), 'grey')
    if detail < 2:
        for y in (10.25, 9.25):    # hooks and struts over the bomb's two eyes
            box(m, (-0.05, y - 0.12, BELLY - 0.42), (0.05, y + 0.12, BELLY - 0.30), 'amber')
        for y in (10.9, 8.4):
            for s in (-1, 1): tube(m, [(s * 0.25, y, BELLY - 0.28), (s * 0.62, y, BELLY - 0.52)], 0.05, 'nearwhite', 8 if detail < 1 else 5)
    return m


# Pictures ------------------------------------------------------------------------------------------
def show(meshes, path, views, size=(900, 560), back=(0.62, 0.72, 0.82)):
    """Draws every mesh from every view (yaw, pitch, distance) into one picture."""
    import moderngl
    from PIL import Image
    g = moderngl.create_standalone_context()
    g.enable(moderngl.DEPTH_TEST | moderngl.CULL_FACE)
    prog = g.program(vertex_shader='''#version 330
        uniform mat4 M; in vec3 p; in vec3 n; in vec3 c; out vec3 N; out vec3 C; out vec3 P; void main() { gl_Position = M * vec4(p, 1); N = n; C = c; P = p; }''',
        fragment_shader='''#version 330
        uniform vec3 eye; in vec3 N; in vec3 C; in vec3 P; out vec4 f; void main() { vec3 n = normalize(N), l = normalize(vec3(.5, .35, .8)), v = normalize(eye - P), h = normalize(l + v);
        float d = max(dot(n, l), 0.) * .85 + .30 + .10 * n.z; f = vec4(pow(pow(C, vec3(2.2)) * d + .10 * pow(max(dot(n, h), 0.), 40.), vec3(1 / 2.2)), 1); }''')
    w, h = size
    sheet = Image.new('RGB', (w * len(views), h * len(meshes)))
    fbo = g.framebuffer([g.renderbuffer(size, 4, 8)], g.depth_renderbuffer(size, 8))
    flat = g.framebuffer([g.renderbuffer(size, 4)])
    rgb = {CHART[k]: [int(v[i:i + 2], 16) / 255 for i in (0, 2, 4)] for k, v in LOOKS.items()}
    for row, m in enumerate(meshes):
        p, n, c, t = m.arrays()
        data = np.concatenate([p, n, np.array([rgb[tuple(x)] for x in c.tolist()], np.float32)], 1)[t.reshape(-1)]
        vao = g.vertex_array(prog, [(g.buffer(data.astype('f4').tobytes()), '3f 3f 3f', 'p', 'n', 'c')])
        for col, (yaw, pitch, dist) in enumerate(views):
            y, q = math.radians(yaw), math.radians(pitch)
            eye = np.array((math.cos(y) * math.cos(q), math.sin(y) * math.cos(q), math.sin(q))) * dist
            f = -unit(eye); s = unit(np.cross(f, (0, 0, 1))); u = np.cross(s, f)
            view = np.eye(4); view[0, :3], view[1, :3], view[2, :3] = s, u, -f; view[:3, 3] = -view[:3, :3] @ eye
            z0, z1, k = 0.1, 500.0, 1 / math.tan(math.radians(32) / 2)
            proj = np.array([[k * h / w, 0, 0, 0], [0, k, 0, 0], [0, 0, -(z1 + z0) / (z1 - z0), -2 * z1 * z0 / (z1 - z0)], [0, 0, -1, 0]])
            prog['M'].write((proj @ view).T.astype('f4').tobytes()); prog['eye'].value = tuple(eye)
            fbo.use(); fbo.clear(*back); vao.render()
            g.copy_framebuffer(flat, fbo)
            sheet.paste(Image.frombytes('RGB', size, flat.read(components=3, alignment=1)).transpose(Image.FLIP_TOP_BOTTOM), (w * col, h * row))
    path.parent.mkdir(exist_ok=True)
    sheet.save(path)


# The game's files ----------------------------------------------------------------------------------
# A model is a drawable (.zdr) and an entry in a list of models (.ztyp). Both are made from those of a small prop of the game, a camera that comes
# with a chart of 25 colours: its shaders stay, the mesh and everything that says how large it is are ours. How the files are built is described by
# VISE (scripts/stream-prop, MIT License, copyright (c) letilav0 and contributors); this also sets the area and the box of every part, which the
# game uses to leave out what is too small to see.
SYS, GFX = 0x50000000, 0x60000000
CAMERA, CAMERA_SYS, FLAGS = 'prop_am_camera_action_01a', 0x5DA0, (0x5DAB, 0x11D71)    # the prop, the length of its first half, and its two flags
LIST_FLAGS = (0x000B0000, 0x00000003)
DIFFUSE, SPECULAR = 0xC8E8C282, 0xC6F46E79


def joaat(t, lower=True):
    h = 0
    for c in (t.lower() if lower else t).encode():
        h = (h + c) & 0xFFFFFFFF; h = (h + (h << 10)) & 0xFFFFFFFF; h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF; h ^= h >> 11
    return (h + (h << 15)) & 0xFFFFFFFF


def mm3(t):    # the 64 bits by which the game knows a model: MurmurHash3 x64-128 without a seed, the lower half
    M = (1 << 64) - 1
    rot = lambda x, r: ((x << r) | (x >> (64 - r))) & M
    def mix(k):
        k ^= k >> 33; k = k * 0xFF51AFD7ED558CCD & M; k ^= k >> 33; k = k * 0xC4CEB9FE1A85EC53 & M
        return k ^ (k >> 33)
    d, a, b, c1, c2 = t.lower().encode(), 0, 0, 0x87C37B91114253D5, 0x4CF5AD432745937F
    n = len(d) // 16
    for i in range(n):
        k, q = (int.from_bytes(d[i * 16 + j:i * 16 + j + 8], 'little') for j in (0, 8))
        a ^= rot(k * c1 & M, 31) * c2 & M; a = ((rot(a, 27) + b) * 5 + 0x52DCE729) & M
        b ^= rot(q * c2 & M, 33) * c1 & M; b = ((rot(b, 31) + a) * 5 + 0x38495AB5) & M
    r = d[n * 16:]
    if len(r) > 8: b ^= rot(int.from_bytes(r[8:], 'little') * c2 & M, 33) * c1 & M
    if r: a ^= rot(int.from_bytes(r[:8], 'little') * c1 & M, 31) * c2 & M
    a ^= len(d); b ^= len(d); a = (a + b) & M; b = (b + a) & M; a, b = mix(a), mix(b)
    return (a + b) & M


def resource(system, graphics, flags):
    pad = lambda s: bytes(s) + bytes(-len(s) % (0x10000 if len(s) > 0x10000 else 16))
    system, graphics = pad(system), pad(graphics)
    return struct.pack('<4I', 0x38435352, 0x1F00 | (flags[0] & 15) << 4 | flags[1] & 15, flags[0] & 0x8000000F | len(system), flags[1] & 15 | len(graphics)) + system + graphics


def pack_corners(old, slots, m):    # old: the first 128 bytes of the camera's, which say what a corner is made of
    pos, nrm, col, _ = m
    n, at, where = len(pos), 128, {}
    for k, off, size, enc in sorted(slots, key=lambda s: s[1]): where[k] = at; at += n * size
    out = bytearray(at)
    out[:128] = old
    lo, hi, bits = pos.min(0).astype('f8'), pos.max(0).astype('f8'), np.array((16, 24, 24))    # x in 16 bits, y and z in 24
    step = np.where(hi > lo, (hi - lo) / (2.0 ** bits - 1), 1e-9)
    q = np.rint((pos - lo) / step).astype(np.uint64)
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    uv_scale = struct.unpack_from('<f', old, 124)[0] or 4.0
    for k, off, size, enc in slots:
        if k == 0: a = (z << np.uint64(8) | y & np.uint64(255) | (y >> np.uint64(8)) << np.uint64(32) | x << np.uint64(48)).astype('<u8')
        elif k == 4:
            v = nrm / np.abs(nrm).sum(1, keepdims=True)
            u, w = v[:, 0].copy(), v[:, 1].copy()
            under = v[:, 2] < 0
            u[under], w[under] = ((1 - np.abs(v[:, 1])) * np.where(v[:, 0] >= 0, 1, -1))[under], ((1 - np.abs(v[:, 0])) * np.where(v[:, 1] >= 0, 1, -1))[under]
            bits10 = lambda t: np.clip(np.rint((t * .5 + .5) * 1023), 0, 1023).astype(np.uint32)
            a = (bits10(u) | bits10(w) << np.uint32(10) | np.uint32(0x800 << 20)).astype('<u4')
        elif k == 28:
            uv = (col + .5) / 5
            a = uv.astype('<f4') if enc == 16 else np.rint(uv / uv_scale * 32767).astype('<i2')
        elif enc == 28: a = np.tile(np.array((255, 255, 2, 255), 'u1'), (n, 1))
        else: raise SystemExit(f'the camera has changed: part {k} of a corner')
        b = a.tobytes()
        assert len(b) == n * size
        out[where[k]:where[k] + len(b)] = b
    was = {off: k for k, off, size, enc in slots}
    for i in range(0, 92, 4):
        w = struct.unpack_from('<I', old, i)[0]
        if w: struct.pack_into('<I', out, i, where[was[w >> 7]] << 7 | w & 127)
    struct.pack_into('<3f', out, 96, *lo[::-1])
    struct.pack_into('<I', out, 108, 0)
    struct.pack_into('<3f', out, 112, *step[::-1])
    return bytes(out), where


def pack_faces(m):    # in groups of up to 128 corners and 128 faces, each with the ball it fits in
    pos, tris = m[0].astype('f8'), m[3]
    groups, own, faces = [], {}, []
    for t in tris.tolist():
        if faces and (len(faces) == 128 or len(own) + len({c for c in t if c not in own}) > 128): groups.append((list(own), faces)); own, faces = {}, []
        faces.append([own.setdefault(c, len(own)) for c in t])
    groups.append((list(own), faces))
    refs, count = sum(len(g[0]) for g in groups), len(tris)
    assert len(groups) < 2048 and refs < 65536 and count < 65536, 'too much for one model'
    head, words, corners, r0, t0 = bytearray(struct.pack('<3I', 0x80000000 | len(groups), count, refs)), [], [], 0, 0
    for i, (own, faces) in enumerate(groups):
        p = pos[own]
        cell = np.floor((p.min(0) + p.max(0)) / 2 * 16).astype(int)
        radius = np.linalg.norm(p - (cell + .5) / 16, axis=1).max() + math.sqrt(3) / 32
        half = int(np.float16(radius).view('u2')); half += float(np.float16(radius)) < radius
        c = [int(v) + 2048 & 0xFFF for v in cell]
        head += struct.pack('<4I', len(own) - 1 | len(faces) - 1 << 7 | half << 16, r0 | t0 << 16, c[0] | c[1] << 12, c[2])
        words += [a | b << 7 | d << 14 | i << 21 for a, b, d in faces]; corners += own
        r0 += len(own); t0 += len(faces)
    out = bytes(head) + np.array(words, '<u4').tobytes() + np.array(corners, '<u2').tobytes()
    return out + bytes(-len(out) % 4), len(groups), count, refs


def drawable(levels, dist, folder):
    d = (folder / 'camera.dr').read_bytes()
    s, g = bytearray(d[:CAMERA_SYS]), d[CAMERA_SYS:]
    u16, u32, u64 = (lambda o, f=f: struct.unpack_from(f, s, o)[0] for f in ('<H', '<I', '<Q'))
    at = lambda o: u64(o) - SYS
    put = lambda f, o, *v: struct.pack_into(f, s, o, *v)
    fresh, old = {}, {}
    lists = at(0xB0)    # the area of every part, then three lists of what belongs together, then the box of every part
    areas, boxes, part = at(lists), at(lists + 64), 0
    for level in range(4):
        model = at(at(at(80 + 8 * level)))
        assert u16(at(80 + 8 * level) + 8) == 1
        mesh = levels[min(level, len(levels) - 1)]
        middle = (mesh[0].min(0) + mesh[0].max(0)) / 2
        nothing = (np.tile(middle, (3, 1)), np.tile(np.array((0, 1, 0), 'f4'), (3, 1)), mesh[2][:3], np.array(((0, 1, 2),)))
        sizes = []
        for k in range(u16(model + 16)):
            geo, shader = at(at(model + 8) + 8 * k), u16(at(model + 32) + 2 * k)
            m = mesh if shader == 0 else nothing    # the other two are its lens and its label
            vb = at(geo + 8); fmt, desc = at(vb + 64), at(geo + 64); ib = at(desc)
            slots = [(i, u32(fmt + 4 * i), s[fmt + 0xD0 + i], s[fmt + 0x104 + i]) for i in range(52) if s[fmt + 0xD0 + i]]
            v0, i0 = u64(vb + 24) - GFX, u64(ib + 24) - GFX
            if shader == 0: corners, where = pack_corners(g[v0:v0 + 128], slots, m)
            else:    # nothing to see: three corners in one place, in the way this part has them
                corners, where = bytearray(g[v0:v0 + 128]), {}
                for i, off, size, enc in sorted(slots, key=lambda q: q[1]): where[i] = len(corners); corners += g[v0 + off:v0 + off + size] * 3
                was = {off: i for i, off, size, enc in slots}
                for i in range(0, 92, 4):
                    w = struct.unpack_from('<I', corners, i)[0]
                    if w: struct.pack_into('<I', corners, i, where[was[w >> 7]] << 7 | w & 127)
                struct.pack_into('<3f', corners, 96, *middle[::-1]); struct.pack_into('<3f', corners, 112, 1e-9, 1e-9, 1e-9)
                corners[where[0]:where[0] + 24] = bytes(24); corners = bytes(corners)
            faces, groups, count, refs = pack_faces(m)
            for i, off in where.items(): put('<I', fmt + 4 * i, off)
            put('<I', fmt + 0x138, len(m[0]) << 10 | sum(q[2] for q in slots) // 4 << 4 | u32(fmt + 0x138) & 15)
            h = 0xCBF29CE484222325
            for b in corners + faces: h = (h ^ b) * 0x100000001B3 & 0xFFFFFFFFFFFFFFFF
            put('<Q', geo + 48, h & ~0xFF)
            for o, buf, new in ((v0, vb, corners), (i0, ib, faces)): old[o], fresh[o] = u32(buf + 8) * 4, new; put('<I', buf + 8, len(new) // 4)
            put('<II', desc + 8, groups | count << 16, refs << 8)
            lo, hi, t = m[0].min(0), m[0].max(0), m[0][m[3]]
            sizes.append((lo, hi))
            put('<4f', areas + 16 * part, float(np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1).sum() / 2), 0, 0, 0)
            put('<20f', boxes + 80 * part, *lo, 0, *hi, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0)
            part += 1
        for k, (lo, hi) in enumerate([(np.min([a for a, _ in sizes], 0), np.max([b for _, b in sizes], 0))] + sizes):
            put('<8f', at(model + 24) + 32 * k, *lo, lo[0], *hi, hi[0])
        put('<f', 112 + 4 * level, dist[level])
    assert part == u16(lists + 72) == u16(lists + 8) // 4
    pos = levels[0][0]
    lo, hi = pos.min(0), pos.max(0)
    put('<7f', 32, *((lo + hi) / 2), float(np.linalg.norm(pos - (lo + hi) / 2, axis=1).max()), *lo); put('<3f', 64, *hi)
    # Shader 0 draws with the chart that shader 3 has, and its dull finish.
    def slot(shader, name):
        o = at(at(at(16) + 16) + 8 * shader); info, textures = at(o + 32), at(o + 16)
        for i in range(s[info + 4]):
            if u32(info + 8 + 8 * i) == name: return at(at(textures + 8 * (u32(info + 12 + 8 * i) >> 2 & 255)) + 48)
    for name in (DIFFUSE, SPECULAR):
        a, b = slot(3, name), slot(0, name)
        assert u32(a - 16) == u32(b - 16)
        s[b - 8:b - 4], s[b + 8:b + 16] = s[a - 8:a - 4], s[a + 8:a + 16]
    # The second half again, with the new corners and faces in it.
    refs = [o for o in range(0, len(s) - 7, 8) if GFX <= u64(o) < GFX + len(g)]
    parts, graphics, place = sorted({u64(o) - GFX for o in refs}), bytearray(), {}
    for i, t in enumerate(parts):
        graphics += bytes(-len(graphics) % 256)
        place[t] = len(graphics)
        graphics += fresh[t] if t in fresh else g[t:(parts + [len(g)])[i + 1]]
    for o in refs: put('<Q', o, GFX + place[u64(o) - GFX])
    return resource(s, graphics, FLAGS)


def entry(name, mesh, far, folder):    # the list of models with one entry in it: the camera's under our name, with our size, drawn up to `far` metres away
    d = bytearray((folder / 'am_electronics.typ').read_bytes())
    u16, u32, u64 = (lambda o, f=f: struct.unpack_from(f, d, o)[0] for f in ('<H', '<I', '<Q'))
    kinds, blocks = u64(0x28) - SYS, u64(0x38) - SYS
    fields = {}
    for i in range(u16(0x48)):
        a = kinds + 32 * i
        fields[u32(a)] = {u32(u64(a + 16) - SYS + 16 * e): u32(u64(a + 16) - SYS + 16 * e + 4) for e in range(u16(a + 30))}
    of = lambda kind, name: fields[joaat(kind, False)][joaat(name, False)]
    where = lambda p: u64(blocks + 16 * ((p & 0xFFFFF) - 1) + 8) - SYS + (p >> 20 & (1 << 36) - 1)
    array = where(u64(0x20)) + of('CMapTypes', 'archetypes')
    items = where(u64(array))
    f = lambda name: of('CBaseArchetypeDef', name)
    mine = next(p for p in (u64(items + 8 * i) for i in range(u16(array + 8))) if u32(where(p) + f('name')) == joaat(CAMERA))
    struct.pack_into('<Q', d, items, mine); struct.pack_into('<HH', d, array + 8, 1, 1)
    o, own = where(mine), mm3('vise-addon:' + name)
    for k in (8, 32): assert u64(o + k) == mm3(CAMERA); struct.pack_into('<Q', d, o + k, mm3(name))
    for k in ('name', 'assetName'): struct.pack_into('<I', d, o + f(k), joaat(name))
    for k in ('guid', 'id'): struct.pack_into('<Q', d, o + f(k), own)
    lo, hi = mesh[0].min(0), mesh[0].max(0)
    struct.pack_into('<f', d, o + f('lodDist'), far)
    struct.pack_into('<3f', d, o + f('bbMin'), *lo); struct.pack_into('<3f', d, o + f('bbMax'), *hi)
    struct.pack_into('<3f', d, o + f('bsCentre'), *((lo + hi) / 2)); struct.pack_into('<f', d, o + f('bsRadius'), float(np.linalg.norm(hi - lo) / 2))
    struct.pack_into('<QHH', d, o + f('extensions'), 0, 0, 0)
    # Nothing of the other props stays in it.
    kept = {items: bytes(d[items:items + 8]), o: bytes(d[o:o + 184]), array - of('CMapTypes', 'archetypes'): bytes(d[array - of('CMapTypes', 'archetypes'):][:80])}
    for i in range(u16(0x4C)): d[(p := u64(blocks + 16 * i + 8) - SYS):p + u32(blocks + 16 * i + 4)] = bytes(u32(blocks + 16 * i + 4))
    for p, own in kept.items(): d[p:p + len(own)] = own
    return resource(d, b'', LIST_FLAGS)


def write(name, levels, dist, far, folder, out):
    levels = [m.arrays() for m in levels]
    for end, data in (('.zdr', drawable(levels, dist, folder)), ('.ztyp', entry(name, levels[0], far, folder))):
        out.mkdir(parents=True, exist_ok=True)
        (out / (name + end)).write_bytes(data)
        print(f'{out / (name + end)}: {len(data)} bytes')
    print(f'{name} = 0x{mm3(name):016X}')


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True)
    for name, build, dist, views in (('sticky_nuke', bomb, (30, 90, 300, 9998), [(15, 12, 16), (165, 20, 16), (60, -40, 16)]),
                                     ('sticky_chute', chute, (70, 220, 700, 9998), [(15, 12, 45), (75, -10, 45), (250, 25, 45)]),
                                     ('sticky_bomber', plane, (120, 400, 1200, 9998), [(20, -25, 95), (160, -20, 95), (90, -80, 95)])):
        if any(a.startswith('sticky') and a != name for a in sys.argv): continue
        levels = [build(d) for d in range(4)]
        for d, m in enumerate(levels):
            p, n, c, t = m.arrays()
            assert np.isfinite(p).all() and np.allclose(np.linalg.norm(n, axis=1), 1, atol=1e-3) and t.max() < len(p)
            print(f'{name} {d}: {len(p)} corners, {len(t)} faces, box {p.min(0).round(2)} to {p.max(0).round(2)}')
            np.savez_compressed(OUT / f'{name}_{d}.npz', pos=p, nrm=n, col=c, tris=t)
        write(name, levels, dist, 4000, OUT / 'game', OUT / 'addon')
        if '--show' in sys.argv: show(levels, OUT / f'{name}.png', views, (560, 360))
