"""可选房间（健身房、餐厅、图书馆）的家具。约定和 props.py 一样：原点在落地中心，正面朝 -Y。
用法：blender -b --python props_rooms.py -- 输出目录 [名字...]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
from props import build

FLAT = (math.pi / 2, 0, 0)          # 让圆柱朝 -Y 躺下
SIDE = (0, math.pi / 2, 0)          # 沿 X 躺下


# ---- 健身房
def treadmill():
    """人站在 z=0.125 的跑带上，脸朝 +Y（屏幕在那头）"""
    p = [box((.74, 1.50, .085), (0, 0, .062), "cabinet", .030, 4), box((.52, 1.36, .012), (0, -.03, .118), "plastic_dark", .004), box((.74, .26, .10), (0, .64, .115), "accent", .035, 5)]
    for s in (1, -1):
        p += [box((.085, 1.30, .020), (s * .318, -.05, .115), "metal_dark", .006), tube([(s * .33, .62, .10), (s * .33, .66, .55), (s * .32, .60, .90)], .022, "metal"),
              tube([(s * .32, .60, .74), (s * .33, .36, .77), (s * .33, .16, .74)], .018, "metal_dark"), box((.05, .10, .03), (s * .30, -.70, .015), "metal_dark", .008)]
    p += [box((.62, .05, .30), (0, .60, .93), "cabinet", .022, 5, rot=(-.30, 0, 0)), box((.40, .006, .19), (0, .572, .945), "phone_glow", .002, 1, rot=(-.30, 0, 0)), box((.60, .10, .03), (0, .53, .79), "accent", .012)]
    for i in range(9):                                     # 跑带上的横纹
        p.append(box((.50, .012, .003), (0, -.62 + i * .14, .1245), "metal_dark", 0))
    return p


def dumbbell():
    """原点在握把中间，沿 X"""
    p = [cyl(.0115, .13, (-.065, 0, 0), "metal", .002, 18, rot=SIDE)]
    for s in (1, -1):
        p += [cyl(.040, .030, (s * .058 - .015, 0, 0), "accent", .009, 26, rot=SIDE), cyl(.030, .020, (s * .080 - .010, 0, 0), "accent2", .007, 24, rot=SIDE)]
    return p


def dumbbell_rack():
    p = []
    for s in (1, -1):
        p += [box((.05, .40, .035), (s * .72, 0, .018), "metal_dark", .010), box((.045, .06, .84), (s * .72, .13, .42), "metal_dark", .010, rot=(-.14, 0, 0))]
    m = ("accent", "accent2", "fabric", "flower_b", "leaf_light")
    for j, (y, z, n, k) in enumerate(((-.10, .24, 4, 1.35), (.02, .50, 5, 1.08), (.12, .76, 6, .86))):
        p += [box((1.44, .20, .022), (0, y, z - .055), "metal_dark", .006, rot=(-.22, 0, 0)), box((1.44, .020, .05), (0, y - .10, z - .062), "metal", .006)]
        for i in range(n):
            x = -.60 + (i + .5) * 1.20 / n
            p += [cyl(.012 * k, .15 * k, (x, y + .075 * k, z), "metal", .002, 14, rot=FLAT)] + [cyl(.047 * k, .036 * k, (x, y + s * .055 * k + .018 * k, z), m[(i + j) % 5], .010, 24, rot=FLAT) for s in (1, -1)]
    return p


def punching_bag():
    p = [cyl(.30, .11, (0, 0, 0), "plastic_dark", .040, 48), cyl(.30, .02, (0, 0, .055), "accent2", .006, 48), cyl(.045, .24, (0, 0, .10), "metal", .006, 24), cyl(.165, .66, (0, 0, .33), "accent", .070, 48)]
    for z in (.45, .85):
        p.append(cyl(.169, .035, (0, 0, z), "ceramic", .006, 48))
    return p


def yoga_mat():
    return [box((.62, 1.50, .012), (0, 0, .008), "flower_b", .005, 3), box((.54, 1.42, .002), (0, 0, .0145), "petal_d", 0)]


# ---- 餐厅
def buffet():
    """2.6 米的自助餐台；人站在 -Y 侧拿，厨师侧在 +Y"""
    p = [box((2.6, .70, .045), (0, 0, .7225), "wood", .012), box((2.52, .60, .64), (0, .02, .38), "cabinet", .010), box((2.46, .54, .07), (0, .03, .035), "metal_dark", .006), box((2.6, .16, .022), (0, -.43, .645), "metal", .008)]
    for i in range(5):
        p.append(box((.48, .018, .50), (-1.0 + i * .5, -.285, .37), "accent2" if i % 2 else "cabinet", .010))
    random.seed(4)
    food = (("leaf_light", "accent"), ("accent2", "ceramic"), ("accent", "leaf"), ("coffee", "accent2"), ("flower_b", "leaf_light"))
    for i, (a, b) in enumerate(food):
        x = -1.0 + i * .5
        p += [box((.42, .40, .030), (x, .02, .752), "metal", .012), box((.36, .34, .012), (x, .02, .764), "metal_dark", .006)]
        for k in range(16):
            p.append(blob([((x - .13 + .26 * random.random(), -.10 + .24 * random.random(), .778 + .018 * random.random()), (.040, .034, .024))], a if k % 3 else b, .008, 2, target=90))
    for s in (1, 0, -1):                                    # 玻璃罩
        p.append(tube([(s * 1.24, .28, .745), (s * 1.24, .28, 1.05), (s * 1.24, .04, 1.19)], .011, "metal", 10))
    p += [box((2.52, .36, .008), (0, .10, 1.155), "glass", .002, rot=(-.52, 0, 0)), tube([(-1.24, .04, 1.19), (1.24, .04, 1.19)], .010, "metal", 10)]
    for j in range(6):                                      # 一摞盘子
        p.append(lathe([(0, .002), (.055, 0), (.085, .012), (.083, .015), (.054, .005), (0, .006)], (1.20, -.20, .746 + j * .009), "ceramic", 32))
    return p


def _plate(x, y, z, a, b, seed):
    random.seed(seed)
    p = [lathe([(0, .003), (.065, 0), (.105, .016), (.102, .020), (.064, .006), (0, .008)], (x, y, z), "ceramic", 36)]
    for k in range(5):
        t = k * 1.257 + seed; p.append(blob([((x + .034 * math.cos(t), y + .034 * math.sin(t), z + .020), (.026, .022, .016))], a if k % 2 else b, .006, 2, target=90))
    return p


def dining_table():
    """直径 1.1 米的圆桌，四个座位在四个正方向"""
    p = [cyl(.55, .032, (0, 0, .573), "wood", .012, 64), cyl(.045, .55, (0, 0, .02), "metal_dark", .006, 24), cyl(.28, .024, (0, 0, 0), "metal_dark", .010, 48), cyl(.17, .010, (0, 0, .605), "accent2", .003, 48)]
    for i, (a, b) in enumerate((("leaf_light", "accent"), ("accent2", "coffee"), ("flower_b", "leaf_light"), ("accent", "accent2"))):
        t = i * math.pi / 2; p += _plate(.375 * math.sin(t), -.375 * math.cos(t), .605, a, b, i + 1)
        p.append(lathe([(0, .004), (.024, 0), (.030, .070), (.027, .070), (.022, .008), (0, .010)], (.41 * math.sin(t + .42), -.41 * math.cos(t + .42), .605), "water_bottle", 24))
    p += [lathe([(0, .004), (.030, 0), (.042, .035), (.022, .075), (.028, .095), (.024, .095), (.018, .075), (0, .06)], (0, 0, .615), "ceramic", 32)]
    for a, h in ((.3, .16), (2.4, .14), (4.4, .18)):
        x, y = .035 * math.cos(a), .035 * math.sin(a)
        p += [tube([(0, 0, .67), (x * .5, y * .5, .62 + h * .6), (x, y, .615 + h)], .003, "leaf", 6), blob([((x + .014 * math.cos(b), y + .014 * math.sin(b), .620 + h), .013) for b in (0, 1.26, 2.51, 3.77, 5.03)], "petal_a", .004, 2, target=160), blob([((x, y, .628 + h), .008)], "petal_heart", .003, 1, target=60)]
    return p


def pendant():
    """吊灯，原点在天花板，往下垂 0.95 米"""
    return [cyl(.055, .022, (0, 0, -.022), "metal_dark", .006, 28), cyl(.0045, .72, (0, 0, -.74), "metal_dark", .001, 10),
            lathe([(.024, -.70), (.030, -.72), (.120, -.78), (.200, -.90), (.196, -.904), (.115, -.788), (.022, -.728)], (0, 0, 0), "accent", 48), blob([((0, 0, -.85), .055)], "lamp_shade", .008, 3, target=400)]


def bowl():
    """端在手里的一碗饭，原点在碗底"""
    return [lathe([(0, .006), (.030, .004), (.034, 0), (.036, .006), (.062, .030), (.074, .062), (.070, .062), (.056, .030), (0, .014)], (0, 0, 0), "accent", 40), blob([((0, 0, .050), (.060, .060, .026)), ((.012, -.010, .066), (.034, .034, .016))], "ceramic", .006, 6, target=700)]


def chopsticks():
    """原点在手握的地方，往 -Y 伸"""
    return [cyl(.0042, .20, (s * .008, .05, .004 * s), "wood", .001, 10, rot=(math.pi / 2, 0, s * .03), r2=.0026) for s in (1, -1)]


# ---- 图书馆
def _books(p, x0, x1, y, z, depth, hmax, seed):
    random.seed(seed); mats = ["accent", "fabric", "accent2", "paper", "sign", "leaf", "cabinet", "flower_b", "wall_accent"]; x = x0
    while x < x1 - .05:
        r = random.random()
        if r < .07:
            x += .07 + .06 * random.random(); continue
        if r < .12 and x < x1 - .26:                        # 平放的一摞
            for j in range(3):
                p.append(box((.21, depth * .78, .030), (x + .11, y, z + .016 + j * .032), random.choice(mats), .004, 2, rot=(0, 0, .06 * (random.random() - .5))))
            x += .24; continue
        w = .024 + .030 * random.random(); h = hmax * (.68 + .28 * random.random()); d = depth * (.72 + .22 * random.random())
        p.append(box((w - .002, d, h), (x + w / 2, y - (depth - d) / 2 * .6, z + h / 2), random.choice(mats), .003, 2, rot=(0, random.choice((0, 0, 0, 0, .06)), 0))); x += w


def bookcase():
    """1.8 米宽、2.3 米高"""
    p = [box((1.80, .34, .05), (0, 0, z), "wood", .008) for z in (.075, 2.275)] + [box((.04, .34, 2.25), (x, 0, 1.15), "wood", .008) for x in (-.88, 0, .88)] + [box((1.78, .012, 2.20), (0, .16, 1.17), "wood", 0), box((1.74, .30, .05), (0, .01, .025), "metal_dark", .006)]
    n = 0
    for k in range(5):
        z = .10 + k * .435
        if k:
            p.append(box((1.74, .31, .026), (0, .005, z - .013), "wood", .005))
        for s in (-1, 1):
            n += 1; a, b = (-.85, -.03) if s < 0 else (.03, .85)
            if (k, s) == (2, 1):                            # 一格放摆件
                p += [lathe([(0, .004), (.050, 0), (.060, .05), (.052, .05), (0, .045)], (.22, -.02, z), "ceramic", 28), blob([((.22, -.02, z + .10), .070), ((.27, -.04, z + .14), .045), ((.17, 0, z + .15), .050)], "leaf", .009, 3, target=900)]
                a = .42
            _books(p, a, b, -.01, z, .27, .33, 20 + n)
    return p


def reading_table():
    """2 米长的阅览桌，两侧坐人"""
    p = [box((2.0, .86, .035), (0, 0, .5825), "wood", .012), box((1.80, .04, .06), (0, 0, .53), "wood", .008)]
    for s in (1, -1):
        p += [box((.07, .70, .045), (s * .84, 0, .025), "wood", .012), box((.07, .10, .52), (s * .84, 0, .30), "wood", .012)]
        x = s * .52                                         # 绿罩台灯
        p += [cyl(.070, .016, (x, 0, .60), "metal", .006, 32), cyl(.009, .24, (x, 0, .612), "metal", .002, 14), blob([((x - .07, 0, .865), (.075, .052, .036)), ((x + .07, 0, .865), (.075, .052, .036))], "leaf", .007, 6, target=700), box((.21, .07, .008), (x, 0, .842), "lamp_shade", .003, 2)]
    for x, y, r, m in ((-.10, -.24, .15, "accent"), (.16, .25, 2.9, "fabric")):         # 摊开的书
        for s in (1, -1):
            c, d = math.cos(r), math.sin(r)
            p += [box((.135, .19, .006), (x + s * .068 * c, y + s * .068 * d, .604), m, .002, 2, rot=(0, 0, r)), box((.125, .18, .014), (x + s * .064 * c, y + s * .064 * d, .613), "paper", .006, 3, rot=(0, s * .07, r))]
    for j, m in enumerate(("accent2", "sign", "flower_b")):
        p.append(box((.20, .145, .030), (-.86, .22, .616 + j * .031), m, .004, 2, rot=(0, 0, .2 * j - .1)))
    return p


def armchair():
    """坐面高 0.40"""
    p = [box((.86, .78, .20), (0, 0, .20), "accent2", .06, 5), box((.86, .20, .58), (0, .30, .52), "accent2", .085, 6), box((.56, .62, .15), (0, -.07, .335), "accent2", .06, 6), box((.40, .13, .30), (0, .15, .55), "ceramic", .055, 5, rot=(-.30, .06, 0))]
    for s in (1, -1):
        p.append(box((.19, .78, .42), (s * .345, -.01, .34), "accent2", .080, 6))
    return p + [cyl(.022, .11, (x, y, 0), "wood") for x in (-.34, .34) for y in (-.30, .30)]


def globe():
    """落地地球仪"""
    p = [cyl(.17, .025, (0, 0, 0), "wood", .010, 40), cyl(.020, .44, (0, 0, .02), "wood", .005, 20), blob([((0, 0, .70), .19)], "water_bottle", .012, 2, target=1600)]
    p.append(tube([(.215 * math.sin(a), 0, .70 - .215 * math.cos(a)) for a in [-.25 + i * .33 for i in range(11)]], .009, "metal", 10))
    for i, (la, lo, s) in enumerate(((.5, -1.7, .085), (-.1, -1.2, .060), (.7, -.3, .075), (.1, .4, .070), (.6, 1.5, .095), (-.4, 2.5, .055), (.2, -2.7, .060))):
        c = Vector((.166 * math.cos(la) * math.cos(lo), .166 * math.cos(la) * math.sin(lo), .70 + .166 * math.sin(la)))
        p.append(blob([(tuple(c), s * .55), (tuple(c + Vector((.02, .02, .025))), s * .42)], "leaf_light", .008, 4, target=260))
    return p


def open_book():
    """捧在手里看的书，原点在书脊中间；封面朝 -Y（对着别人），书页朝 +Y"""
    p = [box((.016, .010, .165), (0, -.012, 0), "accent", .003, 2)]
    for s in (1, -1):
        p += [box((.125, .006, .165), (s * .064, -.004, 0), "accent", .002, 2, rot=(0, 0, s * .22)), box((.115, .012, .152), (s * .060, .006, 0), "paper", .005, 3, rot=(0, 0, s * .22))]
    return p


ALL = [treadmill, dumbbell, dumbbell_rack, punching_bag, yoga_mat, buffet, dining_table, pendant, bowl, chopsticks, bookcase, reading_table, armchair, globe, open_book]
if __name__ == "__main__":
    build(ALL)
