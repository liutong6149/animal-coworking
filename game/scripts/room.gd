class_name Room
extends Node3D
## 按布局文件搭建筑；灯光和天空按时间文件设置，可随时切换。
var layout: Dictionary
var nav := Nav.new()
var env := Environment.new()
var board := Board.new()
var tv := Tv.new()
var _fill := DirectionalLight3D.new()     ## 无影的柔和补光，避免暗角发灰
var _up := DirectionalLight3D.new()       ## 朝上的补光，只为夜里照亮天花板
var _sun := DirectionalLight3D.new()
var _sky := ShaderMaterial.new()
var scenery: Scenery
signal changed                     ## 昼夜、天气或窗外换了
signal thunder(near: bool)         ## 闪电过后，雷声该响了；near：离得近（闪电和雷声隔得短）
var _bolt := DirectionalLight3D.new()      ## 闪电：一下很亮的冷白光
var _storm_wait := 6.0
var flashes := 0                   ## 闪过几次（测试用）
var calm := true                   ## 外面没在下雨下雪
var _ceil: Array[AreaLight3D] = []
var _h := 2.9
var roof: Array[Node3D] = []       ## 天花板和吸顶灯，俯视时可以整个藏起来
var _shell: Node3D                 ## 按布局盖出来的一切；加减房间时整个换掉
const T := 0.2
const SPEC := {"window": [0.72, 2.42], "door": [0.0, 2.2], "glass": [0.0, 2.55], "reserved": [0.0, 2.2]}
const JAMB := 0.07                 ## 门框立柱多宽（_opening 里的 trim）：找路时算墙

func _box(size: Vector3, pos: Vector3, slot: String, solid := true) -> MeshInstance3D:
	if size.x < 0.002 or size.y < 0.002 or size.z < 0.002:
		return null
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	m.material_override = Mats.glass if slot == "glass" else Mats.slot(slot)
	m.layers = 2       # 大平面放第 2 层：面光源不给它们投影，避免弧形怪影
	if slot in NO_SHADOW:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell.add_child(m)
	if solid:
		_solid(size, pos, _shell)
	return m

## 不用投影子的：踢脚线（9 厘米高、贴着墙）、外墙贴面（墙本身已经挡了光）。太阳的四层影子每层都要画一遍房子里所有东西，这几样又多又碎（2026-12-28 性能检查）
const NO_SHADOW := ["skirting", "facade"]

func _solid(size: Vector3, pos: Vector3, parent: Node3D) -> void:
	var s := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var h := BoxShape3D.new()
	h.size = size
	c.shape = h
	s.add_child(c)
	s.position = pos
	parent.add_child(s)

func room_at(p: Vector2) -> Dictionary:
	for r in layout["rooms"]:
		if Plan.has(r, p):                       # 多边形的房间（舰桥、环形走廊）按形状认
			return r
	return {}

## 看着哪扇"可加房间"的门
func site_near(p: Vector3, f: Vector3, reach := 2.4) -> Dictionary:
	for o in layout["openings"]:
		if o["type"] == "reserved":
			var to := Vector3(o["x"], 1.2, o["z"]) - p
			if to.length() < reach and f.angle_to(to) < 0.55:
				if o.has("site"):                        # 环形户型：门上记着是哪一格
					return o["site"]
				return {"side": "north" if o["z"] == layout["corridor"]["z"][0] else "south", "x": o["x"] - 1.05}
	return {}

var _font := ScreenView.new_font()        ## 所有门牌共用一份，免得每块牌子都去读一遍字体
var _signs: Array = []             ## [房间编号, 门牌上的字]

## 只改名字：换门牌就行，不用重搭
func rename(l: Dictionary) -> void:
	layout = l
	for s in _signs:
		for r in l["rooms"]:
			if r["id"] == s[0]:
				(s[1] as Label3D).text = r["name"]

