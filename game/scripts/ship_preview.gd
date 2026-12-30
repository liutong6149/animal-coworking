extends Node3D
## 星际战舰 · 第 1 步预览：白模看空间感和风格，不接入游戏流程（不连后台、不读存档）。
## 尺寸见 play/workspace/<我>/design/星际战舰设计.md。原点在舰桥中心，北是 -z。
## 运行（隐藏桌面截图）：python tools/hidden_run.py godot --audio-driver Dummy --path .test_shell res://scenes/ship_preview.tscn -- --out=目录 [--only=名字]

const C := 8.6          ## 环形走廊外沿离中心多远
const CH := 2.6         ## 外沿四个斜角切掉多少
const A := 6.0          ## 舰桥内切半径（对边 12 米）
const SLOT := 6.0       ## 外圈一个舱位多宽（一条直边 12 米，两格）
const DEEP := 7.0       ## 外圈舱室进深
const H := 2.9          ## 走廊和舱室的层高
const HB := 3.4         ## 舰桥层高
const T := 0.2          ## 墙厚

var M := {}             ## 材质
var roof: Array[Node3D] = []
var cam: Camera3D
var out_dir := ""
var only := ""
## link.gd 在测试时看主场景有没有 dev、hud，没有就当脚本出错退出；预览不需要它们，放两个占位
var dev: Object = RefCounted.new()
var hud: Object = RefCounted.new()

func _ready() -> void:
	var link: Node = get_node_or_null("/root/Link")
	if link:
		link.set("enabled", false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7)
	Mats.load_theme("clear_blue")                     # 小动物身上的材质槽要从主题里取
	_materials()
	_environment()
	_bridge()
	_corridor()
	_work_cabin()
	_airlock()
	_outside()
	cam = Camera3D.new()
	cam.far = 6000.0
	cam.fov = 72.0
	add_child(cam)
	cam.current = true
	_shots()

