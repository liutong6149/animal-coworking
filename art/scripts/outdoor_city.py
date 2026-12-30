"""第三套外景“山城小街”的房子和地面件（2026-12-28，动物工友会3）：
坡上的老住宅楼（防盗网阳台、空调外机、晾的衣服）、高层塔楼、临街小店（横招牌、卷帘门、红灯笼）、挡土墙、路面。
小件（黄桷树、路灯、电线杆、轻轨、拱桥……）在 outdoor_city_props.py（动物工友会2 写），这里不碰。
约定同 outdoor_valley.py：单位米，原点在正面墙脚的中点（地面高度），Z 向上，正面朝 -Y（进 Godot 后朝 +Z）。
房子下面都多垫一截基座（往地下伸），摆在坡上不会露空。
每种楼的材质种类尽量少（每多一种，每一块就多画一次）：晾的衣服只有两色，门和水箱借用铁栏杆、空调外机的槽。材质只写槽名，颜色在 data/scenery/shancheng.json。
窗户一部分是 city_lit（夜里亮的暖色窗），一部分是 city_glass（不亮的玻璃），按固定种子随机，同一种楼每栋一样。
用法：blender -b --python outdoor_city.py -- 输出目录 [名字...]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *

FLOOR = 3.0          # 层高
BASE = 5.0           # 基座往地下伸多少


def bx(size, pos, slot):
    """不倒角的方块，面最少"""
    return box(size, pos, slot, 0, 1)


def facade_bay(p, rng, x, z, bw, y0, balcony_p=.5, laundry_p=.45, ac_p=.4, lit_p=.55):
    """正面的一个开间：窗户，可能带防盗网阳台、晾衣服、空调外机。y0 是墙面（朝 -Y）"""
    ww, wh = bw * .58, 1.55
    win = "city_lit" if rng.random() < lit_p else "city_glass"
    if rng.random() < balcony_p:
        d = .85                                                      # 阳台往外挑
        p.append(bx((bw - .3, d, .14), (x, y0 - d / 2, z + .02), "city_trim"))
        p.append(bx((bw - .5, .04, 1.9), (x, y0 - .02, z + 1.15), win))       # 阳台里面的落地窗
        gy = y0 - d
        for zz in (z + .12, z + 1.05, z + 2.55):                    # 防盗网：上中下三道横杠
            p.append(bx((bw - .3, .05, .05), (x, gy, zz), "city_grill"))
        n = max(4, int((bw - .3) / .45))
        for k in range(n + 1):                                       # 竖杠
            p.append(bx((.04, .04, 2.45), (x - (bw - .3) / 2 + k * (bw - .3) / n, gy, z + 1.33), "city_grill"))
        for s in (-1, 1):
            p.append(bx((.04, d, .04), (x + s * (bw - .3) / 2, y0 - d / 2, z + 2.55), "city_grill"))
        p.append(bx((bw - .2, d + .1, .06), (x, y0 - d / 2, z + 2.62), "city_trim"))      # 雨棚
        if rng.random() < laundry_p:                                 # 晾衣杆和衣服
            p.append(bx((bw - .1, .03, .03), (x, gy - .25, z + 2.35), "city_grill"))
            cx = x - (bw - .4) / 2
            while cx < x + (bw - .4) / 2 - .3:
                w = rng.uniform(.35, .6); h = rng.uniform(.5, .9)
                p.append(bx((w, .03, h), (cx + w / 2, gy - .25, z + 2.33 - h / 2), rng.choice(["laundry_a", "laundry_c"])))
                cx += w + rng.uniform(.06, .25)
    else:
        p.append(bx((ww, .06, wh), (x, y0 - .02, z + 1.55), win))
        p.append(bx((ww + .2, .14, .1), (x, y0 - .07, z + .74), "city_trim"))              # 窗台
        if rng.random() < balcony_p * .6:                            # 窗外一个凸出的防盗笼
            p.append(bx((ww + .2, .4, .05), (x, y0 - .2, z + .78), "city_grill"))
            p.append(bx((ww + .2, .4, .05), (x, y0 - .2, z + 2.36), "city_grill"))
            for k in range(6):
                p.append(bx((.035, .035, 1.6), (x - ww / 2 - .1 + k * (ww + .2) / 5, y0 - .4, z + 1.57), "city_grill"))
    if rng.random() < ac_p:                                          # 空调外机挂在开间边上
        ax = x + (bw / 2 - .45) * rng.choice((-1, 1))
        az = z + rng.choice((.35, 2.3))
        p.append(bx((.8, .32, .55), (ax, y0 - .2, az), "city_ac"))
        p.append(bx((.5, .02, .4), (ax - .08, y0 - .37, az), "city_grill"))


def roof_stuff(p, rng, W, D, top, y_front):
    """屋顶：女儿墙、水箱、楼梯间小屋、几盆绿植"""
    for s in (-1, 1):
        p.append(bx((.2, D, .9), (s * (W / 2 - .1), y_front + D / 2, top + .45), "city_trim"))
    p.append(bx((W, .2, .9), (0, y_front + .1, top + .45), "city_trim"))
    p.append(bx((W, .2, .9), (0, y_front + D - .1, top + .45), "city_trim"))
    hx = rng.uniform(-W / 4, W / 4)
    p.append(bx((2.6, 2.6, 2.6), (hx, y_front + D * .6, top + 1.3), "city_trim"))         # 楼梯间
    if rng.random() < .8:                                            # 不锈钢水箱躺在架子上
        tx = -hx * .8 + rng.uniform(-1, 1)
        p.append(bx((2.2, .1, .5), (tx, y_front + D * .35 - .5, top + .25), "city_grill"))
        p.append(bx((2.2, .1, .5), (tx, y_front + D * .35 + .5, top + .25), "city_grill"))
        p.append(cyl(.65, 2.4, (tx - 1.2, y_front + D * .35, top + 1.15), "city_ac", 0, 12, rot=(0, math.pi / 2, 0)))
    for k in range(rng.randint(1, 4)):                               # 楼顶小菜园
        gx = rng.uniform(-W / 2 + 1, W / 2 - 1)
        p.append(bx((.9, .5, .35), (gx, y_front + .6, top + .18), "city_base"))
        p.append(box((.8, .45, .5), (gx, y_front + .6, top + .55), "city_green", .15, 2))


def block(name, W, N, wall, D=10.0, bay=3.3, seed=1, balcony_p=.55, side_win=True, roof=True):
    """一栋 N 层老住宅楼：正面宽 W、进深 D。原点在正面墙脚中点"""
    rng = random.Random(seed)
    p = []
    H = N * FLOOR + .6
    p.append(bx((W, D, H + BASE), (0, D / 2, (H - BASE) / 2), wall))
    p.append(bx((W + .3, D + .3, BASE + .5), (0, D / 2, -BASE / 2 + .25), "city_base"))    # 基座（露出地面 0.5）
    nb = max(2, round(W / bay))
    bw = W / nb
    for f in range(N):
        z = .6 + f * FLOOR
        p.append(bx((W + .12, .12, .18), (0, -.06, z - .05), "city_trim"))                   # 每层一道腰线
        for k in range(nb):
            x = -W / 2 + bw * (k + .5)
            if f == 0 and k == nb // 2:                                                         # 一楼正中是单元门
                p.append(bx((1.6, .1, 2.3), (x, -.03, .6 + 1.15), "city_grill"))
                p.append(bx((2.2, .9, .12), (x, -.45, .6 + 2.5), "city_trim"))
                continue
            facade_bay(p, rng, x, z, bw, 0, balcony_p * (0 if f == 0 else 1), lit_p=.5)
        if side_win:                                                                            # 侧墙一列小窗
            for s in (-1, 1):
                for yy in (D * .3, D * .7):
                    win = "city_lit" if rng.random() < .45 else "city_glass"
                    p.append(bx((.06, 1.0, 1.2), (s * (W / 2 + .02), yy, z + 1.5), win))
    if roof:
        roof_stuff(p, rng, W, D, H, 0)
    return p


def tower(name, W, N, wall, seed=3):
    """高层住宅：坡顶和对岸用，正面一列列凸窗，楼顶有个架子"""
    rng = random.Random(seed)
    p = []
    D = W * .8
    H = N * FLOOR
    p.append(bx((W, D, H + BASE), (0, D / 2, (H - BASE) / 2), wall))
    p.append(bx((W + .4, D + .4, BASE + .5), (0, D / 2, -BASE / 2 + .25), "city_base"))
    nb = round(W / 3.0)
    bw = W / nb
    for f in range(1, N):
        z = f * FLOOR
        for k in range(nb):
            x = -W / 2 + bw * (k + .5)
            win = "city_lit" if rng.random() < .45 else "city_glass"
            p.append(bx((bw * .62, .3, 1.5), (x, -.15, z + 1.4), win))
            if rng.random() < .3:
                p.append(bx((.7, .3, .5), (x + bw * .4, -.18, z + .5), "city_ac"))
        for s in (-1, 1):
            for yy in (D * .25, D * .75):
                p.append(bx((.06, 1.2, 1.4), (s * (W / 2 + .02), yy, z + 1.4), "city_lit" if rng.random() < .4 else "city_glass"))
    for k in range(nb + 1):                                          # 竖向线脚，让高楼显得挺拔
        p.append(bx((.3, .3, H), (-W / 2 + bw * k, -.15, H / 2), "city_trim"))
    p.append(bx((W + .4, D + .4, .6), (0, D / 2, H + .3), "city_trim"))
    p.append(bx((W * .4, D * .4, 3.5), (0, D / 2, H + 1.75), "city_trim"))
    for s in (-1, 1):
        p.append(bx((.15, .15, 5.0), (s * W * .18, D * .3, H + 3.5 + 2.5), "city_grill"))
    p.append(bx((W * .36, .15, .15), (0, D * .3, H + 7.8), "city_grill"))
    return p


SIGN_COLORS = ["sign_red", "sign_yellow", "sign_blue", "sign_green"]


def shop(name, W, upper, wall, sign, seed=5, lanterns=False, stall=False):
    """临街小店：一楼 4 米高的店面（横招牌、亮着灯的店里、卷帘门拉起一半），楼上 upper 层住人"""
    rng = random.Random(seed)
    p = []
    D = 8.0
    G = 4.0
    H = G + upper * FLOOR + .4
    p.append(bx((W, D, H + BASE), (0, D / 2, (H - BASE) / 2), wall))
    p.append(bx((W + .3, D + .3, BASE + .3), (0, D / 2, -BASE / 2 + .15), "city_base"))
    # 店面
    p.append(bx((W - .8, .1, 2.9), (0, -.02, .3 + 1.45), "shop_lit"))
    for k in range(int((W - 1.6) / 1.6)):                            # 店里的货架（隔着玻璃看得到）
        sx = -(W - 1.6) / 2 + .8 + k * 1.6
        p.append(bx((1.1, .08, 1.8), (sx, -.09, .3 + 1.2), rng.choice(["laundry_a", "laundry_c", "city_trim"])))
        for j in range(3):
            p.append(bx((1.2, .1, .05), (sx, -.12, .3 + .5 + j * .6), "city_grill"))
    p.append(bx((W - .8, .16, .7), (0, -.06, .3 + 2.55), "shutter"))                          # 卷帘门卷上去的那截
    for k in range(4):                                                # 卷帘门的横纹
        p.append(bx((W - .8, .02, .03), (0, -.15, .3 + 2.28 + k * .16), "city_grill"))
    for s in (-1, 1):
        p.append(bx((.4, .2, 3.2), (s * (W / 2 - .2), -.1, 1.6), "city_trim"))
    # 横招牌：一整条，上面一排白色的字块
    p.append(bx((W - .2, .3, 1.0), (0, -.25, G - .1), sign))
    n = max(2, int((W - 2.0) / 1.0))
    for k in range(n):
        p.append(bx((.62, .06, .62), (-(n - 1) * .5 + k, -.42, G - .1), "sign_ink"))
    # 店门口的台阶
    p.append(bx((W, 1.0, .3), (0, -.5, .15), "city_base"))
    if lanterns:                                                      # 火锅店：门口两串红灯笼
        for s in (-1, 1):
            for j in range(2):
                lx = s * (W / 2 - 1.0 - j * .9)
                p.append(bx((.03, .03, .4), (lx, -.6, G - .8), "city_grill"))
                p.append(cyl(.26, .55, (lx, -.6, G - 1.55), "lantern_red", 0, 10))
                p.append(cyl(.18, .06, (lx, -.6, G - 1.04), "city_grill", 0, 10))
                p.append(cyl(.18, .06, (lx, -.6, G - 1.62), "city_grill", 0, 10))
    if stall:                                                         # 遮阳棚
        p.append(bx((W - .4, 1.6, .08), (0, -.95, G - .75), sign))
    # 楼上
    nb = max(2, round(W / 3.3))
    bw = W / nb
    for f in range(upper):
        z = G + .4 + f * FLOOR
        p.append(bx((W + .12, .12, .18), (0, -.06, z - .05), "city_trim"))
        for k in range(nb):
            facade_bay(p, rng, -W / 2 + bw * (k + .5), z, bw, 0, .5)
    roof_stuff(p, rng, W, D, H, 0)
    return p


def retain_wall():
    """挡土墙一段：长 10（沿 X），从墙顶往下 13 米（台地高差最多 10 米，多的埋在下面），厚 3 米（盖住坎儿后面那段斜坡）。
    原点在墙顶前沿中点，按绝对高度摆（fixed_y）"""
    p = [bx((10, 3.0, 13.0), (0, 1.5, -6.5), "retain")]
    rng = random.Random(4)
    for k in range(5):                                                # 几道横向的分层线和泄水孔
        p.append(bx((10.02, .1, .12), (0, -.04, -1.8 - k * 1.8), "city_base"))
        for j in range(4):
            p.append(bx((.2, .12, .2), (-3.75 + j * 2.5 + (k % 2) * 1.2, -.05, -2.6 - k * 1.8), "city_grill"))
    p.append(bx((10, 3.2, .3), (0, 1.5, .15), "city_base"))          # 压顶
    p.append(bx((10, .08, .08), (0, .05, 1.25), "city_grill"))        # 墙顶的栏杆：扶手 + 一根根立柱，透空
    p.append(bx((10, .06, .06), (0, .05, .7), "city_grill"))
    for k in range(9):
        p.append(bx((.07, .07, 1.0), (-4.5 + k * 1.125, .05, .78), "city_grill"))
    for _ in range(5):                                                # 爬藤：从墙顶垂下来
        x = rng.uniform(-4.5, 4.5); h = rng.uniform(1.5, 3.8); w = rng.uniform(.8, 1.8)
        p.append(box((w, .3, h), (x, -.1, -h / 2 + .1), "city_green", .12, 2))
    return p


def road_seg():
    """路面一段：长 10（沿 X）。车道宽 8（中间虚线），两边路沿 + 3 米人行道。原点在车道中心，面朝上 Z=0"""
    p = [bx((10, 8, .6), (0, 0, -.3), "asphalt")]
    p.append(bx((3.2, .16, .02), (-2.5, 0, .005), "road_line"))
    for s in (-1, 1):
        p.append(bx((10, .3, .78), (0, s * 4.15, -.24), "curb"))
        p.append(bx((10, 3.0, .75), (0, s * 5.8, -.225), "pavement"))
        for k in range(5):                                            # 人行道的砖缝
            p.append(bx((.04, 3.0, .01), (-5 + k * 2 + 1, s * 5.8, .155), "curb"))
    return p


VARIANTS = {
    "block_a": lambda: block("block_a", 13.2, 6, "wall_a", seed=11),
    "block_b": lambda: block("block_b", 9.9, 5, "wall_b", seed=12),
    "block_c": lambda: block("block_c", 16.5, 7, "wall_c", seed=13, balcony_p=.65),
    "block_d": lambda: block("block_d", 9.9, 8, "wall_d", seed=14),
    "block_e": lambda: block("block_e", 13.2, 4, "wall_e", seed=15, balcony_p=.7),
    "block_f": lambda: block("block_f", 13.2, 9, "wall_f", seed=16, balcony_p=.45),
    "block_g": lambda: block("block_g", 9.9, 6, "wall_g", seed=17, balcony_p=.6),
    "block_h": lambda: block("block_h", 16.5, 5, "wall_h", seed=18, balcony_p=.6),
    "tower_c": lambda: tower("tower_c", 13, 22, "wall_f", seed=23),
    "tower_a": lambda: tower("tower_a", 15, 18, "wall_b", seed=21),
    "tower_b": lambda: tower("tower_b", 12, 26, "wall_a", seed=22),
    "shop_a": lambda: shop("shop_a", 10.0, 2, "wall_e", "sign_red", seed=31, lanterns=True),
    "shop_b": lambda: shop("shop_b", 8.0, 1, "wall_c", "sign_yellow", seed=32, stall=True),
    "shop_c": lambda: shop("shop_c", 12.0, 2, "wall_b", "sign_blue", seed=33),
    "shop_d": lambda: shop("shop_d", 9.0, 3, "wall_a", "sign_green", seed=34),
    "retain_wall": retain_wall,
    "road_seg": road_seg,
}

if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    out = a[0] if a else os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "models", "outdoor")
    for n, f in VARIANTS.items():
        if a[1:] and n not in a[1:]:
            continue
        reset()
        parts = [o for o in f() if o is not None]
        join(parts, n)
        export(os.path.join(out, f"{n}.glb"))
        print("BUILT", n, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH'))
