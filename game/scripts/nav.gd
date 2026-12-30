class_name Nav
extends RefCounted
## 员工走路用的网格寻路，也负责判断工位能不能放在某处。
const CELL := 0.2
const BODY := 0.2
var rooms: Array[Rect2] = []
var walls: Array[Rect2] = []
var doors: Array[Rect2] = []
var props: Array[Rect2] = []
var desks: Dictionary = {}          ## 员工编号 -> [占地矩形...]（第一个是整个工位，其余是实际挡路的）
var yard: Rect2
var no_desks: Array[Rect2] = []     ## 不给临时帮手支桌子的房间
var areas: Array[Dictionary] = []   ## 多边形的房间（环形户型的舰桥、走廊）：{"shape", "hole", "probe": 屋里一点}
var slants: Array = []              ## 斜墙：[起点, 终点]（Vector2），厚 SLANT
const SLANT := 0.2
var _g := AStarGrid2D.new()

static func in_area(a: Dictionary, p: Vector2) -> bool:
	var hole: PackedVector2Array = a.get("hole", PackedVector2Array())
	return Geometry2D.is_point_in_polygon(p, a["shape"]) and (hole.is_empty() or not Geometry2D.is_point_in_polygon(p, hole))

static func _bounds(pts: PackedVector2Array) -> Rect2:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r

func _by_slant(p: Vector2, grow: float) -> bool:
	for s in slants:
		if Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_to(p) < SLANT / 2.0 + grow:
			return true
	return false

func rebuild() -> void:
	var all := yard
	for r in rooms:
		all = all.merge(r)
	for a in areas:
		all = all.merge(_bounds(a["shape"]))
	_g = AStarGrid2D.new()
	_g.region = Rect2i(Vector2i((all.position / CELL).floor()), Vector2i((all.size / CELL).ceil()) + Vector2i.ONE)
	_g.cell_size = Vector2.ONE * CELL
	_g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_g.update()
	_g.fill_solid_region(_g.region, true)
	for r in [yard] + rooms.map(func(r): return r.grow(0.01)):
		_g.fill_solid_region(_cells(r), false)
	for a in areas:                                  # 多边形的房间：格点落在里面的能走
		var c := _cells(_bounds(a["shape"]))
		for i in range(c.position.x, c.end.x):
			for j in range(c.position.y, c.end.y):
				if in_area(a, Vector2(i, j) * CELL):
					_g.set_point_solid(Vector2i(i, j), false)
	if not areas.is_empty():                         # 门正好开在两个多边形的交界上，那一排格点哪边都不算：门洞里的都能走
		for d in doors:
			_g.fill_solid_region(_cells(d), false)
	for w in walls + props:
		_g.fill_solid_region(_cells(w.grow(BODY)), true)
	for s in slants:                                 # 斜墙：离墙不到半个墙厚加半个身子的格点走不了
		var c := _cells(Rect2(s[0], Vector2.ZERO).expand(s[1]).grow(SLANT / 2.0 + BODY))
		for i in range(c.position.x, c.end.x):
			for j in range(c.position.y, c.end.y):
				var p := Vector2(i, j) * CELL
				if Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_to(p) < SLANT / 2.0 + BODY:
					_g.set_point_solid(Vector2i(i, j), true)
	for d in desks.values():
		for i in range(1, d.size()):
			_g.fill_solid_region(_cells(d[i].grow(BODY - 0.05)), true)

## 落在矩形里的格点
func _cells(r: Rect2) -> Rect2i:
	var a := Vector2i((r.position / CELL - Vector2.ONE * 0.0001).ceil())
	var b := Vector2i((r.end / CELL - Vector2.ONE * 0.0001).ceil())
	return Rect2i(a, b - a).intersection(_g.region)

func clear() -> void:
	for a in [rooms, walls, doors, props, no_desks, areas, slants]:
		a.clear()

func _free(p: Vector2) -> bool:
	var inside := yard.has_point(p)
	for r in rooms:
		inside = inside or r.grow(0.01).has_point(p)
	for a in areas:
		inside = inside or in_area(a, p)
	if not inside:
		return false
	for w in walls + props:
		if w.grow(BODY).has_point(p):
			return false
	if _by_slant(p, BODY):
		return false
	for d in desks.values():
		for i in range(1, d.size()):
			if d[i].grow(BODY - 0.05).has_point(p):
				return false
	return true

func is_free(p: Vector3) -> bool:
	return _free(Vector2(p.x, p.z))

func _near(p: Vector2) -> Vector2i:
	var c := Vector2i((p / CELL).round())
	for r in 12:
		var best := Vector2i(99999, 0)
		var bd := INF
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var q := c + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and _g.is_in_boundsv(q) and not _g.is_point_solid(q) and Vector2(q - c).length() < bd:
					bd = Vector2(q - c).length()
					best = q
		if bd < INF:
			return best
	return c

