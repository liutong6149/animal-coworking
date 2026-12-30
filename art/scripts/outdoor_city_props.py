"""第三套外景“山城小街”的小件和远景（2026-12-28，给“动物工友会3”）：黄桷树、路灯、电线杆和电线、路边摊、电瓶车、石梯、轻轨（梁、墩、车）、远处的拱桥。
楼房、店面、挡土墙、路面在 outdoor_city.py（动物工友会3 写），这里不碰。
约定和 outdoor_valley.py 一样：单位米，原点在底面中心（另有说明的除外），Z 向上，正面朝 -Y（进 Godot 后朝 +Z）；
材质只写槽名，颜色在 data/scenery/shancheng.json 的 slots 里。面数尽量少，很多会用 MultiMesh 批量画。
用法：blender -b --python outdoor_city_props.py -- [输出目录] [名字...] [--preview=文件夹]
  输出目录默认 game/assets/models/outdoor；--preview 每样单独拍一张放进那个文件夹（再用别的程序拼起来）。
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
from outdoor import leaves, _o
from outdoor_valley import flat_core
from outdoor_alien import seg, stalk, wire, rev


def bx(size, pos, slot, bevel=.0, segs=1, rot=(0, 0, 0)):
    """不加 WEIGHTED_NORMAL 的省事方块（大件远景用，面最少）"""
    return box(size, pos, slot, bevel, segs, rot) if bevel else box(size, pos, slot, 0, 1, rot)


# ---- 1 黄桷树：高约 8，树冠宽约 10 的伞形，粗矮的主干，板根，几缕气根
def huang_tree():
    cl = [((0, 0, 6.3), 2.6), ((3.0, .3, 5.6), 2.2), ((-3.0, -.2, 5.7), 2.2), ((.5, 2.6, 5.6), 2.0), ((-.4, -2.6, 5.5), 2.0), ((2.2, -1.9, 5.3), 1.7), ((-2.0, 2.0, 5.3), 1.7)]
    lv = leaves(cl, "huang", 11, .55, 31, .55)
    solid = flat_core(cl, "huang_core", .55)
    t = [seg((0, 0, -.25), (.05, 0, 2.3), .40, .30, "huang_bark", 9)]                       # 粗矮的主干（直径约 0.7）
    for a, b, r0, r1 in (((.05, 0, 2.0), (3.0, .3, 4.4), .26, .10), ((.05, 0, 2.0), (-3.0, -.2, 4.5), .26, .10), ((.05, 0, 2.1), (.5, 2.6, 4.3), .20, .08),
                         ((.05, 0, 2.1), (-.4, -2.6, 4.2), .20, .08), ((.05, 0, 2.2), (.2, .1, 5.0), .20, .08), ((1.5, .15, 3.2), (2.2, -1.9, 4.3), .11, .05), ((-1.5, -.1, 3.3), (-2.0, 2.0, 4.3), .11, .05)):
        t.append(seg(a, b, r0, r1, "huang_bark", 7))
    for i in range(6):                                                                    # 板根：贴着地往外爬
        a = i * math.tau / 6 + .3
        t.append(seg((0, 0, .55), (math.cos(a) * 1.15, math.sin(a) * 1.15, -.05), .22, .05, "huang_bark", 5))
    rng = random.Random(9)
    for x, y, z in ((2.4, .25, 4.0), (2.8, .3, 4.3), (-2.5, -.18, 4.1), (-2.0, -.12, 3.8), (.35, 2.0, 3.9), (-.3, -2.1, 3.8), (1.6, -1.4, 3.9)):     # 冠下垂下的细气根
        t.append(wire([(x, y, z), (x + rng.uniform(-.05, .05), y, z - 1.0), (x + rng.uniform(-.08, .08), y + rng.uniform(-.05, .05), z - rng.uniform(1.8, 2.4))], .025, .012, "huang_bark", 4))
    return [lv], solid + t


# ---- 2 路灯：杆高约 6，顶上往前（-Y）伸 1.2 的臂，挂一个灯罩
def street_lamp():
    p = [cyl(.17, .45, (0, 0, 0), "lamp_pole", .04, 10), seg((0, 0, .4), (0, 0, 6.0), .085, .06, "lamp_pole", 8),
         wire([(0, 0, 5.75), (0, -.25, 6.08), (0, -.75, 6.15), (0, -1.2, 6.05)], .045, .035, "lamp_pole", 6),
         rev([(.32, -.05), (.30, .03), (.18, .12), (.06, .16), (0, .16)], "lamp_pole", 10, at=(0, -1.2, 5.88)),     # 灯罩
         cyl(.28, .02, (0, -1.2, 5.82), "lamp_light", .005, 10)]                                                  # 灯罩下面发光的那片
    return [], p


# ---- 3 电线杆：水泥杆高 9（直径约 0.25），离顶 0.5、1.5 各一根横担，横担上四个瓷瓶，中部一个配电箱
#   横担沿 Y（和电线垂直）：电线沿 X 走，两头落在 y=±0.6 的瓷瓶上（见 WIRE_AT）
WIRE_AT = [(y, z) for z in (8.5 + .17, 7.5 + .17) for y in (-.6, .6)]


def power_pole():
    p = [seg((0, 0, -.2), (0, 0, 9.0), .145, .105, "pole_concrete", 10)]
    for z in (8.5, 7.5):
        p.append(bx((.10, 1.6, .10), (0, 0, z), "pole_metal"))
        p.append(seg((0, -.05, z - .05), (0, -.55, z - .40), .02, .02, "pole_metal", 4))              # 斜撑
        p.append(seg((0, .05, z - .05), (0, .55, z - .40), .02, .02, "pole_metal", 4))
        for y in (-.6, .6):
            p.append(rev([(.045, 0), (.06, .04), (.035, .07), (.05, .10), (.03, .14), (.02, .17), (0, .17)], "pole_concrete", 8, at=(0, y, z + .0)))      # 瓷瓶，顶在 z+0.17
    p += [bx((.40, .32, .62), (0, .30, 4.4), "pole_metal", .03, 2), bx((.44, .36, .04), (0, .30, 4.73), "pole_metal"),   # 配电箱
          bx((.05, .20, .05), (0, .12, 4.6), "pole_metal"), bx((.05, .20, .05), (0, .12, 4.2), "pole_metal"),
          wire([(0, .30, 4.1), (0, .25, 3.6), (0, .12, 3.2)], .02, .02, "pole_metal", 4)]
    return [], p


# ---- 4 一跨电线：长 20（x=-10..10），4 根，两头正好落在 power_pole 的瓷瓶上（y=±0.6，z=8.67 / 7.67），中间下垂约 0.8
def wire_span():
    p = []
    for k, (y, z) in enumerate(WIRE_AT):
        sag = .8 + .05 * k
        p.append(wire([(x, y, z - sag * (1 - (x / 10) ** 2)) for x in [-10 + i for i in range(21)]], .015, .015, "wire", 4))
    return [], p


# ---- 5 路边摊：矮折叠方桌 + 4 张红塑料凳 + 一个红塑料筐
def stools_set():
    p = [bx((.70, .70, .03), (0, 0, .485), "table_top", .012, 2)]
    for x in (-.31, .31):
        for y in (-.31, .31):
            p.append(seg((x, y, 0), (x * .95, y * .95, .47), .012, .012, "metal", 4))
    p += [bx((.66, .02, .02), (0, -.30, .14), "metal"), bx((.66, .02, .02), (0, .30, .14), "metal")]

    def stool(x, y, a):
        q = [bx((.28, .28, .035), (0, 0, .2825), "stool_red", .03, 2), bx((.24, .24, .03), (0, 0, .25), "stool_red", .01, 1)]
        for sx in (-.11, .11):
            for sy in (-.11, .11):
                q.append(seg((sx * 1.15, sy * 1.15, 0), (sx, sy, .26), .022, .018, "stool_red", 4))
        for o in q:
            bake_xform(o)
            o.data.transform(Matrix.Translation((x, y, 0)) @ Matrix.Rotation(a, 4, 'Z'))
        return q
    rng = random.Random(3)
    for x, y in ((-.62, -.05), (.60, .10), (.05, -.62), (-.08, .64)):
        p += stool(x, y, rng.uniform(-.4, .4))
    crate = [bx((.42, .30, .03), (0, 0, .015), "stool_red"), bx((.42, .02, .26), (0, -.14, .14), "stool_red"), bx((.42, .02, .26), (0, .14, .14), "stool_red"),
             bx((.02, .30, .26), (-.20, 0, .14), "stool_red"), bx((.02, .30, .26), (.20, 0, .14), "stool_red")]
    for i in range(6):                                                                      # 筐里的瓶子
        crate.append(rev([(.032, 0), (.034, .16), (.016, .22), (.012, .27), (0, .27)], "metal", 6, at=(-.13 + (i % 3) * .13, -.065 + (i // 3) * .13, .03)))
    for o in crate:
        bake_xform(o)
        o.data.transform(Matrix.Translation((.85, .55, 0)) @ Matrix.Rotation(.5, 4, 'Z'))
    return [], p + crate


# ---- 6 电瓶车：长约 1.7（沿 Y，车头朝 -Y），踏板式，后视镜、前大灯、后座
def _scooter(body):
    p = []
    for y in (-.62, .60):
        p.append(cyl(.22, .10, (-.05, y, .22), "tire", .04, 14, rot=(0, math.pi / 2, 0)))
        p.append(cyl(.10, .11, (-.055, y, .22), "metal", .02, 10, rot=(0, math.pi / 2, 0)))
    p += [bx((.30, .80, .10), (0, -.02, .30), body, .04, 2),                                  # 踏板
          bx((.44, .14, .62), (0, -.47, .62), body, .06, 2, rot=(-.30, 0, 0)),               # 前面的挡板
          bx((.30, .30, .10), (0, -.62, .38), body, .05, 2),                                 # 前挡泥
          bx((.40, .70, .36), (0, .38, .56), body, .10, 3),                                  # 后面的车身
          bx((.32, .62, .10), (0, .33, .79), "seat", .05, 3),                                # 座垫（前后两人坐）
          bx((.34, .14, .06), (0, .74, .73), "metal", .02, 1),                               # 后扶手
          seg((0, -.55, .55), (0, -.60, 1.02), .025, .025, "metal", 6),                      # 车把立柱
          bx((.62, .05, .05), (0, -.60, 1.03), "metal", .02, 1),                             # 车把
          bx((.24, .10, .16), (0, -.66, .98), body, .04, 2),                                 # 车头
          bx((.12, .02, .07), (0, -.715, .98), "lamp_light", .015, 1),                       # 前大灯
          bx((.12, .02, .04), (0, .745, .63), "lamp_light", .01, 1)]                         # 尾灯（同一个发光槽）
    for s in (1, -1):
        p += [seg((s * .24, -.60, 1.04), (s * .29, -.58, 1.22), .008, .008, "metal", 4),     # 后视镜
              bx((.09, .02, .06), (s * .30, -.58, 1.25), "metal", .015, 1)]
    return [], p


def scooter_a():
    return _scooter("scooter_a")


def scooter_b():
    return _scooter("scooter_b")


# ---- 7 石梯一段：宽 3，往 -Y 上爬：水平 9、升高 5（约 33 级，每级 0.15 高），两侧矮挡墙 + 金属扶手，底下填实到地面
#   原点在底面中心：梯子从 y=+4.5（地面）爬到 y=-4.5（高 5）
def stair_flight():
    from ship_props import prism_x
    n = 33
    run, rise = 9.0 / n, 5.0 / n
    pts = [(4.5, 0.0)]
    for i in range(n):
        y0, z1 = 4.5 - i * run, (i + 1) * rise
        pts += [(y0, z1), (y0 - run, z1)]
    pts += [(-4.5, 0.0)]
    p = [prism_x(pts, -1.5, 1.5, "stair_stone")]
    for s in (1, -1):                                                                       # 两侧矮挡墙（跟着坡，填到地面）
        p.append(prism_x([(4.7, 0), (4.7, .65), (-4.5, 5.65), (-4.5, 0)], s * 1.5, s * 1.72, "stair_stone"))
        top = [Vector((s * 1.38, 4.4 - k * 8.8 / 6, (k * 8.8 / 6 + .1) * 5 / 9 + .90)) for k in range(7)]
        p.append(wire(top, .025, .025, "rail_metal", 6))                                    # 扶手
        for q in top[::2]:
            p.append(seg((q.x, q.y, q.z - .90), q, .02, .02, "rail_metal", 4))
    return [], p


# ---- 8 轻轨轨道梁、墩子：原点都在梁的底面（按绝对高度摆，墩子往下伸进地里）
def rail_track():
    """一段梁：长 20（沿 X），高 1.6、宽 0.9，两侧一条细装饰线"""
    p = [bx((20.0, .90, 1.60), (0, 0, .80), "rail_concrete", .05, 1)]
    for s in (1, -1):
        p.append(bx((20.0, .02, .10), (0, s * .455, 1.05), "rail_trim"))
    return [], p


def rail_pylon():
    """T 形墩子：顶上一根横梁托住轨道梁（顶面在 z=0），柱子往下伸 30"""
    return [], [bx((1.6, 2.6, .80), (0, 0, -.40), "rail_concrete", .10, 2),
                seg((0, 0, -30.0), (0, 0, -.75), 1.0, .75, "rail_concrete", 10),
                bx((1.2, 1.4, .30), (0, 0, -.90), "rail_concrete", .08, 1)]


# ---- 9 轻轨列车：4 节，总长约 50（沿 X），跨座在梁上：车底中间留出包住梁的凹槽；原点在梁的顶面
def rail_train():
    p = []
    L, gap = 12.1, .45
    for k in range(4):
        x0 = -25.0 + k * (L + gap) + L / 2
        p += [bx((L, 2.9, 2.7), (x0, 0, 1.65), "train_body", .35, 2),                        # 车厢（底在梁顶上 0.3）
              bx((L - .6, .22, 1.2), (x0, .57, -.30), "train_body", .06, 1),                 # 两边的裙板，中间留出 0.9 宽的槽包住梁
              bx((L - .6, .22, 1.2), (x0, -.57, -.30), "train_body", .06, 1),
              bx((L - .3, 2.94, .16), (x0, 0, .95), "train_stripe")]                         # 蓝色腰线
        for s in (1, -1):
            for i in range(6):                                                               # 一排窗户
                p.append(bx((1.25, .03, .75), (x0 - L / 2 + 1.25 + i * 1.92, s * 1.455, 1.95), "train_window", .04, 1))
    for s in (1, -1):                                                                        # 两头圆圆的车头
        p.append(bx((2.4, 2.86, 2.5), (s * 24.6, 0, 1.55), "train_body", .95, 3))
        p.append(bx((.06, 1.9, .9), (s * 25.78, 0, 2.05), "train_window", .03, 1))
        p.append(bx((.06, 2.0, .14), (s * 25.80, 0, 1.05), "train_stripe"))
    return [], p


# ---- 10 远处跨江的拱桥：总长约 240（沿 X），中承式钢拱（拱高约 45），桥面离水面约 30；原点在桥面中心
def arch_bridge():
    p = [bx((240.0, 18.0, 2.4), (0, 0, -1.2), "bridge_deck")]
    span, z0, rise = 80.0, -26.0, 45.0
    za = lambda x: z0 + rise * (1 - (x / span) ** 2)
    for s in (1, -1):
        p.append(wire([(x, s * 9.5, za(x)) for x in [-span + i * 10 for i in range(17)]], 1.6, 1.6, "bridge_arch", 6))      # 拱肋
        for x in range(-56, 57, 8):                                                           # 吊杆（拱在桥面上面的那段）
            if za(x) > 1.5:
                p.append(seg((x, s * 9.5, 0), (x, s * 9.5, za(x)), .18, .18, "bridge_deck", 4))
        for x in range(-115, 116, 10):                                                       # 桥面两侧一排小灯
            p.append(bx((.5, .5, .5), (x, s * 9.2, .6), "bridge_light"))
    for x in (-40, -20, 0, 20, 40):                                                          # 两根拱肋之间的横撑
        p.append(bx((1.2, 19.0, 1.2), (x, 0, za(x)), "bridge_arch"))
    for x in (-span, span):                                                                  # 拱脚的墩
        p.append(bx((10.0, 24.0, 6.0), (x, 0, -29.0), "bridge_deck"))
    for x in (-112, -96, 96, 112):                                                           # 引桥的桥墩
        p.append(bx((3.0, 10.0, 28.0), (x, 0, -16.0), "bridge_deck"))
    return [], p


ALL = [huang_tree, street_lamp, power_pole, wire_span, stools_set, scooter_a, scooter_b, stair_flight, rail_track, rail_pylon, rail_train, arch_bridge]
COLORS = {"huang": "#5E9A45", "huang_core": "#2E5A32", "huang_bark": "#7A6650", "lamp_pole": "#3E4A48", "lamp_light": "#FFE2A8", "pole_concrete": "#A8A49C", "pole_metal": "#5A5E66",
          "wire": "#2A2A30", "stool_red": "#D8402F", "table_top": "#E8E2D2", "metal": "#9A9EA6", "scooter_a": "#E86A8A", "scooter_b": "#5AA0D8", "tire": "#1E1E22", "seat": "#2A2A2A",
          "stair_stone": "#C8C0B0", "rail_metal": "#6A6E76", "rail_concrete": "#B4B8C0", "rail_trim": "#2F8FD0", "train_body": "#F2F2EE", "train_stripe": "#2F8FD0", "train_window": "#FFE8C0",
          "bridge_arch": "#C86A3A", "bridge_deck": "#9A9EA6", "bridge_light": "#FFE0A0"}


def _rgb(h):
    h = h.lstrip("#")
    return tuple(((int(h[i:i + 2], 16) / 255) ** 2.2) for i in (0, 2, 4)) + (1,)


def preview_one(f, path):
    """单独拍一样：斜前方俯视，正交，按大小取景"""
    reset()
    lv, solid = f()
    objs = list(lv) + ([join(solid, f.__name__)] if solid else [])
    for m in bpy.data.materials:
        m.diffuse_color = _rgb(COLORS.get(m.name, "#FF00FF"))
    vs = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    c, size = (lo + hi) / 2, max((hi - lo).x, (hi - lo).y, (hi - lo).z)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'MATERIAL'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.show_cavity = True
    sc.world = bpy.data.worlds.new("bg")
    sc.world.color = (.55, .62, .72)
    sc.render.resolution_x = sc.render.resolution_y = 600
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = size * 1.25
    d = Vector((.55, -1.0, .55)).normalized()
    cam.location = c + d * size * 3
    cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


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
        vs = [o.matrix_world @ v.co for o in ms for v in o.data.vertices]
        r = max(math.hypot(v.x, v.y) for v in vs)
        print("BUILT", n, "面", sum(len(o.data.polygons) for o in ms), "高 %.2f～%.2f" % (min(v.z for v in vs), max(v.z for v in vs)), "半径 %.1f" % r, "槽", sorted({m.name for o in ms for m in o.data.materials}))
        if pv:
            os.makedirs(pv[0], exist_ok=True)
            preview_one(f, os.path.join(pv[0], n + ".png"))
