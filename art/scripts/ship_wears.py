"""星际战舰上小动物戴的东西（2026-12-28，第 5 步，给“飞船设计”接）。约定和 wears.py 一样：原点就是挂的地方，正面朝 -Y。
两件都挂在 anchor_neck（脖子前面那一点：猫身上在 (0, -0.092, 0.36)，相对它脑袋中心在 (0, +0.092, +0.19)）。
材质槽：hull、hull_dark（白灰）、accent（每只的点缀色）、glass（Mats.dress 换成玻璃）、metal。
用法：blender -b --python ship_wears.py -- [输出目录] [名字...] [--preview=图.png]
  输出目录默认 game/assets/models/accessories；--preview 拿猫戴上拍一张（猫用 animals.py 现做）。
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
from lib import _obj

HEAD_Y, HEAD_Z = .092, .19       # 猫的脑袋中心，相对 anchor_neck


def helmet():
    """宇航服的透明头盔：下面一圈领环（白灰加一道点缀色），上面一个球罩把整个脑袋连耳朵罩住（兔子的长耳朵会戳出来）。
    球心相对 anchor_neck (0, 0.092, 0.23)，半径 0.265；领环在 z -0.01～0.05，外半径约 0.22。按猫的脑袋量的，别的物种由 wears.json 的 fit 缩放。"""
    R, cz, cut = .265, .23, .045
    t0 = math.acos((cz - cut) / R)                                   # 球罩从领环上沿开始
    arc = [(R * math.sin(t), cz - R * math.cos(t)) for t in [t0 + (math.pi - t0) * i / 10 for i in range(11)]]
    arc[-1] = (0.0, arc[-1][1])
    dome = lathe(arc, (0, HEAD_Y, 0), "glass", 32)
    r0 = arc[0][0]
    collar = lathe([(r0 - .022, -.012), (r0 + .018, -.012), (r0 + .030, .004), (r0 + .030, .036), (r0 + .016, .052), (r0 - .022, .052), (r0 - .022, -.012)], (0, HEAD_Y, 0), "hull", 32)
    band = lathe([(r0 + .028, .012), (r0 + .034, .016), (r0 + .034, .028), (r0 + .028, .032)], (0, HEAD_Y, 0), "accent", 32)
    lip = lathe([(r0 - .024, -.020), (r0 + .022, -.020), (r0 + .022, -.010), (r0 - .024, -.010)], (0, HEAD_Y, 0), "hull_dark", 32)
    lamp = box((.030, .016, .014), (.0, HEAD_Y - r0 - .030, .022), "accent", .006, 2)    # 领环正前方一块小灯牌
    return [dome, collar, band, lip, lamp]


def star(r_out, r_in, n=5):
    return [((r_out if i % 2 == 0 else r_in) * math.sin(i * math.pi / n), (r_out if i % 2 == 0 else r_in) * math.cos(i * math.pi / n)) for i in range(2 * n)]


def prism(pts, y0, y1, material):
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in pts]
    b = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(len(pts)):
        bm.faces.new([a[i], a[(i + 1) % len(pts)], b[(i + 1) % len(pts)], b[i]])
    return _obj(bm, "p", material, smooth=False)


BADGE = (0, -.026, -.068)        # 胸口正前方：anchor_neck 往下 6.8 厘米、往前一点贴着毛衣（预览里量过）


def fleet_badge():
    """舰队制服胸前的徽章：五角星，直径 0.05，点缀色，外面一圈 metal 边，略往后仰贴合胸口。原点在 anchor_neck，星心在 (0, -0.026, -0.068)。"""
    front = prism(star(.025, .011), -.004, .002, "accent")
    rim = prism(star(.030, .015), -.001, .004, "metal")
    dot = cyl(.004, .004, (0, -.004, 0), "metal", .001, 12, rot=(math.pi / 2, 0, 0))
    parts = [front, rim, dot]
    for o in parts:                                                    # 各自挪，不先合并（合并会丢掉第二个材质槽）
        bake_xform(o)
        o.data.transform(Matrix.Translation(Vector(BADGE)) @ Matrix.Rotation(math.radians(-14), 4, 'X'))      # 胸口往前鼓，徽章上沿往后仰一点
    return parts


ALL = [helmet, fleet_badge]


def preview(path):
    """猫戴上两样：先现做一只猫（不导出到游戏），配饰挂到 anchor_neck 上"""
    import tempfile, animals
    animals.build("cat", tempfile.mkdtemp())
    anchor = bpy.data.objects["anchor_neck"]
    bpy.context.view_layer.update()
    at = anchor.matrix_world.translation.copy()
    body = bpy.data.objects["body"]
    for y in (-.06, -.068, -.08):                                        # 量一下胸口表面在哪（徽章贴不贴得上）
        sy = surface_y(body, 0, at.z + y)
        print("CHEST z=%.3f 表面 y=%.3f（相对 anchor %.3f）" % (at.z + y, sy[0].y if sy else 0, (sy[0].y - at.y) if sy else 0))
    for f in ALL:
        for o in f():
            o.location = at + Vector(o.location)
    cols = {"fur": (.95, .70, .40, 1), "cloth": (.30, .45, .80, 1), "cloth_trim": (.95, .95, .95, 1), "hull": (.92, .93, .95, 1), "hull_dark": (.35, .38, .44, 1),
            "accent": (.95, .55, .20, 1), "glass": (.75, .90, 1.0, 1), "metal": (.75, .78, .82, 1), "eye": (.1, .1, .1, 1)}
    for m in bpy.data.materials:
        m.diffuse_color = cols.get(m.name, (.85, .8, .75, 1))
        if m.name == "glass":
            m.diffuse_color = (.75, .90, 1.0, .35)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'MATERIAL'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.show_xray = False
    sc.display.shading.show_backface_culling = False
    sc.world = bpy.data.worlds.new("bg")
    sc.world.color = (.20, .23, .30)
    sc.render.resolution_x, sc.render.resolution_y = 900, 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 1.0
    sc.camera = cam
    for tag, pos, rot in (("front", (0, -3, .42), (math.radians(90), 0, 0)), ("side", (3, -.4, .45), (math.radians(90), 0, math.radians(82)))):
        cam.location = pos
        cam.rotation_euler = rot
        sc.render.filepath = path.replace(".png", f"_{tag}.png")
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", sc.render.filepath)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    pv = [x.split("=", 1)[1] for x in a if x.startswith("--preview=")]
    a = [x for x in a if not x.startswith("--")]
    out = a[0] if a else os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "models", "accessories")
    for f in ALL:
        if a[1:] and f.__name__ not in a[1:]:
            continue
        reset()
        o = join(f(), f.__name__)
        export(os.path.join(out, f.__name__ + ".glb"))
        print("BUILT", f.__name__, "尺寸", tuple(round(v, 3) for v in o.dimensions), "面", len(o.data.polygons))
    if pv:
        preview(pv[0])