func build(l: Dictionary) -> void:
	layout = l
	_h = l["height"]
	board.title = String(l.get("board_name", Lang.t("公司看板")))      # 星际战舰叫“飞船状态”
	board.refresh()
	if _shell:
		_shell.free()
		nav.clear()
		roof.clear()
		_signs.clear()
		_ceil.clear()
	else:
		add_child(board)
		add_child(tv)
		_environment()
	_shell = Node3D.new()
	add_child(_shell)
	var lines: Dictionary = {}       # "x|z值" 或 "z|x值" -> 线段列表
	var slants: Dictionary = {}      # 斜着的墙（多边形房间才有）：端点 -> [起点, 终点]
	var all := Rect2()
	for r in l["rooms"]:
		if r.has("shape"):
			all = _shaped(r, lines, slants, all)
			continue
		var rc := Rect2(r["x"], r["z"], r["w"], r["d"])
		nav.rooms.append(rc)
		all = rc if all.size == Vector2.ZERO else all.merge(rc)
		_box(Vector3(rc.size.x, T, rc.size.y), Vector3(rc.get_center().x, -T / 2, rc.get_center().y), r.get("floor", "floor")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # 地板下面没东西可遮
		_box(Vector3(rc.size.x, T, rc.size.y), Vector3(rc.get_center().x, _h + T / 2, rc.get_center().y), "ceiling", false)
		roof.append(_shell.get_child(-1))
		for e in [["x", rc.position.y, rc.position.x, rc.end.x], ["x", rc.end.y, rc.position.x, rc.end.x], ["z", rc.position.x, rc.position.y, rc.end.y], ["z", rc.end.x, rc.position.y, rc.end.y]]:
			var k := "%s|%.2f" % [e[0], e[1]]
			lines.get_or_add(k, []).append(Vector2(e[2], e[3]))
		var grid: Array = r.get("lights", [maxi(1, roundi(rc.size.x / 2.9)), maxi(1, roundi(rc.size.y / 3.2))])
		var nx := int(grid[0])
		var nz := int(grid[1])
		for i in nx:
			for j in nz:
				_light(Vector3(rc.position.x + rc.size.x * (i + 0.5) / nx, _h, rc.position.y + rc.size.y * (j + 0.5) / nz))
	for k in lines:
		_line(k.get_slice("|", 0) == "x", float(k.get_slice("|", 1)), lines[k])
	for k in slants:
		_slant(slants[k][0], slants[k][1])
	for r in l["rooms"]:
		if r.has("shape") and float(r.get("h", _h)) > _h:
			_raise(r)
	for r in l["rooms"]:
		if r.has("shape"):
			continue
		_accent(r)
		if r.get("no_desks", false):
			nav.no_desks.append(Rect2(r["x"], r["z"], r["w"], r["d"]))
	seats.clear()
	for p in l["props"]:
		_prop(p)
	var sp: Array = l["spawn"]
	var gate := all.end.y                       # 大门的位置；院子从这里开始
	for o in l["openings"]:
		if o.get("outside", false):
			gate = o["z"]
	nav.yard = Rect2(sp[0] - 0.9, gate - 0.3, 1.8, sp[1] - gate + 1.0)
	nav.rebuild()
	_gate = Vector2(sp[0], gate)
	if l.has("hull"):                                # 星际战舰的外壳（只是看的）
		ShipHull.build(_shell, l["hull"], roof)
	view(l.get("scenery", "valley"))

## ---- 多边形的房间（环形户型的舰桥、走廊）
## 地板、天花板照形状画（hole 是中间挖掉的那块）；沿 x、z 的边和别的房间一起并成直墙，斜边另外盖（_slant）
func _shaped(r: Dictionary, lines: Dictionary, slants: Dictionary, all: Rect2) -> Rect2:
	var pts: PackedVector2Array = r["shape"]
	var hole: PackedVector2Array = r.get("hole", PackedVector2Array())
	var bb := Nav._bounds(pts)
	var probe: Vector2 = r.get("probe", (pts[0] + hole[0]) / 2.0 if hole.size() > 0 else bb.get_center())      # 找路检查“走不走得到这间”用的点
	nav.areas.append({"shape": pts, "hole": hole, "probe": probe})
	var h: float = float(r.get("h", _h))
	_flat(pts, hole, 0.0, r.get("floor", "floor"), true).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_solid(Vector3(bb.size.x, T, bb.size.y), Vector3(bb.get_center().x, -T / 2, bb.get_center().y), _shell)       # 踩得住
	var sky: PackedVector2Array = r.get("skylight", PackedVector2Array())
	roof.append(_flat(pts, sky if sky.size() > 0 else hole, h, "ceiling", false))
	if sky.size() > 0:
		# 天窗井顶上再铺一层只投影、看不见的板，往外多出 0.6 米：天花板是一张薄片，阳光擦着它的边漏到墙顶，墙和天花板交界处一圈锯齿亮线，走动时一直闪（2026-12-28）
		var c := bb.get_center()
		var k := (minf(bb.size.x, bb.size.y) / 2.0 + 0.6) / (minf(bb.size.x, bb.size.y) / 2.0)
		var big := PackedVector2Array()
		for p in pts:
			big.append(c + (p - c) * k)
		var cap := _flat(big, sky, h + 0.6, "ceiling", true)
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		roof.append(cap)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		if absf(a.x - b.x) < 0.01:
			lines.get_or_add("z|%.2f" % a.x, []).append(Vector2(minf(a.y, b.y), maxf(a.y, b.y)))
		elif absf(a.y - b.y) < 0.01:
			lines.get_or_add("x|%.2f" % a.y, []).append(Vector2(minf(a.x, b.x), maxf(a.x, b.x)))
		else:
			var lo := a if a < b else b
			var hi := b if a < b else a
			slants["%.2f,%.2f|%.2f,%.2f" % [lo.x, lo.y, hi.x, hi.y]] = [lo, hi]
	for p in r.get("light_at", []):
		_light(Vector3(float(p[0]), h, float(p[1])), bool(r.get("light_shadow", true)))
	return bb if all.size == Vector2.ZERO else all.merge(bb)

## 平的多边形：hole 和外圈点数一样就连成一环（走廊地板、开天窗的天花板），否则整块。up：朝上（地板）还是朝下（天花板）
func _flat(pts: PackedVector2Array, hole: PackedVector2Array, y: float, slot: String, up: bool) -> MeshInstance3D:
	var tris := PackedVector2Array()
	if hole.size() == pts.size() and hole.size() > 2:
		for k in pts.size():
			var j := (k + 1) % pts.size()
			tris.append_array(PackedVector2Array([pts[k], pts[j], hole[j], pts[k], hole[j], hole[k]]))
	else:
		for i in Geometry2D.triangulate_polygon(pts):
			tris.append(pts[i])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, tris.size(), 3):
		var tri := PackedVector2Array([tris[i], tris[i + 1], tris[i + 2]])
		var turn: float = (tri[1] - tri[0]).cross(tri[2] - tri[0])      # 从上往下看是顺时针的才朝上（Godot 正面是顺时针）
		if (turn < 0.0) == up:
			tri.reverse()
		for p: Vector2 in tri:
			st.set_normal(Vector3.UP if up else Vector3.DOWN)
			st.set_uv(p * 0.5)
			st.add_vertex(Vector3(p.x, y, p.y))
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = Mats.slot(slot)
	m.layers = 2
	if not up:              # 天花板只有朝下的一面：从上面照下来的阳光看到的是背面，默认不挡光，屋里就只剩天窗井壁那一圈影子（2026-12-28）。两面都投影
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	_shell.add_child(m)
	return m

