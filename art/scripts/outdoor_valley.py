"""窗外主题“溪谷庭院”用的景物：枫树、松、竹、绣球、蕨、石灯笼、木桥、瀑布……
颜色槽都写在 game/data/scenery/valley.json 里，换一份就换一种颜色。
用法：blender -b --python outdoor_valley.py -- 输出目录 [名字...]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
from outdoor import leaves, core, _o, limb


def bark(*seg):
    return [limb(*s) for s in seg]


def cards(items, slot):
    """一堆叶片：每片是 (四个角或三个角, 法线, 明暗, 随机数)"""
    vs, fs, ns, cs = [], [], [], []
    for pts, n, shade, k in items:
        n0 = len(vs)
        vs += [Vector(p) for p in pts]; fs.append(tuple(range(n0, n0 + len(pts))))
        ns += [Vector(n).normalized()] * len(pts)
        sh = shade if isinstance(shade, (list, tuple)) else [shade] * len(pts)
        cs += [(s, k, 0, 1) for s in sh]
    me = bpy.data.meshes.new("cards"); me.from_pydata(vs, [], fs); me.materials.append(mat(slot))
    ca = me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    for i, c in enumerate(cs): ca.data[i].color = c
    for f in me.polygons: f.use_smooth = True
    me.normals_split_custom_set_from_vertices(ns)
    o = bpy.data.objects.new("cards", me); bpy.context.scene.collection.objects.link(o)
    return o


def fuse(objs):
    """同一种材质的叶片合成一个，保留法线"""
    vs, fs, ns, cs = [], [], [], []
    m = objs[0].data.materials[0]
    for o in objs:
        n0 = len(vs); me = o.data
        nn = [None] * len(me.vertices)
        for lp in me.loops: nn[lp.vertex_index] = tuple(me.corner_normals[lp.index].vector)
        vs += [tuple(v.co) for v in me.vertices]; ns += nn
        cs += [tuple(c.color) for c in me.color_attributes["Color"].data]
        fs += [tuple(i + n0 for i in f.vertices) for f in me.polygons]
        bpy.data.objects.remove(o)
    me = bpy.data.meshes.new("fused"); me.from_pydata(vs, [], fs); me.materials.append(m)
    ca = me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    for i, c in enumerate(cs): ca.data[i].color = c
    for f in me.polygons: f.use_smooth = True
    me.normals_split_custom_set_from_vertices(ns)
    o = bpy.data.objects.new("fused", me); bpy.context.scene.collection.objects.link(o)
    return o


def pads(cl, slot, per, size, seed, squash):
    """一层层扁扁的树冠"""
    return leaves([(c, r) for c, r in cl], slot, per, size, seed, squash)


def flat_core(cl, slot, squash):
    out = []
    for c, r in cl:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1, matrix=Matrix.Translation(c) @ Matrix.Diagonal((r * .88, r * .88, r * .88 * squash, 1)))
        out.append(_o(bm, slot))
    return out


def maple():
    cl = [((-.75, .1, 1.75), .72), ((.70, -.15, 1.95), .80), ((.05, .55, 2.25), .70), ((-.25, -.45, 2.45), .72), ((.35, .1, 2.90), .62), ((1.25, .25, 1.60), .46), ((-1.25, -.25, 1.42), .44)]
    t = bark(((0, 0, -.15), (.06, 0, .55), .13, .10), ((.06, 0, .5), (-.35, .05, 1.35), .085, .05), ((.06, 0, .5), (.42, -.08, 1.45), .085, .05), ((-.30, .05, 1.3), (-.9, .05, 1.65), .045, .02), ((.40, -.08, 1.4), (1.0, .1, 1.6), .045, .02), ((.40, -.08, 1.4), (.2, .1, 2.6), .045, .02), ((-.30, .05, 1.3), (-.15, -.2, 2.3), .045, .02))
    return [pads(cl, "maple", 120, .115, 11, .50)], flat_core(cl, "maple_core", .50) + t


def pine():
    """造型松：弯弯的树干托着几团云片"""
    cl = [((-.95, .0, 1.55), .62), ((.80, .15, 2.05), .66), ((-.45, -.2, 2.65), .60), ((.35, .05, 3.25), .62), ((.55, -.55, 1.35), .42)]
    t = bark(((0, 0, -.15), (-.18, 0, .7), .17, .14), ((-.18, 0, .65), (.12, .02, 1.45), .14, .11), ((.12, .02, 1.4), (-.12, -.04, 2.3), .11, .08), ((-.12, -.04, 2.25), (.28, .03, 3.15), .08, .04),
             ((-.05, 0, 1.0), (-.85, 0, 1.45), .06, .03), ((.10, .02, 1.5), (.75, .13, 1.95), .06, .03), ((-.10, -.04, 2.2), (-.42, -.18, 2.55), .05, .03), ((.0, 0, 1.1), (.5, -.5, 1.28), .05, .03))
    rng = random.Random(5); it = []
    for c, r in cl:         # 松针：一簇簇朝上的细叶
        c = Vector(c)
        for _ in range(int(260 * r * r * 3)):
            a, k = rng.uniform(0, math.tau), math.sqrt(rng.random())
            p = c + Vector((math.cos(a) * r * k, math.sin(a) * r * k, r * .42 * math.sqrt(max(0, 1 - k * k)) * rng.choice((1, 1, 1, -.5))))
            d = (Vector((math.cos(a) * k * .9, math.sin(a) * k * .9, 1.0)) + Vector((rng.gauss(0, .35), rng.gauss(0, .35), 0))).normalized()
            t_ = d.cross(Vector((rng.gauss(0, 1), rng.gauss(0, 1), .1))).normalized(); L = rng.uniform(.10, .16)
            sh = .30 + .7 * ss(-.35, .4, (p.z - c.z) / r)
            it.append(((p - t_ * .034, p + t_ * .034, p + d * L + t_ * .012, p + d * L - t_ * .012), d + Vector((0, 0, .5)), [sh * .7, sh * .7, sh, sh], rng.random()))
    return [cards(it, "pine")], flat_core(cl, "pine_core", .40) + t


def bamboo():
    rng = random.Random(9); solid = []; it = []
    for i in range(11):
        a, r = rng.uniform(0, math.tau), .55 * math.sqrt(rng.random())
        x, y, h = r * math.cos(a), r * math.sin(a), rng.uniform(3.6, 5.4)
        lx, ly = rng.gauss(0, .28), rng.gauss(0, .28)
        P = lambda t: Vector((x + lx * t * t, y + ly * t * t, h * t))
        n = int(h / .42)
        for k in range(n):
            solid.append(limb(P(k / n), P((k + .97) / n), .033 * (1 - .5 * k / n), .031 * (1 - .5 * k / n))); solid[-1].data.materials[0] = mat("bamboo")
        for _ in range(26):
            t = rng.uniform(.38, 1.02); b = P(t); a2 = rng.uniform(0, math.tau); R = rng.uniform(.18, .55) * (1.15 - t * .5)
            c = b + Vector((math.cos(a2) * R, math.sin(a2) * R, rng.uniform(-.05, .15)))
            for _ in range(5):
                d = (Vector((math.cos(a2), math.sin(a2), -.75)) + Vector((rng.gauss(0, .5), rng.gauss(0, .5), rng.gauss(0, .3)))).normalized(); s = d.cross(Vector((0, 0, 1))).normalized()
                L, w = rng.uniform(.17, .28), .021
                p = c + Vector((rng.gauss(0, .06), rng.gauss(0, .06), rng.gauss(0, .05)))
                it.append(((p, p + d * L * .35 + s * w, p + d * L, p + d * L * .35 - s * w), Vector((math.cos(a2), math.sin(a2), .9)), .35 + .65 * t * rng.uniform(.7, 1), rng.random()))
    return [cards(it, "bamboo_leaf")], solid


def hydrangea():
    rng = random.Random(4)
    cl = [((0, 0, .30), .36), ((.34, .05, .25), .28), ((-.33, -.03, .26), .28), ((.02, .30, .26), .27), ((.05, -.30, .24), .26)]
    ball = []
    for i in range(15):
        a = i * 2.4; k = math.sqrt((i + .5) / 15)
        c = Vector((.50 * k * math.cos(a), .46 * k * math.sin(a), .20 + .46 * math.sqrt(max(0, 1 - .80 * k * k)) + rng.uniform(-.02, .03)))
        o = leaves([(tuple(c), rng.uniform(.085, .115))], "hydrangea", 1500, .026, i, .85); ball.append(o)
        kk = rng.random()
        for cc in o.data.color_attributes["Color"].data: cc.color = (cc.color[0], kk * .7 + cc.color[1] * .3, 0, 1)
    return [leaves(cl, "shrub", 150, .105, 4), fuse(ball)], core(cl, "shrub_core")


def fern():
    rng = random.Random(2); it = []
    for i in range(13):
        a = i * math.tau / 13 + rng.uniform(-.2, .2); L = rng.uniform(.38, .58); up = rng.uniform(.55, .95)
        d = Vector((math.cos(a), math.sin(a), 0)); s = Vector((-d.y, d.x, 0))
        P = lambda t: d * L * t + Vector((0, 0, L * up * (t - .95 * t * t) * 1.5))
        for k in range(9):
            t = .12 + k * .095; w = .105 * math.sin(math.pi * min(1, .18 + t * .92)) + .012
            for q in (1, -1):
                b = P(t); tip = P(min(1, t + .10)) + s * q * w - Vector((0, 0, w * .28))
                it.append(((b, P(t + .055), tip), Vector((0, 0, 1)) + d * .3, [.35 + .4 * t, .4 + .4 * t, .55 + .45 * t], rng.random() * .4 + i / 26))
    return [cards(it, "fern")], []


def hosta():
    rng = random.Random(7); it = []
    for i in range(16):
        a = i * 2.4; L = .16 + .20 * i / 16; d = Vector((math.cos(a), math.sin(a), 0)); s = Vector((-d.y, d.x, 0)); up = .34 - .22 * i / 16
        p0 = d * .03; m = d * L * .62 + Vector((0, 0, up)); e = d * L * 1.35 + Vector((0, 0, up * .62)); w = L * .42
        k = rng.random()
        it.append(((p0, m + s * w, m + Vector((0, 0, -.012))), Vector((0, 0, 1)) + s * .5, [.2, .95, .55], k)); it.append(((m + Vector((0, 0, -.012)), m + s * w, e), Vector((0, 0, 1)) + s * .5, [.55, .95, .9], k))
        it.append(((p0, m + Vector((0, 0, -.012)), m - s * w), Vector((0, 0, 1)) - s * .5, [.2, .55, .95], k)); it.append(((m + Vector((0, 0, -.012)), e, m - s * w), Vector((0, 0, 1)) - s * .5, [.55, .9, .95], k))
    return [cards(it, "hosta")], []


def _blades(rng, n, r, h0, h1, w, bend):
    it = []
    for i in range(n):
        a, k = rng.uniform(0, math.tau), r * math.sqrt(rng.random()); h = rng.uniform(h0, h1)
        o = Vector((k * math.cos(a), k * math.sin(a), 0)); d = Vector((math.cos(a + rng.gauss(0, .6)), math.sin(a + rng.gauss(0, .6)), 0)); s = Vector((-d.y, d.x, 0)); g = rng.random()
        q = [o, o + d * h * bend * .18 + Vector((0, 0, h * .5)), o + d * h * bend * .55 + Vector((0, 0, h * .85)), o + d * h * bend + Vector((0, 0, h * .97))]
        nn = d * .5 + Vector((0, 0, 1))
        it.append(((q[0] - s * w, q[0] + s * w, q[1] + s * w, q[1] - s * w), nn, [.25, .25, .6, .6], g)); it.append(((q[1] - s * w, q[1] + s * w, q[2] + s * w * .7, q[2] - s * w * .7), nn, [.6, .6, .85, .85], g)); it.append(((q[2] - s * w * .7, q[2] + s * w * .7, q[3]), nn, [.85, .85, 1], g))
    return it


def iris():
    rng = random.Random(3); it = _blades(rng, 20, .14, .34, .58, .013, .22); fl = []; stems = []
    for i in range(5):
        a = i * 2.4; x, y, h = .12 * math.cos(a), .12 * math.sin(a), rng.uniform(.50, .68)
        stems.append(limb((x * .5, y * .5, 0), (x, y, h), .006, .005)); stems[-1].data.materials[0] = mat("shrub_core")
        c = Vector((x, y, h + .01)); k = rng.random() * .5
        for j in range(6):
            b = j * math.tau / 6; d = Vector((math.cos(b), math.sin(b), 0)); s = Vector((-d.y, d.x, 0)); z = .075 if j % 2 else -.045; L = .05 if j % 2 else .085
            fl.append(((c, c + d * L * .6 + s * .032 + Vector((0, 0, z * .7 + .02)), c + d * L + Vector((0, 0, z)), c + d * L * .6 - s * .032 + Vector((0, 0, z * .7 + .02))), d * .4 + Vector((0, 0, 1)), [.3, .8, 1, .8], k + j * .02))
    return [cards(it, "reed"), cards(fl, "iris")], stems


def reeds():
    """芒草：细长的叶子，顶上一束白穗"""
    rng = random.Random(6); it = _blades(rng, 46, .22, .7, 1.25, .010, .55); pl = []
    for i in range(9):
        a = rng.uniform(0, math.tau); k = .14 * rng.random(); d = Vector((math.cos(a), math.sin(a), 0)); h = rng.uniform(1.25, 1.65); o = d * k
        P = lambda t: o + d * (.28 * t * t * h) + Vector((0, 0, h * t))
        s0 = Vector((-d.y, d.x, 0))
        for j in range(5): it.append(((P(j / 5) - s0 * .004, P(j / 5) + s0 * .004, P((j + 1) / 5) + s0 * .004, P((j + 1) / 5) - s0 * .004), d + Vector((0, 0, 1)), .7, .5))
        for j in range(26):
            t = .78 + .24 * j / 26; b = P(t); dd = (d * .8 + Vector((rng.gauss(0, .45), rng.gauss(0, .45), .8))).normalized(); s = dd.cross(Vector((rng.gauss(0, 1), rng.gauss(0, 1), 0))).normalized()
            pl.append(((b - s * .006, b + dd * .06 + s * .012, b + dd * .13, b + dd * .06 - s * .012), dd + Vector((0, 0, .6)), .6 + .4 * rng.random(), rng.random()))
    return [cards(it, "reed"), cards(pl, "plume")], []


def _rock(seed, size, detail=3):
    rng = random.Random(seed)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1)
    planes = [(Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(.15, .8))).normalized(), rng.uniform(.62, .92)) for _ in range(11)]
    from mathutils import noise
    off = Vector((rng.uniform(0, 50),) * 3)
    for v in bm.verts:
        p = v.co.copy()
        for n, d in planes:         # 用几个平面削一削，有棱有角
            k = p.dot(n) - d
            if k > 0: p -= n * k * .86
        p *= 1 + .10 * noise.noise(p * 2.1 + off) + .035 * noise.noise(p * 6 + off)
        v.co = Vector((p.x * size[0], p.y * size[1], p.z * size[2]))
    return _o(bm, "rock")


def rock_a():
    return [], [_rock(1, (.62, .50, .42))]


def rock_b():
    o = [_rock(2, (.42, .36, .26)), _rock(3, (.24, .22, .18), 2)]; o[1].location = (.52, .12, -.04); return [], o


def rock_c():
    o = [_rock(5, (.95, .70, .80)), _rock(6, (.55, .50, .42)), _rock(7, (.34, .30, .22), 2)]; o[1].location = (.92, -.25, -.10); o[2].location = (-.85, -.42, -.10); return [], o


def pebbles():
    rng = random.Random(8); p = []
    for i in range(9):
        a, r = i * 2.4, .11 * math.sqrt(i); s = rng.uniform(.05, .12); o = _rock(20 + i, (s, s * .8, s * .5), 2); o.location = (r * math.cos(a) * 1.3, r * math.sin(a) * 1.3, 0); p.append(o)
    return [], p


def cliff():
    """瀑布后面的岩壁。水从中间的缺口落下来，水帘是单独的一片"""
    rng = random.Random(12); p = []
    lay = [(-3.6, .5, .6, 1.5, 1.2, 1.1), (-2.2, .25, 1.1, 1.5, 1.2, 1.5), (-1.35, .55, 2.35, 1.0, .9, .9), (2.2, .2, 1.0, 1.5, 1.2, 1.45), (1.45, .5, 2.3, 1.05, .95, .95), (3.7, .6, .5, 1.4, 1.1, 1.0), (0, 1.0, 1.4, 1.5, .85, 1.75),
           (-1.15, -.35, .15, .55, .5, .42), (1.2, -.45, .12, .62, .5, .40), (.35, -.55, -.05, .40, .36, .26), (-.45, -.5, -.05, .36, .32, .24), (2.9, .5, 2.0, .9, .8, .8), (-2.9, .6, 1.9, .9, .8, .75)]
    for i, (x, y, z, a, b, c) in enumerate(lay):
        o = _rock(40 + i, (a, b, c)); o.location = (x, y, z); p.append(o)
    vs, fs, uv = [], [], []
    n = 14
    for i in range(n + 1):
        t = i / n
        y = .32 - .55 * min(1, t * 3.2) - .16 * max(0, t - .3); z = 3.02 + .06 * math.sin(min(1, t * 3) * 1.5) - 3.35 * max(0, t - .10) ** 1.25 * 1.12
        for x in (-1, -.5, 0, .5, 1):
            w = .52 + .14 * t; vs.append((x * w, y - .05 * (1 - x * x), z)); uv.append((x * .5 + .5, t * 3.3))
    for i in range(n):
        for j in range(4): k = i * 5 + j; fs.append((k, k + 1, k + 6, k + 5))
    me = bpy.data.meshes.new("fall"); me.from_pydata(vs, [], fs); me.materials.append(mat("fall"))
    ul = me.uv_layers.new(name="UVMap")
    for lp in me.loops: ul.data[lp.index].uv = uv[lp.vertex_index]
    for f in me.polygons: f.use_smooth = True
    o = bpy.data.objects.new("fall", me); bpy.context.scene.collection.objects.link(o)
    return [o], p


def lantern():
    """石灯笼，夜里会亮"""
    S = "jp_stone"
    p = [cyl(.24, .10, (0, 0, 0), S, .02, 6), cyl(.17, .08, (0, 0, .10), S, .02, 6), cyl(.085, .52, (0, 0, .18), S, .01, 14), cyl(.20, .09, (0, 0, .70), S, .02, 6, r2=.24)]
    for i in range(6):
        a = (i + .5) * math.tau / 6; p.append(box((.05, .05, .24), (.165 * math.cos(a), .165 * math.sin(a), .91), S, .008, 1, rot=(0, 0, a)))
    p += [cyl(.125, .22, (0, 0, .80), "lantern_light", .01, 6), cyl(.36, .17, (0, 0, 1.03), S, .015, 6, r2=.09), cyl(.055, .05, (0, 0, 1.19), S, .01, 12), blob([((0, 0, 1.28), (.055, .055, .070))], S, .008, 2)]
    return [], p


def bridge():
    """木拱桥，沿 Y 方向过河，长 6 米"""
    p = []; W = "jp_wood"; R = "jp_red"
    z = lambda y: .62 * (1 - (y / 3.0) ** 2)
    n = 25
    for i in range(n):
        y = -3 + 6 * (i + .5) / n; p.append(box((1.7, 6 / n * .90, .06), (0, y, z(y)), W, .01, 1, rot=(math.atan(-.62 * 2 * y / 9), 0, 0)))
    for s in (1, -1):
        p.append(tube([(s * .80, y, z(y) - .10) for y in [-3 + 6 * i / 10 for i in range(11)]], .075, R, 8))
        p.append(tube([(s * .86, y, z(y) + .72) for y in [-2.9 + 5.8 * i / 10 for i in range(11)]], .045, R, 8)); p.append(tube([(s * .86, y, z(y) + .40) for y in [-2.9 + 5.8 * i / 10 for i in range(11)]], .028, R, 8))
        for i in range(5):
            y = -2.8 + 5.6 * i / 4; p.append(cyl(.055, .96, (s * .86, y, z(y) - .12), R, .01, 12)); p.append(blob([((s * .86, y, z(y) + .90), (.062, .062, .078))], "brass", .012, 2))
    return [], p


def torii():
    R, K = "jp_red", "jp_roof"
    p = [cyl(.17, 3.5, (s * 1.35, 0, 0), R, .02, 20, rot=(0, -s * .035, 0), r2=.14) for s in (1, -1)] + [cyl(.21, .30, (s * 1.35, 0, 0), K, .02, 20) for s in (1, -1)]
    p += [box((3.5, .16, .22), (0, 0, 2.72), R, .02, 2), box((.22, .10, .42), (0, 0, 3.04), R, .01, 1)]
    for a, m, h, w in ((3.50, R, .20, 3.9), (3.68, K, .13, 4.3)):
        o = box((w, .26 if m == R else .34, h), (0, 0, 0), m, .02, 2)
        bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if abs(e.verts[0].co.x - e.verts[1].co.x) > w * .5], cuts=8)
        for v in bm.verts: v.co.z += .035 * v.co.x ** 2
        bm.to_mesh(o.data); bm.free(); o.location = (0, 0, a); p.append(o)
    return [], p


def bamboo_fence():
    rng = random.Random(1); p = []
    for i in range(21):
        x = -.96 + i * .096; p.append(cyl(.040, 1.12 + rng.uniform(-.015, .015), (x, rng.uniform(-.006, .006), 0), "bamboo_dry", .008, 10))
    for z in (.30, .86):
        p += [cyl(.030, 2.0, (-1.0, s * .062, z), "bamboo_dry", .006, 10, rot=(0, math.pi / 2, 0)) for s in (1, -1)]
        for i in range(5): p.append(ring_(-.8 + i * .4, z))
    p += [cyl(.065, 1.25, (s * 1.0, 0, 0), "jp_wood", .012, 12) for s in (1,)]
    return [], p


def ring_(x, z):
    return box((.034, .172, .085), (x, 0, z), "jp_roof", .012, 1)


def shishi():
    """添水：竹筒接满水就翻下去，咚的一声。tip 是会动的那根"""
    p = [cyl(.36, .30, (0, -.62, 0), "jp_stone", .05, 28), cyl(.27, .02, (0, -.62, .285), "basin_water", .0, 24)]
    p += [cyl(.045, 1.05, (0, .62, 0), "bamboo_dry", .008, 12), cyl(.028, .62, (0, .66, .92), "bamboo_dry", .006, 10, rot=(math.pi / 2 + .22, 0, 0))]
    p += [cyl(.030, .62, (s * .10, .0, 0), "bamboo_dry", .006, 10) for s in (1, -1)] + [cyl(.014, .28, (-.14, 0, .50), "jp_wood", .003, 8, rot=(0, math.pi / 2, 0))]
    tip = cyl(.050, 1.05, (0, .50, 0), "bamboo_dry", .008, 14, rot=(math.pi / 2, 0, 0)); bake_xform(tip)
    r = _rock(33, (.22, .18, .12), 2); r.location = (.05, .50, .02); p.append(r)
    tip.name = "tip"
    return [tip], p


def house_jp():
    """远处的老屋：白墙、木柱、灰瓦大屋顶"""
    p = [box((5.6, 3.8, .35), (0, 0, .17), "jp_stone", .03, 1), box((5.0, 3.2, 2.2), (0, 0, 1.45), "jp_wall", .02, 1)]
    for x in (-2.5, -1.25, 0, 1.25, 2.5): p.append(box((.13, .08, 2.2), (x, -1.60, 1.45), "jp_wood", .01, 1))
    p += [box((5.1, .08, .14), (0, -1.61, 2.45), "jp_wood", .01, 1), box((5.1, .08, .12), (0, -1.61, 1.0), "jp_wood", .01, 1)]
    for x in (-1.87, -.62, .62): p.append(box((1.05, .05, 1.30), (x, -1.60, 1.72), "town_window", .01, 1))
    p.append(box((1.05, .06, 1.95), (1.87, -1.60, 1.35), "jp_wood", .01, 1))
    p.append(_roof(3.6, 2.7, 2.5, 1.55, 1.7)); p.append(box((3.6, .28, .22), (0, 0, 4.05), "jp_roof", .05, 2))
    return [], p


def _roof(a, b, z0, h, top, slot="jp_roof"):
    """四坡屋顶，檐角微微翘起"""
    n = 10; bm = bmesh.new(); rows = []
    for i in range(n + 1):
        t = i / n; k = 1 - t; x, y = top + (a - top) * k, .10 + (b - .10) * k; z = z0 + h * (t ** 1.35)
        ringv = []
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            for j in range(6):
                u = j / 6
                px, py = [(-x + 2 * x * u, -y), (x, -y + 2 * y * u), (x - 2 * x * u, y), (-x, y - 2 * y * u)][len(ringv) // 6]
                c = min(1, max(0, (abs(px) / x + abs(py) / y - 1))) ** 3
                ringv.append(bm.verts.new((px, py, z + .22 * c * k)))
        rows.append(ringv)
    for r0, r1 in zip(rows, rows[1:]):
        for j in range(24): bm.faces.new((r0[j], r0[(j + 1) % 24], r1[(j + 1) % 24], r1[j]))
    bm.faces.new(rows[-1])
    o = _o(bm, slot); m = o.modifiers.new("s", 'SOLIDIFY'); m.thickness = .10; m.offset = -1; apply_mods(o); return o


def pagoda():
    p = []
    for i in range(5):
        s = 1 - .13 * i; z = i * 2.1
        p += [box((2.6 * s, 2.6 * s, 1.5), (0, 0, z + .75), "jp_wall", .02, 1), box((2.7 * s, 2.7 * s, .18), (0, 0, z + .25), "jp_red", .02, 1)]
        r = _roof(2.35 * s, 2.35 * s, z + 1.42, .75, 1.2 * s); p.append(r)
    p += [cyl(.07, 2.4, (0, 0, 10.6), "jp_roof", .01, 10)] + [cyl(.24 - i * .025, .07, (0, 0, 11.2 + i * .24), "jp_roof", .01, 14) for i in range(6)]
    return [], p


def tree_far():
    """山坡上的远树：只有几团，便宜"""
    p = []; rng = random.Random(3)
    for c, r in [((0, 0, 1.9), 1.15), ((.7, .2, 1.5), .8), ((-.65, -.2, 1.55), .85), ((.05, .1, 2.7), .75)]:
        bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r, matrix=Matrix.Translation(c))
        for v in bm.verts: v.co += (v.co - Vector(c)) * rng.uniform(-.12, .12)
        p.append(_o(bm, "far_leaf"))
    return _shade(p), [limb((0, 0, -.4), (0, 0, 1.2), .14, .10)]


def cedar_far():
    p = []; rng = random.Random(5)
    for z, r, h in ((.5, 1.05, 1.9), (1.5, .85, 1.8), (2.5, .62, 1.7), (3.4, .40, 1.5)):
        bm = bmesh.new(); bmesh.ops.create_cone(bm, segments=11, radius1=r, radius2=.02, depth=h, cap_ends=True, matrix=Matrix.Translation((0, 0, z + h / 2)))
        for v in bm.verts:
            if v.co.z < z + .1: v.co += Vector((rng.uniform(-.08, .08), rng.uniform(-.08, .08), rng.uniform(-.16, .10)))
        p.append(_o(bm, "far_pine"))
    return _shade(p), [limb((0, 0, -.4), (0, 0, .8), .12, .10)]


def _shade(objs):
    """给远树的团块写上明暗，合成一个"""
    zs = [v.co.z for o in objs for v in o.data.vertices]; a, b = min(zs), max(zs)
    for o in objs:
        ca = o.data.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
        for i, v in enumerate(o.data.vertices): ca.data[i].color = (.15 + .85 * ss(a, b, v.co.z), .5, 0, 1)
    return [fuse(objs)]


def duckling():
    p = [blob([((0, 0, .035), (.085, .125, .060)), ((0, .11, .065), (.035, .05, .03)), ((0, -.095, .125), (.050, .050, .050)), ((0, -.07, .08), (.045, .05, .05))], "duck_white", .008, 6),
         blob([((0, -.150, .118), (.022, .028, .009))], "duck_beak", .005, 3)] + [blob([((s * .036, -.130, .138), .008)], "eye", .003, 1) for s in (1, -1)]
    return [], p


ALL = [maple, pine, bamboo, hydrangea, fern, hosta, iris, reeds, rock_a, rock_b, rock_c, pebbles, cliff, lantern, bridge, torii, bamboo_fence, shishi, house_jp, pagoda, tree_far, cedar_far, duckling]
if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    for f in ALL:
        n = f.__name__
        if a[1:] and n not in a[1:]: continue
        reset()
        lv, solid = f()
        if solid: join(solid, n)
        for i, o in enumerate(lv):
            if o.name not in ("tip", "fall"): o.name = f"{n}_leaves{i}"
        export(os.path.join(a[0], f"{n}.glb"))
        print("BUILT", n, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH'))
