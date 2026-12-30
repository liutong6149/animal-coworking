class_name ShipHull
extends RefCounted
## 星际战舰的外壳（只是看的，不挡路、不参与找路）：一整个圆碟，把舰桥、走廊和外圈所有舱位（盖没盖都算）包在里面。
## 顶板从舰桥边上往外微微下斜，底板在地板下面、肚子收成浅锥；两块板之间的外缘不封墙，所以从舱室窗户往外看是“从船沿往外看”。
## 没盖的舱位用一块封闭的船体顶上；四个斜角观景窗外面是敞开的凹槽，放管道、散热片、天线、小灯；气闸外面接对接通道和穿梭机。
## 尺寸都来自 ring_plan.gd 算好的 layout["hull"]；零件优先用 assets/models/ship/ 里的模型（art/scripts/ship_parts.py 生成），没有就用简单形状顶着。
const SEG := 96
const DECK := 0.3          ## 空舱位那层甲板的上表面多高（窗台 0.72，站着看得到甲板）

static func build(parent: Node3D, h: Dictionary, roof: Array) -> void:
	var root := Node3D.new()
	root.name = "Hull"
	parent.add_child(root)
	var skin := _skin()
	var r: float = h["r"]
	var top: Array = h["top"]                       # [内圈半径, 内圈高, 外沿高, 厚]
	var deck: Array = h["deck"]                     # [上表面高, 外沿下沿高, 肚子最低处]
	var t0: float = top[1]
	var t1: float = top[2]
	var th: float = top[3]
	roof.append(_lathe(root, PackedVector2Array([Vector2(top[0], t0 - th), Vector2(top[0], t0), Vector2(r, t1), Vector2(r, t1 - th), Vector2(top[0], t0 - th)]), skin))
	_lathe(root, PackedVector2Array([Vector2(0, deck[0]), Vector2(r, deck[0]), Vector2(r, deck[1]), Vector2(r * 0.55, deck[2] + 0.25), Vector2(0, deck[2])]), skin)
	for i in 24:                                    # 船沿上一圈小灯
		var a := TAU * i / 24.0
		_part(root, "beacon", Transform3D(Basis(), Vector3(cos(a) * (r - 0.15), t1 + 0.02, sin(a) * (r - 0.15))), roof)
	for f in h.get("fill", []):                     # 没盖的舱位：一层矮甲板，从走廊的窗户越过它看太空；上面零星几样设备（2026-12-28 原来是封到顶的船体，走廊那面墙没法开窗）
		var rc := Rect2(f[0], f[1], f[2], f[3])
		var m := _box(root, Vector3(rc.size.x, DECK - float(deck[0]), rc.size.y), Vector3(rc.get_center().x, (DECK + float(deck[0])) / 2.0, rc.get_center().y), skin)
		m.name = "Fill"
		_deck_kit(root, rc)
	for b in h.get("bays", []):
		_bay(root, h, b, roof)
	_engines(root, h)
	if h.has("dock"):
		var space := Node3D.new()                   # 在太空里才有的：对接通道和穿梭机（落地以后换成舷梯，见 land()）
		space.name = "Space"
		root.add_child(space)
		_dock(space, h["dock"], skin)