func path(a: Vector3, b: Vector3) -> Array[Vector3]:
	var ids := _g.get_id_path(_near(Vector2(a.x, a.z)), _near(Vector2(b.x, b.z)))
	var out: Array[Vector3] = [a]
	if not ids.is_empty() and Vector2(a.x, a.z).distance_to(Vector2(ids[0]) * CELL) > CELL * 0.75:
		out.append(Vector3(ids[0].x * CELL, 0, ids[0].y * CELL))      # 起点不在能走的格子上（贴着墙、桌边）：先走到最近的空格，再抄近路，免得斜着穿过门框
	var i := 0
	while i < ids.size() - 1:
		var j := ids.size() - 1
		while j > i + 1 and not _clear(ids[i], ids[j]):
			j -= 1
		out.append(Vector3(ids[j].x * CELL, 0, ids[j].y * CELL))
		i = j
	out.append(b)
	return out

func reachable(a: Vector3, b: Vector3) -> bool:
	return not _g.get_id_path(_near(Vector2(a.x, a.z)), _near(Vector2(b.x, b.z))).is_empty()

## 两个格点之间能不能直着走：沿线每 1/3 格取一点，这一点所在格子的四个角都得能走。
## 只看最近的那个格点的话，斜线能擦着墙角过去，小动物半个身子穿进门框（2026-12-28 老板看到的）
func _clear(a: Vector2i, b: Vector2i) -> bool:
	var n := int(Vector2(b - a).length() * 3) + 1
	for k in n + 1:
		var p := Vector2(a).lerp(Vector2(b), k / float(n))
		var lo := Vector2i(p.floor())
		var hi := Vector2i(p.ceil())
		for q in [lo, hi, Vector2i(lo.x, hi.y), Vector2i(hi.x, lo.y)]:
			if not _g.is_in_boundsv(q) or _g.is_point_solid(q):
				return false
	return true