## 斜着的一面墙：在自己的坐标里盖（x 沿墙，z 是墙的法线），能开窗、开门；找路时整段都挡，门洞那里断开
func _slant(a: Vector2, b: Vector2) -> void:
	var u := (b - a).normalized()
	var L := a.distance_to(b)
	var f := _frame(a, u)
	var nz := Vector2(-u.y, u.x)                         # 这面墙的 +z 在世界里朝哪
	var holes := []
	for o in layout["openings"]:
		var q := Vector2(o["x"], o["z"]) - a
		var t := q.dot(u)
		if absf(q.cross(u)) < 0.02 and t > 0.0 and t < L:
			holes.append([t - o["w"] / 2.0, t + o["w"] / 2.0, o])
	holes.sort_custom(func(p, q): return p[0] < q[0])
	var ext := T / 2.0 * tan(deg_to_rad(22.5))           # 转角处和隔壁的墙接上
	var at := -ext
	for h in holes:
		var y: Array = SPEC[h[2]["type"]]
		_lpiece(f, a, u, at, h[0], 0.0, _h + T)
		_lpiece(f, a, u, h[0], h[1], 0.0, y[0])
		_lpiece(f, a, u, h[0], h[1], y[1], _h + T)
		if h[2]["type"] == "window":
			var mid: float = (h[0] + h[1]) / 2.0
			var win := Mats.prop("window", {"glass": Mats.pane})
			win.position = Vector3(mid, 1.57, 0)
			win.scale.x = (h[1] - h[0]) / 2.2
			win.rotation.y = 0.0 if not room_at(a + u * mid + nz * 0.3).is_empty() else PI
			f.add_child(win)
			_big(win)
			_solid(Vector3(h[1] - h[0], 1.7, T), Vector3(mid, 1.57, 0), f)
		elif h[2]["type"] == "door":
			_slant_door(f, a, u, h[0], h[1], h[2])
		at = h[1]
	_lpiece(f, a, u, at, L + ext, 0.0, _h + T)
	var from := 0.0                                      # 找路：斜墙在门洞那里断开（门框立柱照样挡）
	for h in holes:
		if h[2]["type"] == "door":
			nav.slants.append([a + u * from, a + u * (h[0] + JAMB)])
			from = h[1] - JAMB
	nav.slants.append([a + u * from, b])

## 斜墙上的门：两根立柱、门楣压条，门洞记进 nav.doors（外接方框），战舰再装自动门
func _slant_door(f: Node3D, a: Vector2, u: Vector2, u0: float, u1: float, o: Dictionary) -> void:
	var y: Array = SPEC["door"]
	for e in [u0 + 0.03, u1 - 0.03]:
		_lpiece(f, a, u, e - 0.035, e + 0.035, 0.001, y[1] + 0.04, "trim", false, T + 0.05)
	_lpiece(f, a, u, u0, u1, y[1] - 0.035, y[1] + 0.035, "trim", false, T + 0.05)
	var nz := Vector2(-u.y, u.x) * T / 2.0
	var p0 := a + u * u0
	var p1 := a + u * u1
	nav.doors.append(Rect2(p0 - nz, Vector2.ZERO).expand(p0 + nz).expand(p1 - nz).expand(p1 + nz))
	if layout.get("doors", "") == "auto":
		var d := AutoDoor.make(u1 - u0 - 0.1, y[1], o.get("outside", false))
		d.position = Vector3((u0 + u1) / 2.0, 0, 0)
		f.add_child(d)

## 一面斜墙的坐标架
func _frame(a: Vector2, u: Vector2) -> Node3D:
	var f := Node3D.new()
	f.position = Vector3(a.x, 0, a.y)
	f.rotation.y = atan2(-u.y, u.x)
	_shell.add_child(f)
	return f

## 斜墙上的一块（坐标架里 x 从 u0 到 u1）；落地的那块两面贴踢脚
func _lpiece(f: Node3D, a: Vector2, u: Vector2, u0: float, u1: float, y0: float, y1: float, slot := "wall", solid := true, t := T) -> void:
	if u1 - u0 < 0.002 or y1 - y0 < 0.002:
		return
	var m := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(u1 - u0, y1 - y0, t)
	m.mesh = bx
	m.position = Vector3((u0 + u1) / 2.0, (y0 + y1) / 2.0, 0)
	m.material_override = Mats.slot(slot)
	m.layers = 2
	f.add_child(m)
	if solid:
		_solid(bx.size, m.position, f)
	if y0 == 0.0 and slot == "wall":
		var nz := Vector2(-u.y, u.x)
		for sd in [-1.0, 1.0]:
			if not room_at(a + u * (u0 + u1) / 2.0 + nz * sd * 0.3).is_empty():
				var k := MeshInstance3D.new()
				var kb := BoxMesh.new()
				kb.size = Vector3(u1 - u0, 0.09, 0.015)
				k.mesh = kb
				k.position = Vector3((u0 + u1) / 2.0, 0.045, sd * (T / 2.0 + 0.0075))
				k.material_override = Mats.slot("skirting")
				k.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				f.add_child(k)