## 换了窗外（room.view 里调用）：落在星球上（窗外文件写 landed）就伸出着陆腿、气闸外搭一段平台和舷梯通到地面，穿梭机停在旁边；
## 在太空里就收起来，换回对接通道。地面多高看窗外文件的 base
static func land(root: Node3D, h: Dictionary, sc: Dictionary) -> void:
	var old := root.get_node_or_null("Land")
	if old:
		old.free()
	var on: bool = sc.get("landed", false)
	var space := root.get_node_or_null("Space")
	if space:
		space.visible = not on
	if not on:
		return
	var f := Node3D.new()
	f.name = "Land"
	root.add_child(f)
	var skin := _skin()
	var dark := Mats.slot("hull_dark")
	var ground := float(sc.get("base", -2.6)) - 0.06
	var r: float = h["r"]
	var deck: Array = h["deck"]
	var dock: Dictionary = h.get("dock", {})
	var back := Vector2(dock.get("dir", [0, 1])[0], dock.get("dir", [0, 1])[1])
	for k in 6:                                     # 六条着陆腿，避开气闸那一边
		var a := atan2(back.y, back.x) + deg_to_rad(30.0 + 60.0 * k)
		var at := Vector2(cos(a), sin(a)) * r * 0.7
		var t := clampf((r - at.length()) / (r * 0.45), 0.0, 1.0)
		var top: float = lerpf(float(deck[1]), float(deck[2]) + 0.25, t) - 0.05      # 那里的船肚子有多低
		var leg := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.22
		c.bottom_radius = 0.16
		c.height = top - ground
		leg.mesh = c
		leg.material_override = dark
		leg.position = Vector3(at.x, (top + ground) / 2.0, at.y)
		f.add_child(leg)
		var foot := MeshInstance3D.new()
		var fc := CylinderMesh.new()
		fc.top_radius = 0.35
		fc.bottom_radius = 0.55
		fc.height = 0.18
		foot.mesh = fc
		foot.material_override = skin
		foot.position = Vector3(at.x, ground + 0.09, at.y)
		f.add_child(foot)
	if dock.is_empty():
		return
	var p := Node3D.new()                           # 气闸外：一段平台（员工在这里出现、离开），再一道舷梯下到地面
	p.position = Vector3(dock["x"], 0, dock["z"])
	p.basis = Basis(Vector3.UP, atan2(back.x, back.y))
	f.add_child(p)
	var porch := 2.8
	_box(p, Vector3(2.4, 0.16, porch), Vector3(0, -0.08, porch / 2.0), skin)
	for sx in [-1.0, 1.0]:
		_box(p, Vector3(0.06, 0.9, porch), Vector3(sx * 1.17, 0.45, porch / 2.0), dark)          # 栏杆
	var drop := -ground
	var run := drop / tan(deg_to_rad(26.0))
	var ramp := _box(p, Vector3(2.0, 0.14, Vector2(run, drop).length()), Vector3(0, -drop / 2.0, porch + run / 2.0), skin)
	ramp.rotation.x = atan2(drop, run)
	_part(p, "shuttle", Transform3D(Basis(Vector3.UP, 1.9), Vector3(-7.5, ground, porch + run + 3.0)))

## 外壳的材质：主题里的 hull（船壳）、hull_dark（板缝）、accent（点缀）
static func _skin() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ship_hull.gdshader")
	for k in [["color", "hull", "color"], ["seam", "hull_dark", "color"], ["accent", "accent", "color"]]:
		var c = Mats.slot(k[1]).get_shader_parameter(k[2])
		if c is Color:
			m.set_shader_parameter(k[0], Color(c.r, c.g, c.b))
	return m

