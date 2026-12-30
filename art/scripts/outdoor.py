"""窗外景物。树叶是一片片小叶片，法线朝外散开，看起来蓬松；颜色仍由主题决定。
顶点色 R = 明暗（底部和内侧暗，顶部亮）。
用法：blender -b --python outdoor.py -- 输出目录 [名字...]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *


def leaves(clusters, slot, per_m2=95, size=.15, seed=1, squash=1.0):
    rng = random.Random(seed)
    vs, fs, ns, cs = [], [], [], []
    zs = [c[2] - r for c, r in clusters] + [c[2] + r for c, r in clusters]
    z0, z1 = min(zs), max(zs)
    for c, r in clusters:
        c = Vector(c)
        for _ in range(int(4 * math.pi * r * r * per_m2)):
            d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            p = c + Vector((d.x * r, d.y * r, d.z * r * squash)) * rng.uniform(.86, 1.06)
            if any((p - Vector(c2)).length < r2 * .80 for c2, r2 in clusters if (c2, r2) != (tuple(c), r)):
                continue
            s = size * rng.uniform(.7, 1.25)
            # 叶片大致贴着树冠表面，再随机翘起
            t = d.cross(Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1)))).normalized()
            b = (d.cross(t) + d * rng.uniform(-.7, .7)).normalized()
            n0 = len(vs)
            vs += [p - t * s * .9, p - b * s * .42 + d * s * .10, p + t * s * .9, p + b * s * .42 + d * s * .10]
            fs.append((n0, n0 + 1, n0 + 2, n0 + 3))
            shade = .25 + .75 * ss(z0, z1, p.z) * (.75 + .25 * rng.random())
            ns += [(d + Vector((0, 0, .25))).normalized()] * 4
            cs += [(shade, rng.random(), 0, 1)] * 4
    me = bpy.data.meshes.new("leaves")
    me.from_pydata(vs, [], fs)
    me.materials.append(mat(slot))
    ca = me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    for i, c in enumerate(cs):
        ca.data[i].color = c
    for f in me.polygons:
        f.use_smooth = True
    me.normals_split_custom_set_from_vertices(ns)
    o = bpy.data.objects.new("leaves", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def core(clusters, slot):
    """树冠里面垫一层实心，免得透光"""
    out = []
    for c, r in clusters:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r * .88, matrix=Matrix.Translation(c))
        out.append(_o(bm, slot))
    return out


def _o(bm, slot):
    me = bpy.data.meshes.new("c")
    bm.to_mesh(me); bm.free()
    for f in me.polygons: f.use_smooth = True
    me.materials.append(mat(slot))
    o = bpy.data.objects.new("c", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def limb(a, b, r0, r1):
    a, b = Vector(a), Vector(b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, segments=9, radius1=r0, radius2=r1, depth=(b - a).length, cap_ends=False,
                          matrix=Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat('Z', 'Y').to_matrix().to_4x4())
    return _o(bm, "trunk")


def _tree(cl, trunk, slot, seed, size=.15):
    return [leaves(cl, slot, 95, size, seed)], core(cl, slot + "_core") + [limb(*t) for t in trunk]


def tree_round():
    cl = [((0, 0, 2.75), .95), ((.72, .1, 2.35), .68), ((-.66, .25, 2.40), .70), ((.05, -.62, 2.25), .66), ((.1, .62, 2.55), .62), ((-.2, -.1, 3.35), .62)]
    return _tree(cl, [((0, 0, -.1), (.03, 0, 1.3), .17, .11), ((.03, 0, 1.25), (0, 0, 2.4), .11, .06), ((.02, 0, 1.3), (.6, .1, 2.1), .06, .03), ((.02, 0, 1.35), (-.55, .2, 2.1), .06, .03)], "tree", 1)


def tree_tall():
    cl = [((0, 0, 1.5), .50), ((.05, .03, 2.15), .58), ((-.04, 0, 2.85), .52), ((.02, .02, 3.5), .42), ((0, 0, 4.05), .28)]
    return _tree(cl, [((0, 0, -.1), (0, 0, 2.2), .11, .05)], "tree", 2, .13)


def tree_blossom():
    cl = [((0, 0, 2.2), .72), ((.75, 0, 2.0), .55), ((-.70, .1, 2.05), .58), ((.1, .6, 2.1), .52), ((-.1, -.55, 1.95), .52), ((.3, .1, 2.65), .48)]
    return _tree(cl, [((0, 0, -.1), (-.06, 0, .9), .13, .10), ((-.06, 0, .85), (.62, 0, 1.8), .075, .03), ((-.06, 0, .85), (-.6, .1, 1.8), .075, .03), ((-.06, 0, .9), (0, .1, 2.0), .07, .03)], "blossom", 3, .12)


def bush():
    cl = [((0, 0, .32), .42), ((.42, .05, .25), .32), ((-.40, -.04, .26), .34)]
    return [leaves(cl, "tree", 150, .095, 4)], core(cl, "tree_core")


def flowers():
    rng = random.Random(6); p = []
    for i in range(9):
        a, r = rng.uniform(0, math.tau), .30 * math.sqrt(rng.random()); x, y = r * math.cos(a), r * math.sin(a); h = rng.uniform(.16, .30)
        p.append(limb((x, y, 0), (x * 1.15, y * 1.15, h), .006, .005)); p[-1].data.materials[0] = mat("leaf")
        s = "flower_a" if i % 3 else "flower_b"
        for k in range(5):
            b = k * math.tau / 5 + a
            bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=5, radius=1, matrix=Matrix.Translation((x * 1.15 + .030 * math.cos(b), y * 1.15 + .030 * math.sin(b), h)) @ Matrix.Rotation(b, 4, 'Z') @ Matrix.Diagonal((.026, .017, .008, 1)))
            p.append(_o(bm, s))
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=5, radius=.014, matrix=Matrix.Translation((x * 1.15, y * 1.15, h + .006))); p.append(_o(bm, "accent2"))
    return [], p


def grass():
    rng = random.Random(8); bm = bmesh.new(); col = []
    for i in range(9):
        a, r = rng.uniform(0, math.tau), .07 * rng.random(); h = rng.uniform(.07, .15); w = .007
        o = Vector((r * math.cos(a), r * math.sin(a), 0)); d = Vector((math.cos(a), math.sin(a), 0)); t = Vector((-d.y, d.x, 0))
        v = [bm.verts.new(q) for q in (o - t * w, o + t * w, o + d * h * .2 + t * w * .8 + Vector((0, 0, h * .6)), o + d * h * .2 - t * w * .8 + Vector((0, 0, h * .6)), o + d * h * .5 + Vector((0, 0, h)))]
        bm.faces.new((v[0], v[1], v[2], v[3])); bm.faces.new((v[3], v[2], v[4])); col += [.35, .35, .8, .8, 1.0]
    me = bpy.data.meshes.new("g"); bm.to_mesh(me); bm.free(); me.materials.append(mat("grass_blade"))
    ca = me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    for i, c in enumerate(col): ca.data[i].color = (c, .5, 0, 1)
    me.normals_split_custom_set_from_vertices([(0, 0, 1)] * len(me.vertices))
    o = bpy.data.objects.new("g", me); bpy.context.scene.collection.objects.link(o)
    return [o], []


def fence():
    p = [box((2.0, .03, .07), (0, 0, z), "trim_light", .005, 1) for z in (.28, .62)]
    for i in range(10):
        x = -.9 + i * .2
        p.append(box((.09, .025, .78), (x, -.026, .42), "trim_light", .006, 1))
        p.append(box((.064, .024, .064), (x, -.026, .81), "trim_light", .003, 1, rot=(0, math.pi / 4, 0)))
    return [], p


def house():
    p = [box((3.6, 3.0, 2.3), (0, 0, 1.15), "house_wall", .03, 2), box((.75, .08, 1.5), (-.7, -1.5, .75), "house_door", .02, 2), box((.5, .5, 1.2), (1.0, .5, 3.4), "house_wall", .02, 1)]
    for x in (.75,):
        p += [box((1.0, .08, .9), (x, -1.5, 1.35), "trim_light", .02, 1), box((.40, .10, .74), (x - .23, -1.5, 1.35), "house_window", 0), box((.40, .10, .74), (x + .23, -1.5, 1.35), "house_window", 0)]
    for s in (1, -1):
        p.append(box((4.1, 2.25, .14), (0, s * .86, 2.86), "house_roof", .03, 1, rot=(-s * .66, 0, 0)))
    bm = bmesh.new()
    for x in (-1.78, 1.78):
        bm.faces.new([bm.verts.new(q) for q in ((x, -1.5, 2.28), (x, 1.5, 2.28), (x, 0, 3.45))])
    p.append(_o(bm, "house_wall"))
    return [], p


def stones():
    rng = random.Random(3); p = []
    for i in range(6):
        o = blob([((0, 0, 0), (rng.uniform(.17, .25), rng.uniform(.14, .2), .035))], "stone", .02, 3)
        o.location = (rng.uniform(-.08, .08), i * .52 - 1.3, .0); o.rotation_euler = (0, 0, rng.uniform(0, 3)); p.append(o)
    return [], p


ALL = [tree_round, tree_tall, tree_blossom, bush, flowers, grass, fence, house, stones]
if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    for f in ALL:
        n = f.__name__
        if a[1:] and n not in a[1:]: continue
        reset()
        lv, solid = f()
        if solid: join(solid, n)
        for o in lv: o.name = n + "_leaves"
        os.makedirs(a[0], exist_ok=True)
        export(os.path.join(a[0], f"{n}.glb")); print("BUILT", n)