## 比别处高的房间（舰桥）：墙从公共层高往上接到自己的层高；天窗四周围一圈井壁
func _raise(r: Dictionary) -> void:
	var h: float = float(r["h"])
	var pts: PackedVector2Array = r["shape"]
	var ext := T / 2.0 * tan(deg_to_rad(22.5))
	for i in pts.size():
		var a := pts[i]
		var u := (pts[(i + 1) % pts.size()] - a).normalized()
		_lpiece(_frame(a, u), a, u, -ext, a.distance_to(pts[(i + 1) % pts.size()]) + ext, _h + T, h + T, "wall", false)
	var sky: PackedVector2Array = r.get("skylight", PackedVector2Array())
	for i in sky.size():
		var a := sky[i]
		var u := (sky[(i + 1) % sky.size()] - a).normalized()
		var f := _frame(a, u)
		# 井壁比天花板低 5 厘米，成一圈小檐：底面和天花板不在同一个平面上，不然两层面抢着画、天窗边一直闪（2026-12-28 老板看到的）
		_lpiece(f, a, u, -ext, a.distance_to(sky[(i + 1) % sky.size()]) + ext, h - 0.05, h + 0.6, "wall", false)
		roof.append(f)

var _gate := Vector2.ZERO
## 窗外只搭一次；房子变了只把压住的藏起来
func view(id: String) -> void:
	if scenery == null or scenery.id != id:
		if scenery:
			scenery.free()
		scenery = Scenery.new()
		add_child(scenery)
		scenery.build(id, _gate)
		_sky.shader = preload("res://shaders/space_sky.gdshader") if scenery.data.has("space") else preload("res://shaders/sky.gdshader")      # 太空：星空
		if not Mats.time.is_empty():
			apply_time()
	var under: Array[Rect2] = nav.rooms.duplicate()
	if layout.has("hull"):           # 星际战舰：整个圆碟底下都算屋里（舰桥、走廊是多边形，不在 nav.rooms 里），雨下不进来（2026-12-28 外星球下雨时走廊里也在下）。圆用一条条横带拼
		var r: float = float(layout["hull"]["r"]) + 0.3
		for i in 16:
			var z0 := -r + 2.0 * r * i / 16.0
			var z1 := z0 + 2.0 * r / 16.0
			var half := sqrt(maxf(r * r - minf(z0 * z0, z1 * z1), 0.0))      # 这一条最宽处
			under.append(Rect2(-half, z0, 2.0 * half, z1 - z0))
	scenery.fit(under)
	var hull := _shell.get_node_or_null("Hull")
	if hull:                                          # 星际战舰：落在星球上就伸出着陆腿、搭舷梯；回到太空就收起来（重盖房子、换窗外都要看一遍）
		ShipHull.land(hull, layout["hull"], scenery.data)

## 能坐的家具：座面多高、坐下时离中心往前挪多少
const SEAT_H := {"sofa": [0.42, 0.08], "armchair": [0.42, 0.06], "bench": [0.45, 0.0], "stool": [0.6, 0.0], "beanbag": [0.3, 0.05]}
const SEAT_NAME := {"sofa": "沙发", "armchair": "扶手椅", "bench": "长椅", "stool": "凳子", "beanbag": "懒人沙发"}
var seats: Array = []              ## {"at", "face", "h", "name"}

## 挂在墙上的东西别压在窗户或门上：压上了就顺着这面墙挪到最近的空处，挪不开就不挂
const ON_WALL := {"picture": 0.5, "pinboard": 0.6}
func _wall_spot(p: Dictionary) -> Dictionary:
	if not ON_WALL.has(p["prop"]):
		return p
	var along_x: bool = absf(fmod(absf(float(p.get("rot", 0))), 180.0)) < 1.0      # 0 或 180 度：挂在东西向的墙上
	var u: float = p["x"] if along_x else p["z"]
	var v: float = p["z"] if along_x else p["x"]
	var half: float = ON_WALL[p["prop"]]
	var holes := []
	for o in layout["openings"]:
		var ou: float = o["x"] if along_x else o["z"]
		var ov: float = o["z"] if along_x else o["x"]
		if absf(ov - v) < 0.4:
			holes.append([ou - o["w"] / 2.0 - 0.12, ou + o["w"] / 2.0 + 0.12])
	var home := room_at(Vector2(p["x"], p["z"]))     # 画挂在哪间屋里（画面离墙一点，正好在屋里）
	var clear := func(x: float) -> bool:
		if holes.any(func(h): return x + half > h[0] and x - half < h[1]):
			return false
		for d in [-half, half]:                        # 两头都还在自己这间屋的墙上：挪到走廊、挪进隔壁都不行（2026-12-28 餐厅的画被挪进了走廊，穿墙出来）
			var q := Vector2(x + d, v) if along_x else Vector2(v, x + d)
			if home.is_empty() or not is_same(room_at(q), home):
				return false
		return true
	if clear.call(u):
		return p
	for k in range(1, 25):
		for sgn in [1.0, -1.0]:
			var x: float = u + sgn * k * 0.2
			if clear.call(x):
				var q := p.duplicate()
				q["x" if along_x else "z"] = x
				return q
	return {}