## 绕 Y 轴转一圈的面：profile 是 (半径, 高) 的折线，按顺序连起来；法线取 (-dy, dr)，所以顶面从里往外、侧面从上往下写
static func _lathe(parent: Node3D, profile: PackedVector2Array, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var p0 := profile[i]
		var p1 := profile[i + 1]
		var d := (p1 - p0).normalized()
		var n2 := Vector2(-d.y, d.x)
		for s in SEG:
			var a0 := TAU * s / SEG
			var a1 := TAU * (s + 1) / SEG
			var q := [[p0, a0], [p1, a0], [p1, a1], [p0, a0], [p1, a1], [p0, a1]]
			for v in q:
				var p: Vector2 = v[0]
				var a: float = v[1]
				st.set_normal(Vector3(n2.x * cos(a), n2.y, n2.x * sin(a)))
				st.add_vertex(Vector3(p.x * cos(a), p.y, p.x * sin(a)))
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mat
	m.layers = 2
	parent.add_child(m)
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	m.material_override = mat
	parent.add_child(m)
	return m

## 一样零件：有模型用模型，没有就用简单形状顶着（等 ship_parts.py 的模型做好）
static func _part(parent: Node3D, kind: String, xf: Transform3D, roof: Array = [], stretch := 1.0) -> Node3D:
	var n: Node3D
	if ResourceLoader.exists("res://assets/models/ship/%s.glb" % kind):
		n = Mats.prop(kind, {}, "ship")
	else:
		n = _stand_in(kind)
	n.transform = xf
	if stretch != 1.0:
		n.scale.z *= stretch
	parent.add_child(n)
	if kind == "beacon":
		roof.append(n)
		n.set_meta("beacon", true)
		for m in n.find_children("*", "GeometryInstance3D", true, false):      # 发光的小灯，不用投影子（24 盏，太阳的四层影子都要画一遍）
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

static func _stand_in(kind: String) -> Node3D:
	var n := Node3D.new()
	var dark := Mats.slot("hull_dark")
	var light := Mats.slot("hull")
	match kind:
		"beacon":
			var s := SphereMesh.new()
			s.radius = 0.07
			s.height = 0.14
			var m := MeshInstance3D.new()
			m.mesh = s
			m.material_override = Mats.slot("glow")
			m.position.y = 0.07
			n.add_child(m)
		"pipes":
			for i in 3:
				var c := CylinderMesh.new()
				c.top_radius = 0.09 + 0.04 * i
				c.bottom_radius = c.top_radius
				c.height = 4.0
				var m := MeshInstance3D.new()
				m.mesh = c
				m.material_override = dark if i != 1 else light
				m.rotation.z = PI / 2.0
				m.position = Vector3(0, 0.25 + i * 0.32, 0.18)
				n.add_child(m)
		"radiator":
			for i in 7:
				var m := MeshInstance3D.new()
				var b := BoxMesh.new()
				b.size = Vector3(0.06, 1.4, 0.38)
				m.mesh = b
				m.material_override = light if i % 2 == 0 else dark
				m.position = Vector3(-1.05 + i * 0.35, 0.7, 0.2)
				n.add_child(m)
		"antenna":
			var c := CylinderMesh.new()
			c.top_radius = 0.05
			c.bottom_radius = 0.09
			c.height = 2.2
			var m := MeshInstance3D.new()
			m.mesh = c
			m.material_override = dark
			m.position.y = 1.1
			n.add_child(m)
			var d := CylinderMesh.new()
			d.top_radius = 0.6
			d.bottom_radius = 0.15
			d.height = 0.25
			var dm := MeshInstance3D.new()
			dm.mesh = d
			dm.material_override = light
			dm.position = Vector3(0, 2.2, 0.1)
			dm.rotation.x = -0.6
			n.add_child(dm)
		"engine":
			var c := CylinderMesh.new()
			c.top_radius = 1.3
			c.bottom_radius = 1.5
			c.height = 4.0
			var m := MeshInstance3D.new()
			m.mesh = c
			m.material_override = light
			m.rotation.x = PI / 2.0
			n.add_child(m)
			var g := CylinderMesh.new()
			g.top_radius = 1.05
			g.bottom_radius = 1.05
			g.height = 0.1
			var gm := MeshInstance3D.new()
			gm.mesh = g
			gm.material_override = Mats.slot("glow")
			gm.rotation.x = PI / 2.0
			gm.position.z = -2.02
			n.add_child(gm)
		"shuttle":
			var cap := CapsuleMesh.new()
			cap.radius = 1.3
			cap.height = 7.0
			var m := MeshInstance3D.new()
			m.mesh = cap
			m.material_override = light
			m.rotation.x = PI / 2.0
			m.position.y = 1.3
			n.add_child(m)
			for sx in [-1.0, 1.0]:
				var w := MeshInstance3D.new()
				var b := BoxMesh.new()
				b.size = Vector3(2.6, 0.14, 2.2)
				w.mesh = b
				w.material_override = light
				w.position = Vector3(sx * 2.4, 0.9, -0.6)
				w.rotation.z = sx * 0.12
				n.add_child(w)
			var stripe := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(2.7, 0.22, 0.3)
			stripe.mesh = sb
			stripe.material_override = Mats.slot("accent")
			stripe.position = Vector3(0, 1.3, 1.6)
			n.add_child(stripe)
	return n

## 斜角观景窗外面的凹槽：两边舱位的端墙上挂管道和散热片，甲板上一根天线；写了 engine 的放一台引擎
static func _bay(root: Node3D, h: Dictionary, b: Dictionary, roof: Array) -> void:
	var dir := Vector2(b["dir"][0], b["dir"][1])
	var sx := signf(dir.x)
	var sz := signf(dir.y)
	var e: float = h["edge"]                        # 舱位一边的半宽（12 米一边就是 6）
	var c: float = h["c"]
	var deep: float = h["deep"]
	var mid := c + deep * 0.5
	# 南北那边舱位的端墙在 x = ±e，挂一捆管道（正面朝凹槽）；东西那边的端墙在 z = ±e，挂散热片
	# pipes、radiator 的原点在贴墙那面的中心，往 +Z 伸出（ship_parts.py）
	_part(root, "pipes", Transform3D(Basis(Vector3.UP, PI / 2.0 if sx > 0 else -PI / 2.0), Vector3(sx * (e + 0.1), 1.6, sz * mid)))
	_part(root, "radiator", Transform3D(Basis(Vector3.UP, 0.0 if sz > 0 else PI), Vector3(sx * mid, 1.3, sz * (e + 0.1))))
	var deck_y: float = h["deck"][0]
	var p := Vector2(sx, sz).normalized() * (c + deep * 0.9)
	_part(root, "antenna", Transform3D(Basis(), Vector3(p.x, deck_y, p.y)))

## 空舱位甲板上的设备：外沿两角各一盏小灯，一根天线、一组散热片、一块深色检修盖板。rc 一条长边贴着走廊外墙
static func _deck_kit(root: Node3D, rc: Rect2) -> void:
	var c := rc.get_center()
	var out := Vector2(signf(c.x), 0.0) if absf(c.x) > absf(c.y) else Vector2(0.0, signf(c.y))     # 朝船外
	var along := Vector2(-out.y, out.x)
	var depth := rc.size.x if out.x != 0.0 else rc.size.y
	var length := rc.size.y if out.x != 0.0 else rc.size.x
	var inner := c - out * depth / 2.0                    # 贴走廊外墙那条边的中点
	var at := func(u: float, v: float) -> Vector3:      # u：沿墙 -0.5..0.5，v：往外 0..1
		var p := inner + along * u * length + out * v * depth
		return Vector3(p.x, DECK, p.y)
	var face := atan2(out.x, out.y)
	for u in [-0.5, 0.5]:
		var b: Vector3 = at.call(u * 0.94, 0.95)
		_part(root, "beacon", Transform3D(Basis(), b))
	if length >= 4.0:
		_part(root, "antenna", Transform3D(Basis(Vector3.UP, face), at.call(-0.28, 0.68)))
	var rad: Vector3 = at.call(0.24, 0.62)
	_part(root, "radiator", Transform3D(Basis(Vector3.UP, face + PI / 2.0).scaled(Vector3(0.8, 0.55, 0.8)), rad))
	var lid: Vector3 = at.call(0.02, 0.3)
	var plate := _box(root, Vector3(1.3, 0.04, 1.3), lid + Vector3(0, 0.02, 0), Mats.slot("hull_dark"))
	plate.rotation.y = face

## 船尾外缘的引擎：一半塞在顶板底下，喷口朝外
static func _engines(root: Node3D, h: Dictionary) -> void:
	for e in h.get("engines", []):
		var at := Vector3(e[0], 1.3, e[1])
		var out := Vector2(e[0], e[1]).normalized()
		_part(root, "engine", Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), at))

