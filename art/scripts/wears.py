"""小动物身上戴的东西。颜色槽：accent 是主色（每只随机一种），sign 是浅色，ink 是深色。
原点就是挂的地方：头顶、脸前或领口；哪件挂哪里写在 game/data/wears.json。
用法：blender -b --python wears.py -- game/assets/models的绝对路径 [名字...]
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from lib import *
from props import build, _arc


def ring(r, z, w, material, squash=1.0, n=16):
    return tube([(r * math.cos(a), r * squash * math.sin(a), z) for a in [i * math.tau / n for i in range(n)]], w, material, cyclic=True)


def sunglasses():
    p = []
    for s in (1, -1):
        p.append(blob([((s * .086, -.044, .000), (.054, .008, .040)), ((s * .086, -.044, .012), (.058, .008, .030))], "eye", .004, 4))
        p.append(tube([(s * .134, -.036, .014), (s * .176, .03, .018), (s * .205, .13, .018)], .0044, "accent"))
    p.append(tube([(-.044, -.046, .014), (0, -.052, .020), (.044, -.046, .014)], .0050, "accent"))
    return p


def bowtie():
    p = [blob([((0, -.020, -.004), (.017, .014, .017))], "accent", .004, 3)]
    for s in (1, -1):
        p.append(blob([((s * .028, -.018, -.004), (.020, .011, .016)), ((s * .052, -.014, -.004), (.018, .012, .030)), ((s * .062, -.012, -.004), (.010, .010, .034))], "accent", .004, 4))
    return p


def ribbon():
    """头顶的蝴蝶结"""
    p = [blob([((0, 0, .022), (.018, .016, .018))], "accent", .004, 3)]
    for s in (1, -1):
        p.append(blob([((s * .034, 0, .028), (.024, .013, .018)), ((s * .066, 0, .036), (.024, .015, .034))], "accent", .004, 4))
        p.append(blob(chain([(s * .010, -.004, .012), (s * .030, -.012, -.004), (s * .046, -.018, -.016)], [.010, .011, .012], 6), "accent", .004, 3))
    return p


def beret():
    p = [blob([((.016, .006, .022), (.112, .108, .030)), ((.030, .010, .030), (.090, .086, .030))], "accent", .006, 8)]
    p += [tube([(.030, .010, .056), (.034, .010, .070), (.040, .010, .080)], .0050, "accent"), ring(.082, -.002, .010, "accent")]
    return p


def beanie():
    dome = lathe([(0, .108), (.030, .105), (.060, .092), (.084, .066), (.096, .030), (.100, -.010)], (0, 0, 0), "accent", 40)
    p = [dome]
    p += [_ring_knit(.100, -.008, .020), blob([((0, 0, .120), .030)], "ceramic", .005, 3)]
    return p


def _ring_knit(r, z, h):
    o = lathe([(r - .006, z - h * .5), (r + .006, z - h * .5), (r + .011, z), (r + .006, z + h * .9), (r - .008, z + h * .9)], (0, 0, 0), "ceramic", 72)
    for i, v in enumerate(o.data.vertices):
        a = math.atan2(v.co.y, v.co.x)
        k = 1 + .022 * math.sin(a * 24)
        v.co.x *= k; v.co.y *= k
    return o


def cap():
    p = [lathe([(0, .082), (.040, .079), (.074, .060), (.094, .028), (.099, -.010)], (0, 0, 0), "accent", 40), cyl(.009, .008, (0, 0, .079), "ceramic", .003, 16)]
    brim = blob([((0, -.086, -.004), (.078, .050, .007)), ((0, -.118, -.008), (.064, .040, .006))], "ceramic", .004, 5)
    return p + [brim, blob([((0, -.094, .036), (.022, .010, .018))], "ceramic", .004, 3)]


def daisy():
    """别在耳朵边的小花"""
    p = [blob([((0, -.014, 0), (.013, .008, .013))], "accent", .003, 3)]
    for i in range(7):
        a = i * math.tau / 7
        o = blob([((0, 0, .024), (.0115, .0055, .0165))], "ceramic", .003, 3)
        o.data.transform(Matrix.Rotation(a, 4, 'Y'))
        o.location = (0, -.009, 0)
        p.append(o)
    p.append(blob([((.030, .000, -.022), (.022, .006, .011))], "leaf", .003, 3))
    return p


def mandarin():
    """顶着一个小橘子"""
    p = [blob([((0, 0, .034), (.044, .044, .037))], "accent", .004, 5)]
    p += [blob([((0, 0, .071), (.006, .006, .004))], "leaf", .0025, 1)]
    for a in (.4, 2.3):
        o = blob([((.018, 0, .0), (.020, .009, .003))], "leaf", .0025, 2)
        o.location = (0, 0, .073); o.rotation_euler = (0, -.25, a)
        p.append(o)
    return p


def sprout():
    """头顶长出一棵小芽"""
    p = [tube([(0, 0, -.010), (.005, 0, .026), (0, -.002, .060)], .0072, "leaf")]
    for s in (1, -1):
        o = blob([((.040, 0, 0), (.040, .025, .009)), ((.018, 0, -.001), (.020, .014, .008))], "leaf", .0035, 3)
        o.location = (0, -.002, .060); o.rotation_euler = (0, -.55, 0 if s > 0 else math.pi)
        p.append(o)
    return p


def crown():
    n, r = 7, .062
    bm = bmesh.new()
    lo, hi = [], []
    for i in range(n * 8):
        a = i * math.tau / (n * 8)
        t = abs((i / 8) % 1 - .5) * 2
        z = .026 + .034 * t ** 1.4
        k = 1 + .10 * z / .06
        lo.append(bm.verts.new((r * math.cos(a), r * math.sin(a), 0))); hi.append(bm.verts.new((r * k * math.cos(a), r * k * math.sin(a), z)))
    for i in range(n * 8):
        j = (i + 1) % (n * 8)
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    me = bpy.data.meshes.new("c"); bm.to_mesh(me); bm.free(); me.materials.append(mat("brass"))
    o = bpy.data.objects.new("c", me); bpy.context.scene.collection.objects.link(o)
    s = o.modifiers.new("s", 'SOLIDIFY'); s.thickness = .006; s.offset = 0
    apply_mods(o)
    p = [o, ring(r + .001, .005, .0062, "brass")]
    for i in range(n):
        a = i * math.tau / n
        p.append(blob([((r * 1.11 * math.cos(a), r * 1.11 * math.sin(a), .063), .0085)], "accent", .003, 2))
    return p


def party_hat():
    p = [lathe([(.0, .150), (.010, .145), (.066, .0), (.060, .0)], (0, 0, 0), "accent", 36), ring(.064, .004, .010, "ceramic"), blob([((0, 0, .152), .021)], "ceramic", .004, 2)]
    for z, r in ((.045, .0505), (.090, .0325)):
        p.append(ring(r + .0005, z, .0042, "ceramic"))
    return p


ALL = [sunglasses, bowtie, ribbon, beret, beanie, cap, daisy, mandarin, sprout, crown, party_hat]
if __name__ == "__main__":
    build(ALL, "accessories")