func _prop(p: Dictionary) -> void:
	p = _wall_spot(p)
	if p.is_empty():
		return
	var n := Mats.prop(p["prop"])
	n.position = Vector3(p["x"], p.get("y", 0.0), p["z"])
	n.rotation_degrees.y = p.get("rot", 0)
	_shell.add_child(n)
	if p.has("text"):                                # 告示板上的字；正面朝模型的 +Z
		var at: Array = p.get("text_at", [0, 1, 0.03])
		_text(n, p["text"], Vector3(at[0], at[1], at[2]), 0.0011)
	if SEAT_H.has(p["prop"]):
		var front := n.global_basis.z.normalized()
		seats.append({"at": n.global_position + front * SEAT_H[p["prop"]][1], "face": front, "h": SEAT_H[p["prop"]][0], "name": Lang.t(SEAT_NAME[p["prop"]])})
	if p["prop"] == "picture":                       # 每幅挂画画的都不一样
		var art := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.84, 0.60)
		art.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_texture = Paint.make(int(p.get("art", hash(Vector2(snappedf(p["x"], 0.01), snappedf(p["z"], 0.01))))))
		m.roughness = 0.85
		art.material_override = m
		art.position = Vector3(0, 0, 0.0265)
		n.add_child(art)
	if p["prop"] == "wall_screen":
		_big(n)
		board.attach(n)
	elif p["prop"] == "tv_stand":
		tv.attach(n)
	elif p["prop"] == "floor_lamp":
		_lamp(n, Vector3(0, 1.45, 0))
	var bb := AABB()
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.global_transform * m.mesh.get_aabb()
		bb = b if bb.size == Vector3.ZERO else bb.merge(b)
	if bb.position.y < 0.3 and bb.size.y > 0.1:       # 落地的家具挡路；地毯、挂画不挡
		if p["prop"] == "big_plant":
			bb = AABB(Vector3(p["x"] - 0.27, 0, p["z"] - 0.27), Vector3(0.54, 1, 0.54))
		elif p["prop"] == "beanbag":                      # 斜着放的软沙发，外接方框会偏大
			bb = AABB(Vector3(p["x"] - 0.4, 0, p["z"] - 0.4), Vector3(0.8, 1, 0.8))
		nav.props.append(Rect2(bb.position.x, bb.position.z, bb.size.x, bb.size.z))
		_solid(Vector3(bb.size.x, 1.6, bb.size.z), Vector3(bb.get_center().x, 0.8, bb.get_center().z), _shell)

static var lamp_shadow := true
static func _lamp(parent: Node3D, pos: Vector3) -> void:
	var glow := OmniLight3D.new()
	glow.position = pos
	glow.omni_range = 2.6
	glow.shadow_enabled = lamp_shadow
	glow.light_size = 0.03
	glow.add_to_group("desk_lamp")
	parent.add_child(glow)

## 一条直线上的墙：先合并各房间贡献的线段，再挖门窗
func _line(along_x: bool, c: float, segs: Array) -> void:
	segs.sort_custom(func(a, b): return a.x < b.x)
	var merged: Array[Vector2] = []
	for s: Vector2 in segs:
		if not merged.is_empty() and s.x <= merged[-1].y + 0.001:
			merged[-1].y = maxf(merged[-1].y, s.y)
		else:
			merged.append(s)
	for s in merged:
		var holes := []
		for o in layout["openings"]:
			var u: float = o["x"] if along_x else o["z"]
			var v: float = o["z"] if along_x else o["x"]
			if absf(v - c) < 0.01 and u > s.x and u < s.y:
				holes.append([u - o["w"] / 2.0, u + o["w"] / 2.0, o])
		holes.sort_custom(func(a, b): return a[0] < b[0])
		var at := s.x - T / 2
		for h in holes:
			_piece(along_x, c, at, h[0], 0, _h + T)
			_opening(along_x, c, h[0], h[1], h[2])
			at = h[1]
		_piece(along_x, c, at, s.y + T / 2, 0, _h + T)

func _at(along_x: bool, c: float, u: float, y: float, off := 0.0) -> Vector3:
	return Vector3(u, y, c + off) if along_x else Vector3(c + off, y, u)

func _piece(along_x: bool, c: float, a: float, b: float, y0: float, y1: float, slot := "wall", t := T, solid := true) -> void:
	if b - a < 0.002 or y1 - y0 < 0.002:
		return
	_box(Vector3(b - a, y1 - y0, t) if along_x else Vector3(t, y1 - y0, b - a), _at(along_x, c, (a + b) / 2, (y0 + y1) / 2), slot, solid)
	if slot == "wall":
		_board(along_x, c, a, b, y0, y1)
	if y0 == 0 and slot in ["wall", "glass"]:
		nav.walls.append(Rect2(a, c - t / 2, b - a, t) if along_x else Rect2(c - t / 2, a, t, b - a))
		if slot == "wall":
			for sd in [-1.0, 1.0]:
				var q := _at(along_x, c, (a + b) / 2, 0, sd * 0.3)
				if not room_at(Vector2(q.x, q.z)).is_empty():
					_box(Vector3(b - a, 0.09, 0.015) if along_x else Vector3(0.015, 0.09, b - a), _at(along_x, c, (a + b) / 2, 0.045, sd * (T / 2 + 0.0075)), "skirting", false)

## 朝外的墙面钉一层木板；同一段墙可能一半朝外一半朝屋里，按房间的边切开看
func _board(along_x: bool, c: float, a: float, b: float, y0: float, y1: float) -> void:
	var cuts := [a, b]
	for r in layout["rooms"]:
		for e in ([r["x"], r["x"] + r["w"]] if along_x else [r["z"], r["z"] + r["d"]]):
			if e > a + 0.01 and e < b - 0.01:
				cuts.append(e)
	cuts.sort()
	for sd in [-1.0, 1.0]:
		for i in cuts.size() - 1:
			var q := _at(along_x, c, (cuts[i] + cuts[i + 1]) / 2.0, 0, sd * 0.3)
			var l: float = cuts[i + 1] - cuts[i]
			if l > 0.1 and room_at(Vector2(q.x, q.z)).is_empty():
				_box(Vector3(l, y1 - y0, 0.02) if along_x else Vector3(0.02, y1 - y0, l), _at(along_x, c, (cuts[i] + cuts[i + 1]) / 2.0, (y0 + y1) / 2, sd * (T / 2 + 0.01)), "facade", false)