## 气闸外：一节方的对接通道（员工从里面走出来），尽头停着穿梭机，机头朝外
static func _dock(root: Node3D, d: Dictionary, skin: Material) -> void:
	var at := Vector3(d["x"], 0, d["z"])
	var out := Vector3(d["dir"][0], 0, d["dir"][1])
	var L: float = d["length"]
	var f := Node3D.new()
	f.position = at
	f.basis = Basis(Vector3.UP, atan2(out.x, out.z))
	root.add_child(f)
	var w := 1.9
	var hh := 2.5
	_box(f, Vector3(w + 0.3, 0.12, L), Vector3(0, -0.06, L / 2.0), skin)
	_box(f, Vector3(w + 0.3, 0.12, L), Vector3(0, hh + 0.06, L / 2.0), skin)
	for sx in [-1.0, 1.0]:
		_box(f, Vector3(0.15, hh, L), Vector3(sx * (w / 2.0 + 0.075), hh / 2.0, L / 2.0), skin)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, hh - 0.3, L / 2.0)
	lamp.omni_range = 3.0
	lamp.light_energy = 0.8
	f.add_child(lamp)
	# 穿梭机的原点在底部中心，尾部舱门圈的后沿在 z≈-3.6、圆心离地 1.38：对准通道的正中
	_part(f, "shuttle", Transform3D(Basis(), Vector3(0, hh / 2.0 - 1.38, L + 3.6)))
	_part(f, "dock_ring", Transform3D(Basis.from_scale(Vector3(1.3, 1.3, 1.0)), Vector3(0, hh / 2.0, L - 0.04)))
