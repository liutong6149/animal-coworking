"""星际战舰外面的零件（2026-12-28，给“飞船设计”摆在船壳外面用）。
约定和别的脚本一样：材质只带槽名，颜色全在主题里（data/themes/ship_white.json）。槽名：
  hull 船壳浅灰、hull_dark 深灰结构、accent 点缀蓝、glow 发光、glass 舷窗玻璃。
单位米。Blender 里 Z 向上、正面朝 -Y；导出 glTF 时转成 Godot 的 Y 向上、正面朝 +Z。
下面每样的“原点、朝向”都按 Godot 里的说法写（+Z 朝前、-Z 朝后、Y 向上）。

用法：blender -b --python ship_parts.py -- [输出目录] [名字...]
  输出目录默认 game/assets/models/ship；名字不写就全做。
  另外 --preview=图片.png 会把全部零件排成一排拍一张预览（只在 Blender 里上色，不影响导出的 .glb）。
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from lib import *

ALONG_Y = (math.pi / 2, 0, 0)       # lathe 绕 Z 转出来的东西，转成沿 -Y（Godot 的 +Z）躺下：原来的顶端朝前
BACK_Y = (-math.pi / 2, 0, 0)       # 同上，但顶端朝后（+Y，Godot 的 -Z）
ALONG_X = (0, math.pi / 2, 0)       # 沿 +X 躺下


def ring(r_in, r_out, width, pos, material, seg=48, rot=ALONG_Y, bevel=0.02, name="p"):
    """一圈法兰 / 环：内半径、外半径、厚度；默认沿前后方向"""
    b = min(bevel, (r_out - r_in) * 0.4, width * 0.4)
    prof = [(r_in, 0), (r_out - b, 0), (r_out, b), (r_out, width - b), (r_out - b, width), (r_in, width), (r_in, 0)]
    return lathe(prof, pos, material, seg, rot, name)


def egg(r, pos, material, seg=32, rot=(0, 0, 0), name="p"):
    """圆球（再用 scale 压成椭球）"""
    prof = [(r * math.sin(math.pi * i / 16), -r * math.cos(math.pi * i / 16)) for i in range(17)]
    o = lathe(prof, (0, 0, 0), material, seg, rot, name)
    o.location = pos
    return o


# ---- 1 穿梭机
def shuttle():
    """小穿梭机：长约 7（Z）、机身宽约 3、高约 2.6，翼展约 5.2。
    原点：底部中心（着陆滑橇底面，y=0）。机头朝 +Z；机尾 -Z 正中是对接舱门圈（外径约 1.7，圆心离地 1.38，圈的后沿在 z≈-3.6），对接通道从这里往后接。"""
    p = []
    body = lathe([(0.0, 0.0), (1.05, 0.0), (1.28, 0.35), (1.36, 1.2), (1.36, 4.4), (1.18, 5.6), (0.82, 6.4), (0.38, 6.85), (0.0, 7.0)],
                 (0, 3.5, 1.38), "hull", 48, ALONG_Y)
    body.scale = (1.10, 1.0, 0.92)                                     # 宽 3、高 2.5
    p.append(body)
    band = ring(1.355, 1.395, 0.22, (0, 0.55, 1.38), "accent", 48)     # 腰上一圈蓝
    band.scale = (1.10, 1.0, 0.92)
    p.append(band)
    nose = ring(0.0, 0.30, 0.10, (0, -3.44, 1.38), "accent", 32)       # 机头一点蓝
    p.append(nose)
    win = egg(0.62, (0, -2.05, 2.18), "glass", 32)                    # 驾驶舱的大玻璃罩
    win.scale = (1.35, 1.75, 0.62)
    p.append(win)
    for s in (1, -1):
        side = egg(0.22, (s * 1.43, -0.6 + 0.0, 1.62), "glass", 24)    # 两边各一排小圆舷窗
        side.scale = (0.25, 1.0, 1.0)
        p.append(side)
        side2 = egg(0.22, (s * 1.43, 0.35, 1.62), "glass", 24)
        side2.scale = (0.25, 1.0, 1.0)
        p.append(side2)
        p.append(box((1.30, 1.70, 0.16), (s * 1.95, 0.75, 1.05), "hull", 0.075, 4, rot=(0, s * 0.10, 0)))      # 短翼
        p.append(box((0.10, 1.60, 0.17), (s * 2.58, 0.75, 1.10), "accent", 0.05, 3, rot=(0, s * 0.10, 0)))    # 翼尖蓝边
        pod = lathe([(0.0, 0.0), (0.26, 0.0), (0.33, 0.25), (0.33, 1.25), (0.22, 1.55), (0.0, 1.62)], (s * 2.55, 1.9, 1.22), "hull_dark", 32, ALONG_Y)
        p.append(pod)                                                    # 翼尖小引擎（喷口朝后）
        p.append(ring(0.0, 0.22, 0.04, (s * 2.55, 1.93, 1.22), "glow", 28, BACK_Y))
        p.append(cyl(0.07, 1.05, (s * 0.85, -1.5, 0.0), "hull_dark", 0.03, 16))                   # 前后两根起落架
        p.append(cyl(0.07, 1.05, (s * 0.85, 1.6, 0.0), "hull_dark", 0.03, 16))
        p.append(box((0.26, 4.0, 0.10), (s * 0.85, 0.05, 0.05), "hull_dark", 0.045, 3))            # 滑橇
    p.append(ring(0.62, 0.86, 0.14, (0, 3.46, 1.38), "hull_dark", 48, BACK_Y))                    # 机尾对接舱门圈（y 3.46～3.60）
    p.append(ring(0.0, 0.62, 0.06, (0, 3.50, 1.38), "hull", 48, BACK_Y))                          # 舱门
    p.append(box((0.62, 0.02, 0.05), (0, 3.565, 1.38), "accent", 0.01, 1))                        # 门缝那道蓝
    return p


# ---- 2 对接通道
def dock_tube():
    """对接通道的一节圆管：外径 1.8，长 1（沿 Z，可以按距离拉长 Z），两头各一圈法兰（外径 2.0、厚 0.08）。
    原点：起始那头的端面圆心；管子往 +Z 伸 1 米。注意拉长 Z 时法兰也跟着变厚，要两头法兰不变厚就用 dock_ring 单独摆。"""
    p = [ring(0.83, 0.90, 1.0, (0, 0, 0), "hull", 48, bevel=0.0)]
    p.append(ring(0.80, 0.83, 1.0, (0, 0, 0), "hull_dark", 48, bevel=0.0))                 # 里面一层深色
    for y in (0.0, -0.92):
        p.append(ring(0.80, 1.00, 0.08, (0, y, 0), "hull_dark", 48))
    for x in range(6):                                                                     # 中间一圈蓝色小灯带
        a = x * math.tau / 6
        p.append(box((0.06, 0.30, 0.03), (math.cos(a) * 0.905, -0.5, math.sin(a) * 0.905), "accent", 0.012, 2, rot=(0, -a, 0)))
    return p


def dock_ring():
    """对接通道的法兰单独一圈：外径 2.0、内径 1.6、厚 0.08。原点在圆心，厚度往 +Z。"""
    return [ring(0.80, 1.00, 0.08, (0, 0, 0), "hull_dark", 48)]


# ---- 3 引擎
def engine():
    """船尾大引擎：喷口直径约 3、长 4。原点：安装面（前端，贴船尾那面）圆心；引擎往 -Z 伸 4 米，喷口朝 -Z。
    喷口里面一圈 glow（发光），最里面是一块 glow 的盘。"""
    p = [lathe([(0.0, 0.0), (1.05, 0.0), (1.18, 0.15), (1.22, 1.2), (1.30, 2.6), (1.50, 3.85), (1.50, 4.0), (1.34, 4.0), (1.16, 3.0), (0.95, 2.4), (0.0, 2.4)],
               (0, 0, 0), "hull", 48, BACK_Y)]
    for y, w in ((0.35, 0.14), (1.55, 0.12)):                                   # 两道蓝色环带
        p.append(ring(1.20 + y * 0.02, 1.25 + y * 0.02, w, (0, y, 0), "accent", 48, BACK_Y))
    p.append(ring(1.47, 1.53, 0.10, (0, 3.92, 0), "hull_dark", 48, BACK_Y))      # 喷口唇边
    p.append(ring(1.12, 1.30, 0.06, (0, 3.30, 0), "glow", 48, BACK_Y))            # 喷口里那圈发光
    p.append(ring(0.0, 0.94, 0.04, (0, 2.42, 0), "glow", 48, BACK_Y))             # 最里面的发光盘
    for i in range(8):                                                           # 外面的加强筋
        a = i * math.tau / 8
        p.append(box((0.10, 2.2, 0.08), (math.cos(a) * 1.29, 1.9, math.sin(a) * 1.29), "hull_dark", 0.03, 2, rot=(0, -a, 0)))
    return p


# ---- 4 天线
def antenna():
    """天线：高约 2.5，顶上一个直径 1.2 的小碟（朝前上方斜 35°）。原点：底座底面中心，装在船壳表面上。"""
    p = [cyl(0.30, 0.12, (0, 0, 0), "hull_dark", 0.04, 32), cyl(0.18, 0.18, (0, 0, 0.12), "hull", 0.04, 32),
         cyl(0.055, 1.55, (0, 0, 0.28), "hull_dark", 0.02, 20), ring(0.055, 0.10, 0.08, (0, 0, 1.0), "accent", 20, rot=(0, 0, 0))]
    tilt = (math.radians(55), 0, 0)                                     # 碟面朝 -Y（Godot 前方）往上斜
    dish = lathe([(0.0, 0.0), (0.18, 0.012), (0.35, 0.045), (0.50, 0.095), (0.60, 0.14), (0.60, 0.16), (0.48, 0.12), (0.32, 0.075), (0.15, 0.04), (0.0, 0.03)],
                 (0, 0.02, 1.86), "hull", 40, tilt)
    p.append(dish)
    p.append(cyl(0.09, 0.12, (0, 0.0, 1.78), "hull_dark", 0.03, 20))
    d = (0, -math.sin(math.radians(55)), math.cos(math.radians(55)))     # 碟的朝向
    tip = (d[0] * 0.55, 0.02 + d[1] * 0.55, 1.86 + d[2] * 0.55)
    p.append(tube([(0, 0.02, 1.86), tip], 0.018, "hull_dark", 8))
    p.append(egg(0.045, tip, "glow", 16))
    p.append(egg(0.05, (0, 0, 2.45), "glow", 16))                       # 杆顶一颗小灯，总高 2.5
    p.append(cyl(0.022, 0.62, (0, 0, 1.83), "hull_dark", 0.01, 12))
    return p


# ---- 5 散热片
def radiator():
    """散热片组：宽 2.4（X）、高 1.4（Y）、厚 0.4（Z）。原点：背面（贴墙那面）的中心；整组往 +Z 伸出 0.4。
    竖着一排 11 片，上下各一道深色框。"""
    p = [box((2.40, 0.05, 1.40), (0, -0.025, 0), "hull_dark", 0.015, 2)]       # 背板（贴墙）
    for z in (0.66, -0.66):
        p.append(box((2.40, 0.40, 0.08), (0, -0.20, z), "hull_dark", 0.025, 3))
    for i in range(11):
        x = -1.10 + i * 0.22
        p.append(box((0.045, 0.34, 1.24), (x, -0.22, 0), "hull", 0.012, 2))
    p.append(box((2.30, 0.03, 0.04), (0, -0.395, 0.0), "accent", 0.01, 2))      # 正面一道蓝
    return p


# ---- 6 管道
def pipes():
    """一捆管道：沿 X 长 4，4 根粗细不一，每隔约 1.3 米一个卡箍。原点：背面（贴墙那面）的中心；往 +Z 伸出约 0.36。"""
    p = []
    for r, y, z, m in ((0.13, -0.17, 0.10, "hull"), (0.09, -0.12, -0.17, "hull_dark"), (0.07, -0.29, -0.13, "accent"), (0.05, -0.08, 0.29, "hull")):
        p.append(cyl(r, 4.0, (-2.0, y, z), m, 0.015, 24, rot=ALONG_X))
    for x in (-1.35, 0.0, 1.35):
        p.append(box((0.12, 0.40, 0.78), (x, -0.20, 0.02), "hull_dark", 0.04, 3))      # 卡箍
        p.append(box((0.22, 0.04, 0.90), (x, -0.02, 0.02), "hull_dark", 0.015, 2))     # 卡箍贴墙的座
    return p


# ---- 7 航行灯
def beacon():
    """小航行灯：灯头直径 0.15（glow），底座直径 0.16。原点：底座底面中心；总高约 0.22。"""
    return [cyl(0.08, 0.04, (0, 0, 0), "hull_dark", 0.012, 24), cyl(0.045, 0.06, (0, 0, 0.04), "hull", 0.01, 20),
            ring(0.04, 0.085, 0.02, (0, 0, 0.09), "accent", 24, rot=(0, 0, 0)), egg(0.075, (0, 0, 0.145), "glow", 24)]


ALL = [shuttle, dock_tube, dock_ring, engine, antenna, radiator, pipes, beacon]
COLORS = {"hull": (0.86, 0.88, 0.91, 1), "hull_dark": (0.24, 0.27, 0.32, 1), "accent": (0.25, 0.55, 0.95, 1), "glow": (0.55, 0.95, 1.0, 1), "glass": (0.30, 0.45, 0.60, 1)}


def preview(path):
    """全部零件排成一排拍一张（工作台渲染，只给预览上色）"""
    reset()
    x = 0.0
    for f in ALL:
        parts = f()
        o = join([q for q in parts], f.__name__)
        w = o.dimensions.x
        o.location.x = x + w / 2
        x += w + 1.2
    for m in bpy.data.materials:
        m.diffuse_color = COLORS.get(m.name, (1, 0, 1, 1))
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'MATERIAL'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.show_cavity = True
    sc.render.resolution_x, sc.render.resolution_y = 1800, 700
    sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new("bg")
    sc.world.color = (0.93, 0.94, 0.96)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = x + 0.4
    sc.camera = cam
    for tag, y, turn in (("front", -40, 0.0), ("back", 40, math.pi)):     # 前面一张（Godot 的 +Z 那面），后面一张
        cam.location = (x / 2 - 0.6, y, 15)
        cam.rotation_euler = (math.radians(68), 0, turn)
        sc.render.filepath = path.replace(".png", f"_{tag}.png")
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", sc.render.filepath)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    pv = [x.split("=", 1)[1] for x in a if x.startswith("--preview=")]
    a = [x for x in a if not x.startswith("--preview=")]
    out = a[0] if a else os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "models", "ship")
    want = a[1:]
    os.makedirs(out, exist_ok=True)
    for f in ALL:
        if want and f.__name__ not in want:
            continue
        reset()
        o = join(f(), f.__name__)
        o.name = f.__name__
        export(os.path.join(out, f.__name__ + ".glb"))
        print("BUILT", f.__name__, "尺寸(x,y,z blender)", tuple(round(v, 2) for v in o.dimensions), "面", len(o.data.polygons))
    if pv:
        preview(pv[0])