func _opening(along_x: bool, c: float, a: float, b: float, o: Dictionary) -> void:
	var y: Array = SPEC[o["type"]]
	_piece(along_x, c, a, b, 0, y[0])
	_piece(along_x, c, a, b, y[1], _h + T)
	var u := (a + b) / 2
	var q := _at(along_x, c, u, 0, 0.3)
	var inside := 1.0 if not room_at(Vector2(q.x, q.z)).is_empty() else -1.0
	match o["type"]:
		"window":
			var win := Mats.prop("window", {"glass": Mats.pane})
			win.position = _at(along_x, c, u, 1.57)
			win.scale.x = (b - a) / 2.2                      # 模型宽 2.2 米，窗洞多宽就拉多宽
			win.rotation.y = (0.0 if inside > 0 else PI) if along_x else (PI / 2 if inside > 0 else -PI / 2)
			_shell.add_child(win)
			_big(win)
			_solid(Vector3(b - a, 1.7, T) if along_x else Vector3(T, 1.7, b - a), _at(along_x, c, u, 1.57), _shell)
		"glass":
			_piece(along_x, c, a, b, 0, y[1], "glass", 0.02)
			var n := maxi(2, roundi((b - a) / 1.1))
			for i in n + 1:
				_piece(along_x, c, a + (b - a) * i / n - 0.025, a + (b - a) * i / n + 0.025, 0.001, y[1], "trim", 0.06, false)
			for yy in [0.03, 1.05, y[1] - 0.03]:
				_piece(along_x, c, a, b, yy - 0.025, yy + 0.025, "trim", 0.055, false)
		"door", "reserved":
			for e in [a + 0.03, b - 0.03]:
				_piece(along_x, c, e - 0.035, e + 0.035, 0.001, y[1] + 0.04, "trim", T + 0.05, false)
			_piece(along_x, c, a, b, y[1] - 0.035, y[1] + 0.035, "trim", T + 0.05, false)
			var hole := Rect2(a, c - T / 2, b - a, T) if along_x else Rect2(c - T / 2, a, T, b - a)
			if o["type"] == "reserved":                 # 预留的门：关着，走不过去
				var leaf := Mats.prop("door_leaf")
				leaf.position = _at(along_x, c, u, 0)
				leaf.rotation.y = 0.0 if along_x else PI / 2
				leaf.scale.x = (b - a - 0.12) / 1.0
				_shell.add_child(leaf)
				nav.walls.append(hole)
				_solid(Vector3(b - a, 2.2, 0.1) if along_x else Vector3(0.1, 2.2, b - a), _at(along_x, c, u, 1.1), _shell)
				_plate(along_x, c, u, inside, o.get("label", Lang.t("预留")))
				return
			nav.doors.append(hole)
			for e in [[a, a + JAMB], [b - JAMB, b]]:      # 门框两根立柱也挡路：能走的宽度和看到的门洞一样（2026-12-28 小动物贴着门边走，身子穿进门框）
				nav.walls.append(Rect2(e[0], c - T / 2, e[1] - e[0], T) if along_x else Rect2(c - T / 2, e[0], T, e[1] - e[0]))
			if o.get("outside", false):       # 玩家不出大门，员工可以
				_solid(Vector3(b - a, 2.2, 0.1) if along_x else Vector3(0.1, 2.2, b - a), _at(along_x, c, u, 1.1), _shell)
			if layout.get("doors", "") == "auto":         # 星际战舰：自动推拉门
				var d := AutoDoor.make(b - a - 0.1, y[1], o.get("outside", false))
				d.position = _at(along_x, c, u, 0)
				d.rotation.y = 0.0 if along_x else PI / 2
				_shell.add_child(d)
			for sd in [-1.0, 1.0]:
				_door_sign(along_x, c, u, sd)

func _door_sign(along_x: bool, c: float, u: float, sd: float) -> void:
	# 门上方写对面房间的名字
	var here := _at(along_x, c, u, 0, sd * 0.4)
	var there := _at(along_x, c, u, 0, -sd * 0.4)
	var r := room_at(Vector2(there.x, there.z))
	if r.is_empty() or room_at(Vector2(here.x, here.z)).is_empty() or not r.get("sign", false):
		return
	_signs.append([r["id"], _plate(along_x, c, u, sd, r["name"])])

func _plate(along_x: bool, c: float, u: float, sd: float, words: String) -> Label3D:
	var yaw := (0.0 if sd > 0 else PI) if along_x else (PI / 2 if sd > 0 else -PI / 2)
	var n := Mats.prop("nameplate")
	n.position = _at(along_x, c, u, 2.32, sd * (T / 2 + 0.012))
	n.rotation.y = yaw
	_shell.add_child(n)
	return _text(n, words, Vector3(0.01, 0.085, 0.0115), 0.0009, Color.WHITE)

func _text(n: Node3D, words: String, at: Vector3, px: float, tint := Color("#2b3a57")) -> Label3D:
	var t := Label3D.new()
	t.text = words
	t.font = _font
	t.font_size = 88
	t.pixel_size = px
	t.outline_size = 0
	t.modulate = tint
	t.position = at
	n.add_child(t)
	return t

## 给墙刷颜色：accent 是一面墙的强调色，paint 是整间房的墙色。门窗的地方留空
func _accent(r: Dictionary) -> void:
	var rc := Rect2(r["x"], r["z"], r["w"], r["d"])
	for side in ["north", "south", "west", "east"]:
		var slot: String = r.get("paint", "")
		if r.get("accent", "") == side:
			slot = r.get("accent_slot", "wall_accent")
		if slot == "":
			continue
		var along_x: bool = side in ["north", "south"]
		var c: float = {"north": rc.position.y, "south": rc.end.y, "west": rc.position.x, "east": rc.end.x}[side]
		var off := (T / 2 + 0.002) * (1.0 if side in ["north", "west"] else -1.0)
		var at := (rc.position.x if along_x else rc.position.y) + T / 2
		var end := (rc.end.x if along_x else rc.end.y) - T / 2
		var holes := []
		for o in layout["openings"]:
			var u: float = o["x"] if along_x else o["z"]
			var v: float = o["z"] if along_x else o["x"]
			if absf(v - c) < 0.01 and u > at and u < end:
				holes.append([u - o["w"] / 2.0, u + o["w"] / 2.0, SPEC[o["type"]]])
		holes.sort_custom(func(a, b): return a[0] < b[0])
		for h in holes:
			_paint(along_x, c, off, at, h[0], 0.09, _h, slot)
			_paint(along_x, c, off, h[0], h[1], 0.09, h[2][0], slot)
			_paint(along_x, c, off, h[0], h[1], h[2][1], _h, slot)
			at = h[1]
		_paint(along_x, c, off, at, end, 0.09, _h, slot)

