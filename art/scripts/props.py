"""家具和桌面小物。每个函数一件，原点在落地/落桌的中心，正面朝 -Y。
用法：blender -b --python props.py -- 输出目录 [名字...]（不写名字就全做）
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
from lib import _obj

ACC = {'glasses', 'headphones', 'necktie', 'scarf'}


def desk():
    p = [box((1.6, .78, .035), (0, 0, .7225), "wood", .010)]
    for x in (-.74, .74):
        p += [box((.045, .62, .03), (x, .02, .69), "metal_dark", .006), box((.045, .70, .03), (x, .0, .015), "metal_dark", .010),
              box((.045, .07, .67), (x, .06, .355), "metal_dark", .008)]
    p.append(box((1.42, .02, .28), (0, .30, .55), "metal_dark", .006))
    return p


def drawer():
    p = [box((.40, .52, .56), (0, 0, .32), "cabinet", .012)]
    for i, (z, h) in enumerate(((.50, .15), (.335, .15), (.15, .19))):
        p += [box((.37, .02, h), (0, -.262, z), "cabinet", .008), box((.13, .018, .014), (0, -.280, z + h * .22), "metal_dark", .006)]
    for x in (-.15, .15):
        for y in (-.2, .2):
            p.append(cyl(.02, .04, (x, y, 0), "metal_dark"))
    return p


def partition():
    """1.7 宽的隔断，自带边框；板面朝 -Y"""
    p = [box((1.66, .045, 1.02), (0, 0, .67), "fabric", .012), box((1.72, .06, .035), (0, 0, 1.195), "trim", .010),
         box((1.72, .06, .05), (0, 0, .135), "trim", .010)]
    for x in (-.845, .845):
        p += [box((.035, .06, 1.20), (x, 0, .61), "trim", .008), box((.05, .30, .02), (x, 0, .01), "trim", .008)]
    p.append(box((1.60, .006, .006), (0, -.026, .80), "trim", .002))
    return p


def partition_side():
    p = [box((.86, .045, .78), (0, 0, .55), "fabric", .012), box((.92, .06, .035), (0, 0, .955), "trim", .010)]
    for x in (-.445, .445):
        p.append(box((.035, .06, .96), (x, 0, .48), "trim", .008))
    p.append(box((.05, .062, .10), (-.445, 0, .60), "accent", .008))
    return p


def monitor():
    w, h = .74, .43
    p = [box((w, .026, h), (0, 0, .365), "plastic_dark", .009), box((w * .55, .03, h * .55), (0, .022, .365), "plastic_dark", .014),
         box((.05, .022, .24), (0, .045, .20), "metal_dark", .008), box((.24, .17, .012), (0, .03, .006), "metal_dark", .006)]
    return p + [screen_quad(w - .022, h - .022 - .006, (0, -.0136, .368))]


def keyboard():
    p = [box((.40, .135, .016), (0, 0, .012), "plastic_dark", .006, rot=(.05, 0, 0))]
    random.seed(2)
    for r in range(5):
        widths = {0: [1] * 13 + [1.9], 1: [1.5] + [1] * 12 + [1.4], 2: [1.8] + [1] * 11 + [2.1], 3: [2.3] + [1] * 10 + [2.6], 4: [1.3, 1.3, 1.3, 6.2, 1.3, 1.3, 1.3, .9]}[r]
        u = .384 / sum(widths); x = -.192
        for i, w in enumerate(widths):
            a = "accent" if (r, i) in ((0, 0), (3, 12 - 1), (4, 0)) else ("key_dark" if w > 1.25 and w < 5 else "key")
            y = .052 - r * .0258
            p.append(box((w * u - .0025, .0228, .010), (x + w * u / 2, y, .0245 + y * .05), a, .0035, 2, rot=(.05, 0, 0)))
            x += w * u
    return p


def mouse():
    o = blob([((0, 0, .012), (.031, .053, .024))], "key", .004, 4)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(0, 0, .001), plane_no=(0, 0, -1), clear_outer=True)
    bm.to_mesh(o.data); bm.free()
    return [o, box((.006, .016, .008), (0, -.026, .031), "accent", .003), box((.0015, .05, .003), (0, -.02, .0335), "key_dark", 0)]


def deskpad():
    return [box((.86, .34, .005), (0, 0, .0025), "pad", .0024, 2), box((.05, .035, .0008), (.38, -.135, .0054), "accent", 0)]


def mug():
    p = [lathe([(0, .004), (.030, .004), (.034, .0), (.038, .004), (.040, .015), (.040, .088), (.0385, .091), (.037, .088), (.037, .014), (0, .012)], (0, 0, 0), "ceramic"),
         cyl(.0368, .002, (0, 0, .074), "coffee", 0), tube([(.038, 0, .072), (.062, 0, .068), (.066, 0, .045), (.056, 0, .026), (.038, 0, .022)], .0058, "ceramic")]
    for s in (1, -1):   # 小爪印
        p.append(box((.001, .001, .001), (0, 0, .02), "ceramic", 0))
    for x, z, r in ((0, .040, .011), (-.014, .056, .0052), (-.005, .062, .0055), (.006, .062, .0055), (.015, .056, .0052)):
        a = x / .040
        p.append(cyl(r, .0016, (.0395 * math.sin(a), -.0395 * math.cos(a), z), "accent", 0, 16, rot=(math.pi / 2, 0, a)))
    return p


def coaster():
    return [cyl(.055, .006, (0, 0, 0), "pad", .002)]


def penpot():
    p = [lathe([(0, .003), (.034, .003), (.037, 0), (.038, .003), (.038, .098), (.036, .10), (.034, .098), (.034, .01), (0, .008)], (0, 0, 0), "metal_dark")]
    for i, (m, x, y, tx, ty, l) in enumerate((("accent", .012, .01, .16, -.10, .165), ("wood", -.014, .006, -.10, -.16, .172), ("fabric", .004, -.014, .10, .14, .16), ("accent2", -.006, .016, -.18, .06, .155))):
        p.append(cyl(.0042, l, (x, y, .01), m, .001, 8, rot=(tx, ty, 0)))
    return p


def notebook():
    p = [box((.15, .21, .016), (0, 0, .009), "paper", .001, 1), box((.156, .216, .0025), (0, 0, .0185), "accent", .001), box((.156, .216, .0025), (0, 0, .0012), "accent", .001),
         box((.005, .218, .0215), (.055, 0, .0100), "line", .001), box((.07, .045, .0006), (-.02, .045, .0200), "paper", 0)]
    return p


def papers():
    p = []
    for i, r in enumerate((.04, -.06, .02)):
        p.append(box((.21, .297, .0012), (0, 0, .001 + i * .0013), "paper", 0, rot=(0, 0, r)))
    for i in range(9):
        w = .15 if i % 4 != 3 else .09
        p.append(box((w, .004, .0003), (-.0 - (.15 - w) / 2, .11 - i * .022, .0045), "ink", 0, rot=(0, 0, .02)))
    return p


def pinboard():
    """贴在隔断上的便签和纸，正面朝 -Y，原点在板面中心"""
    p = [box((.19, .0012, .25), (-.28, -.001, .02), "paper", 0, rot=(0, .04, 0)), box((.085, .0012, .085), (-.09, -.001, .09), "accent", 0, rot=(0, -.06, 0)),
         box((.085, .0012, .085), (-.07, -.001, -.03), "accent2", 0, rot=(0, .05, 0)), box((.12, .0012, .09), (.06, -.001, .06), "paper", 0, rot=(0, .03, 0))]
    for i in range(6):
        w = .13 if i != 5 else .07
        p.append(box((w, .0006, .004), (-.28 - (.13 - w) / 2, -.0022, .10 - i * .028), "ink" if i else "accent", 0, rot=(0, .04, 0)))
    for x, z in ((-.28, .135), (-.09, .125), (-.07, .005), (.06, .097)):
        p.append(cyl(.0065, .008, (x, -.001, z), "trim", .002, 14, rot=(math.pi / 2, 0, 0)))
    return p


def plant():
    random.seed(5)
    p = [lathe([(0, 0), (.055, 0), (.060, .004), (.078, .115), (.081, .125), (.078, .130), (.072, .127), (.070, .11), (0, .108)], (0, 0, 0), "ceramic"), cyl(.071, .004, (0, 0, .108), "soil", 0)]
    for i in range(15):
        a = i * 2.4; ln = .15 + .10 * random.random(); lean = .35 + .65 * (i / 15); w = .024 + .012 * random.random()
        bm = bmesh.new(); rows = []
        for j in range(9):
            t = j / 8; r = math.sin(lean * t * 1.5) * ln * .75; z = ln * (t - .28 * lean * t * t) * 1.15
            ww = w * math.sin(math.pi * min(1, .12 + t * .88)) ** .7
            rows.append([bm.verts.new((r, s * ww, z + abs(s) * ww * .35)) for s in (-1, 0, 1)])
        for A, B in zip(rows, rows[1:]):
            for k in (0, 1):
                bm.faces.new((A[k], A[k + 1], B[k + 1], B[k]))
        me = bpy.data.meshes.new("l"); bm.to_mesh(me); bm.free()
        o = bpy.data.objects.new("l", me); bpy.context.scene.collection.objects.link(o); me.materials.append(mat("leaf" if i % 3 else "leaf_light"))
        for f in me.polygons: f.use_smooth = True
        s = o.modifiers.new("s", 'SOLIDIFY'); s.thickness = .0016; apply_mods(o)
        o.location = (.012 * math.cos(a), .012 * math.sin(a), .108); o.rotation_euler = (0, 0, a)
        p.append(o)
    return p


def big_plant():
    p = plant()
    for o in p:
        bake_xform(o); o.data.transform(Matrix.Scale(3.4, 4))
    return p


def lamp():
    return [cyl(.075, .014, (0, 0, 0), "metal_dark", .005), tube([(0, 0, .012), (0, .015, .16), (0, .0, .30), (0, -.09, .37)], .0065, "metal_dark"),
            lathe([(.012, .055), (.022, .052), (.068, 0), (.066, -.002), (.020, .046), (0, .048)], (0, -.115, .335), "accent", rot=(-.35, 0, 0)),
            blob([((0, -.115, .345), .021)], "lamp_glow", .005, 2)]


def chair():
    p = [blob([((0, 0, .47), (.235, .225, .045))], "fabric", .010, 8, warp=lambda c: (max(-.215, min(.215, c.x)), max(-.205, min(.205, c.y)), c.z)),
         blob([((0, .235, .74), (.215, .045, .20))], "fabric", .010, 8, warp=lambda c: (max(-.19, min(.19, c.x)), c.y + .25 * c.x * c.x * -1.6 - .0, max(.57, min(.92, c.z)))),
         box((.06, .02, .26), (0, .27, .56), "plastic_dark", .008), box((.06, .20, .02), (0, .18, .43), "plastic_dark", .008), box((.22, .22, .025), (0, 0, .42), "plastic_dark", .010),
         cyl(.022, .30, (0, 0, .13), "metal"), cyl(.032, .14, (0, 0, .11), "plastic_dark")]
    for i in range(5):
        a = i * math.tau / 5 + .3; c, s = math.cos(a), math.sin(a)
        p += [box((.27, .042, .028), (c * .145, s * .145, .10), "plastic_dark", .012, rot=(0, .10, a)), cyl(.028, .044, (c * .275 - s * .022, s * .275 + c * .022, .030), "plastic_dark", .010, 20, rot=(math.pi / 2, 0, a))]
    for s in (1, -1):
        p += [tube([(s * .14, .05, .43), (s * .27, .05, .44), (s * .285, .04, .56), (s * .285, .03, .635)], .012, "plastic_dark"), box((.055, .22, .024), (s * .285, .01, .645), "plastic_dark", .011)]
    return p


def speaker():
    return [box((.10, .11, .17), (0, 0, .085), "plastic_dark", .010), cyl(.036, .004, (0, -.0555, .062), "metal_dark", .001, rot=(math.pi / 2, 0, 0)), blob([((0, -.058, .062), (.018, .007, .018))], "plastic_dark", .003, 2),
            cyl(.017, .004, (0, -.0555, .130), "metal_dark", .001, rot=(math.pi / 2, 0, 0))]


def nameplate():
    """挂在隔断顶上的牌子；文字由游戏写"""
    return [box((.62, .018, .15), (0, 0, .085), "sign", .006), box((.016, .020, .11), (-.285, -.001, .085), "accent", .003), box((.03, .012, .03), (-.2, 0, .0), "trim", .002), box((.03, .012, .03), (.2, 0, .0), "trim", .002)]


def bookshelf():
    random.seed(11)
    p = [box((1.2, .32, .03), (0, 0, z), "wood", .006) for z in (.06, .44, .82, 1.20, 1.58)] + [box((.03, .32, 1.60), (x, 0, .80), "wood", .006) for x in (-.6, .6)] + [box((1.18, .012, 1.5), (0, .15, .82), "wood", 0)]
    mats = ["accent", "fabric", "accent2", "paper", "sign", "leaf", "cabinet"]
    for z in (.075, .455, .835, 1.215):
        x = -.56
        while x < .50:
            if random.random() < .13: x += .10 + .08 * random.random(); continue
            w = .022 + .03 * random.random(); h = .20 + .09 * random.random(); d = .17 + .05 * random.random()
            p.append(box((w - .002, d, h), (x + w / 2, .02 - (.2 - d) / 2, z + h / 2), random.choice(mats), .003, 2, rot=(0, random.choice((0, 0, 0, .05)), 0)))
            x += w
    return p


def rug():
    return [cyl(1.15, .012, (0, 0, 0), "rug", .005, 64), cyl(.92, .0128, (0, 0, 0), "rug2", .002, 64)]


def window():
    """2.2 x 1.7 的窗框，原点在洞口中心，墙厚 .2"""
    p = []
    for s in (1, -1):
        p += [box((.06, .24, 1.70), (s * 1.07, 0, 0), "trim_light", .008), box((2.2, .24, .06), (0, 0, s * .82), "trim_light", .008)]
    p += [box((.045, .06, 1.6), (x, .04, 0), "trim_light", .006) for x in (-.36, .36)] + [box((2.3, .34, .035), (0, -.08, -.865), "trim_light", .010)]
    return p


def ceiling_light():
    return [box((1.24, .34, .05), (0, 0, -.025), "trim_light", .008), box((1.16, .26, .012), (0, 0, -.052), "light_panel", .004)]


def wall_screen():
    return [box((2.5, .08, 1.52), (0, .0, 0), "sign", .020), box((2.5, .085, .035), (0, -.002, .745), "accent", .006), screen_quad(2.36, 1.3275, (0, -.0415, -.03))]


# ---- 配饰：原点对准小动物的锚点
def glasses():
    p = []
    for s in (1, -1):
        p.append(tube([(s * .085 + .046 * math.cos(a), -.036 + .010 * abs(math.cos(a)), .044 * math.sin(a)) for a in [i * math.tau / 12 for i in range(12)]], .0046, "metal_dark", cyclic=True))
        p.append(tube([(s * .130, -.028, .008), (s * .175, .03, .014), (s * .205, .13, .016)], .0036, "metal_dark"))
    p.append(tube([(-.040, -.036, .008), (0, -.042, .016), (.040, -.036, .008)], .0042, "metal_dark"))
    return p


def headphones():
    p = [tube([(.232 * math.sin(a), .0, -.175 + .232 * math.cos(a) * .94) for a in [-1.45, -1.0, -.5, 0, .5, 1.0, 1.45]], .0125, "sign")]
    for s in (1, -1):
        p += [blob([((s * .222, -.005, -.155), (.030, .058, .062))], "sign", .006, 6), blob([((s * .246, -.005, -.155), (.012, .036, .040))], "accent", .005, 3)]
    return p


def necktie():
    return [blob([((0, -.012, .0), (.020, .013, .016))], "accent", .004, 3),
            blob([(c, (r, .0065, r * .8)) for c, r in chain([(0, -.016, -.016), (0, -.020, -.060), (0, -.023, -.105), (0, -.025, -.142)], [.010, .0155, .0205, .004], 12)], "accent", .0032, 3)]


def scarf():
    ring = tube([(.098 * math.cos(a), .092 + .092 * math.sin(a), -.002 + .006 * math.sin(3 * a)) for a in [i * math.tau / 12 for i in range(12)]], .027, "accent", cyclic=True)
    end = blob(chain([(.05, -.005, -.01), (.062, -.040, -.06), (.066, -.052, -.13)], [.022, .025, .028]), "accent", .006, 4)
    return [ring, end]


def moving_box():
    """入职/离开时抱着的纸箱，里面露出一点私人物品"""
    w, d, h, t = .30, .22, .17, .006
    p = [box((w, d, t), (0, 0, t / 2), "cardboard", .001)]
    for s in (1, -1):
        p += [box((w, t, h), (0, s * d / 2, h / 2), "cardboard", .001), box((t, d, h), (s * w / 2, 0, h / 2), "cardboard", .001),
              box((w, .075, t * .7), (0, s * (d / 2 + .030), h - .012), "cardboard", .001, rot=(s * -.75, 0, 0)), box((.075, .012, .022), (0, s * (d / 2 + .003), h * .62), "ink", .004)]
    p += [box((.15, .03, .20), (-.06, .05, .12), "accent", .003, rot=(.1, .12, 0)), box((.13, .025, .19), (-.03, .0, .12), "fabric", .003, rot=(-.08, .05, 0)),
          cyl(.036, .08, (.08, -.03, .12), "ceramic", .004), blob([((.09, .05, .17), .045), ((.06, .06, .20), .032), ((.115, .04, .205), .030)], "leaf", .007, 2)]
    return p


def exec_desk():
    """领导和老板的大桌子：正面有挡板，坐在 -Y 侧"""
    p = [box((2.0, .92, .05), (0, 0, .715), "wood", .014), box((1.9, .03, .56), (0, .36, .40), "wood", .008), box((1.9, .036, .03), (0, .36, .15), "accent2", .004)]
    for x in (-.80, .80):
        p += [box((.34, .78, .60), (x, .0, .39), "wood", .012), box((.36, .80, .06), (x, 0, .05), "metal_dark", .008)]
        for i in range(3):
            p += [box((.30, .02, .17), (x, -.392, .20 + i * .19), "wood", .008), box((.10, .016, .012), (x, -.408, .20 + i * .19), "metal", .004)]
    return p


def desk_sign():
    return [box((.42, .02, .10), (0, 0, .055), "sign", .006, rot=(-.22, 0, 0)), box((.44, .07, .012), (0, .012, .006), "accent2", .004)]


def sofa():
    sq = lambda w, d, h: (lambda c: (max(-w, min(w, c.x)), max(-d, min(d, c.y)), c.z))
    p = [box((1.9, .80, .20), (0, 0, .20), "sofa", .05, 5), box((1.9, .20, .52), (0, .32, .50), "sofa", .07, 6)]
    for s in (1, -1):
        p += [box((.20, .82, .44), (s * .92, 0, .36), "sofa", .07, 6), box((.80, .64, .17), (s * .41, -.06, .375), "sofa", .06, 6), box((.78, .17, .40), (s * .41, .20, .62), "sofa", .07, 6, rot=(-.16, 0, 0))]
    p += [box((.38, .13, .38), (-.62, .03, .62), "accent", .055, 5, rot=(-.35, .10, .12)), box((.36, .13, .36), (.66, .04, .61), "accent2", .055, 5, rot=(-.32, -.12, -.10))]
    return p + [cyl(.022, .11, (x, y, 0), "wood") for x in (-.85, .85) for y in (-.3, .3)]


def coffee_table():
    p = [cyl(.42, .035, (0, 0, .36), "wood", .012, 56)] + [cyl(.02, .36, (.27 * math.cos(a), .27 * math.sin(a), 0), "wood", .005, 16, rot=(.10 * math.sin(a), -.10 * math.cos(a), 0)) for a in (.5, 2.6, 4.7)]
    for i, (m, r) in enumerate((("fabric", .1), ("accent", -.15), ("paper", .3))):
        p.append(box((.20, .27, .010), (-.12, .04, .400 + i * .011), m, .002, 1, rot=(0, 0, r)))
    return p


def picture():
    """一幅抽象风景挂画，正面朝 -Y"""
    p = [box((.92, .035, .68), (0, 0, 0), "wood", .008), box((.84, .012, .60), (0, -.016, 0), "paper", .002, 1)]
    p += [cyl(.075, .002, (.17, -.0225, .09), "accent2", 0, 32, rot=(math.pi / 2, 0, 0))]
    for z, m, h, ph in ((-.02, "wall_accent", .10, 0), (-.08, "fabric", .09, 1.4), (-.16, "leaf", .07, 2.9)):
        bm = bmesh.new(); n = 28; y = -.0232 - .0006 * ph
        top = [bm.verts.new((-.36 + .72 * i / n, y, z + h * .5 * math.sin(i / n * 5 + ph) + h * .4)) for i in range(n + 1)]
        bot = [bm.verts.new((-.36 + .72 * i / n, y, -.255)) for i in range(n + 1)]
        for i in range(n): bm.faces.new((bot[i], bot[i + 1], top[i + 1], top[i]))
        me = bpy.data.meshes.new("h"); bm.to_mesh(me); bm.free(); me.materials.append(mat(m)); o = bpy.data.objects.new("h", me); bpy.context.scene.collection.objects.link(o); p.append(o)
    return p


def water_cooler():
    return [box((.32, .34, .92), (0, 0, .46), "cabinet", .025, 4), box((.24, .02, .20), (0, -.17, .72), "metal_dark", .008), cyl(.012, .03, (-.05, -.195, .73), "accent", .003, 12), cyl(.012, .03, (.05, -.195, .73), "fabric", .003, 12),
            lathe([(0, 0), (.05, 0), (.055, .03), (.125, .10), (.135, .13), (.135, .20), (.128, .215), (.135, .23), (.135, .33), (.11, .37), (0, .375)], (0, 0, .92), "water_bottle")]


def floor_lamp():
    return [cyl(.15, .02, (0, 0, 0), "metal_dark", .006), cyl(.011, 1.42, (0, 0, .02), "metal_dark", .002), lathe([(.13, .30), (.20, 0), (.195, 0), (.125, .295)], (0, 0, 1.32), "lamp_shade", 48)]


def filing_cabinet():
    p = [box((.80, .42, 1.05), (0, 0, .54), "cabinet", .012)]
    for z in (.88, .55, .22):
        for x in (-.2, .2): p += [box((.37, .02, .29), (x, -.212, z), "cabinet", .008), box((.12, .016, .014), (x, -.228, z + .09), "metal_dark", .005)]
    for x, m, h in ((-.27, "accent2", .20), (.05, "accent2", .15)):   # 奖杯
        p += [box((.09, .09, .05), (x, 0, 1.09), "wood", .006), lathe([(0, 0), (.012, 0), (.012, .05), (.05, .09), (.055, h), (.048, h), (.04, .10), (0, .08)], (x, 0, 1.115), m, 32)]
    return p


# ---- 咖啡娱乐间
def coffee_bar():
    """2.2 米的吧台：咖啡机、糖果罐、杯子；人站在 -Y 侧"""
    p = [box((2.2, .60, .045), (0, 0, .7225), "wood", .012), box((2.12, .52, .64), (0, .02, .38), "cabinet", .010), box((2.06, .46, .07), (0, .03, .035), "metal_dark", .006)]
    for i in range(4):
        x = -.795 + i * .53
        p += [box((.50, .02, .56), (x, -.245, .39), "wall_accent" if i % 2 else "cabinet", .010), box((.12, .018, .014), (x, -.262, .61), "metal_dark", .006)]
    x = -.52                                     # 咖啡机
    p += [box((.46, .36, .06), (x, .06, .775), "accent", .02, 4), box((.46, .16, .30), (x, .16, .93), "accent", .03, 5), box((.50, .38, .11), (x, .05, 1.11), "accent", .035, 6), box((.40, .22, .012), (x, -.02, .812), "metal_dark", .004)]
    for d in (-.11, .11):
        p += [cyl(.036, .05, (x + d, -.03, 1.01), "metal", .006), cyl(.041, .022, (x + d, -.03, .992), "metal_dark", .005), box((.024, .13, .022), (x + d, -.12, 1.003), "wood", .009),
              cyl(.020, .02, (x + d, -.146, 1.115), "metal", .005, 20, rot=(math.pi / 2, 0, 0))]
    p += [cyl(.028, .012, (x, -.138, 1.115), "ceramic", .003, 24, rot=(math.pi / 2, 0, 0))]
    for i, (dx, dy) in enumerate(((-.14, .02), (-.05, .02), (.04, .02), (.13, .02), (-.10, .11), (.0, .11), (.10, .11))):
        p.append(lathe([(0, .004), (.026, 0), (.036, .055), (.033, .055), (.024, .008), (0, .010)], (x + dx, dy, 1.166), "ceramic", 24))
    p += [lathe([(0, .004), (.030, 0), (.040, .072), (.037, .072), (.028, .010), (0, .012)], (x - .11, -.03, .82), "ceramic", 28)]
    random.seed(8)                               # 糖果罐
    for jx, h in ((.32, .20), (.52, .15)):
        p += [lathe([(0, .004), (.070, 0), (.080, .02), (.080, h), (.062, h + .02), (.058, h + .02), (.074, h - .004), (.074, .02), (0, .012)], (jx, .06, .745), "glass", 36), lathe([(0, .03), (.012, .03), (.018, .045), (.012, .058), (0, .06), ], (jx, .06, .745 + h + .018), "accent", 20), cyl(.066, .03, (jx, .06, .745 + h + .016), "accent", .008)]
        for k in range(int(h * 150)):
            a = random.random() * math.tau; rr = .056 * math.sqrt(random.random())
            p.append(blob([((jx + rr * math.cos(a), .06 + rr * math.sin(a), .765 + k * .72 * h / int(h * 150) * .95), .016)], ("accent", "accent2", "flower_b", "leaf_light", "fabric")[k % 5], .006, 2, target=60))
    p += [box((.30, .22, .02), (.86, .02, .757), "wood", .008)]     # 点心
    for i, (dx, dy) in enumerate(((-.08, .03), (.01, .05), (.09, .02), (-.03, -.045), (.06, -.05))):
        p += [cyl(.036, .016, (.86 + dx, .02 + dy, .768), "cardboard", .007, 20)] + [blob([((.86 + dx + .016 * math.cos(a), .02 + dy + .016 * math.sin(a), .784), .005)], "coffee", .003, 1, target=40) for a in (.4, 2.4, 4.6)]
    return p


def snack_machine():
    p = [box((.86, .66, 1.72), (0, 0, .90), "accent", .035, 5), box((.80, .60, .06), (0, 0, .03), "metal_dark", .006), box((.56, .02, 1.12), (-.105, -.326, 1.08), "sign", .010),
         box((.50, .008, .028), (-.105, -.338, 1.60), "lamp_shade", .002), box((.16, .02, .52), (.295, -.326, 1.30), "sign", .010), box((.12, .008, .07), (.295, -.338, 1.49), "lamp_shade", .003), box((.50, .03, .17), (-.105, -.322, .32), "metal_dark", .012)]
    for i in range(12):
        p.append(cyl(.012, .006, (.265 + .03 * (i % 3), -.336, 1.40 - .035 * (i // 3)), "ceramic", .002, 14, rot=(math.pi / 2, 0, 0)))
    m = ("accent2", "flower_b", "leaf_light", "ceramic", "fabric", "accent")
    for j in range(5):
        p.append(box((.52, .012, .012), (-.105, -.340, .60 + j * .20), "metal", .003))
        for i in range(5):
            c = m[(i * 2 + j) % 6]; x = -.305 + i * .10
            p.append(cyl(.032, .115, (x, -.345, .608 + j * .20), c, .008, 18) if j % 2 else box((.072, .03, .125), (x, -.350, .675 + j * .20), c, .012))
    return p


def pingpong():
    """1.7×0.9 的小号球桌，长边沿 X"""
    p = [box((1.70, .90, .035), (0, 0, .4625), "fabric", .008), box((.62, .05, .06), (0, .30, .415), "metal_dark", .008), box((.62, .05, .06), (0, -.30, .415), "metal_dark", .008)]
    for s in (1, -1):
        p += [box((1.70, .018, .002), (0, s * .438, .4808), "paper", 0), box((.018, .90, .002), (s * .838, 0, .4808), "paper", 0)]
        for t in (1, -1):
            p.append(box((.05, .05, .44), (s * .62, t * .32, .22), "metal_dark", .010))
        p.append(cyl(.008, .115, (0, s * .47, .475), "metal", .002, 12))
    p += [box((1.70, .010, .002), (0, 0, .4808), "paper", 0), box((.006, .94, .085), (0, 0, .530), "net", 0), box((.010, .94, .012), (0, 0, .577), "paper", .003)]
    return p


def paddle():
    """原点在握把处，拍面朝 -Y，往 +Z 伸"""
    d = lambda y, m, t: cyl(.062, t, (0, y, .135), m, .003, 36, rot=(math.pi / 2, 0, 0))
    return [box((.024, .020, .09), (0, 0, .035), "wood", .009, 4), d(.004, "wood", .008), d(-.004, "accent", .004), d(.008, "metal_dark", .004)]


def pong_ball():
    return [blob([((0, 0, 0), .021)], "ceramic", .005, 2, target=400)]


def tv_stand():
    p = [box((1.50, .38, .30), (0, .02, .22), "wood", .012), box((1.42, .32, .07), (0, .03, .035), "metal_dark", .006), box((.46, .02, .24), (-.49, -.175, .22), "cabinet", .008), box((.46, .02, .24), (.49, -.175, .22), "cabinet", .008),
         box((.34, .22, .05), (0, -.03, .255), "sign", .012, 4), box((.05, .004, .008), (.10, -.142, .258), "accent", .001),
         box((.36, .20, .02), (0, .06, .38), "metal_dark", .008), box((.06, .04, .16), (0, .09, .44), "metal_dark", .008), box((1.24, .045, .73), (0, .06, .83), "plastic_dark", .014), screen_quad(1.19, .67, (0, .036, .835))]
    return p


def gamepad():
    """原点在中间，按键朝上（+Z），正面朝 -Y"""
    p = [blob(chain([(-.062, -.030, -.010), (-.045, .010, .0), (0, .014, .002), (.045, .010, .0), (.062, -.030, -.010)], [.018, .022, .020, .022, .018], 8), "ceramic", .004, 6, target=1500)]
    for x, y, m in ((.040, .014, "accent"), (.054, .002, "accent2"), (.028, .002, "fabric"), (.040, -.010, "leaf_light")):
        p.append(cyl(.0055, .006, (x, y, .019), m, .002, 12))
    return p + [box((.026, .008, .006), (-.042, .003, .021), "metal_dark", .002), box((.008, .026, .006), (-.042, .003, .021), "metal_dark", .002)]


def beanbag():
    """懒人沙发，坐的方向朝 -Y"""
    return [blob([((0, 0, .17), (.42, .42, .17)), ((0, .15, .33), (.34, .24, .20)), ((0, .24, .46), (.22, .14, .12))], "accent2", .014, 26, warp=lambda c: (c.x, c.y, max(.004, c.z))), blob([((0, .30, .575), (.035, .02, .03))], "accent", .006, 3)]


def lollipop():
    """原点在棒子下端"""
    p = [cyl(.0048, .15, (0, 0, 0), "paper", .001, 12), lathe([(0, -.013), (.034, -.011), (.044, 0), (.034, .011), (0, .013)], (0, 0, .18), "flower_b", 32, rot=(math.pi / 2, 0, 0))]
    n = 46; pts = [((.004 + .034 * i / n) * math.cos(i * .33), -.0125, .18 + (.004 + .034 * i / n) * math.sin(i * .33)) for i in range(n)]
    return p + [tube(pts[::2], .0042, "paper", 8)]


def blossom():
    """摸头时冒出来的小花：五片花瓣，原点在花心，正面朝 -Y"""
    p = [blob([((0, 0, 0), (.012, .005, .012))] + [((.0195 * math.sin(i * math.tau / 5), 0, .0195 * math.cos(i * math.tau / 5)), (.0145, .0062, .0145)) for i in range(5)], "petal_a", .0018, 6, target=1800)]
    return p + [blob([((0, -.004, 0), (.0095, .0065, .0095))], "petal_heart", .0016, 4, target=500)]


def _hug(x, y, up=0.0, r=.23):
    """贴着圆脑袋的弧度往下弯"""
    return (x, y, math.sqrt(r * r - y * y) - r - x * x * 1.6 + up)


def hand():
    """老板的右手（卡通手套，没有胳膊）：掌心朝下，手指朝 -Y，拇指在 +X；原点在掌心里。手指另做，好让它动"""
    palm = [((0, .012, 0), (.056, .056, .030)), ((0, -.022, -.002), (.055, .034, .027)), ((.022, .030, -.004), (.036, .034, .028))]
    thumb = chain([_hug(.036, .026, -.004), _hug(.070, .000, -.004), _hug(.088, -.036, -.006)], [.026, .0235, .0215], 8)
    p = [blob(palm + thumb + chain([(0, .040, .001), (0, .058, .002)], [.038, .034], 4), "glove", .004, 10, target=5000)]
    for x in (-.024, 0, .024):      # 手背上的三道缝线
        p.append(tube([(x * .8, .030, .0285 - abs(x) * .10), (x, .010, .0305 - abs(x) * .12), (x * 1.15, -.012, .0275 - abs(x) * .12)], .0021, "glove_line", 8))
    ring = [(.030, -.009), (.041, -.0085), (.0455, -.004), (.0455, .004), (.041, .0085), (.030, .009)]       # 腕口一圈细边，后面收圆
    return p + [lathe(ring, (0, .074, .002), "accent", 40, rot=(-math.pi / 2, 0, 0)), blob([((0, .074, .002), (.040, .022, .040))], "glove", .003, 8, target=2500)]


def hand_fingers():
    """三根胖手指，原点在指根"""
    o, y0 = [], -.040
    for x, k, l in ((-.037, -.052, .100), (0, 0, .112), (.037, .050, .098)):
        pts = [_hug(x, y0 + .006, -.001), _hug((x + k) / 2, y0 - l * .5, -.001), _hug(k, y0 - l * .86, -.003)]
        o += chain([(a, b - y0, c) for a, b, c in pts], [.0225, .0225, .0215], 9)
    return [blob(o, "glove", .0036, 8, target=5000)]


def door_leaf():
    """关着的门扇，原点在底边中间，两面一样"""
    p = [box((1.0, .045, 2.13), (0, 0, 1.075), "door", .006)]
    for s in (1, -1):
        p += [box((.70, .012, .78), (0, s * .021, .56), "door", .010), box((.70, .012, .74), (0, s * .021, 1.52), "door", .010), box((.92, .006, .16), (0, s * .024, .11), "metal", .002),
              cyl(.026, .012, (.40, s * .022, 1.02), "metal", .003, 20, rot=(-s * math.pi / 2, 0, 0)), tube([(.40, s * .034, 1.02), (.40, s * .066, 1.02), (.36, s * .070, 1.02), (.29, s * .070, 1.02)], .010, "metal", 10)]
    return p


def easel():
    """立着的告示板，板面朝 -Y，中心高 1.02；字由游戏写"""
    p = [box((.86, .030, .60), (0, 0, 1.02), "wood", .010), box((.78, .012, .52), (0, -.014, 1.02), "paper", .004), box((.90, .07, .03), (0, -.02, .70), "wood", .006)]
    for x, y, tx, ty in ((-.40, .03, .10, -.06), (.40, .03, .10, .06), (0, .06, -.36, 0)):
        p.append(tube([(x, y, 1.38 if x else 1.25), (x * 1.12, y + (.02 if x else .40), 0.0)], .017, "wood", 10))
    return p


def ladder():
    """人字梯"""
    p = [box((.40, .20, .035), (0, 0, 1.22), "accent", .008)]
    for s in (1, -1):
        for t in (1, -1):
            p.append(tube([(s * .17, t * .07, 1.21), (s * .23, t * .34, .0)], .017, "metal", 10))
        p.append(tube([(s * .205, .23, .50), (s * .205, -.23, .50)], .007, "metal_dark", 8))
    for i in range(4):
        k = (i + 1) / 5; p.append(box((.34 + .11 * (1 - k), .085, .022), (0, -.07 - .27 * (1 - k), 1.21 * k), "metal", .004))
    return p


def paint_bucket():
    return [lathe([(0, 0), (.095, 0), (.105, .006), (.112, .19), (.118, .195), (.118, .205), (.106, .205), (.104, .165), (0, .165)], (0, 0, 0), "metal", 36), cyl(.103, .004, (0, 0, .165), "wall_mint", .001, 36),
            tube([(.113, 0, .18), (.09, -.10, .10), (0, -.150, .055), (-.09, -.10, .10), (-.113, 0, .18)], .004, "metal_dark", 8), blob([((.108, -.03, .16), (.012, .016, .045)), ((.106, .02, .175), (.012, .014, .03))], "wall_mint", .004, 3, target=500)]


def carton():
    """封好的大纸箱"""
    w, d, h = .54, .42, .40
    return [box((w, d, h), (0, 0, h / 2), "cardboard", .008), box((w + .003, .06, h * .003 + .001), (0, 0, h), "paper", 0), box((.002, .06, .11), (w / 2 + .0005, 0, h - .055), "paper", 0), box((.002, .06, .11), (-w / 2 - .0005, 0, h - .055), "paper", 0),
            box((.16, .002, .10), (.12, -d / 2 - .0005, .15), "paper", 0), box((.10, .002, .010), (.12, -d / 2 - .002, .17), "ink", 0), box((.07, .002, .010), (.105, -d / 2 - .002, .145), "ink", 0)]


def bench():
    p = [box((1.40, .085, .032), (0, y, .41), "wood", .008) for y in (-.145, -.048, .048, .145)]
    for s in (1, -1):
        p += [tube([(s * .52, -.15, 0), (s * .52, -.13, .385), (s * .52, .13, .385), (s * .52, .15, 0)], .014, "metal_dark", 10), box((.05, .36, .014), (s * .52, 0, .388), "metal_dark", .003)]
    return p


def cafe_table():
    return [cyl(.34, .030, (0, 0, .575), "wood", .010, 56), cyl(.024, .56, (0, 0, .015), "metal_dark", .003, 20), cyl(.19, .020, (0, 0, 0), "metal_dark", .008, 40),
            cyl(.045, .012, (.03, .06, .605), "ceramic", .004, 24), blob([((.03, .06, .655), .040), ((.055, .05, .690), .028), ((.005, .075, .695), .026)], "leaf", .006, 2, target=700)]


def stool():
    return [cyl(.175, .075, (0, 0, .355), "accent", .030, 44), cyl(.150, .020, (0, 0, .338), "wood", .004, 40)] + [tube([(.10 * math.cos(a), .10 * math.sin(a), .345), (.165 * math.cos(a), .165 * math.sin(a), 0)], .014, "wood", 10) for a in (.785, 2.356, 3.927, 5.498)]


def phone():
    """大屏手机，原点在中间，屏幕朝 -Y"""
    return [box((.078, .012, .142), (0, 0, 0), "accent2", .009, 4), box((.068, .002, .128), (0, -.0062, 0), "phone_glow", .0008, 1),
            cyl(.010, .003, (-.022, .006, .050), "metal_dark", .001, 16, rot=(-math.pi / 2, 0, 0)), cyl(.010, .003, (.002, .006, .050), "metal_dark", .001, 16, rot=(-math.pi / 2, 0, 0))]


def _arc(r0, r1, z0, z1, half, material, bevel=.010, n=72):
    """圆弧形的板，圆心在原点，弧朝 -Y；half 是半角（度）"""
    bm = bmesh.new()
    rings = []
    for i in range(n + 1):
        a = math.radians(-half + 2 * half * i / n)
        rings.append([bm.verts.new((r * math.sin(a), -r * math.cos(a), z)) for r, z in ((r0, z0), (r1, z0), (r1, z1), (r0, z1))])
    for a, b in zip(rings, rings[1:]):
        for k in range(4):
            bm.faces.new([a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]])
    bm.faces.new(rings[0]); bm.faces.new(rings[-1])
    bm.edges.ensure_lookup_table()
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > .6]
    if bevel:
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=3, profile=.5, affect='EDGES')
    o = _obj(bm, "p", material)
    m = o.modifiers.new("wn", 'WEIGHTED_NORMAL'); m.keep_sharp = False
    return apply_mods(o)


def meeting_table():
    """弧形会议桌：员工坐外圈，老板站在圆心"""
    p = [_arc(1.58, 2.22, .700, .740, 88, "wood", .012), _arc(1.68, 1.70, .10, .700, 85, "cabinet", .003), _arc(1.672, 1.680, .575, .600, 85, "accent", .002), _arc(1.66, 1.72, .02, .10, 85.4, "metal_dark", .006)]
    for d in (-84, -56, -28, 0, 28, 56, 84):
        a = math.radians(d); x, y = 2.10 * math.sin(a), -2.10 * math.cos(a)
        p += [cyl(.024, .70, (x, y, 0), "metal_dark", .003, 20), cyl(.048, .012, (x, y, 0), "metal_dark", .004, 24)]
    return p


def laptop_base():
    """笔记本的下半部分，键盘朝 -Y 那边的人"""
    p = [box((.44, .285, .018), (0, 0, .009), "metal", .007, 4), box((.390, .125, .003), (0, .055, .0185), "plastic_dark", .001), box((.130, .078, .002), (0, -.085, .0185), "metal_dark", .001)]
    for j in range(4):
        n = 12 - (j == 3) * 5
        for i in range(n):
            w = .374 / n
            p.append(box((w - .005, .023, .004), (-.187 + w * (i + .5), .100 - j * .029, .0212), "key", .0015, 1))
    return p


def laptop_lid():
    """上半部分，原点在转轴；里外两面都是屏幕（老板站对面也看得到）"""
    return [box((.44, .012, .270), (0, 0, .137), "metal", .005, 4), box((.424, .0135, .252), (0, 0, .139), "plastic_dark", .003, 2), box((.10, .0138, .006), (0, 0, .008), "accent", .002),
            screen_quad(.410, .2293, (0, -.0072, .139), "screen_in"), screen_quad(.410, .2293, (0, .0072, .139), "screen_out", rot=(0, 0, math.pi))]


def laptop_shut():
    """合上的，夹在怀里走路用；原点在中间，盖子朝 -Y"""
    return [box((.36, .030, .235), (0, 0, 0), "metal", .009, 4), cyl(.030, .003, (0, -.0145, 0), "accent", .001, 32, rot=(math.pi / 2, 0, 0))]


def whiteboard():
    return [box((2.74, .030, 1.60), (0, .010, 0), "metal", .012), box((1.0, .070, .018), (0, -.030, -.800), "metal", .006),
            box((.12, .018, .018), (-.22, -.036, -.782), "accent", .006), box((.12, .018, .018), (-.06, -.036, -.782), "sign", .006), box((.11, .035, .030), (.18, -.036, -.776), "accent2", .006),
            screen_quad(2.66, 1.49625, (0, -.0062, .004))]


ALL = [meeting_table, laptop_base, laptop_lid, laptop_shut, whiteboard, phone, door_leaf, easel, ladder, paint_bucket, carton, bench, cafe_table, stool, coffee_bar, snack_machine, pingpong, paddle, pong_ball, tv_stand, gamepad, beanbag, lollipop, blossom, hand, hand_fingers, exec_desk, desk_sign, sofa, coffee_table, picture, water_cooler, floor_lamp, filing_cabinet, moving_box, desk, drawer, partition, partition_side, monitor, keyboard, mouse, deskpad, mug, coaster, penpot, notebook, papers, pinboard, plant, big_plant, lamp, chair, speaker,
       nameplate, bookshelf, rug, window, ceiling_light, wall_screen, glasses, headphones, necktie, scarf]


def build(things, folder=None):
    a = sys.argv[sys.argv.index("--") + 1:]
    for f in things:
        n = f.__name__
        if a[1:] and n not in a[1:]:
            continue
        reset()
        parts = f()
        scr = [o for o in parts if o.name.startswith("screen")]
        join([o for o in parts if o not in scr], n)
        export(os.path.join(a[0], folder or ("accessories" if n in ACC else "props"), f"{n}.glb"))
        print("BUILT", n)


if __name__ == "__main__":
    build(ALL)
