"""小动物员工。所有物种用同一套部件名，动画代码只认名字：
body / head / arm_L arm_R / leg_L leg_R / tail / ear_L ear_R / eyes / lids
另有空物体 anchor_face、anchor_top、anchor_neck 给配饰用。
用法：blender -b --python animals.py -- 输出目录 cat shiba ...
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from lib import *

NECK = 0.385
HEAD = dict(
    cat=dict(skull=(.215, .185, .175), cheek=(.105, .085, .10, .085), muzzle=[((0, -.165, .098), (.062, .045, .042))], eye=(.088, .165, .030, .036), nose=(.0165, .011, .011)),
    shiba=dict(skull=(.205, .182, .172), cheek=(.112, .095, .10, .10), muzzle=[((0, -.18, .092), (.068, .075, .052))], eye=(.080, .172, .023, .028), nose=(.026, .016, .018)),
    bunny=dict(skull=(.198, .18, .178), cheek=(.095, .088, .095, .09), muzzle=[((0, -.165, .10), (.05, .038, .038))], eye=(.094, .168, .030, .037), nose=(.014, .010, .009)),
    bear=dict(skull=(.215, .19, .18), cheek=(.105, .09, .10, .085), muzzle=[((0, -.18, .095), (.074, .055, .055))], eye=(.080, .172, .020, .023), nose=(.027, .017, .019)),
    # 新来的
    panda=dict(skull=(.222, .195, .185), cheek=(.115, .095, .10, .092), muzzle=[((0, -.18, .092), (.070, .050, .050))], eye=(.080, .172, .021, .025), nose=(.024, .015, .016)),
    koala=dict(skull=(.205, .185, .178), cheek=(.105, .090, .098, .088), muzzle=[((0, -.165, .092), (.066, .040, .044))], eye=(.092, .168, .020, .024), nose=(.030, .021, .044)),
    hamster=dict(skull=(.200, .180, .172), cheek=(.116, .100, .112, .086), muzzle=[((0, -.170, .098), (.044, .034, .032))], eye=(.090, .172, .027, .033), nose=(.012, .009, .008)),
    capybara=dict(skull=(.172, .188, .160), cheek=(.080, .095, .090, .092), muzzle=[((0, -.130, .098), (.122, .110, .084)), ((0, -.205, .096), (.112, .066, .076)), ((0, -.150, .165), (.098, .085, .050))], eye=(.122, .226, .017, .018), nose=None),
    duck=dict(skull=(.198, .182, .185), cheek=(.095, .085, .100, .088), muzzle=[], eye=(.096, .182, .024, .033), nose=None),
    penguin=dict(skull=(.206, .185, .182), cheek=(.105, .085, .100, .086), muzzle=[], eye=(.082, .172, .022, .028), nose=None),
    fox=dict(skull=(.205, .18, .165), cheek=(.13, .09, .095, .085), muzzle=[((0, -.17, .088), (.058, .06, .042)), ((0, -.215, .084), (.036, .05, .03))], eye=(.085, .162, .024, .031), nose=(.020, .014, .014)),
)
BIRDS = ('duck', 'penguin')                          # 翅膀、嘴、脚蹼
DARK_PAWS = ('fox', 'panda')
PLAIN_PAWS = ('koala', 'capybara', 'duck', 'penguin')
HC = Vector((0, 0, .165))  # 头心，相对脖子


def ear(kind):
    """返回左耳（+X 侧），原点在耳根"""
    if kind in ('cat', 'fox', 'shiba'):
        h, w, d = dict(cat=(.135, .072, .032), fox=(.17, .078, .034), shiba=(.115, .066, .036))[kind]
        o = blob([((0, 0, h * .42), (w, d, h * .60))], "fur", .006, 6,
                 warp=lambda c: (c.x * (1.05 - .80 * ss(0, h, c.z)), c.y * (1.1 - .5 * ss(0, h, c.z)) + (.010 * (1 - min(1, (c.x / w) ** 2)) if c.y < 0 else 0), c.z))
        inner = lambda p, n: ss(.35, .75, -n.y) * (1 - ss(.55, .85, abs(p.x) / (w * (1.05 - .80 * ss(0, h, p.z)) + 1e-4))) * (1 - ss(h * .62, h * .85, p.z))
        tip = (lambda p: ss(h * .55, h * .75, p.z)) if kind == 'fox' else (lambda p: 0)
        paint(o, lambda p, n: (0, inner(p, n), tip(p)))
        return o, dict(cat=(.115, .015, .285), fox=(.118, .015, .275), shiba=(.115, .01, .285))[kind], (.05, .30, 0)
    if kind == 'bunny':
        o = blob([((0, 0, .15), (.046, .024, .175))], "fur", .006, 6)
        paint(o, lambda p, n: (0, ss(.4, .8, -n.y) * (1 - ss(.018, .032, abs(p.x))) * ss(.0, .06, p.z) * (1 - ss(.26, .30, p.z)), 0))
        return o, (.072, .02, .30), (.10, .16, 0)
    if kind == 'duck':      # 头顶两撮翘起来的呆毛
        o = blob(chain([(0, 0, -.010), (.004, .012, .030), (.020, .040, .052), (.034, .064, .040)], [.013, .012, .009, .005], 8), "fur", .0035, 3)
        paint(o, lambda p, n: (0, 0, 0))
        return o, (.008, .010, .345), (0, 0, 0)
    if kind == 'penguin':   # 没有耳朵
        return empty("ear", (0, 0, 0)), (.1, 0, .28), (0, 0, 0)
    if kind == 'koala':     # 毛茸茸的大耳朵
        o = blob([((.010, 0, .030), (.088, .036, .080)), ((.062, .004, .000), (.040, .028, .042)), ((.050, .004, .075), (.040, .026, .036)), ((-.004, .004, .098), (.040, .026, .026)), ((.030, 0, -.030), (.046, .028, .030))], "fur", .006, 5)
        paint(o, lambda p, n: (ss(.35, .75, -n.y) * ss(.082, .050, math.hypot(p.x - .014, p.z - .028)), ss(.45, .8, -n.y) * ss(.050, .026, math.hypot(p.x - .012, p.z - .022)) * .55, 0))
        return o, (.165, .012, .232), (0, .30, 0)
    if kind == 'capybara':
        o = blob([((0, .004, .018), (.034, .022, .036))], "fur", .005, 6)
        paint(o, lambda p, n: (0, 0, ss(.45, .8, -n.y) * ss(.026, .012, math.hypot(p.x, p.z - .020)) * .8))
        return o, (.108, .055, .285), (.1, .55, 0)
    if kind == 'hamster':
        o = blob([((0, 0, .024), (.050, .024, .048))], "fur", .005, 7)
        paint(o, lambda p, n: (0, ss(.45, .8, -n.y) * (1 - ss(.022, .036, Vector((p.x, 0, p.z - .026)).length)), 0))
        return o, (.122, .012, .288), (0, .42, 0)
    if kind == 'panda':
        o = blob([((0, 0, .028), (.064, .036, .062))], "fur", .006, 8)
        paint(o, lambda p, n: (0, 0, 1))
        return o, (.148, .01, .278), (0, .55, 0)
    o = blob([((0, 0, .028), (.062, .034, .06))], "fur", .006, 8)
    paint(o, lambda p, n: (0, ss(.45, .8, -n.y) * (1 - ss(.026, .042, Vector((p.x, 0, p.z - .03)).length)), 0))
    return o, (.142, .01, .272), (0, .55, 0)


def tail(kind):
    if kind == 'cat':
        o = blob(chain([(0, .0, 0), (0, .10, -.01), (.02, .19, .06), (.03, .20, .17), (.0, .235, .25)], [.027, .027, .027, .026, .024]), "fur", .006, 4)
        paint(o, lambda p, n: (ss(.19, .215, p.z), 0, 0))
    elif kind == 'shiba':
        o = blob(chain([(0, 0, 0), (0, .07, .06), (0, .06, .15), (0, -.01, .155), (0, .005, .095)], [.035, .045, .048, .042, .028]), "fur", .006, 6)
        paint(o, lambda p, n: (ss(.02, .05, .05 - p.y) * ss(.05, .1, p.z), 0, 0))
    elif kind == 'fox':
        o = blob(chain([(0, 0, 0), (0, .12, .0), (0, .24, .07), (0, .30, .20), (0, .30, .30)], [.03, .06, .082, .068, .018]), "fur", .008, 8)
        paint(o, lambda p, n: (ss(.19, .225, p.z), 0, 0))
    elif kind == 'duck':
        o = blob([((0, .0, -.01), (.060, .045, .042)), ((0, .045, .012), (.046, .040, .028)), ((0, .080, .040), (.030, .030, .020)), ((0, .100, .062), (.015, .018, .014))], "fur", .005, 5)
        paint(o, lambda p, n: (0, 0, 0))
    elif kind == 'penguin':
        o = blob([((0, .010, -.005), (.046, .035, .028)), ((0, .045, -.022), (.030, .035, .015))], "fur", .005, 4)
        paint(o, lambda p, n: (0, 0, 0))
    else:
        r = dict(bunny=.05, hamster=.020, capybara=.018, koala=.024).get(kind, .034)
        o = blob([((0, .02, 0), r), ((.015, .035, .012), r * .8), ((-.012, .035, -.01), r * .8)], "fur", .006, 4)
        paint(o, lambda p, n: (1 if kind == 'bunny' else 0, 0, 0))
    return o


def face_mask(kind):
    def f(p, n):
        x, y, z = p.x, p.y, p.z
        front = ss(.02, .10, -y)
        blush = ss(.034, .014, math.hypot(abs(x) - .135, z - .098)) * front * .75
        if kind == 'cat':    # 白下巴 + 眉心白道
            w = max(ss(.105, .075, math.hypot(x * .92, (z - .075) * 1.15)), ss(.030, .012, abs(x) + max(0, z - .20) * .35) * ss(.27, .20, z)) * front
            back = ss(-.02, .06, y)
            st = max(ss(.013, .006, abs(abs(x) - .036 * k)) * ss(.21, .25, z) * (1 - ss(.315, .335, z)) * front * ss(-.02, -.06, y) for k in (0, 1))
            st = max(st, back * max(ss(.014, .006, abs(z - h - .25 * x * x)) * ss(.02, .05, abs(x)) for h in (.12, .18, .24)))
            st = max(st, max(ss(.010, .005, abs(z - h + .20 * (abs(x) - .2))) for h in (.115, .150)) * ss(.165, .185, abs(x)) * ss(.05, .02, y))
            return w, blush, st * .55
        if kind == 'shiba':  # 白腮、白眉点
            w = max(ss(.165, .125, math.hypot(x * .86, (z - .055) * 1.35)), ss(.024, .014, math.hypot(abs(x) - .062, (z - .245) * 1.3))) * front
            return w, blush, 0
        if kind == 'fox':
            w = ss(.012, -.012, z - .105 - .28 * max(0, abs(x) - .045)) * ss(-.02, .06, -y)
            return w, blush * .6, 0
        if kind == 'panda':  # 眼圈往外下方斜
            u, v = abs(x) - .092, z - .160
            u, v = u * .82 + v * .57, v * .82 - u * .57
            ring = ss(1.12, .88, math.hypot(u / .040, v / .056)) * front
            return ss(.095, .070, math.hypot(x, (z - .095) * 1.2)) * front, blush * .9, ring
        if kind == 'koala':
            w = ss(.100, .070, math.hypot(x * .95, (z - .062) * 1.25)) * front
            return w, blush, 0
        if kind == 'hamster':  # 白腮帮子、背上一道深色
            w = max(ss(.018, -.018, z - .120 - .10 * abs(x)) * ss(.0, .08, -y), ss(.020, .010, abs(x) + max(0, z - .20) * .25) * ss(.27, .20, z) * front)
            back = ss(.030, .016, abs(x)) * ss(.0, .06, y + max(0, z - .30) * .8) * ss(.10, .2, z)
            return w, blush, back * .75
        if kind == 'capybara':  # 鼻头一片颜色深
            d = ss(.112, .060, math.hypot(x * .82, (z - .150) * 1.25)) * ss(.17, .24, -y)
            return ss(.070, .045, math.hypot(x * .8, (z - .045) * 1.5)) * ss(.1, .2, -y) * .8, ss(.032, .012, math.hypot(abs(x) - .150, z - .110)) * ss(.02, .08, -y) * .75, d * .50
        if kind == 'duck':
            return 0, blush, 0
        if kind == 'penguin':  # 白脸：两边圆，额头中间尖下来
            e = min(math.hypot((abs(x) - .070) / .098, (z - .160) / .100), math.hypot(x / .150, (z - .080) / .105))
            return ss(1.05, .93, e) * ss(-.01, .05, -y), blush, 0
        if kind == 'bear':
            return ss(.095, .070, math.hypot(x, (z - .095) * 1.2)) * front, blush, 0
        return ss(.080, .050, math.hypot(x, (z - .09) * 1.1)) * front, blush, 0
    return f


def empty(name, pos):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.location = pos
    return e


def beak(kind, head):
    """鸟嘴：单独一种材质，颜色在形象文件里"""
    if kind == 'duck':
        p, _ = surface_y(head, 0, .120)
        y = p.y
        up = blob([((0, y - .012, .124), (.054, .044, .024)), ((0, y - .050, .118), (.064, .042, .015)), ((0, y - .076, .121), (.056, .026, .011))], "beak", .004, 5)
        lo = blob([((0, y - .010, .104), (.042, .038, .014)), ((0, y - .040, .099), (.046, .034, .010))], "beak", .004, 4)
        holes = [blob([((s * .015, y - .044, .1335), (.0050, .0066, .0034))], "line", .0016, 1) for s in (1, -1)]
        return [up, lo] + holes
    p, _ = surface_y(head, 0, .122)
    y = p.y
    return [blob([((0, y - .004, .124), (.030, .022, .017)), ((0, y - .026, .118), (.017, .020, .010)), ((0, y - .042, .111), (.008, .010, .006))], "beak", .0032, 4)]


def build(kind, out):
    reset()
    H = HEAD[kind]
    # ---- 身体
    body = blob([((0, .0, .13), (.148, .128, .135)), ((0, 0, .24), (.122, .106, .13)), ((0, 0, .35), (.075, .07, .07))], "fur", .008, 10)
    paint(body, lambda p, n: (ss(.09, .06, math.hypot(p.x, (p.z - .12) * .9)) * ss(.02, .08, -p.y), 0, 0))
    # 毛衣：比身体大一圈的壳，下摆和领口加一道罗纹
    sw = blob([((0, .0, .145), (.161, .141, .125)), ((0, 0, .24), (.137, .121, .13)), ((0, 0, .345), (.088, .083, .06))], "cloth", .008, 10)
    bm = bmesh.new(); bm.from_mesh(sw.data)
    for z, no in ((.085, (0, 0, -1)), (.375, (0, 0, 1))):
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(0, 0, z), plane_no=no, clear_outer=True)
    bm.to_mesh(sw.data); bm.free()
    hem = tube([(.150 * math.cos(a), .131 * math.sin(a), .086) for a in [i * math.tau / 12 for i in range(12)]], .012, "cloth_trim", cyclic=True)
    col = tube([(.082 * math.cos(a), .077 * math.sin(a), .372) for a in [i * math.tau / 12 for i in range(12)]], .017, "cloth_trim", cyclic=True)
    cloth = join([sw, hem, col], "sweater")
    body.name = "body"

    # ---- 头
    parts = [(tuple(HC), H['skull'])]
    cx, cy, cr, cz = H['cheek']
    for s in (1, -1):
        parts.append(((s * cx, -.055, cz), (cr, cy, cr * .82)))
    head = blob(parts + H['muzzle'], "fur", .0065, 14, target=16000)
    paint(head, face_mask(kind))
    ex, ez, ew, eh = H['eye']
    eyes, lids = [], []
    for s in (1, -1):
        p, n = surface_y(head, s * ex, ez)
        rot = n.to_track_quat('-Y', 'Z').to_euler()
        rot.x *= .4
        e = blob([((0, 0, 0), (ew, ew * .55, eh))], "eye", .004, 3)
        e.location = p + n * .002; e.rotation_euler = rot
        eyes.append(e)
        for dx, dz, r in ((.36, .38, .30), (-.34, -.36, .15)):
            hl = blob([((0, 0, 0), (ew * r, ew * .12, ew * r))], "eye_shine", .0022, 1)
            q = Matrix.Translation(p + n * .002) @ rot.to_matrix().to_4x4()
            hl.location = q @ Vector((dx * ew, -ew * .50, dz * eh)); hl.rotation_euler = rot
            eyes.append(hl)
        # 闭眼时显示的弯线
        w = ew * 1.05
        l = tube([tuple(surface_y(head, s * ex + t * w, ez - .006 - .010 * (1 - t * t))[0] + Vector((0, -.002, 0))) for t in (-1, -.5, 0, .5, 1)], .0042, "line")
        lids.append(l)
    if kind in BIRDS:
        nose, mouth = beak(kind, head), []
    elif kind == 'capybara':          # 宽鼻头：两个分开的鼻孔，中间一道线连到嘴
        nose, mouth = [], []
        for s in (1, -1):
            p, n = surface_y(head, s * .034, .150)
            h = blob([((0, 0, 0), (.012, .005, .0085))], "nose", .0022, 2)
            h.location = p + n * .001; h.rotation_euler = (n.to_track_quat('-Y', 'Z').to_euler().x, s * .5, n.to_track_quat('-Y', 'Z').to_euler().z)
            nose.append(h)
        on = lambda x, z: tuple(surface_y(head, x, z)[0] + Vector((0, -.0012, 0)))
        mouth = [tube([on(0, .118), on(0, .100), on(0, .084)], .0030, "line")] + [tube([on(0, .084), on(s * .022, .070), on(s * .046, .072)], .0030, "line") for s in (1, -1)]
    else:
        p, n = surface_y(head, 0, H['muzzle'][-1][0][2] + H['muzzle'][-1][1][2] * (.35 if kind == 'koala' else .55))
        nose = blob([((0, 0, 0), H['nose'])], "nose", .003, 3)
        nose.location = p + Vector((0, -.003, 0))
        nz = p.z - H['nose'][2]
        nose = [nose]
        mw = H['muzzle'][-1][1][0] * (.30 if kind == 'capybara' else .52)
        mouth = [tube([tuple(surface_y(head, s * t * mw, nz - .004 - .018 * math.sin(min(t, 1) * math.pi * .78))[0] + Vector((0, -.0012, 0))) for t in (0, .25, .5, .75, 1)], .0030, "line") for s in (1, -1)]
    whisk = []
    if kind == 'cat':
        for s in (1, -1):
            for dz, up in ((.012, .012), (-.012, -.008)):
                a, _ = surface_y(head, s * .105, .095 + dz)
                whisk.append(tube([tuple(a), tuple(a + Vector((s * .045, -.012, up * .6))), tuple(a + Vector((s * .09, .004, up)))], .0014, "line", 8))
    feat = join(nose + mouth + whisk, "face")
    eyes = join(eyes, "eyes")
    lids = join(lids, "lids")

    # ---- 四肢：静止时垂直向下，转动交给游戏
    limbs = []
    dark = 1 if kind in DARK_PAWS else 0
    pale = 0 if dark or kind in PLAIN_PAWS else 1
    bird = kind in BIRDS
    for s, side in ((1, 'L'), (-1, 'R')):
        arm = blob(chain([(0, 0, 0), (0, 0, -.12), (0, -.004, -.225)], [.043, .040, .046], 10), "fur", .006, 6)
        if bird:            # 翅膀：扁的，往下收窄
            bpy.data.objects.remove(arm)
            arm = blob([(c, (r * .62, r * 1.45, r * 1.1)) for c, r in chain([(0, 0, -.01), (0, .004, -.10), (0, -.002, -.185), (0, -.016, -.245)], [.042, .046, .036, .018], 10)], "fur", .005, 5)
        paint(arm, lambda p, n: (pale * ss(-.185, -.205, p.z), 0, dark * ss(-.13, -.17, p.z)))
        cut = -.075 if bird else -.165
        sl = blob(chain([(0, 0, .004), (0, 0, -.09), (0, 0, -.15)], [.056, .053, .054], 10), "cloth", .006, 6)
        bm = bmesh.new(); bm.from_mesh(sl.data)
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(0, 0, cut), plane_no=(0, 0, -1), clear_outer=True)
        bm.to_mesh(sl.data); bm.free()
        if bird:            # 短袖，袖口按翅膀的扁形放宽
            for v in sl.data.vertices:
                v.co.x *= .82; v.co.y *= 1.22
        cuff = tube([((.041 if bird else .049) * math.cos(a), (.060 if bird else .049) * math.sin(a), cut + .002) for a in [i * math.tau / 8 for i in range(8)]], .010, "cloth_trim", cyclic=True)
        sleeve = join([sl, cuff], f"sleeve_{side}")
        arm.name = f"arm_{side}"
        leg = blob(chain([(0, 0, 0), (0, 0, -.08), (0, -.012, -.135)], [.060, .054, .052], 8) + [((0, -.045, -.150), (.054, .078, .038))], "fur", .007, 8)
        if bird:            # 短腿加脚蹼
            bpy.data.objects.remove(leg)
            leg = blob(chain([(0, 0, 0), (0, 0, -.06), (0, -.006, -.105)], [.060, .052, .036], 8), "fur", .006, 6)
            foot = blob([((0, 0, -.125), (.026, .026, .040)), ((0, -.040, -.166), (.046, .062, .016))] + [((t * .036, -.085 + .012 * abs(t), -.169), (.021, .034, .013)) for t in (-1, 0, 1)], "beak", .005, 4)
            foot.name = f"foot_{side}"; foot.parent = leg
        paint(leg, lambda p, n: (pale * ss(-.105, -.125, p.z), 0, dark * ss(-.07, -.11, p.z)))
        leg.name = f"leg_{side}"
        limbs.append((arm, sleeve, leg, s))
    t = tail(kind); t.name = "tail"

    # ---- 组装
    def attach(o, par, pos):
        o.parent = par
        o.location = pos
    cloth.parent = body
    attach(head, body, (0, 0, NECK)); head.name = "head"
    for o in (feat, eyes, lids):
        o.parent = head
    for s, side in ((1, 'L'), (-1, 'R')):
        e, pos, rot = ear(kind)
        if s < 0 and e.data:
            e.data.transform(Matrix.Scale(-1, 4, (1, 0, 0))); e.data.flip_normals()
        e.name = f"ear_{side}"
        attach(e, head, (s * pos[0], pos[1], pos[2]))
        e.rotation_euler = (rot[0], s * rot[1], 0)
    for arm, sleeve, leg, s in limbs:
        attach(arm, body, (s * .128, -.005, .315)); sleeve.parent = arm
        attach(leg, body, (s * .078, -.02, .055))
    attach(t, body, (0, .115, .075))
    fy = surface_y(head, 0, ez)[0].y
    attach(empty("anchor_face", (0, 0, 0)), head, (0, fy, ez))
    attach(empty("anchor_top", (0, 0, 0)), head, (0, 0, HC.z + H['skull'][2]))
    attach(empty("anchor_neck", (0, 0, 0)), body, (0, -.092, NECK - .025))
    export(os.path.join(out, f"{kind}.glb"))
    print("BUILT", kind, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH'))


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    for k in a[1:]:
        build(k, a[0])