func _paint(along_x: bool, c: float, off: float, a: float, b: float, y0: float, y1: float, slot: String) -> void:
	if b - a > 0.005 and y1 - y0 > 0.005:
		_box(Vector3(b - a, y1 - y0, 0.004) if along_x else Vector3(0.004, y1 - y0, b - a), _at(along_x, c, (a + b) / 2, (y0 + y1) / 2, off), slot, false)

func _big(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		m.layers = 2

## shadow：这盏投不投影子（战舰的环形走廊不投：里面只有长凳、盆栽，看不出来，14 盏灯里省掉 8 盏的影子，2026-12-28 性能检查）
func _light(p: Vector3, shadow := true) -> void:
	var n := Mats.prop("ceiling_light")
	n.position = p
	_shell.add_child(n)
	roof.append(n)
	var a := AreaLight3D.new()
	a.area_size = Vector2(1.16, 0.26)
	a.area_range = 5.5
	a.rotation_degrees.x = -90
	a.position = p + Vector3(0, -0.075, 0)
	a.shadow_enabled = quality.get("ceiling", true) and shadow
	if not shadow:
		a.set_meta("no_shadow", true)                 # 换画质时也别打开
	a.shadow_caster_mask = 1
	a.distance_fade_enabled = true       # 走廊很长，远处的灯不必算影子
	a.distance_fade_shadow = 9.0
	a.distance_fade_begin = 26.0
	a.distance_fade_length = 8.0
	_shell.add_child(a)
	_ceil.append(a)

func _environment() -> void:
	_sky.shader = preload("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_min_cell_size = 0.08
	env.sdfgi_bounce_feedback = 0.45
	env.ssao_enabled = true
	env.ssao_radius = 0.35
	env.ssao_intensity = 1.6
	env.ssil_enabled = true
	env.ssil_radius = 1.5
	env.ssil_intensity = 0.7
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 22.0
	env.fog_depth_end = 130.0
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.25
	env.adjustment_contrast = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_sun.shadow_enabled = true
	_sun.light_angular_distance = 0.8
	_sun.directional_shadow_max_distance = 40
	add_child(_sun)
	_fill.rotation_degrees = Vector3(-50, 20, 0)
	_fill.light_specular = 0.0
	_fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_fill)
	_up.rotation_degrees = Vector3(80, 0, 0)
	_up.light_specular = 0.0
	_up.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_up)
	_bolt.rotation_degrees = Vector3(-62, 35, 0)
	_bolt.light_color = Color("#D8E4FF")           # 屋里只亮一点点：光是从窗户进来的，太亮会像穿墙
	_bolt.light_specular = 0.4
	_bolt.visible = false
	add_child(_bolt)

var quality: Dictionary = {}
## 画质档位，见 data/quality
func apply_quality(q: Dictionary) -> void:
	quality = q
	env.sdfgi_enabled = q["gi"]
	env.ssao_enabled = int(q["corner"]) > 0
	env.ssil_enabled = int(q["corner"]) > 1
	_flat_light()
	for a in _ceil:
		a.shadow_enabled = q["ceiling"] and not a.has_meta("no_shadow")
	lamp_shadow = q["lamp"]
	for n in get_tree().get_nodes_in_group("desk_lamp"):
		n.shadow_enabled = q["lamp"]
	RenderingServer.positional_soft_shadow_filter_set_quality(int(q["soft"]))
	RenderingServer.directional_soft_shadow_filter_set_quality(int(q["soft"]))
	RenderingServer.directional_shadow_atlas_set_size(int(q["sun"]), true)

## 关掉反弹光以后，天光会直接漫进屋里，发白发蓝；换成一份固定的底光
func _flat_light() -> void:
	var space: bool = scenery != null and scenery.data.has("ambient")      # 太空的天是黑的，屋里一直用窗外文件里的底光
	var flat: bool = space or not quality.get("gi", true)
	var f: Dictionary = scenery.data["ambient"] if space else Mats.time.get("flat", {"color": "#FFFFFF", "energy": 0.4})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if flat else Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if flat else Environment.REFLECTION_SOURCE_BG
	env.ambient_light_color = Color(f["color"])
	env.ambient_light_energy = float(f["energy"]) * _mood()["dim"] if flat else 1.0

## 雷雨天：隔一阵闪一次电（闪一两下），过一会儿才响雷；离得近的雷跟得紧
func _process(dt: float) -> void:
	var storm := float(Mats.weather.get("storm", 0.0))
	if storm <= 0.0:
		return
	_storm_wait -= dt
	if _storm_wait > 0.0:
		return
	_storm_wait = randf_range(7.0, 26.0) / storm
	flash()

func flash() -> void:
	flashes += 1
	var m := _mood()
	var base: float = m["energy"]
	var tw := create_tween()
	_bolt.visible = true
	var beats := [[1.0, 0.035], [0.1, 0.07], [0.75, 0.04], [0.0, 0.32]] if randf() < 0.6 else [[1.2, 0.03], [0.0, 0.42]]
	for b in beats:
		tw.tween_method(_lit.bind(base), _bolt.light_energy, b[0], b[1])
	tw.tween_callback(func():
		_bolt.visible = false
		_sky.set_shader_parameter("energy", _mood()["energy"]))
	var delay := randf_range(0.4, 5.0)            # 光比声音快：雷声晚到，晚得越多离得越远
	get_tree().create_timer(delay).timeout.connect(func(): thunder.emit(delay < 1.6))