# ---------------------------------------------------------------- 材质
func _mat(color: String, rough := 0.5, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = Color(color)
		m.emission_energy_multiplier = glow
	return m

func _materials() -> void:
	M["hull"] = _mat("#E6EAEE", 0.42)
	M["panel"] = _mat("#CDD4DC", 0.5)
	M["seam"] = _mat("#7E8895", 0.6)
	M["trim"] = _mat("#59626F", 0.35, 0.55)
	M["frame"] = _mat("#F2F4F6", 0.3, 0.1)
	M["floor"] = _mat("#2C323B", 0.62)
	M["floor2"] = _mat("#383F49", 0.58)
	M["line"] = _mat("#DCE5EE", 0.4, 0.0, 0.35)
	M["strip"] = _mat("#F4F8FF", 0.3, 0.0, 4.0)
	M["cyan"] = _mat("#5EC8FF", 0.3, 0.0, 3.0)
	M["amber"] = _mat("#FFB347", 0.3, 0.0, 2.5)
	M["hazard"] = _mat("#E8B630", 0.5)
	M["dark"] = _mat("#1C2129", 0.4, 0.3)
	M["seat"] = _mat("#F4F5F7", 0.55)
	M["leaf"] = _mat("#6FBF5A", 0.7)
	M["pot"] = _mat("#BFC7D0", 0.4)
	M["shuttle"] = _mat("#D9DDE2", 0.35, 0.2)
	M["stripe"] = _mat("#E8743A", 0.45)
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.75, 0.88, 1.0, 0.10)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.03
	g.metallic_specular = 0.8
	M["glass"] = g
	for k in ["floor", "floor2", "hull", "panel"]:
		(M[k] as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED

func _screen(mode: int, seed: float, tint := Color(0.35, 0.85, 1.0)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ship_screen.gdshader")
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("seed", seed)
	m.set_shader_parameter("tint", tint)
	return m

# ---------------------------------------------------------------- 基本形状
func box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	(parent if parent else self).add_child(mi)
	return mi

func cyl(r: float, h: float, pos: Vector3, mat: Material, parent: Node3D = null, r2 := -1.0, sides := 32) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r if r2 < 0.0 else r2
	c.height = h
	c.radial_segments = sides
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi

func quad(size: Vector2, pos: Vector3, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

## 平的多边形（地板朝上、天花板朝下）
func poly(pts: PackedVector2Array, y: float, mat: Material, up := true) -> MeshInstance3D:
	var idx := Geometry2D.triangulate_polygon(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in idx.size():
		var p: Vector2 = pts[idx[i]]
		st.set_normal(Vector3.UP if up else Vector3.DOWN)
		st.set_uv(p * 0.25)
		st.add_vertex(Vector3(p.x, y, p.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)
	return mi

## 两圈多边形之间的一环（点数相同、同一方向排）
func ring(inner: PackedVector2Array, outer: PackedVector2Array, y: float, mat: Material, up := true) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for k in inner.size():
		var j := (k + 1) % inner.size()
		out.append(poly(PackedVector2Array([inner[k], inner[j], outer[j], outer[k]]), y, mat, up))
	return out

func octagon(apothem: float) -> PackedVector2Array:
	var r := apothem / cos(deg_to_rad(22.5))
	var out := PackedVector2Array()
	for k in 8:
		var t := deg_to_rad(22.5 + 45.0 * k)
		out.append(Vector2(r * cos(t), r * sin(t)))
	return out

func hull_outline() -> PackedVector2Array:
	# 和 octagon() 同样从东边、按角度递增的方向排，方便连成一环
	return PackedVector2Array([Vector2(C, C - CH), Vector2(C - CH, C), Vector2(-C + CH, C), Vector2(-C, C - CH),
		Vector2(-C, -C + CH), Vector2(-C + CH, -C), Vector2(C - CH, -C), Vector2(C, -C + CH)])

# ---------------------------------------------------------------- 墙
## a→b 一面墙。holes：[{"u": 中心离 a 多远, "w", "y0", "y1", "kind": door/window/closed/screen}]
## 返回墙的坐标架（x 沿墙，y 朝上，z 是墙的法线：站在 a 看 b，+z 在右手边）
func wall(a: Vector2, b: Vector2, h: float, holes: Array, mat := "hull") -> Node3D:
	var f := Node3D.new()
	var d := b - a
	var L := d.length()
	f.position = Vector3(a.x, 0, a.y)
	f.rotation.y = atan2(-d.y, d.x)
	add_child(f)
	holes.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p["u"]) < float(q["u"]))
	var at := -T * 0.5
	for o: Dictionary in holes:
		var u0: float = float(o["u"]) - float(o["w"]) / 2.0
		var u1: float = float(o["u"]) + float(o["w"]) / 2.0
		var y0: float = float(o.get("y0", 0.0))
		var y1: float = float(o.get("y1", 2.2))
		_piece(f, at, u0, 0.0, h, mat)
		_piece(f, u0, u1, 0.0, y0, mat)
		_piece(f, u0, u1, y1, h, mat)
		_frame(f, u0, u1, y0, y1, String(o.get("kind", "door")))
		at = u1
	_piece(f, at, L + T * 0.5, 0.0, h, mat)
	# 踢脚和一条腰线，让白墙有分块感（参考图 1）
	box(Vector3(L, 0.12, T + 0.03), Vector3(L / 2.0, 0.06, 0), M["trim"], f)
	return f

func _piece(f: Node3D, u0: float, u1: float, y0: float, y1: float, mat: String) -> void:
	if u1 - u0 < 0.01 or y1 - y0 < 0.01:
		return
	box(Vector3(u1 - u0, y1 - y0, T), Vector3((u0 + u1) / 2.0, (y0 + y1) / 2.0, 0), M[mat], f)
	if y0 < 0.01 and y1 > 1.5:                       # 竖向接缝，每 1.25 米一条
		var n := int((u1 - u0) / 1.25)
		for i in range(1, n + 1):
			var u := u0 + (u1 - u0) * i / (n + 1)
			box(Vector3(0.03, y1 - 0.14, T + 0.012), Vector3(u, 0.12 + (y1 - 0.14) / 2.0, 0), M["seam"], f)

## 切角的门框、窗框：参考图 2 的八边形窗。窗的上沿有一条白色灯带
func _frame(f: Node3D, u0: float, u1: float, y0: float, y1: float, kind: String) -> void:
	var w := u1 - u0
	var hh := y1 - y0
	var c := minf(0.38, minf(w, hh) * 0.22)
	var fw := 0.13
	var dep := T + 0.16
	var mid := Vector2((u0 + u1) / 2.0, (y0 + y1) / 2.0)
	var bottom := kind != "door"
	# 四个角填成斜角（略薄一点藏在墙里，免得和墙面打架）
	for sx in [-1.0, 1.0]:
		for sy in ([-1.0, 1.0] if bottom else [1.0]):
			var corner := Vector2(mid.x + sx * w / 2.0, mid.y + sy * hh / 2.0)
			var hyp_mid := corner - Vector2(sx * c / 2.0, sy * c / 2.0)
			var p := hyp_mid + Vector2(sx, sy).normalized() * (c / (2.0 * sqrt(2.0)))
			box(Vector3(c * sqrt(2.0), c / sqrt(2.0), T - 0.01), Vector3(p.x, p.y, 0), M["hull"], f, Vector3(0, 0, -sx * sy * PI / 4.0))
			var q := hyp_mid
			box(Vector3(c * sqrt(2.0) + fw * 0.6, fw, dep), Vector3(q.x, q.y, 0), M["frame"], f, Vector3(0, 0, -sx * sy * PI / 4.0))
	box(Vector3(w - 2.0 * c, fw, dep), Vector3(mid.x, y1, 0), M["frame"], f)
	if bottom:
		box(Vector3(w - 2.0 * c, fw, dep), Vector3(mid.x, y0, 0), M["frame"], f)
	for sx in [-1.0, 1.0]:
		var top := y1 - c
		var bot := (y0 + c) if bottom else y0
		box(Vector3(fw, top - bot, dep), Vector3(mid.x + sx * w / 2.0, (top + bot) / 2.0, 0), M["frame"], f)
	match kind:
		"window":
			box(Vector3(w, hh, 0.02), Vector3(mid.x, mid.y, 0), M["glass"], f)
			box(Vector3(w - 2.0 * c - 0.1, 0.04, dep - 0.04), Vector3(mid.x, y1 - fw * 0.5 - 0.02, 0), M["strip"], f)
		"door":
			for sz in [-1.0, 1.0]:                    # 门两边的小指示灯
				box(Vector3(0.05, 0.3, 0.03), Vector3(u1 + 0.18, 1.2, sz * (T / 2.0 + 0.02)), M["cyan"], f)
		"closed":                                     # 还没盖的舱位：门关着，亮琥珀色
			box(Vector3(w, hh, 0.08), Vector3(mid.x, mid.y, 0), M["panel"], f)
			box(Vector3(0.03, hh - 0.1, 0.1), Vector3(mid.x, mid.y, 0), M["seam"], f)
			for sz in [-1.0, 1.0]:
				box(Vector3(0.4, 0.06, 0.03), Vector3(mid.x, y1 - 0.35, sz * 0.05), M["amber"], f)

# ---------------------------------------------------------------- 舰桥
func _bridge() -> void:
	var o := octagon(A)
	poly(o, 0.012, M["floor2"])
	# 天花板一圈，中间留八边形天窗；天窗井往上 0.7 米
	var sky := octagon(3.6)
	for m in ring(sky, o, HB, M["hull"], false):
		roof.append(m)
	for k in 8:
		var a: Vector2 = sky[k]
		var b: Vector2 = sky[(k + 1) % 8]
		var f := wall(a, b, 0.7, [], "panel")
		f.position.y = HB
		roof.append(f)
		var mid := (a + b) / 2.0
		var n := -mid.normalized()
		var sb := box(Vector3(a.distance_to(b) - 0.3, 0.05, 0.08), Vector3(mid.x + n.x * 0.12, HB - 0.03, mid.y + n.y * 0.12), M["strip"])
		sb.rotation.y = atan2(-(b - a).y, (b - a).x)
		roof.append(sb)
	for t in [0.0, PI / 2.0]:                        # 天窗上的十字梁
		var beam := box(Vector3(7.4, 0.22, 0.3), Vector3(0, HB + 0.6, 0), M["trim"])
		beam.rotation.y = t
		roof.append(beam)
	# 八面墙：0 东南斜、1 南、2 西南斜、3 西、4 西北斜、5 北、6 东北斜、7 东（octagon 从东边起按角度递增）
	for k in 8:
		var a: Vector2 = o[k]
		var b: Vector2 = o[(k + 1) % 8]
		var holes := []
		var L := a.distance_to(b)
		if k == 1:
			holes.append({"u": L / 2.0, "w": 1.7, "kind": "door", "y1": 2.4})
		var f := wall(a, b, HB, holes)
		match k:
			5:                                       # 北墙：主屏幕，朝舰桥里面（这面墙 +z 朝里）
				var sc := quad(Vector2(3.8, 1.45), Vector3(L / 2.0, 1.9, T / 2.0 + 0.07), _screen(0, 1.0), f)
				sc.rotation.y = 0.0
				box(Vector3(4.1, 1.75, 0.08), Vector3(L / 2.0, 1.9, T / 2.0 + 0.01), M["dark"], f)
			0, 2, 4, 6:                              # 斜墙：一块信息屏
				var s := quad(Vector2(1.3, 0.75), Vector3(L / 2.0, 1.6, T / 2.0 + 0.06), _screen(1, float(k)), f)
				s.rotation.y = 0.0
				box(Vector3(1.45, 0.9, 0.06), Vector3(L / 2.0, 1.6, T / 2.0 + 0.01), M["dark"], f)
	# 每个角一根竖灯条（参考图 2）
	for p in octagon(A - 0.16):
		box(Vector3(0.08, HB - 0.5, 0.08), Vector3(p.x, 0.25 + (HB - 0.5) / 2.0, p.y), M["strip"])
	# 地上一圈白线
	var lines := octagon(2.7)
	for k in 8:
		var a: Vector2 = lines[k]
		var b: Vector2 = lines[(k + 1) % 8]
		var l := box(Vector3(a.distance_to(b), 0.006, 0.06), Vector3((a.x + b.x) / 2.0, 0.016, (a.y + b.y) / 2.0), M["line"])
		l.rotation.y = atan2(-(b - a).y, (b - a).x)
	# 舰长台和舰长椅
	cyl(1.6, 0.16, Vector3(0, 0.08, 0.3), M["panel"])
	cyl(1.63, 0.03, Vector3(0, 0.02, 0.3), M["cyan"])
	_captain_chair(Vector3(0, 0.16, 0.45))
	# 六个控制台：北 2、东 2、西 2，员工面朝墙
	var who := ["cat", "", "panda", "", "fox", ""]
	var e := A - 1.0                                   # 控制台离中心多远（背板离墙约半米）
	var spots := [[Vector3(-1.5, 0, -e), 0.0], [Vector3(1.5, 0, -e), 0.0], [Vector3(e, 0, -1.5), -PI / 2.0], [Vector3(e, 0, 1.5), -PI / 2.0], [Vector3(-e, 0, -1.5), PI / 2.0], [Vector3(-e, 0, 1.5), PI / 2.0]]
	for i in spots.size():
		_console(spots[i][0], spots[i][1], i, who[i], 1 + i % 3)
	# 舰桥里的灯
	for p in octagon(3.9):
		_lamp(Vector3(p.x, HB - 0.35, p.y), 1.0, 6.0)
	_lamp(Vector3(0, HB - 0.3, 0), 0.8, 7.0)

## 控制台：底座、斜台面、背板上的屏幕（screens 块，档次越高越多）、白色转椅。operator 面朝 -z（转 yaw 之后朝墙）
func _console(pos: Vector3, yaw: float, i: int, animal: String, screens: int) -> void:
	var f := Node3D.new()
	f.position = pos
	f.rotation.y = yaw
	add_child(f)
	box(Vector3(1.5, 0.66, 0.5), Vector3(0, 0.33, -0.05), M["panel"], f)
	box(Vector3(1.4, 0.06, 0.52), Vector3(0, 0.03, -0.05), M["trim"], f)
	var top := box(Vector3(1.7, 0.07, 0.78), Vector3(0, 0.72, 0.0), M["hull"], f, Vector3(deg_to_rad(16), 0, 0))
	var pad := quad(Vector2(1.2, 0.5), Vector3(0, 0.04, 0.0), _screen(1, 40.0 + i, Color(1.0, 0.72, 0.35)), top)
	pad.rotation.x = -PI / 2.0
	box(Vector3(1.66, 0.5, 0.08), Vector3(0, 1.02, -0.36), M["hull"], f, Vector3(deg_to_rad(-10), 0, 0))
	var main := quad(Vector2(0.9, 0.42), Vector3(0, 1.04, -0.31), _screen(1, float(i)), f)
	main.rotation.x = deg_to_rad(-10)
	if screens >= 2:
		for sx in [-1.0, 1.0]:
			var side := quad(Vector2(0.34, 0.36), Vector3(sx * 0.7, 1.04, -0.29), _screen(1, float(i) + sx * 3.0), f)
			side.rotation = Vector3(deg_to_rad(-10), -sx * deg_to_rad(18), 0)
	if screens >= 3:
		var up := quad(Vector2(0.9, 0.28), Vector3(0, 1.43, -0.38), _screen(1, float(i) + 9.0, Color(0.5, 1.0, 0.8)), f)
		up.rotation.x = deg_to_rad(-14)
		box(Vector3(0.98, 0.36, 0.05), Vector3(0, 1.43, -0.41), M["dark"], f, Vector3(deg_to_rad(-14), 0, 0))
	_chair(Vector3(0, 0, 0.78), 0.0, f)
	if animal != "":
		_animal(animal, Vector3(0, 0.02, 0.62), PI, f)

func _chair(pos: Vector3, yaw: float, parent: Node3D, big := false) -> Node3D:
	var f := Node3D.new()
	f.position = pos
	f.rotation.y = yaw
	parent.add_child(f)
	var s := 1.25 if big else 1.0
	cyl(0.32 * s, 0.05, Vector3(0, 0.025, 0), M["trim"], f)
	cyl(0.06, 0.38, Vector3(0, 0.24, 0), M["trim"], f)
	box(Vector3(0.56 * s, 0.12, 0.54 * s), Vector3(0, 0.48, 0), M["seat"], f)
	box(Vector3(0.52 * s, 0.7 * s, 0.12), Vector3(0, 0.5 + 0.35 * s + 0.05, 0.27 * s), M["seat"], f, Vector3(deg_to_rad(8), 0, 0))
	box(Vector3(0.34 * s, 0.18, 0.1), Vector3(0, 0.5 + 0.7 * s + 0.16, 0.31 * s), M["seat"], f)
	box(Vector3(0.5 * s, 0.04, 0.06), Vector3(0, 0.5 + 0.35 * s, 0.34 * s), M["trim"], f)
	if big:
		for sx in [-1.0, 1.0]:
			box(Vector3(0.1, 0.08, 0.5), Vector3(sx * 0.4, 0.72, 0.0), M["seat"], f)
			box(Vector3(0.1, 0.24, 0.1), Vector3(sx * 0.4, 0.6, 0.18), M["trim"], f)
	return f

func _captain_chair(pos: Vector3) -> void:
	var f := _chair(pos, 0.0, self, true)
	var arm := quad(Vector2(0.3, 0.2), Vector3(0.4, 0.77, -0.05), _screen(1, 77.0), f)
	arm.rotation.x = -PI / 2.0 + 0.3

func _lamp(pos: Vector3, energy: float, rng: float, shadow := false) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.light_color = Color(0.92, 0.96, 1.0)
	l.shadow_enabled = shadow
	add_child(l)

## 用游戏里的小动物（花色、衣服都是形象文件里原本的），站着比一比大小
func _animal(kind: String, pos: Vector3, yaw: float, parent: Node3D) -> void:
	var a := Animal.new()
	parent.add_child(a)
	a.setup(kind)
	a.position = pos
	a.rotation.y = yaw

# ---------------------------------------------------------------- 环形走廊
## 外圈八条边：0 东南斜、1 南、2 西南斜、3 西、4 西北斜、5 北、6 东北斜、7 东（和 hull_outline 同序）
## 每条直边两个舱位，舱位里写着盖了什么（空的是关着的门）
## 注意南边那条是从东往西排的：第 0 格是 x 7..0，第 1 格是 x 0..-7
const SLOTS := {1: ["", "airlock"], 3: ["", ""], 5: ["", "work"], 7: ["", ""]}

func _corridor() -> void:
	var o := octagon(A)
	var hl := hull_outline()
	for m in ring(o, hl, 0.0, M["floor"]):
		pass
	for m in ring(o, hl, H, M["hull"], false):
		roof.append(m)
	for k in 8:
		var a: Vector2 = hl[k]
		var b: Vector2 = hl[(k + 1) % 8]
		var L := a.distance_to(b)
		var holes := []
		if k % 2 == 0:                               # 斜角：八边形观景大窗
			holes.append({"u": L / 2.0, "w": 2.7, "y0": 0.45, "y1": 2.45, "kind": "window"})
		else:
			var slots: Array = SLOTS[k]
			for s in 2:
				var what: String = slots[s]
				if what == "airlock":
					holes.append({"u": L * (0.25 + 0.5 * s), "w": 1.5, "kind": "door", "y1": 2.3})
				elif what != "":                         # 门靠舱位的一头，留出中间摆控制台
					holes.append({"u": SLOT * s + 1.0, "w": 1.2, "kind": "door"})
				else:
					holes.append({"u": L * (0.25 + 0.5 * s), "w": 1.2, "kind": "closed"})
		wall(a, b, H, holes)
	# 地上中间一条白线，天花板一圈灯带
	var mid := PackedVector2Array()
	for k in 8:
		mid.append((o[k] + hl[k]) / 2.0)
	for k in 8:
		var a: Vector2 = mid[k]
		var b: Vector2 = mid[(k + 1) % 8]
		var yaw := atan2(-(b - a).y, (b - a).x)
		var c := (a + b) / 2.0
		var l := box(Vector3(a.distance_to(b) - 1.2, 0.006, 0.05), Vector3(c.x, 0.008, c.y), M["line"])
		l.rotation.y = yaw
		var s := box(Vector3(a.distance_to(b) - 1.4, 0.04, 0.22), Vector3(c.x, H - 0.02, c.y), M["strip"])
		s.rotation.y = yaw
		roof.append(s)
		_lamp(Vector3(c.x, H - 0.3, c.y), 0.7, 5.0)
	# 观景角：长凳和一盆水培植物
	for k in [0, 2, 4, 6]:
		var a: Vector2 = hl[k]
		var b: Vector2 = hl[(k + 1) % 8]
		var c := (a + b) / 2.0
		var n := -c.normalized()
		var bench := Node3D.new()
		bench.position = Vector3(c.x + n.x * 1.3, 0, c.y + n.y * 1.3)
		bench.rotation.y = atan2(-(b - a).y, (b - a).x)
		add_child(bench)
		box(Vector3(1.8, 0.12, 0.5), Vector3(0, 0.44, 0), M["seat"], bench)
		box(Vector3(1.6, 0.38, 0.3), Vector3(0, 0.19, 0), M["panel"], bench)
		_planter(Vector3(c.x + n.x * 0.7 + (b - a).normalized().x * 1.7, 0, c.y + n.y * 0.7 + (b - a).normalized().y * 1.7))
	_animal("duck", Vector3(-3.0, 0, -(A + C) / 2.0), PI / 2.0, self)

func _planter(pos: Vector3) -> void:
	cyl(0.28, 0.5, pos + Vector3(0, 0.25, 0), M["pot"], null, 0.22)
	cyl(0.3, 0.03, pos + Vector3(0, 0.5, 0), M["cyan"])
	for i in 5:
		var t := i * 1.3
		var s := SphereMesh.new()
		s.radius = 0.16 + 0.04 * (i % 2)
		s.height = s.radius * 2.0
		var mi := MeshInstance3D.new()
		mi.mesh = s
		mi.material_override = M["leaf"]
		mi.position = pos + Vector3(cos(t) * 0.12, 0.68 + 0.1 * (i % 3), sin(t) * 0.12)
		add_child(mi)

# ---------------------------------------------------------------- 外圈舱室
## 一间舱室的三面墙、地板、天花板（朝走廊那面由走廊建）。slot：北边那条的第几格。rect 用全局坐标
func _room_shell(r: Rect2, walls: Array) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	poly(pts, 0.0, M["floor"])
	roof.append(poly(pts, H, M["hull"], false))
	for w: Array in walls:
		wall(w[0], w[1], H, w[2])
	# 天花板两条灯带
	for i in 2:
		var x := r.position.x + r.size.x * (0.3 + 0.4 * i)
		roof.append(box(Vector3(0.22, 0.04, r.size.y - 1.4), Vector3(x, H - 0.02, r.get_center().y), M["strip"]))
		_lamp(Vector3(x, H - 0.3, r.get_center().y), 0.9, 6.0)
	# 地上白色框线（参考图 1）
	var g := r.grow(-0.6)
	for e in [[g.position, Vector2(g.end.x, g.position.y)], [Vector2(g.position.x, g.end.y), g.end]]:
		box(Vector3(g.size.x, 0.006, 0.05), Vector3((e[0].x + e[1].x) / 2.0, 0.008, e[0].y), M["line"])
	for x in [g.position.x, g.end.x]:
		box(Vector3(0.05, 0.006, g.size.y), Vector3(x, 0.008, g.get_center().y), M["line"])

func _work_cabin() -> void:
	# 北边东格：x 0..6，z -15.6..-8.6。小工作舱，4 个控制台，两排面朝外墙的窗
	var r := Rect2(0.0, -C - DEEP, SLOT, DEEP)
	var win := func(u: float) -> Dictionary: return {"u": u, "w": 1.9, "y0": 0.7, "y1": 2.35, "kind": "window"}
	_room_shell(r, [
		[Vector2(SLOT, -C - DEEP), Vector2(0, -C - DEEP), [win.call(1.6), win.call(4.4)]],  # 外墙（北）
		[Vector2(0, -C - DEEP), Vector2(0, -C), []],                                          # 西：隔壁空舱位
		[Vector2(SLOT, -C), Vector2(SLOT, -C - DEEP), [win.call(3.5)]],                        # 东：外侧
	])
	var who := ["bear", "", "shiba", "bunny"]
	var spots := [Vector3(1.6, 0, -C - 5.4), Vector3(4.4, 0, -C - 5.4), Vector3(1.6, 0, -C - 3.0), Vector3(4.4, 0, -C - 3.0)]
	for i in 4:
		_console(spots[i], 0.0, 10 + i, who[i], 1 + (i % 2))
	var s := quad(Vector2(1.6, 0.9), Vector3(0, 1.6, 0), _screen(1, 55.0, Color(0.5, 1.0, 0.75)), self)
	s.position = Vector3(0.12, 1.6, -C - 4.2)
	s.rotation.y = PI / 2.0
	_planter(Vector3(SLOT - 0.6, 0, -C - 0.7))
	_planter(Vector3(0.6, 0, -C - DEEP + 0.6))

func _airlock() -> void:
	# 南边西格：x -6..0，z 8.6..15.6。外墙正中是接穿梭机的舱门，西墙开窗能看见穿梭机
	var r := Rect2(-SLOT, C, SLOT, DEEP)
	_room_shell(r, [
		[Vector2(-SLOT, C + DEEP), Vector2(0, C + DEEP), [{"u": SLOT / 2.0, "w": 2.0, "y1": 2.35, "kind": "closed"}]],
		[Vector2(-SLOT, C), Vector2(-SLOT, C + DEEP), [{"u": 4.6, "w": 1.6, "y0": 0.8, "y1": 2.2, "kind": "window"}]],
		[Vector2(0, C + DEEP), Vector2(0, C), []],
	])
	# 舱门前的黄黑警示地面
	for i in 9:
		box(Vector3(0.18, 0.008, 1.2), Vector3(-SLOT / 2.0 - 2.0 + i * 0.5, 0.01, C + DEEP - 0.9), M["hazard"] if i % 2 == 0 else M["dark"])
	# 东墙一排太空服柜
	for i in 4:
		var z := C + 1.4 + i * 1.25
		box(Vector3(0.6, 2.2, 1.1), Vector3(-0.45, 1.1, z), M["panel"])
		box(Vector3(0.02, 2.0, 0.03), Vector3(-0.76, 1.1, z), M["seam"])
		box(Vector3(0.03, 0.12, 0.12), Vector3(-0.76, 1.7, z + 0.35), M["cyan"])
	var bench := box(Vector3(0.5, 0.45, 2.4), Vector3(-SLOT / 2.0, 0.225, C + 3.4), M["seat"])
	bench.name = "bench"
	_animal("hamster", Vector3(-SLOT / 2.0 + 0.5, 0, C + 4.8), 0.0, self)

func _outside() -> void:
	# 气闸外停着的穿梭机和对接通道
	var f := Node3D.new()
	f.position = Vector3(-SLOT / 2.0, 0.2, C + DEEP + 4.6)
	add_child(f)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 1.4
	cap.height = 7.0
	body.mesh = cap
	body.material_override = M["shuttle"]
	body.rotation.x = PI / 2.0
	body.position = Vector3(0, 1.4, 0.8)
	f.add_child(body)
	for sx in [-1.0, 1.0]:
		box(Vector3(3.0, 0.15, 2.4), Vector3(sx * 2.4, 1.0, 1.6), M["shuttle"], f, Vector3(0, 0, sx * 0.12))
		box(Vector3(0.08, 0.16, 2.0), Vector3(sx * 3.8, 1.2, 1.6), M["stripe"], f)
	box(Vector3(2.9, 0.25, 0.4), Vector3(0, 1.4, 0.0), M["stripe"], f)
	var tube := cyl(1.0, 2.6, Vector3(0, 1.2, -2.3), M["panel"], f)
	tube.rotation.x = PI / 2.0
	# 行星
	var planet := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 900.0
	sp.height = 1800.0
	sp.radial_segments = 128
	sp.rings = 64
	planet.mesh = sp
	var pm := ShaderMaterial.new()
	pm.shader = preload("res://shaders/ship_planet.gdshader")
	pm.set_shader_parameter("sun_dir", Vector3(-0.2, 0.55, 0.8))
	planet.material_override = pm
	planet.position = Vector3(1400.0, -700.0, -1900.0)
	add_child(planet)

# ---------------------------------------------------------------- 环境
func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/space_sky.gdshader")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.88)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()                # 行星那边的恒星光，从东北窗斜照进来
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(-0.75, -0.45, 0.45), Vector3.UP)

# ---------------------------------------------------------------- 截图
const SHOTS := [
	["bridge_door", Vector3(0, 1.55, 5.3), Vector3(0, 1.3, -5.0)],
	["bridge_side", Vector3(-3.6, 1.75, 3.8), Vector3(2.5, 0.9, -2.8)],
	["skylight", Vector3(0.5, 1.3, 2.4), Vector3(-0.4, 6.5, -2.2)],
	["corridor", Vector3(-4.0, 1.55, -7.3), Vector3(8.0, 1.3, -7.0)],
	["corner", Vector3(4.4, 1.5, -5.2), Vector3(9.6, 1.2, -8.8)],
	["work_cabin", Vector3(0.8, 1.7, -9.3), Vector3(4.6, 0.9, -14.8)],
	["airlock", Vector3(-0.8, 1.7, 9.2), Vector3(-4.4, 1.1, 15.2)],
	["overview", Vector3(0, 37, 22), Vector3(0, 0, 0)],
]

func _shots() -> void:
	for i in 40:
		await get_tree().process_frame
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	for s: Array in SHOTS:
		var id: String = s[0]
		if only != "" and id != only:
			continue
		var top := id == "overview"
		for n in roof:
			n.visible = not top
		cam.fov = 46.0 if top else 72.0
		cam.look_at_from_position(s[1], s[2], Vector3.UP)
		for i in 25:
			await get_tree().process_frame
		if out_dir != "":
			get_viewport().get_texture().get_image().save_png(out_dir.path_join(id + ".png"))
	get_tree().quit()