## 工位占地（世界坐标）。90 度的倍数是准的；斜着摆的（舰桥斜墙前的控制台，45 度）取转过去以后四个角的外接方框，偏大一点
static func footprint(x: float, z: float, rot: float, lead: bool) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Rect2 in _local(lead):
		var bb := Rect2(_rot(r.position, rot), Vector2.ZERO)
		for p in [Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			bb = bb.expand(_rot(p, rot))
		bb.position += Vector2(x, z)
		out.append(bb)
	return out

## 工位在自己坐标里的三块：整个工位、桌子、椅子
static func _local(lead: bool) -> Array[Rect2]:
	var hw := 1.03 if lead else 0.9
	return [Rect2(-hw, -0.5, hw * 2, 1.85), Rect2(-hw, -0.5, hw * 2, 0.96), Rect2(-0.33, 0.4, 0.66, 0.42)]

## 整个工位转过去以后的四个角（世界坐标），往外再放 grow
static func corners(x: float, z: float, rot: float, lead: bool, grow := 0.0) -> PackedVector2Array:
	var r: Rect2 = _local(lead)[0].grow(grow)
	var out := PackedVector2Array()
	for p in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		out.append(_rot(p, rot) + Vector2(x, z))
	return out

static func _rot(p: Vector2, deg: float) -> Vector2:
	var t := Basis(Vector3.UP, deg_to_rad(deg)) * Vector3(p.x, 0, p.y)
	return Vector2(t.x, t.z)

## 返回空字符串表示可以放，否则是原因
func why_not(x: float, z: float, rot: float, lead: bool, ignore := "") -> String:
	var f := footprint(x, z, rot, lead)[0]
	var ok := false
	for r in rooms:
		ok = ok or r.grow(-0.1).encloses(f)
	var g := corners(x, z, rot, lead, 0.1)          # 按真的朝向算四个角（斜着摆的控制台，外接方框会压到斜墙）
	for a in areas:                                  # 多边形的房间：四个角（再往外 0.1 米）都在屋里，也没压到斜墙
		ok = ok or (Array(g).all(func(p): return in_area(a, p)) and not slants.any(func(s): return _cuts_poly(s, g)))
	if not ok:
		return Lang.t("要整个放在一间房里")
	for d in doors:                                  # 门前要留一条道：门宽两边各 0.2 米、往屋里 1.2 米（用户 2026-12-28：飞船舱室的默认工位正对着门）
		if apron(d).intersects(f):
			return Lang.t("会挡住门")
	for p in props:
		if p.intersects(f):
			return Lang.t("和家具撞上了")
	for k in desks:
		if k != ignore and desks[k][0].intersects(f):
			return Lang.t("和别的工位撞上了")
	return ""

## 自动找空地（招人、帮手、F4 排不下时）离门再远一点：门两边各 0.6 米、往屋里 1.5 米都不放。
## 户型里设计好的默认位置不受这条限制（领导办公室小，默认那张离门角 1.3 米，不挡路）；玩家自己摆只要让开 apron
## （用户 2026-12-29：自动选位不要选到紧挨门口的地方）
func near_door(x: float, z: float, rot: float, lead: bool) -> bool:
	var f := footprint(x, z, rot, lead)[0]
	return doors.any(func(d): return porch(d).intersects(f))

## 挡门：压到门前那一块（apron）
func blocks_door(x: float, z: float, rot: float, lead: bool) -> bool:
	var f := footprint(x, z, rot, lead)[0]
	return doors.any(func(d): return apron(d).intersects(f))

static func porch(d: Rect2) -> Rect2:
	return d.grow_individual(0.6, 1.5, 0.6, 1.5) if d.size.x >= d.size.y else d.grow_individual(1.5, 0.6, 1.5, 0.6)

## 门前不能摆工位的那一块
static func apron(d: Rect2) -> Rect2:
	return d.grow_individual(0.2, 1.2, 0.2, 1.2) if d.size.x >= d.size.y else d.grow_individual(1.2, 0.2, 1.2, 0.2)

## 放下之后，是否会有人走不到自己的工位或老板走不到各个房间
func would_block(x: float, z: float, rot: float, lead: bool, ignore: String, from: Vector3) -> bool:
	var keep := desks.duplicate()
	desks.erase(ignore)
	desks["__try"] = footprint(x, z, rot, lead)
	rebuild()
	var bad := cut_off(from)
	desks = keep
	rebuild()
	return bad

## 现在有没有走不到的工位或房间
func cut_off(from: Vector3) -> bool:
	var bad := false
	for k in desks:
		var c: Rect2 = desks[k][0]
		var d: Rect2 = desks[k][1]
		var to := c.get_center() * 2.0 - d.get_center()      # 椅子那一侧
		bad = bad or not reachable(from, Vector3(to.x, 0, to.y))
	for r in rooms:
		bad = bad or not reachable(from, Vector3(r.get_center().x, 0, r.get_center().y))
	for a in areas:
		var q: Vector2 = a["probe"]
		bad = bad or not reachable(from, Vector3(q.x, 0, q.y))
	return bad

## 斜墙穿不穿过这个矩形
static func _cuts(s: Array, r: Rect2) -> bool:
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(s[0], s[1], c[i], c[(i + 1) % 4]) != null:
			return true
	return r.has_point(s[0]) or r.has_point(s[1])

## 斜墙穿不穿过这个四边形（工位转过去的四个角）
static func _cuts_poly(s: Array, q: PackedVector2Array) -> bool:
	for i in q.size():
		if Geometry2D.segment_intersects_segment(s[0], s[1], q[i], q[(i + 1) % q.size()]) != null:
			return true
	return Geometry2D.is_point_in_polygon(s[0], q) or Geometry2D.is_point_in_polygon(s[1], q)

## 站在桌椅里的话，挪到旁边最近的空地
func step_out(p: Vector3) -> Vector3:
	var c := Vector2(p.x, p.z)
	for d in desks.values():
		if d[1].grow(0.2).has_point(c) or d[2].grow(0.1).has_point(c):
			var q := Vector2(_near(c)) * CELL
			return Vector3(q.x, p.y, q.y)
	return p

## 在某处附近找一块能支桌子的空地；找不到返回空字典
func free_spot(near: Vector2, from: Vector3, avoid: Vector2, lead := false) -> Dictionary:
	var found := []
	for r in rooms:                                  # 多边形的房间（舰桥）不在这里找空地：舰桥只用设计好的默认位置
		if minf(r.size.x, r.size.y) < 3.0 or r in no_desks:
			continue
		for i in int(r.size.x / 0.5):
			for j in int(r.size.y / 0.5):
				var p := r.position + Vector2(i + 0.5, j + 0.5) * 0.5
				for rot in [0.0, 180.0, 90.0, 270.0]:
					if why_not(p.x, p.y, rot, lead) == "" and not near_door(p.x, p.y, rot, lead) and not footprint(p.x, p.y, rot, lead)[0].grow(0.3).has_point(avoid):
						found.append([p.distance_to(near) + rot * 0.001, p, rot])
						break
	found.sort_custom(func(a, b): return a[0] < b[0])
	for f in found.slice(0, 8):
		if not would_block(f[1].x, f[1].y, f[2], lead, "", from):
			return {"x": f[1].x, "z": f[1].y, "rot": f[2]}
	return {}