func _lit(v: float, base: float) -> void:
	_bolt.light_energy = v
	_sky.set_shader_parameter("energy", base * (1.0 + v * 9.0))      # 主要是窗外的天一下子亮了

## 时间和天气合起来：太阳、天空、雾各是什么样
func _mood() -> Dictionary:
	var t := Mats.time
	var w := Mats.weather
	var grey := float(w.get("grey", 0.0))
	var lum: float = Color(t["sky"]["horizon"]).get_luminance()
	var dull := Color(w.get("tone", "#C9D3DC")) * lerpf(0.10, 1.0, clampf(lum, 0, 1))       # 阴天的灰，夜里就是暗灰
	dull.a = 1.0
	var sky := {}
	for k in ["top", "horizon", "cloud"]:
		sky[k] = Color(t["sky"][k]).lerp(dull * (0.80 if k == "top" else 1.0), grey)
	return {"sky": sky, "haze": sky["horizon"], "sun_raw": float(t["sun"]["energy"]), "sun": float(t["sun"]["energy"]) * w.get("sun", 1.0), "dim": float(w.get("dim", 1.0)),
		"cloud_amount": lerpf(t["sky"]["cloud_amount"], 1.0, grey), "stars": float(t["sky"]["stars"]) * (1.0 - grey), "energy": float(t["sky"]["energy"]) * w.get("sky", 1.0),
		"clear": not w.has("rain") and not w.has("flakes"), "rain": float(w.get("rain", 0.0)), "flakes": float(w.get("flakes", 0.0)),
		"fog_from": float(w.get("fog_from", 22.0)), "fog_to": float(w.get("fog_to", 150.0)), "fog": float(t["fog"]) * w.get("fog", 1.0)}

var _soak: Tween
## 地面慢慢变湿、慢慢积雪；instant 是刚开门时直接到位
func _settle(instant: bool) -> void:
	var w := Mats.weather
	if _soak:
		_soak.kill()
		_soak = null
	for k in ["snow", "wet", "rain", "mist"]:
		var to := float(w.get(k, 0.0))
		var from: float = _ground.get(k, 0.0)
		if instant or absf(to - from) < 0.01:
			_wash(to, k)
			continue
		if _soak == null:
			_soak = create_tween().set_parallel()
		_soak.tween_method(_wash.bind(k), from, to, {"snow": 9.0, "wet": 5.0}.get(k, 1.5))

var _ground: Dictionary = {}
func _wash(v: float, k: String) -> void:
	_ground[k] = v
	RenderingServer.global_shader_parameter_set(k, v)

func apply_weather(instant := false) -> void:
	apply_time()
	_settle(instant)

func apply_time() -> void:
	changed.emit.call_deferred()
	var t := Mats.time
	var m := _mood()
	calm = m["clear"]
	_sun.rotation_degrees = Vector3(t["sun"]["pitch"], -t["sun"]["yaw"], 0)
	_sun.light_energy = m["sun"]
	_sun.light_color = Color(t["sun"]["color"])
	_sun.light_angular_distance = 0.8 if m["clear"] else 4.0       # 阴天影子发虚
	for k in ["top", "horizon", "cloud"]:
		_sky.set_shader_parameter(k, m["sky"][k])
	for k in ["cloud_amount", "stars", "energy"]:
		_sky.set_shader_parameter(k, m[k])
	if scenery and scenery.data.has("space"):         # 星空：星云多浓、星星多亮、跃迁的光线（昼夜文件的 stars、天气文件的 nebula / warp）
		_sky.set_shader_parameter("nebula", 0.55 * float(Mats.weather.get("nebula", 1.0)))
		_sky.set_shader_parameter("star_gain", 1.6 * float(t.get("stars", 1.0)))
		_sky.set_shader_parameter("warp", float(Mats.weather.get("warp", 0.0)))
		_sky.set_shader_parameter("glory", float(Mats.weather.get("nebula_glory", 0.0)))      # 大星云（星云天气）和它的颜色
		for k in ["glory_a", "glory_b", "glory_c"]:
			if Mats.weather.has(k):
				_sky.set_shader_parameter(k, Color(Mats.weather[k]))
	for a in _ceil:
		a.light_energy = t["ceiling"]["light"]
		a.light_color = Color(t["ceiling"]["color"])
		a.visible = t["ceiling"]["light"] > 0.0
	env.tonemap_exposure = t["exposure"]
	env.sdfgi_energy = t["gi"]
	_fill.light_energy = t["fill"]
	_up.light_energy = t.get("up", 0.0)
	_up.light_color = Color(t["ceiling"]["color"])
	_up.visible = _up.light_energy > 0.0
	_flat_light()
	env.fog_light_color = m["haze"]
	env.fog_light_energy = m["energy"]
	env.fog_depth_begin = m["fog_from"]
	env.fog_depth_end = m["fog_to"]
	env.fog_density = m["fog"]
	env.glow_intensity = t["glow"]
	RenderingServer.global_shader_parameter_set("night", clampf(1.0 - m["sun_raw"] / 1.5, 0.0, 1.0))
	if scenery:
		scenery.apply(m)
	for n in get_tree().get_nodes_in_group("desk_lamp"):
		n.light_energy = t["lamp"]["light"]
		n.light_color = Color(t["lamp"]["color"])
		n.visible = t["lamp"]["light"] > 0.0
