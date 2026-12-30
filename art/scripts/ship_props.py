"""星际战舰的家具（2026-12-28，第 4 步，给“飞船设计”按对照表替换办公楼的家具用）。
每件都和被替换的原件（props.py）占地、高度、原点、安装点一样，摆放代码不用改：
  console ← desk、console_screen ← monitor、console_panel ← partition、console_fin ← partition_side、
  pilot_chair ← chair、captain_console ← exec_desk、captain_chair（老板用，和 chair 同样的座高原点）、
  window_oct ← window、hatch ← door_leaf。
约定和 props.py 一样：原点在落地 / 落桌的中心，正面朝 -Y（进 Godot 后朝 +Z），单位米。
材质槽沿用原件的名字（wood、fabric、metal、metal_dark、plastic_dark、cabinet、trim、trim_light、door……，ship_white 主题里改成了白和灰），
新加的：glow（发光）、accent（点缀蓝）、glow_amber（舱门的琥珀色指示灯）、glass（窗玻璃，room.gd 会换成窗玻璃的材质）。

用法：blender -b --python ship_props.py -- [输出目录] [名字...] [--preview=图.png] [--check]
  输出目录默认 game/assets/models/props；--check 把每件和原件的外形尺寸对一遍。
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
import props as orig
from lib import _obj

SIDE = (0, math.pi / 2, 0)          # 沿 X 躺下


def prism(pts, y0, y1, material, name="p"):
    """XZ 平面上的一个多边形（逆时针或顺时针都行），沿 Y 从 y0 挤到 y1"""
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in pts]
    b = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    n = len(pts)
    for i in range(n):
        bm.faces.new([a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]])
    return _obj(bm, name, material, smooth=False)


def rail(length, r, pos, material, seg=20):
    """沿 X 的一根圆杆，pos 是中点"""
    return cyl(r, length, (pos[0] - length / 2, pos[1], pos[2]), material, min(r * 0.4, .01), seg, rot=SIDE)


def prism_x(pts, x0, x1, material):
    """YZ 平面上的一个多边形，沿 X 从 x0 挤到 x1（做斜面、楔子）"""
    bm = bmesh.new()
    a = [bm.verts.new((x0, y, z)) for y, z in pts]
    b = [bm.verts.new((x1, y, z)) for y, z in pts]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(len(pts)):
        bm.faces.new([a[i], a[(i + 1) % len(pts)], b[(i + 1) % len(pts)], b[i]])
    return _obj(bm, "p", material, smooth=False)


def op_deck(w, front, back, seed=0):
    """朝操作员（-Y）倾斜的操作台面：front、back 是前沿、后沿的 (y, 顶面高度)。上面一排排按钮、两个旋钮、一块小触摸屏、一排“键盘”。
    先在台面自己的坐标里摆（原点在前沿中点的顶面，+Y 沿斜面往后，+Z 垂直台面），再整体转上去。"""
    (yf, zf), (yb, zb) = front, back
    L, th = math.hypot(yb - yf, zb - zf), math.atan2(zb - zf, yb - yf)
    p = [box((w, L, .035), (0, L / 2, -.0175), "cabinet", .010, 3),                 # 台面
         box((w - .04, L - .04, .004), (0, L / 2, .001), "metal_dark", .002, 1)]     # 台面上深色的一层
    pat = ("cabinet", "cabinet", "metal_dark", "accent", "cabinet", "metal_dark", "cabinet", "glow")
    k = seed
    for s in (1, -1):                                                                # 左右两组按钮
        for r in range(4):
            for c in range(5):
                m = pat[(k * 5 + r * 3 + c * 7) % len(pat)]
                k += 1
                p.append(box((.030, .022, .010), (s * (w / 2 - .055 - c * .042), .07 + r * .038, .006), m, .004, 2))
        p += [cyl(.018, .016, (s * (w / 2 - .09), L - .075, .002), "metal_dark", .005, 20),     # 旋钮
              cyl(.008, .006, (s * (w / 2 - .09), L - .075, .018), "accent", .002, 12),
              box((.08, .012, .006), (s * (w / 2 - .19), L - .075, .004), "metal_dark", .003, 1),  # 推杆的槽
              box((.020, .026, .016), (s * (w / 2 - .17), L - .075, .010), "cabinet", .006, 2)]
    p += [box((.26, .13, .008), (0, L - .095, .004), "metal_dark", .004, 2),        # 后面一块小触摸屏
          box((.23, .10, .003), (0, L - .095, .009), "accent", .002, 1),
          box((.12, .006, .002), (0, L - .062, .0115), "glow", .001, 1),
          box((.34, .11, .006), (0, .085, .003), "metal_dark", .003, 1)]           # 前面一排“键盘”：小动物在这里打字
    for r in range(3):
        for c in range(9):
            p.append(box((.030, .026, .008), (-.16 + c * .04, .052 + r * .034, .009), "cabinet", .004, 2))
    M = Matrix.Translation(Vector((0, yf, zf))) @ Matrix.Rotation(th, 4, 'X')
    for o in p:
        bake_xform(o)
        o.data.transform(M)
    return p


# ---- 1 控制台（换 desk）：1.6 × 0.78，两边平台面在 0.74；中间一块斜的操作台（键盘那一带高约 0.74）
def console():
    yf, yb = -.385, .04
    p = [box((1.56, .66, .64), (0, .045, .32), "cabinet", .060, 5),                  # 封闭、圆润的底座
         box((1.48, .60, .05), (0, .045, .025), "metal_dark", .020, 3),               # 踢脚
         box((.88, .36, .04), (0, .21, .72), "cabinet", .012, 3)]                    # 中间后面一段平的（两块屏幕立在这）
    p += op_deck(.88, (yf, .705), (yb, .785))
    p.append(prism_x([(yf + .02, .62), (yf + .02, .69), (yb, .77), (yb, .62)], -.43, .43, "cabinet"))     # 斜台面下面填实
    for s in (1, -1):
        p += [box((.36, .78, .04), (s * .62, 0, .72), "wood", .016, 3),               # 两边平的台面
              rail(.34, .02, (s * .62, -.37, .72), "trim"),                           # 前沿圆边
              box((.006, .46, .020), (s * .781, -.02, .50), "glow", .003, 1),         # 侧面灯带（克制）
              box((.006, .30, .010), (s * .781, -.02, .44), "accent", .003, 1),
              box((.30, .010, .14), (s * .60, -.282, .46), "metal_dark", .006, 2),     # 正面两块深色检修板
              box((.06, .012, .012), (s * .52, -.29, .50), "accent", .004, 1)]
    p.append(box((.80, .010, .012), (0, -.288, .60), "accent", .004, 1))              # 正面一道点缀蓝
    return p


# ---- 2 控制台屏幕（换 monitor）：没有支架，从台面后沿长出来的一块厚屏壳；屏幕网格大小、位置、UV 和 monitor 一样
def console_screen():
    w, h = .74, .43
    p = [box((.76, .072, .465), (0, .024, .365), "cabinet", .030, 4),               # 厚屏壳（正面在 y=-0.012，屏幕贴在它前面）
         prism_x([(.058, .595), (.150, .30), (.150, .10), (.058, .10)], -.31, .31, "cabinet"),       # 背后斜下去的一块，看起来往后仰
         box((.60, .17, .13), (0, .060, .065), "cabinet", .045, 4),                 # 和台面连在一起的底
         box((.50, .012, .010), (0, -.026, .118), "accent", .004, 1),
         box((.30, .004, .006), (0, -.0135, .583), "glow", .002, 1)]                # 上边一条细灯
    for s in (1, -1):                                                                # 屏幕两边各一列小指示灯
        for i in range(6):
            m = ("glow", "metal_dark", "accent", "metal_dark", "accent", "metal_dark")[(i + (s > 0)) % 6]
            p.append(box((.011, .004, .030), (s * .3695, -.0135, .205 + i * .062), m, .002, 1))
    return p + [screen_quad(w - .022, h - .022 - .006, (0, -.0136, .368))]


# ---- 3 控制台背后的设备柜（换 partition）：矮一些、薄（前后 0.12，背靠背的工位不打架）；名牌挂在 (-0.42, 1.21) 的架子上
def console_panel():
    p = [box((1.70, .11, .92), (0, 0, .46), "cabinet", .040, 4),                     # 柜体
         rail(1.70, .045, (0, 0, .92), "trim"),                                      # 圆的上沿
         box((1.60, .006, .012), (0, -.056, .84), "accent", .003, 1),
         box((.05, .06, .34), (-.42, 0, 1.06), "trim", .015, 2),                     # 挂名牌的架子
         box((.34, .045, .07), (-.42, 0, 1.205), "cabinet", .015, 3),
         box((.20, .004, .008), (-.42, -.024, 1.172), "glow", .002, 1)]
    for s in (1, -1):
        p += [box((.66, .006, .46), (s * .42, -.056, .52), "metal_dark", .004, 1),    # 两块深色设备面板
              box((.62, .004, .02), (s * .42, -.060, .70), "accent", .002, 1)]
        for i in range(5):                                                           # 面板上的格栅
            p.append(box((.50, .004, .016), (s * .42, -.060, .38 + i * .05), "cabinet", .002, 1))
        for i in range(4):                                                           # 一列指示灯（大多不亮）
            p.append(box((.022, .006, .022), (s * .80, -.057, .40 + i * .09), "glow" if i == 1 else "metal_dark", .004, 1))
    for i in range(8):                                                               # 下面的通风口
        p.append(box((.14, .006, .012), (-.66 + i * .19, -.056, .13), "metal_dark", .003, 1))
    return p


# ---- 4 控制台侧板（换 partition_side）：0.92 宽、高 0.97
def console_fin():
    p = [box((.86, .05, .66), (0, 0, .45), "fabric", .016, 3),
         box((.86, .04, .20), (0, .005, .85), "cabinet", .014, 3),
         rail(.90, .028, (0, 0, .94), "trim")]
    for x in (-.445, .445):
        p.append(box((.05, .07, .96), (x, 0, .48), "trim", .020, 3))
    p += [box((.006, .012, .55), (-.40, -.031, .52), "glow", .003, 1),                 # 竖着一条灯
          box((.06, .07, .10), (-.445, 0, .60), "accent", .015, 2)]                    # 原来那块蓝色小标记
    return p


# ---- 5 驾驶椅（换 chair）：座面中心 (0, 0, 0.47)、座顶 0.515，靠背在 +Y
def pilot_chair():
    p = [box((.47, .45, .09), (0, 0, .47), "fabric", .040, 5),                         # 座垫
         box((.50, .48, .05), (0, .01, .41), "plastic_dark", .020, 3),                 # 座下的白壳
         box((.44, .09, .52), (0, .235, .80), "fabric", .040, 5, rot=(-.10, 0, 0)),     # 高靠背
         box((.48, .06, .58), (0, .285, .79), "plastic_dark", .025, 4, rot=(-.10, 0, 0)),
         box((.30, .10, .15), (0, .265, 1.15), "fabric", .045, 5, rot=(-.10, 0, 0)),    # 头枕
         box((.012, .01, .40), (0, .322, .80), "glow", .004, 1, rot=(-.10, 0, 0)),      # 靠背后面一条灯
         cyl(.055, .33, (0, 0, .06), "metal", .015, 24),                               # 一根粗立柱
         cyl(.26, .06, (0, 0, 0), "plastic_dark", .025, 40),                           # 圆底座
         cyl(.20, .012, (0, 0, .055), "accent", .004, 40)]
    return p


# ---- 6 舰长控制台（换 exec_desk）：2.0 × 0.92，桌面在 0.74，坐在 -Y 侧
def captain_console():
    yf, yb = -.455, .05
    p = [box((1.96, .80, .64), (0, .05, .32), "cabinet", .065, 5),
         box((1.88, .74, .05), (0, .05, .025), "metal_dark", .020, 3),
         box((1.10, .40, .04), (0, .25, .72), "cabinet", .012, 3)]
    p += op_deck(1.10, (yf, .705), (yb, .795), seed=3)
    p.append(prism_x([(yf + .02, .62), (yf + .02, .69), (yb, .78), (yb, .62)], -.54, .54, "cabinet"))
    p += [box((1.80, .010, .016), (0, .455, .55), "glow", .004, 1),                # 对着来人那一面一条灯
          box((1.70, .008, .30), (0, .452, .34), "metal_dark", .004, 1),
          box((1.00, .010, .012), (0, -.352, .60), "accent", .004, 1)]
    for s in (1, -1):
        p += [box((.45, .92, .05), (s * .775, 0, .715), "wood", .020, 3),
              rail(.43, .024, (s * .775, -.435, .715), "trim"),
              box((.006, .56, .020), (s * .981, -.02, .50), "glow", .003, 1),
              box((.36, .010, .18), (s * .76, -.352, .44), "metal_dark", .006, 2),
              box((.08, .012, .012), (s * .66, -.36, .50), "accent", .004, 1)]
    return p


# ---- 7 舰长椅：和驾驶椅同样的座高、原点，大一号，有扶手
def captain_chair():
    p = [box((.56, .52, .10), (0, 0, .465), "fabric", .045, 5),
         box((.60, .56, .06), (0, .01, .40), "plastic_dark", .022, 3),
         box((.52, .10, .62), (0, .27, .86), "fabric", .045, 5, rot=(-.10, 0, 0)),
         box((.58, .07, .70), (0, .325, .85), "plastic_dark", .028, 4, rot=(-.10, 0, 0)),
         box((.34, .11, .17), (0, .30, 1.28), "fabric", .050, 5, rot=(-.10, 0, 0)),
         box((.40, .012, .014), (0, .365, 1.18), "glow", .004, 1, rot=(-.10, 0, 0)),
         cyl(.07, .32, (0, 0, .06), "metal", .018, 28),
         cyl(.32, .07, (0, 0, 0), "plastic_dark", .028, 48),
         cyl(.25, .012, (0, 0, .066), "accent", .004, 48)]
    for s in (1, -1):
        p += [box((.08, .46, .07), (s * .33, -.01, .655), "plastic_dark", .030, 4),     # 扶手
              box((.06, .10, .23), (s * .33, .10, .53), "plastic_dark", .020, 3),
              box((.06, .09, .008), (s * .33, -.17, .692), "glow", .003, 1)]           # 扶手前端的小发光面板
    return p


# ---- 8 八边形窗（换 window）：2.2 × 1.7，原点在洞口中心，墙厚 0.2；room.gd 按窗洞宽度拉伸 X
def window_oct():
    c = .30                                                                           # 四个角切掉多少
    p = []
    for s in (1, -1):
        p += [box((.06, .24, 1.70), (s * 1.07, 0, 0), "trim_light", .008), box((2.2, .24, .06), (0, 0, s * .82), "trim_light", .008)]
        for t in (1, -1):                                                              # 切角：每个角一块三角，斜边上再压一根框
            p.append(prism([(s * 1.05, t * .80), (s * (1.05 - c), t * .80), (s * 1.05, t * (.80 - c))], -.12, .12, "trim_light"))
            p.append(box((c * 1.42, .24, .06), (s * (1.04 - c / 2), 0, t * (.79 - c / 2)), "trim_light", .008, rot=(0, s * t * math.pi / 4, 0)))
    p += [box((2.3, .34, .035), (0, -.08, -.865), "trim_light", .010),                # 窗台和原来一样
          box((1.30, .02, .016), (0, -.105, .765), "glow", .004, 1),                  # 窗框上沿内侧一条灯
          box((2.06, .012, 1.56), (0, 0, 0), "glass", .002, 1)]                       # 玻璃
    return p


# ---- 9 舱门（换 door_leaf）：1.0 × 2.13，原点在底边中间，两面一样；按门洞拉伸 X
def hatch():
    p = [box((1.0, .045, 2.13), (0, 0, 1.075), "door", .008),
         box((.012, .052, 2.05), (0, 0, 1.06), "metal_dark", .003, 1)]               # 中缝
    for s in (1, -1):
        y = s * .022
        for x in (-.25, .25):
            p += [box((.40, .010, .80), (x, y, .62), "door", .030, 3), box((.40, .010, .70), (x, y, 1.52), "door", .030, 3)]
        p += [box((.92, .008, .10), (0, y + s * .003, 1.09), "metal_dark", .004, 1),     # 中间一道横带
              box((.10, .010, .028), (-.18, y + s * .006, 1.09), "glow_amber", .006, 2),  # 两条琥珀色指示灯
              box((.10, .010, .028), (.18, y + s * .006, 1.09), "glow_amber", .006, 2),
              box((.92, .006, .14), (0, y, .10), "metal_dark", .003, 1),
              box((.80, .008, .03), (0, y + s * .002, 2.02), "accent", .006, 2)]
    return p


# ======== 第 7 步：娱乐类舱室（会议、休息、餐厅、健身、水培）。和原件（props.py、props_rooms.py）占地、高度、原点、坐 / 躺 / 站的位置一样
import props_rooms as orig_rooms


def ring(r_in, r_out, width, pos, material, seg_n=32, rot=(0, 0, 0), bevel=.0):
    """一圈环（绕 Z 转出来，厚度往 +Z）"""
    prof = [(r_in, 0), (r_out, 0), (r_out, width), (r_in, width), (r_in, 0)]
    return lathe(prof, pos, material, seg_n, rot)


def egg_(r, pos, slot, seg_n=16, scale=(1, 1, 1)):
    o = lathe([(r * math.sin(math.pi * i / 8), -r * math.cos(math.pi * i / 8)) for i in range(9)], (0, 0, 0), slot, seg_n)
    o.location = pos
    o.scale = scale
    return o


def holo_table():
    """弧形会议桌（换 meeting_table）：员工坐外圈、老板站圆心；桌面在 0.74。底座封闭，桌面中间一圈 glow；弧的两头各一个淡淡的全息投影（不挡任何人的笔记本）"""
    p = [orig._arc(1.58, 2.22, .700, .740, 88, "wood", .014), orig._arc(1.66, 1.96, .03, .70, 85, "cabinet", .03),
         orig._arc(1.655, 1.665, .45, .47, 84.5, "accent", .003), orig._arc(1.88, 1.92, .740, .745, 86, "glow", .0),
         orig._arc(1.68, 1.94, .00, .03, 85.3, "metal_dark", .006)]
    for d in (-80, 80):                                                                       # 两头的全息投影
        a = math.radians(d)
        x, y = 1.90 * math.sin(a), -1.90 * math.cos(a)
        p += [cyl(.13, .022, (x, y, .74), "metal_dark", .008, 24), cyl(.09, .006, (x, y, .762), "glow", .002, 24),
              egg_(.16, (x, y, 1.08), "glass", 16), egg_(.045, (x, y, 1.08), "glow", 10),
              ring(.20, .212, .010, (x, y, 1.075), "glow", 32, rot=(.35, .2, 0), bevel=.0)]
    return p


def ship_dispenser():
    """饮料机吧台（换 coffee_bar）：2.2 × 0.6，台面 0.745，人站在 -Y 侧；左边饮料机、中间一摞杯子、右边一盘小点心"""
    p = [box((2.2, .60, .045), (0, 0, .7225), "wood", .016, 3), box((2.14, .54, .68), (0, .02, .36), "cabinet", .045, 4),
         box((2.06, .48, .05), (0, .03, .025), "metal_dark", .015, 2), box((2.0, .012, .016), (0, -.252, .62), "glow", .004, 1)]
    for i in range(4):
        p.append(box((.48, .010, .46), (-.795 + i * .53, -.252, .34), "metal_dark" if i % 2 else "cabinet", .008, 1))
    x = -.52
    p += [box((.50, .36, .46), (x, .06, .975), "cabinet", .07, 4), box((.34, .03, .20), (x, -.115, .93), "metal_dark", .02, 2),     # 机身、出杯的凹槽
          box((.20, .012, .06), (x, -.123, 1.12), "accent", .01, 1), box((.10, .006, .006), (x, -.128, 1.16), "glow", .002, 1)]
    for d in (-.07, .07):
        p.append(cyl(.018, .05, (x + d, -.07, .98), "metal", .006, 12))
    p.append(lathe([(0, .004), (.030, 0), (.040, .072), (.037, .072), (.028, .010), (0, .012)], (x, -.07, .845), "ceramic", 20))
    for j in range(5):                                                                        # 一摞杯子
        p.append(lathe([(0, .004), (.032, 0), (.040, .06), (.036, .06), (.028, .008), (0, .010)], (.10, .02, .745 + j * .018), "ceramic", 18))
    p += [box((.32, .22, .02), (.80, .02, .755), "metal_dark", .008, 2)]
    for i, (dx, dy) in enumerate(((-.09, .03), (.0, .05), (.09, .02), (-.04, -.05), (.06, -.05))):
        p.append(box((.05, .05, .035), (.80 + dx, .02 + dy, .783), ("accent", "flower_b", "leaf_light", "accent2", "ceramic")[i], .012, 2))
    return p


def ship_vending():
    """零食机（换 snack_machine）：0.86 × 0.66 × 1.76，正面一大块玻璃窗看得见里面一层层零食，右边操作板"""
    p = [box((.86, .66, 1.72), (0, 0, .90), "cabinet", .06, 4), box((.80, .60, .05), (0, 0, .025), "metal_dark", .015, 2),
         box((.58, .02, 1.14), (-.105, -.326, 1.08), "metal_dark", .02, 2), box((.54, .01, 1.10), (-.105, -.338, 1.08), "glass", .006, 1),
         box((.50, .008, .020), (-.105, -.343, 1.61), "glow", .002, 1),
         box((.17, .02, .56), (.295, -.326, 1.28), "metal_dark", .02, 2), box((.12, .008, .10), (.295, -.338, 1.48), "accent", .006, 1),
         box((.50, .04, .17), (-.105, -.320, .32), "metal_dark", .03, 2), box((.40, .006, .006), (-.105, -.343, .40), "glow", .002, 1)]
    for i in range(9):
        p.append(box((.026, .010, .022), (.265 + .03 * (i % 3), -.340, 1.36 - .034 * (i // 3)), "cabinet", .005, 1))
    m = ("accent2", "flower_b", "leaf_light", "ceramic", "fabric", "accent")
    for j in range(5):
        p.append(box((.52, .10, .012), (-.105, -.29, .60 + j * .20), "metal", .003, 1))
        for i in range(5):
            p.append(box((.07, .05, .11 if j % 2 else .13), (-.305 + i * .10, -.29, .668 + j * .20), m[(i * 2 + j) % 6], .015, 2))
    return p


def ship_sofa():
    """白色圆润沙发（换 sofa）：2.04 × 0.83，座面 0.46（小动物坐在 0.455 打游戏），靠背在 +Y"""
    p = [box((1.92, .80, .28), (0, 0, .19), "sofa", .09, 4), box((1.92, .22, .52), (0, .30, .52), "sofa", .10, 4),
         box((1.80, .68, .06), (0, 0, .03), "metal_dark", .02, 2), box((1.84, .72, .012), (0, 0, .055), "glow", .004, 1)]      # 缩进去的底座，一圈淡淡的光
    for s in (1, -1):
        p += [box((.22, .82, .46), (s * .91, 0, .36), "sofa", .10, 4), box((.80, .64, .14), (s * .41, -.06, .39), "sofa", .06, 4),
              box((.78, .16, .38), (s * .41, .19, .62), "sofa", .07, 4, rot=(-.16, 0, 0)), box((.012, .60, .012), (s * 1.021, -.02, .30), "accent", .004, 1)]
    p += [box((.36, .13, .36), (-.62, .03, .62), "accent", .06, 4, rot=(-.35, .10, .12)), box((.34, .13, .34), (.66, .04, .61), "accent2", .06, 4, rot=(-.32, -.12, -.10))]
    return p


def ship_holo_tv():
    """全息屏（换 tv_stand）：屏幕网格叫 "screen"，大小位置和原件一样（1.19 × 0.67，中心 (0, 0.036, 0.835)）；悬浮的底座，屏框四边细细的 glow"""
    p = [box((1.50, .38, .26), (0, .02, .20), "cabinet", .07, 4), box((1.40, .32, .05), (0, .03, .025), "metal_dark", .015, 2),
         box((1.30, .012, .016), (0, -.172, .26), "glow", .004, 1), box((.34, .20, .04), (0, .06, .35), "metal_dark", .015, 2),
         box((.12, .05, .14), (0, .08, .42), "cabinet", .02, 2), box((1.26, .05, .74), (0, .062, .835), "cabinet", .025, 3)]
    for s in (1, -1):
        p += [box((1.21, .004, .006), (0, .0365, .835 + s * .344), "glow", .002, 1), box((.006, .004, .69), (s * .604, .0365, .835), "glow", .002, 1)]
    return p + [screen_quad(1.19, .67, (0, .036, .835))]


def sleep_pod():
    """睡眠舱（换 beanbag）：半开的胶囊床，0.84 见方。小动物躺在正中、高 0.3；后半截上面罩一片弧形顶盖（很高，不挡人）"""
    p = [box((.82, .82, .22), (0, 0, .11), "cabinet", .09, 4), box((.70, .70, .08), (0, -.01, .24), "accent2", .05, 4),
         box((.30, .16, .07), (0, .24, .30), "accent", .04, 3), box((.74, .012, .016), (0, -.412, .16), "glow", .004, 1)]
    arc = [(.41 * math.cos(t), .20 + .70 * math.sin(t)) for t in [i * (math.pi * .62) / 10 for i in range(11)]]
    inner = [(y - .05 * math.cos(t), z - .05 * math.sin(t)) for (y, z), t in zip(arc, [i * (math.pi * .62) / 10 for i in range(11)])]
    p.append(prism_x(arc + list(reversed(inner)), -.41, .41, "cabinet"))                                # 弧形顶盖，从背后（+Y）翘到头顶
    p.append(box((.70, .012, .012), (0, arc[-1][0] - .02, arc[-1][1] - .03), "glow", .004, 1))
    return p


def ship_pong():
    """乒乓台（换 pingpong）：1.7 × 0.9，台面 0.48（球照原来的算）；底下封闭的圆润底座，台边一圈 glow"""
    p = [box((1.70, .90, .035), (0, 0, .4625), "fabric", .010, 2), box((1.20, .56, .40), (0, 0, .225), "cabinet", .06, 4),
         box((1.30, .66, .04), (0, 0, .02), "metal_dark", .015, 2)]
    for s in (1, -1):
        p += [box((1.70, .018, .002), (0, s * .438, .4808), "paper", 0), box((.018, .90, .002), (s * .838, 0, .4808), "paper", 0),
              box((1.66, .008, .010), (0, s * .453, .455), "glow", .003, 1), box((.008, .86, .010), (s * .853, 0, .455), "glow", .003, 1),
              cyl(.008, .115, (0, s * .47, .475), "metal", .002, 12)]
    p += [box((1.70, .010, .002), (0, 0, .4808), "paper", 0), box((.006, .94, .085), (0, 0, .530), "net", 0), box((.010, .94, .012), (0, 0, .577), "accent", .003)]
    return p


def ship_table():
    """圆餐桌（换 dining_table）：直径 1.1，桌面 0.605，四个座位在四个正方向；中间一盏小灯、四个盘子"""
    p = [cyl(.55, .032, (0, 0, .573), "wood", .014, 48), cyl(.53, .012, (0, 0, .562), "glow", .004, 48),
         cyl(.07, .54, (0, 0, .02), "cabinet", .02, 20), cyl(.28, .03, (0, 0, 0), "cabinet", .012, 40), cyl(.17, .010, (0, 0, .605), "accent2", .003, 40),
         cyl(.035, .08, (0, 0, .615), "metal_dark", .01, 16), egg_(.035, (0, 0, .72), "glow", 10)]
    for i, (a, b) in enumerate((("leaf_light", "flower_b"), ("coffee", "accent2"), ("leaf", "ceramic"), ("accent", "leaf_light"))):      # 盘子里有菜（和办公楼的餐桌一样用 _plate），四种配色
        t = i * math.pi / 2
        p += orig_rooms._plate(.375 * math.sin(t), -.375 * math.cos(t), .605, a, b, i + 1)
    return p


def ship_stool():
    """圆凳（换 stool）：座面顶在 0.43，单柱圆底座"""
    return [cyl(.175, .07, (0, 0, .36), "accent", .03, 32), cyl(.165, .03, (0, 0, .33), "cabinet", .01, 32),
            cyl(.035, .31, (0, 0, .02), "metal", .01, 14), cyl(.16, .025, (0, 0, 0), "cabinet", .01, 32)]


def food_counter():
    """取餐台（换 buffet）：2.6 × 0.86，台面 0.745，人站在 -Y 侧；五格菜、斜玻璃罩、罩下一条灯"""
    p = [box((2.6, .70, .045), (0, 0, .7225), "wood", .016, 3), box((2.54, .62, .68), (0, .02, .36), "cabinet", .045, 4),
         box((2.46, .56, .05), (0, .03, .025), "metal_dark", .015, 2), box((2.6, .16, .022), (0, -.43, .645), "metal", .008, 2),
         box((2.4, .012, .016), (0, -.312, .55), "glow", .004, 1)]
    food = (("leaf_light", "accent"), ("accent2", "ceramic"), ("accent", "leaf"), ("coffee", "accent2"), ("flower_b", "leaf_light"))
    rng = random.Random(4)
    for i, (a, b) in enumerate(food):
        x = -1.0 + i * .5
        p += [box((.42, .40, .030), (x, .02, .752), "metal", .012, 2), box((.36, .34, .012), (x, .02, .764), "metal_dark", .006, 1),
              box((.012, .012, .50), (-.75 + i * .5, -.292, .37), "metal_dark", .004, 1)]
        for k in range(6):
            p.append(egg_(.038, (x - .12 + .24 * rng.random(), -.09 + .22 * rng.random(), .782), a if k % 3 else b, 8, (1, .85, .55)))
    for s in (1, 0, -1):
        p.append(seg_(( s * 1.24, .28, .745), (s * 1.24, .28, 1.05), .011, "metal"))
        p.append(seg_((s * 1.24, .28, 1.05), (s * 1.24, .04, 1.19), .011, "metal"))
    p += [box((2.52, .36, .008), (0, .10, 1.155), "glass", .002, 1, rot=(-.52, 0, 0)), box((2.48, .012, .012), (0, .05, 1.165), "glow", .004, 1)]
    for j in range(5):
        p.append(lathe([(0, .002), (.055, 0), (.085, .012), (.083, .015), (.054, .005), (0, .006)], (1.20, -.20, .746 + j * .009), "ceramic", 24))
    return p


def seg_(a, b, r, slot):
    a, b = Vector(a), Vector(b)
    o = cyl(r, (b - a).length, (0, 0, 0), slot, r * .4, 10)
    o.rotation_euler = (b - a).to_track_quat('Z', 'Y').to_euler()
    o.location = a
    return o


def ship_pendant():
    """吊灯（换 pendant）：原点在天花板，往下垂约 0.9；扁扁的白灯罩，下面一片 glow、一圈细光"""
    return [cyl(.06, .02, (0, 0, -.02), "metal_dark", .006, 20), cyl(.005, .66, (0, 0, -.68), "metal_dark", .001, 8),
            lathe([(.03, -.66), (.05, -.68), (.17, -.74), (.20, -.80), (.20, -.83), (.17, -.84), (0, -.84)], (0, 0, 0), "cabinet", 32),
            cyl(.15, .012, (0, 0, -.852), "glow", .004, 32), ring(.188, .196, .012, (0, 0, -.835), "glow", 32, rot=(0, 0, 0), bevel=.0)]


def ship_treadmill():
    """跑步机（换 treadmill）：0.74 × 1.52，跑带面在 0.125（小动物站在这里跑），屏幕那头在 +Y"""
    p = [box((.74, 1.50, .11), (0, 0, .055), "cabinet", .035, 3), box((.52, 1.36, .012), (0, -.03, .119), "metal_dark", .004, 1),
         box((.74, .28, .12), (0, .63, .12), "cabinet", .05, 3), box((.70, .010, .014), (0, -.752, .07), "glow", .004, 1)]
    for s in (1, -1):
        p += [box((.08, 1.30, .025), (s * .32, -.05, .115), "cabinet", .01, 1),
              seg_((s * .33, .62, .10), (s * .32, .58, .92), .025, "cabinet"), box((.05, .40, .04), (s * .32, .36, .78), "cabinet", .02, 2)]
    p += [box((.64, .08, .32), (0, .62, .94), "cabinet", .04, 3, rot=(-.30, 0, 0)), box((.44, .006, .20), (0, .577, .955), "glow", .003, 1, rot=(-.30, 0, 0)),
          box((.60, .10, .03), (0, .53, .79), "accent", .012, 2)]
    return p


def ship_weights():
    """哑铃架（换 dumbbell_rack）：1.49 宽，三层斜架，圆润的白架子"""
    p = []
    for s in (1, -1):
        p += [box((.06, .42, .04), (s * .72, 0, .02), "cabinet", .015, 2), box((.06, .08, .84), (s * .72, .13, .42), "cabinet", .025, 3, rot=(-.14, 0, 0))]
    m = ("accent", "accent2", "fabric", "flower_b", "leaf_light")
    for j, (y, z, n, k) in enumerate(((-.10, .24, 4, 1.35), (.02, .50, 5, 1.08), (.12, .76, 6, .86))):
        p += [box((1.44, .20, .025), (0, y, z - .055), "cabinet", .01, 2, rot=(-.22, 0, 0)), box((1.40, .010, .012), (0, y - .10, z - .07), "glow", .004, 1)]
        for i in range(n):
            x = -.60 + (i + .5) * 1.20 / n
            p.append(seg_((x, y - .075 * k, z), (x, y + .075 * k, z), .012 * k, "metal"))
            for t in (1, -1):
                p.append(seg_((x, y + t * .055 * k, z), (x, y + t * .09 * k, z), .046 * k, m[(i + j) % 5]))
    return p


def ship_bag():
    """沙袋（换 punching_bag）：落地式，底座直径 0.6、高约 1"""
    p = [cyl(.30, .10, (0, 0, 0), "cabinet", .04, 32), cyl(.26, .012, (0, 0, .10), "glow", .004, 32), cyl(.05, .20, (0, 0, .10), "metal", .01, 16),
         lathe([(0, 0), (.13, .01), (.165, .07), (.165, .60), (.13, .67), (0, .68)], (0, 0, .30), "accent", 24)]
    for z in (.48, .80):
        p.append(cyl(.169, .03, (0, 0, z), "cabinet", .008, 24))
    return p


def ship_water():
    """饮水机（换 water_cooler）：0.32 × 0.38 × 1.3，圆润的机身，上面一个水桶"""
    return [box((.32, .34, .92), (0, 0, .46), "cabinet", .05, 4), box((.24, .03, .22), (0, -.165, .72), "metal_dark", .02, 2),
            cyl(.012, .03, (-.05, -.195, .73), "accent", .003, 12), cyl(.012, .03, (.05, -.195, .73), "glow", .003, 12),
            box((.20, .006, .006), (0, -.172, .85), "glow", .002, 1),
            lathe([(0, 0), (.05, 0), (.055, .03), (.125, .10), (.135, .13), (.135, .33), (.11, .37), (0, .375)], (0, 0, .92), "water_bottle", 20)]


def grow_rack():
    """水培种植架（新的）：宽 1.6、深 0.5、高 1.9，四层；原点在落地背面的中心，正面朝 -Y（Godot 的 +Z），贴墙放。每层一排小菜苗，上面一条 grow light（glow）"""
    rng = random.Random(7)
    p = [box((1.60, .03, 1.90), (0, -.015, .95), "cabinet", .01, 1)]                                     # 背板（贴墙）
    for s in (1, -1):
        p.append(box((.05, .50, 1.90), (s * .775, -.25, .95), "cabinet", .02, 2))
    for k, z in enumerate((.12, .55, 1.00, 1.45)):
        p += [box((1.50, .46, .06), (0, -.25, z), "metal_dark", .015, 2), box((1.46, .012, .03), (0, -.49, z + .02), "accent", .006, 1),
              box((1.40, .05, .02), (0, -.26, z + .40), "glow", .006, 1)]                                # 灯在上一层底下
        for i in range(9):
            for j in range(2):
                x, y = -.64 + i * .16 + rng.uniform(-.02, .02), -.16 - j * .17
                p.append(egg_(rng.uniform(.04, .055), (x, y, z + .07), "leaf" if (i + j) % 3 else "leaf_light", 6, (1, 1, 1.4)))
    p.append(box((1.60, .50, .04), (0, -.25, 1.88), "cabinet", .015, 2))
    return p


ALL = [console, console_screen, console_panel, console_fin, pilot_chair, captain_console, captain_chair, window_oct, hatch,
       holo_table, ship_dispenser, ship_vending, ship_sofa, ship_holo_tv, sleep_pod, ship_pong, ship_table, ship_stool, food_counter, ship_pendant,
       ship_treadmill, ship_weights, ship_bag, ship_water, grow_rack]
PAIRS = {"console": orig.desk, "console_screen": orig.monitor, "console_panel": orig.partition, "console_fin": orig.partition_side,
         "pilot_chair": orig.chair, "captain_console": orig.exec_desk, "captain_chair": orig.chair, "window_oct": orig.window, "hatch": orig.door_leaf,
         "holo_table": orig.meeting_table, "ship_dispenser": orig.coffee_bar, "ship_vending": orig.snack_machine, "ship_sofa": orig.sofa, "ship_holo_tv": orig.tv_stand,
         "sleep_pod": orig.beanbag, "ship_pong": orig.pingpong, "ship_table": orig_rooms.dining_table, "ship_stool": orig.stool, "food_counter": orig_rooms.buffet,
         "ship_pendant": orig_rooms.pendant, "ship_treadmill": orig_rooms.treadmill, "ship_weights": orig_rooms.dumbbell_rack, "ship_bag": orig_rooms.punching_bag,
         "ship_water": orig.water_cooler}
COLORS = {"wood": (.92, .93, .95, 1), "fabric": (.80, .83, .88, 1), "cabinet": (.95, .96, .97, 1), "trim": (.88, .90, .93, 1), "trim_light": (.93, .94, .96, 1),
          "metal": (.70, .73, .78, 1), "metal_dark": (.35, .38, .44, 1), "plastic_dark": (.93, .94, .96, 1), "door": (.90, .91, .94, 1),
          "glow": (.55, .95, 1.0, 1), "glow_amber": (1.0, .72, .25, 1), "accent": (.25, .55, .95, 1), "glass": (.55, .70, .85, 1), "screen": (.15, .20, .32, 1),
          "accent2": (.55, .70, .95, 1), "sofa": (.93, .94, .96, 1), "paper": (1, 1, 1, 1), "net": (.85, .87, .9, 1), "ceramic": (.97, .97, .97, 1), "leaf": (.30, .62, .30, 1),
          "leaf_light": (.55, .80, .40, 1), "flower_b": (.95, .55, .70, 1), "coffee": (.45, .30, .20, 1), "water_bottle": (.65, .85, 1.0, 1)}


def _box_of(f):
    reset()
    o = join(f(), f.__name__)
    lo = [min(v.co[i] for v in o.data.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in o.data.vertices) for i in range(3)]
    return lo, hi


def check():
    """和原件比外形：x、y、z 的最小最大值"""
    for f in ALL:
        if f.__name__ not in PAIRS:
            continue
        a, b = _box_of(f), _box_of(PAIRS[f.__name__])
        d = max(max(abs(a[0][i] - b[0][i]), abs(a[1][i] - b[1][i])) for i in range(3))
        r = lambda q: "(" + ", ".join(f"{q[0][i]:.3f}~{q[1][i]:.3f}" for i in range(3)) + ")"
        print("CHECK", f.__name__, "新", r(a), "原", r(b), "最大差 %.3f" % d)


def preview(path, items=None):
    reset()
    x = 0.0
    for f in items or ALL:
        o = join(f(), f.__name__)
        w = o.dimensions.x
        o.location.x = x + w / 2
        x += w + .5
    for m in bpy.data.materials:
        m.diffuse_color = COLORS.get(m.name, (1, 0, 1, 1))
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'MATERIAL'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.show_cavity = True
    sc.world = bpy.data.worlds.new("bg")
    sc.world.color = (.20, .23, .30)
    sc.render.resolution_x, sc.render.resolution_y = 2000, 640
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = x + .2
    sc.camera = cam
    for tag, y, turn in (("front", -30, 0.0), ("back", 30, math.pi)):
        cam.location = (x / 2 - .25, y, 12)
        cam.rotation_euler = (math.radians(70), 0, turn)
        sc.render.filepath = path.replace(".png", f"_{tag}.png")
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", sc.render.filepath)


def station_preview(path):
    """照 station.gd 的摆法拼两个工位（普通的两块屏、领导 / 老板的），斜上方拍一张：看控制台和屏幕搭在一起好不好看"""
    reset()
    def put(f, pos, rz=0.0, dx=0.0):
        parts = f()
        o = join(parts, f.__name__)
        o.location = (pos[0] + dx, pos[1], pos[2])
        o.rotation_euler = (0, 0, math.radians(rz))
    # station.gd 的坐标是 Godot 的：x 一样，Godot 的 z 是这里的 -y，绕 Godot y 转的角度就是绕这里的 z 转
    put(console, (0, 0, 0)); put(console_panel, (0, .44, 0)); put(console_fin, (-.86, -.03, 0), 90); put(console_fin, (.86, -.03, 0), 90)
    put(console_screen, (-.35, .14, .74), 12); put(console_screen, (.40, .14, .74), -12); put(pilot_chair, (0, -.55, 0), 180)
    put(captain_console, (0, 0, 0), 0, 2.6); put(console_screen, (-.39, .14, .74), 13, 2.6); put(console_screen, (.39, .14, .74), -13, 2.6); put(captain_chair, (0, -.55, 0), 180, 2.6)
    for m in bpy.data.materials:
        m.diffuse_color = COLORS.get(m.name, (1, 0, 1, 1))
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'MATERIAL'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.show_cavity = True
    sc.world = bpy.data.worlds.new("bg")
    sc.world.color = (.20, .23, .30)
    sc.render.resolution_x, sc.render.resolution_y = 1800, 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 30
    sc.camera = cam
    for tag, loc, rot in (("op", (1.3, -5.2, 2.6), (math.radians(66), 0, 0)), ("top", (1.3, -3.0, 4.6), (math.radians(36), 0, 0))):
        cam.location = loc
        cam.rotation_euler = rot
        sc.render.filepath = path.replace(".png", f"_{tag}.png")
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", sc.render.filepath)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    pv = [x.split("=", 1)[1] for x in a if x.startswith("--preview=")]
    want_check = "--check" in a
    a = [x for x in a if not x.startswith("--")]
    out = a[0] if a else os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "models", "props")
    for f in ALL:
        if a[1:] and f.__name__ not in a[1:]:
            continue
        reset()
        parts = f()
        scr = [o for o in parts if o.name.startswith("screen")]
        join([o for o in parts if o not in scr], f.__name__)
        export(os.path.join(out, f.__name__ + ".glb"))
        print("BUILT", f.__name__)
    if want_check:
        check()
    if pv:
        pick = [f for f in ALL if not a[1:] or f.__name__ in a[1:]]
        preview(pv[0], pick)
        if any(f in pick for f in (console, console_screen, console_panel, captain_console)):
            station_preview(pv[0].replace(".png", "_station.png"))
