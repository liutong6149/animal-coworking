"""窗外的外星植物（2026-12-28，星际战舰第 6 步，给“飞船设计”的异星丛林 jungle.json、泰坦 titan.json 用）。
约定和 outdoor_valley.py 一样：原点在根部地面中心，Z 向上，朝向随意（摆的时候会随机转）；每个材质名就是窗外文件 slots 里的槽名。
面数尽量少：一次会摆几十上百棵（scenery.gd 把每个网格做成 MultiMesh）。
造型是自己设计的“发光丛林”：蘑菇树、螺旋蕨、发光管丛、灯笼果、伞叶、水晶；泰坦是冰块和冰柱。
用法：blender -b --python outdoor_alien.py -- 输出目录 [名字...] [--preview=图.png]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
from outdoor import _o
from outdoor_valley import _shade
from mathutils import noise


def seg(a, b, r0, r1, slot, n=7):
    """一段锥形的茎"""
    a, b = Vector(a), Vector(b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, segments=n, radius1=r0, radius2=r1, depth=(b - a).length, cap_ends=False,
                          matrix=Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat('Z', 'Y').to_matrix().to_4x4())
    return _o(bm, slot)


def stalk(pts, r0, r1, slot, n=7):
    """沿一串点长出来的弯茎，越往上越细"""
    out = []
    for i in range(len(pts) - 1):
        k0, k1 = i / (len(pts) - 1), (i + 1) / (len(pts) - 1)
        out.append(seg(pts[i], pts[i + 1], r0 + (r1 - r0) * k0, r0 + (r1 - r0) * k1, slot, n))
    return out


def wire(pts, r0, r1, slot, n=5):
    """沿折线的细管（每个点一圈 n 个顶点，不用曲线细分，面数很少）"""
    pts = [Vector(q) for q in pts]
    bm = bmesh.new()
    rings = []
    for i, q in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = t.cross(Vector((0, 0, 1)) if abs(t.z) < .95 else Vector((1, 0, 0))).normalized()
        up = side.cross(t)
        r = r0 + (r1 - r0) * i / (len(pts) - 1)
        rings.append([bm.verts.new(q + (side * math.cos(a) + up * math.sin(a)) * r) for a in [k * math.tau / n for k in range(n)]])
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]])
    return _o(bm, slot)


def rev(profile, slot, seg_n=14, at=(0, 0, 0), smooth=True):
    """绕 Z 转一圈：profile 是 (半径, 高度)"""
    o = lathe(profile, at, slot, seg_n)
    for f in o.data.polygons:
        f.use_smooth = smooth
    return o


# ---- 异星丛林
def mushroom_tree():
    """巨型蘑菇树：高约 7.6，细长微弯的柄，伞盖直径约 4.8，伞盖底下一圈发光的褶，伞沿垂着几颗发光的小珠"""
    s = stalk([(0, 0, -.2), (.10, 0, 1.6), (.34, .05, 3.4), (.42, .02, 5.2), (.25, -.04, 6.75)], .30, .13, "shroom_stem", 9)
    s.append(rev([(.55, 0), (.30, .15), (0, .16)], "shroom_stem", 9, at=(0, 0, -.18)))          # 根部鼓一点
    cx, cy = .25, -.04
    cap = rev([(0, 7.62), (.9, 7.52), (1.7, 7.22), (2.25, 6.86), (2.42, 6.62), (2.30, 6.52), (1.9, 6.56)], "shroom_cap", 16, at=(cx, cy, 0))
    glow = rev([(2.28, 6.50), (1.6, 6.47), (.9, 6.55), (.35, 6.70), (.18, 6.74)], "shroom_glow", 16, at=(cx, cy, 0))
    rim = rev([(2.405, 6.58), (2.445, 6.61), (2.445, 6.66), (2.40, 6.69)], "shroom_glow", 16, at=(cx, cy, 0))   # 伞沿一圈细细的光，从侧面也看得见
    s += [cap, glow, rim]
    for i in range(7):                                                    # 伞沿垂下来的发光小珠
        a = i * math.tau / 7 + .3
        p = Vector((cx + math.cos(a) * 2.05, cy + math.sin(a) * 2.05, 6.42))
        s.append(seg(p + Vector((0, 0, .1)), p - Vector((0, 0, .32)), .018, .012, "shroom_stem", 4))
        o = rev([(0, -.12), (.07, -.06), (.06, .03), (0, .07)], "shroom_glow", 6, at=tuple(p - Vector((0, 0, .38))))
        s.append(o)
    return [], s


def spiral_fern():
    """卷成螺旋的蕨：6 根卷头，高约 1.2"""
    rng = random.Random(4)
    p = [rev([(.16, 0), (.12, .10), (0, .14)], "spiral", 8)]
    for i in range(6):
        a = i * math.tau / 6 + rng.uniform(-.2, .2)
        u, z = Vector((math.cos(a), math.sin(a), 0)), Vector((0, 0, 1))
        h = rng.uniform(.75, .98)
        e = u * .22 + z * h
        pts = [Vector((0, 0, .05)), u * .05 + z * .35 * h, u * .14 + z * .72 * h, e]
        R0 = rng.uniform(.12, .16)
        c = e + u * R0
        for j in range(1, 15):                                           # 从茎顶接着卷：往外翻过顶，再往里卷小
            t = math.pi - j * (2.4 * math.pi / 14)
            R = R0 * (1 - j / 17)
            pts.append(c + (u * math.cos(t) + z * math.sin(t)) * R)
        p.append(wire(pts, .026, .012, "spiral", 5))
        for k in (1, 2):                                                  # 茎上两片小叶
            q = pts[k]
            p.append(wire([q, q + u.cross(z) * .10 + z * .06, q + u.cross(z) * .16 + z * .02], .012, .004, "spiral", 4))
            p.append(wire([q, q - u.cross(z) * .10 + z * .06, q - u.cross(z) * .16 + z * .02], .012, .004, "spiral", 4))
    return [], p


def tube_plant():
    """一丛高矮不一的管子，顶端发光，高约 1.5"""
    rng = random.Random(8)
    p = []
    for i, (h, r) in enumerate(((1.5, .085), (1.15, .075), (.95, .07), (1.3, .08), (.7, .06), (.55, .055), (.85, .065))):
        a = i * 2.4
        d = .0 if i == 0 else rng.uniform(.12, .30)
        base = Vector((math.cos(a) * d, math.sin(a) * d, -.05))
        lean = Vector((math.cos(a) * .10 * d / .3, math.sin(a) * .10 * d / .3, 0))
        top = base + lean + Vector((0, 0, h))
        p.append(seg(base, top, r * 1.15, r, "tube", 8))
        q = top - base
        rot = q.to_track_quat('Z', 'Y').to_euler()
        p.append(rev([(r * 1.12, -.02), (r * 1.18, .03), (r * .80, .05), (r * .80, .0)], "tube", 8, at=tuple(top)))   # 管口
        p[-1].rotation_euler = rot
        g = rev([(r * .80, .0), (r * .70, .06), (r * .35, .10), (0, .11)], "tube_glow", 8, at=tuple(top))           # 管口冒出来的光
        g.rotation_euler = rot
        p.append(g)
    return [], p


def lantern_pod():
    """几根弯弯的细茎，垂着发光的果囊，高约 2"""
    rng = random.Random(12)
    p = [rev([(.14, 0), (.10, .08), (0, .10)], "pod_stem", 8)]
    for i in range(5):
        a = i * math.tau / 5 + rng.uniform(-.3, .3)
        u = Vector((math.cos(a), math.sin(a), 0))
        h = rng.uniform(1.6, 2.05)
        reach = rng.uniform(.45, .75)
        pts = [Vector((0, 0, .04)), u * reach * .15 + Vector((0, 0, h * .55)), u * reach * .55 + Vector((0, 0, h)), u * reach + Vector((0, 0, h - .18))]
        p += stalk([tuple(q) for q in pts], .030, .012, "pod_stem", 5)
        end = pts[-1]
        p.append(seg(end, end - Vector((0, 0, .14)), .010, .010, "pod_stem", 4))
        p.append(rev([(0, -.30), (.07, -.25), (.115, -.14), (.10, -.04), (.05, .0), (0, .01)], "pod_glow", 8, at=tuple(end - Vector((0, 0, .13)))))
    return [], p


def umbrella_leaf():
    """一根茎顶着一片超大的圆叶子，高约 2.5，叶子直径约 2.2，边缘往下垂"""
    p = stalk([(0, 0, -.1), (.06, 0, .9), (.20, .03, 1.8), (.30, .0, 2.30)], .07, .035, "umbrella_core", 7)
    top = rev([(0, 2.42), (.45, 2.40), (.85, 2.32), (1.10, 2.16), (1.16, 2.05)], "umbrella", 18, at=(.30, 0, 0))
    under = rev([(1.14, 2.03), (.85, 2.28), (.45, 2.36), (0, 2.38)], "umbrella", 18, at=(.30, 0, 0))        # 背面也要有，从底下看得见
    p += [top, under]
    for i in range(9):                                                    # 叶脉
        a = i * math.tau / 9
        u = Vector((math.cos(a), math.sin(a), 0))
        c = Vector((.30, 0, 0))
        p.append(wire([c + Vector((0, 0, 2.428)), c + u * .5 + Vector((0, 0, 2.408)), c + u * 1.0 + Vector((0, 0, 2.225))], .014, .006, "umbrella_core", 4))
    return [], p


def crystal():
    """一簇青色水晶，高约 1：六棱柱加尖头，斜着往外长"""
    rng = random.Random(21)
    p = []
    for i, (h, r) in enumerate(((1.0, .14), (.72, .11), (.60, .10), (.48, .08), (.40, .07), (.30, .06))):
        a = i * 2.2 + rng.uniform(-.2, .2)
        tilt = 0 if i == 0 else rng.uniform(.25, .55)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, segments=6, radius1=r, radius2=r * .92, depth=h * .72, cap_ends=True, matrix=Matrix.Translation((0, 0, h * .36)))
        bmesh.ops.create_cone(bm, segments=6, radius1=r * .92, radius2=0, depth=h * .28, cap_ends=True, matrix=Matrix.Translation((0, 0, h * .86)))
        o = _o(bm, "crystal")
        for f in o.data.polygons:
            f.use_smooth = False
        o.rotation_euler = (tilt * math.cos(a), tilt * math.sin(a), rng.uniform(0, 1))
        o.location = (math.cos(a) * .08 * (i > 0), math.sin(a) * .08 * (i > 0), -.04)
        p.append(o)
    return [], p


def alien_far():
    """远处的剪影：几棵蘑菇树挤在一起，极简"""
    p = []
    for (x, y, h, r) in ((0, 0, 5.2, 1.7), (1.4, .4, 3.8, 1.2), (-1.2, -.3, 4.2, 1.3)):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, segments=6, radius1=.16, radius2=.10, depth=h, cap_ends=False, matrix=Matrix.Translation((x, y, h / 2 - .2)))
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1, matrix=Matrix.Translation((x, y, h)) @ Matrix.Diagonal((r, r, r * .42, 1)))
        p.append(_o(bm, "far_alien"))
    return _shade(p), []


# ---- 泰坦
def _ice(seed, size, sub=2, flat=.0):
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    off = Vector((rng.uniform(0, 40),) * 3)
    for v in bm.verts:
        q = v.co.copy()
        q *= 1 + .14 * noise.noise(q * 1.4 + off)
        if q.z < -flat:
            q.z = -flat + (q.z + flat) * .25                               # 底下压平一点，坐在地上
        v.co = Vector((q.x * size[0], q.y * size[1], q.z * size[2]))
    return _o(bm, "ice")


def ice_boulder():
    """被风磨圆的冰块：直径约 1.5，旁边一块小的"""
    a = _ice(3, (.78, .66, .55), 2, .45)
    a.location = (0, 0, .45)
    b = _ice(9, (.34, .30, .24), 1, .4)
    b.location = (.82, .28, .14)
    return [], [a, b]


def ice_spire():
    """细高的冰柱：高约 2.5，旁边两根矮的"""
    rng = random.Random(6)
    p = []
    for (x, y, h, r, lx) in ((0, 0, 2.5, .30, .10), (.42, .18, 1.3, .18, -.12), (-.30, .28, .9, .14, .15)):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, segments=7, radius1=r, radius2=.015, depth=h, cap_ends=True, matrix=Matrix.Translation((0, 0, h / 2)))
        for v in bm.verts:
            k = v.co.z / h
            v.co.x += lx * k * k * h * .3 + rng.uniform(-.03, .03) * (1 - k)
            v.co.y += rng.uniform(-.03, .03) * (1 - k)
        o = _o(bm, "ice")
        for f in o.data.polygons:
            f.use_smooth = False
        o.location = (x, y, -.05)
        p.append(o)
    return [], p


ALL = [mushroom_tree, spiral_fern, tube_plant, lantern_pod, umbrella_leaf, crystal, alien_far, ice_boulder, ice_spire]
COLORS = {"shroom_stem": (.82, .78, .92, 1), "shroom_cap": (.30, .25, .62, 1), "shroom_glow": (.35, 1.0, .95, 1), "spiral": (.25, .70, .62, 1), "tube": (.55, .30, .70, 1),
          "tube_glow": (1.0, .45, .85, 1), "pod_stem": (.30, .45, .40, 1), "pod_glow": (1.0, .80, .35, 1), "umbrella": (.15, .55, .55, 1), "umbrella_core": (.70, .85, .55, 1),
          "crystal": (.40, .95, 1.0, 1), "far_alien": (.25, .30, .55, 1), "ice": (.80, .90, .98, 1)}


def preview(path):
    reset()
    x = 0.0
    for f in ALL:
        lv, solid = f()
        objs = list(lv) + ([join(solid, f.__name__)] if solid else [])
        lo = min(min((o.matrix_world @ v.co).x for v in o.data.vertices) for o in objs)
        hi = max(max((o.matrix_world @ v.co).x for v in o.data.vertices) for o in objs)
        for o in objs:
            o.location.x += x - lo
        x += hi - lo + .6
    for m in bpy.data.materials:
        m.diffuse_color = COLORS.get(m.name, (1, 0, 1, 1))
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'MATERIAL'
    sc.display.shading.light = 'STUDIO'
    sc.world = bpy.data.worlds.new("bg")
    sc.world.color = (.12, .14, .22)
    sc.render.resolution_x, sc.render.resolution_y = 2000, 760
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = x + .4
    sc.camera = cam
    cam.location = (x / 2 - .3, -30, 9)
    cam.rotation_euler = (math.radians(80), 0, 0)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", path)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    pv = [q.split("=", 1)[1] for q in a if q.startswith("--preview=")]
    a = [q for q in a if not q.startswith("--")]
    out = a[0] if a else os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "models", "outdoor")
    for f in ALL:
        n = f.__name__
        if a[1:] and n not in a[1:]:
            continue
        reset()
        lv, solid = f()
        if solid:
            join(solid, n)
        for i, o in enumerate(lv):
            o.name = f"{n}_leaves{i}"
        export(os.path.join(out, f"{n}.glb"))
        ms = [o for o in bpy.data.objects if o.type == 'MESH']
        top = max(max((o.matrix_world @ v.co).z for v in o.data.vertices) for o in ms)
        print("BUILT", n, "面", sum(len(o.data.polygons) for o in ms), "高 %.2f" % top, "槽", sorted({m.name for o in ms for m in o.data.materials}))
    if pv:
        preview(pv[0])
