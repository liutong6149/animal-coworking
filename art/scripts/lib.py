"""造型工具。约定：
- 材质只起"槽位"名字（wood、fabric、accent……），颜色一律由游戏里的主题文件决定。
- 单位米，Z 向上，正面朝 -Y（进 Godot 后朝 +Z）。
- 小动物的花色写在顶点颜色里：R=第二毛色，G=粉色（耳内、腮红），B=深色（耳尖、爪尖）。
"""
import bpy, bmesh, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def _obj(bm, name, material, smooth=True):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = smooth
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(material))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def apply_mods(o):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    old = o.data
    o.modifiers.clear()
    o.data = me
    bpy.data.meshes.remove(old)
    return o


def box(size, pos, material, bevel=0.006, seg=3, rot=(0, 0, 0), name="p"):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    b = min(bevel, min(size) * 0.49)
    if b > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, segments=seg, profile=0.5, affect='EDGES')
    o = _obj(bm, name, material)
    m = o.modifiers.new("wn", 'WEIGHTED_NORMAL')
    m.keep_sharp = False
    apply_mods(o)
    o.location = pos
    o.rotation_euler = rot
    return o


def lathe(profile, pos, material, seg=40, rot=(0, 0, 0), name="p"):
    """profile: [(半径, 高度)...] 绕 Z 旋转"""
    bm = bmesh.new()
    vs = [bm.verts.new((r, 0, z)) for r, z in profile]
    es = [bm.edges.new((a, b)) for a, b in zip(vs, vs[1:])]
    bmesh.ops.spin(bm, geom=vs + es, cent=(0, 0, 0), axis=(0, 0, 1), angle=math.tau, steps=seg)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    o = _obj(bm, name, material)
    o.location = pos
    o.rotation_euler = rot
    return o


def cyl(r, h, pos, material, bevel=0.004, seg=32, rot=(0, 0, 0), r2=None, name="p"):
    r2 = r if r2 is None else r2
    b = min(bevel, r * 0.45, r2 * 0.45, h * 0.45)
    k = 0.293 * b
    return lathe([(0, 0), (r - b, 0), (r - k, k), (r, b), (r2, h - b), (r2 - k, h - k), (r2 - b, h), (0, h)],
                 pos, material, seg, rot, name)


def tube(points, radius, material, seg=12, name="p", cyclic=False):
    cu = bpy.data.curves.new(name, 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = radius
    cu.bevel_resolution = max(2, seg // 4)
    cu.use_fill_caps = True
    sp = cu.splines.new('BEZIER')
    sp.bezier_points.add(len(points) - 1)
    for bp, p in zip(sp.bezier_points, points):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = 'AUTO'
    sp.use_cyclic_u = cyclic
    o = bpy.data.objects.new(name, cu)
    bpy.context.scene.collection.objects.link(o)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(o)
    me.materials.clear()
    me.materials.append(mat(material))
    for f in me.polygons:
        f.use_smooth = True
    o2 = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o2)
    return o2


def screen_quad(w, h, pos, name="screen", rot=(0, 0, 0)):
    """朝 -Y 的矩形，UV 铺满，给游戏贴实时画面"""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    c = [(-w / 2, 0, -h / 2), (w / 2, 0, -h / 2), (w / 2, 0, h / 2), (-w / 2, 0, h / 2)]
    f = bm.faces.new([bm.verts.new(p) for p in c])
    for l, t in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
        l[uv].uv = t
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat("screen"))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.location = pos
    o.rotation_euler = rot
    return o


_SPHERE = None


def blob(parts, material, voxel=0.007, smooth=12, name="p", warp=None, target=9000):
    """parts: [(中心, 半径或(rx,ry,rz))...]，融成一个光滑的整体"""
    global _SPHERE
    if _SPHERE is None:
        t = bmesh.new()
        bmesh.ops.create_uvsphere(t, u_segments=40, v_segments=24, radius=1.0)
        t.verts.index_update()
        _SPHERE = ([tuple(v.co) for v in t.verts], [[v.index for v in f.verts] for f in t.faces])
        t.free()
    V, F = _SPHERE
    vs, fs = [], []
    for c, r in parts:
        r = (r, r, r) if isinstance(r, (int, float)) else r
        n = len(vs)
        vs += [Vector((c[0] + x * r[0], c[1] + y * r[1], c[2] + z * r[2])) for x, y, z in V]
        fs += [[i + n for i in f] for f in F]
    if warp:
        vs = [warp(v) for v in vs]
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    me.materials.append(mat(material))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    r = o.modifiers.new("r", 'REMESH')
    r.mode = 'VOXEL'
    r.voxel_size = voxel
    r.use_smooth_shade = True
    s = o.modifiers.new("s", 'SMOOTH')
    s.factor = 0.5
    s.iterations = smooth
    apply_mods(o)
    n = len(o.data.polygons)
    if n > target:
        d = o.modifiers.new("d", 'DECIMATE')
        d.ratio = target / n
        apply_mods(o)
    for f in o.data.polygons:
        f.use_smooth = True
    if not o.data.materials:
        o.data.materials.append(mat(material))
    return o


def chain(pts, radii, n=14):
    """沿折线（平滑插值）排一串球"""
    out = []
    P = [Vector(p) for p in pts]
    k = len(P) - 1
    for i in range(n * k + 1):
        t = i / n
        j = min(int(t), k - 1)
        u = t - j
        p0, p1, p2, p3 = P[max(j - 1, 0)], P[j], P[j + 1], P[min(j + 2, k)]
        q = 0.5 * ((2 * p1) + (p2 - p0) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (3 * p1 - p0 - 3 * p2 + p3) * u ** 3)
        out.append((tuple(q), radii[j] * (1 - u) + radii[j + 1] * u))
    return out


def ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def paint(o, fn):
    """fn(位置, 法线) -> (第二毛色, 粉, 深色)"""
    me = o.data
    ca = me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    for i, v in enumerate(me.vertices):
        r, g, b = fn(v.co, v.normal)
        ca.data[i].color = (r, g, b, 1)
    me.color_attributes.active_color = ca


def surface_y(o, x, z):
    """物体正面（-Y 侧）在 (x,z) 处的位置和法线"""
    t = BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get())
    loc, n, _, _ = t.ray_cast(Vector((x, -2, z)), Vector((0, 1, 0)))
    return loc, n


def bake_xform(o):
    o.data.transform(o.matrix_basis)
    o.matrix_basis = Matrix.Identity(4)
    return o


def join(objs, name):
    """把一堆零件合成一个物体，保留各自材质槽"""
    bm = bmesh.new()
    mats = []
    me = bpy.data.meshes.new(name)
    for o in objs:
        bake_xform(o)
        m = o.data.materials[0]
        if m not in mats:
            mats.append(m)
        idx = mats.index(m)
        n0 = len(bm.faces)
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        for f in bm.faces[n0:]:
            f.material_index = idx
        bpy.data.objects.remove(o)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def pivot(o, p):
    """把物体原点挪到 p（世界坐标不变）"""
    p = Vector(p)
    o.data.transform(Matrix.Translation(-p))
    o.location = p
    return o


def parent(child, par):
    child.parent = par
    child.matrix_parent_inverse = Matrix.Identity(4)
    child.location = child.location - par.matrix_world.translation if par.parent is None else child.location - par.matrix_world.translation
    bpy.context.view_layer.update()


def export(path):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True, export_apply=True,
                              export_animations=False, export_vertex_color='ACTIVE', export_all_vertex_colors=False)
