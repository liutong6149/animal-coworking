class_name RingPlan
extends RefCounted
## 环形户型（星际战舰）：中间八边形舰桥，外面一圈环形走廊（外沿是切角方形），走廊外沿四条直边挂舱室。
## 和 plan.gd 输出同样的布局（rooms / openings / props / boss_desk …），room.gd、nav.gd 认得多边形房间（shape、hole）和斜墙。
## Plan.expand / sites / why_not / start 看到户型里有 ring 就转到这里，调用的地方不用改。
## 房间写法：{"id","kind","name","side": north/east/south/west,"x": 沿这一边从哪开始}；北、南两边的 x 是世界 x，东、西两边是世界 z。
## 舱室文件的坐标和办公楼一样：x 沿走廊那面墙（站在走廊看进去从右往左），z 往里。
const SIDES := ["north", "east", "south", "west"]
const NAME := {"north": "北", "east": "东", "south": "南", "west": "西"}

static func size(base: Dictionary) -> Dictionary:
	var g: Dictionary = base["ring"]
	return {"a": float(g["bridge"]), "c": float(g["hull"]), "ch": float(g["chamfer"]), "deep": float(g["depth"])}

static func reach(base: Dictionary) -> Vector2:
	var s: Array = base.get("span", [-6, 6])
	return Vector2(float(s[0]), float(s[1]))

## 正八边形（边平行于坐标轴），从东边起按角度递增排
static func octagon(apothem: float) -> PackedVector2Array:
	var r := apothem / cos(deg_to_rad(22.5))
	var out := PackedVector2Array()
	for k in 8:
		var t := deg_to_rad(22.5 + 45.0 * k)
		out.append(Vector2(snappedf(r * cos(t), 0.001), snappedf(r * sin(t), 0.001)))
	return out

## 走廊外沿：切角方形，和 octagon() 同样的起点和方向，好连成一环
static func hull(base: Dictionary) -> PackedVector2Array:
	var s := size(base)
	var c: float = s["c"]
	var ch: float = s["ch"]
	return PackedVector2Array([Vector2(c, c - ch), Vector2(c - ch, c), Vector2(-c + ch, c), Vector2(-c, c - ch),
		Vector2(-c, -c + ch), Vector2(-c + ch, -c), Vector2(c - ch, -c), Vector2(c, -c + ch)])

# ---- 一边上的位置 <-> 世界坐标
## 舱室里的一点（lx 沿走廊墙、lz 往里）-> 世界。s 是这间从哪开始，w 是多宽
static func to_world(base: Dictionary, side: String, s: float, w: float, lx: float, lz: float) -> Vector2:
	var c: float = size(base)["c"]
	match side:
		"north": return Vector2(s + w - lx, -c - lz)
		"east": return Vector2(c + lz, s + w - lx)
		"west": return Vector2(-c - lz, s + lx)
	return Vector2(s + lx, c + lz)

const TURN := {"south": 0.0, "north": 180.0, "east": 90.0, "west": 270.0}

## 这一边上从 a 到 b 的一段（沿边的坐标）在世界里占的矩形，往外 deep 米
static func box(base: Dictionary, side: String, a: float, b: float, deep: float) -> Rect2:
	var c: float = size(base)["c"]
	match side:
		"north": return Rect2(a, -c - deep, b - a, deep)
		"east": return Rect2(c, a, deep, b - a)
		"west": return Rect2(-c - deep, a, deep, b - a)
	return Rect2(a, c, b - a, deep)

## 走廊外墙上，沿边坐标 u 那一点
static func on_wall(base: Dictionary, side: String, u: float) -> Vector2:
	var c: float = size(base)["c"]
	match side:
		"north": return Vector2(u, -c)
		"east": return Vector2(c, u)
		"west": return Vector2(-c, u)
	return Vector2(u, c)

static func width(r: Dictionary) -> float:
	return float(Plan.kinds()[r["kind"]]["w"])

## 这一边被占着的段 [从, 到]：舱室和气闸
static func taken(base: Dictionary, rooms: Array, side: String) -> Array:
	var out := []
	for r in rooms:
		if r["side"] == side:
			out.append(Vector2(float(r["x"]), float(r["x"]) + width(r)))
	var g: Dictionary = base["gate"]
	if g["side"] == side:
		out.append(Vector2(float(g["x"]), float(g["x"]) + float(Plan.kinds()[g["kind"]]["w"])))
	out.sort_custom(func(p, q): return p.x < q.x)
	return out

static func gaps(base: Dictionary, rooms: Array, side: String) -> Array[Vector2]:
	var span := reach(base)
	var out: Array[Vector2] = []
	var at := span.x
	for t: Vector2 in taken(base, rooms, side):
		if t.x - at > 0.05:
			out.append(Vector2(at, t.x))
		at = maxf(at, t.y)
	if span.y - at > 0.05:
		out.append(Vector2(at, span.y))
	return out

## 能盖新舱室的地方：{"side","x","room": 有多宽,"ring": true}
static func sites(base: Dictionary, rooms: Array) -> Array[Dictionary]:
	var least := INF
	for id in Plan.kinds():
		var k: Dictionary = Plan.kinds()[id]
		if not k.get("fixed", false):
			least = minf(least, float(k["w"]))
	var out: Array[Dictionary] = []
	for side in base.get("sides", SIDES):
		for g in gaps(base, rooms, side):
			if g.y - g.x >= least - 0.01:
				out.append({"side": side, "x": snappedf(g.x, 0.01), "room": g.y - g.x, "ring": true, "last": false})
	return out

static func why_not(rooms: Array, kind: String, site: Dictionary) -> String:
	var k: Dictionary = Plan.kinds()[kind]
	if k.get("fixed", false):
		return Lang.t("不能另盖")
	if k.has("most") and rooms.filter(func(r): return r["kind"] == kind).size() >= int(k["most"]):
		return Lang.t("只能有一间")
	if float(k["w"]) > float(site["room"]) + 0.01:
		return Lang.t("这里不够宽")
	if rooms.size() >= 24:
		return Lang.t("舱室太多了")
	return ""

static func side_name(side: String) -> String:
	return Lang.t(NAME.get(side, side))

# ---- 展开成坐标
static func expand(base: Dictionary, rooms: Array) -> Dictionary:
	var s := size(base)
	var a: float = s["a"]
	var c: float = s["c"]
	var ch: float = s["ch"]
	var out := base.duplicate(true)
	out["rooms"] = []
	out["openings"] = []
	out["spots"] = []
	out["props"] = base.get("props", []).duplicate(true)
	var ks := Plan.kinds()
	# 舰桥
	var bk: Dictionary = ks["ship_bridge"]
	var oct := octagon(a)
	var bridge := {"id": "bridge", "kind": "ship_bridge", "name": bk["name"], "shape": oct, "x": -a, "z": -a, "w": 2.0 * a, "d": 2.0 * a,
		"floor": bk.get("floor", "floor"), "h": float(bk.get("h", base["height"])), "light_at": bk.get("light_at", []), "desks": bk.get("desks", []).duplicate(true), "sign": true,
		"probe": Vector2(0, a - 0.8)}                       # 找路检查“走不走得到这间”用的点：大门里面（正中是老板的桌子）
	if bk.has("skylight"):
		bridge["skylight"] = octagon(float(bk["skylight"]))
	out["rooms"].append(bridge)
	for p in bk.get("props", []):
		if p["prop"] == "wall_screen" and not bool(Prefs.take("board_bridge", true)):      # 舰桥的“飞船状态”老板在 B 里去掉了（用户 2026-12-28）
			continue
		out["props"].append(p.duplicate())
	if bk.has("boss_desk"):
		out["boss_desk"] = bk["boss_desk"].duplicate()
	# 舰桥的门开在直墙正中：大门朝南，side_doors 里的几面（东、西）也开，正对走廊外那一边舱室的门（舱室的门开在离这一边正中近的那头，见 _flip）。
	# 北墙放控制台、挂飞船状态，斜墙放控制台（老板 2026-12-28：门要对着外面房间的门，一眼看见外面是什么房间）
	for sd in ["south"] + Array(bk.get("side_doors", [])):
		var m: Vector2 = OUT[sd] * a
		out["openings"].append({"type": "door", "x": snappedf(m.x, 0.001), "z": snappedf(m.y, 0.001), "w": float(bk.get("door", 2.0))})
	# 环形走廊：外沿多边形，中间挖掉舰桥
	var hl := hull(base)
	var lights := []
	for k in 8:                                             # 灯：四条直边的正中，四个观景角的正中
		var t := deg_to_rad(45.0 * k)
		var dir := Vector2(cos(t), sin(t))
		var m := dir * (a + c) / 2.0 if k % 2 == 0 else dir * (a + (2.0 * c - ch) / sqrt(2.0)) / 2.0
		lights.append([snappedf(m.x, 0.01), snappedf(m.y, 0.01)])
	var corridor := {"id": "corridor", "name": base["corridor"]["name"], "shape": hl, "hole": oct, "x": -c, "z": -c, "w": 2.0 * c, "d": 2.0 * c,
		"floor": base["corridor"]["floor"], "no_desks": true, "light_at": lights, "probe": Vector2(0, (a + c) / 2.0),
		"light_shadow": bool(base["corridor"].get("light_shadow", false))}      # 走廊的灯不投影子（省显卡，见 room.gd _light）
	out["rooms"].append(corridor)
	for k in [0, 2, 4, 6]:                                  # 四个斜角：观景大窗，窗前一张长凳、一盆植物
		var p: Vector2 = (hl[k] + hl[(k + 1) % 8]) / 2.0
		out["openings"].append({"type": "window", "x": snappedf(p.x, 0.001), "z": snappedf(p.y, 0.001), "w": 2.6})
		var dir := p.normalized()
		var seat := p - dir * 1.35
		var face := rad_to_deg(atan2(dir.x, dir.y))            # 长凳正面朝窗
		out["props"].append({"prop": "bench", "x": snappedf(seat.x, 0.01), "z": snappedf(seat.y, 0.01), "rot": snappedf(face, 0.1)})
		var along := Vector2(-dir.y, dir.x)
		var pot := p - dir * 0.75 + along * 1.65
		out["props"].append({"prop": "big_plant", "x": snappedf(pot.x, 0.01), "z": snappedf(pot.y, 0.01), "rot": float(k * 20)})
	# 气闸和舱室
	var g: Dictionary = base["gate"]
	var all := [{"id": "gate", "kind": g["kind"], "name": ks[g["kind"]]["name"], "side": g["side"], "x": float(g["x"])}] + rooms
	var can := sites(base, rooms)
	var fill := []
	for side in base.get("sides", SIDES):
		var row := all.filter(func(r): return r["side"] == side)
		row.sort_custom(func(p, q): return float(p["x"]) < float(q["x"]))
		for i in row.size():
			_room(base, out, row[i], row.slice(0, i) + row.slice(i + 1))
		for gp in gaps(base, rooms, side):
			_gap(base, out, side, gp, can.any(func(x): return x["side"] == side and absf(float(x["x"]) - gp.x) < 0.06))
			var rc := box(base, side, gp.x, gp.y, s["deep"])
			rc.position += OUT[side] * 0.1                   # 贴着走廊外墙的外表面
			fill.append([rc.position.x, rc.position.y, rc.size.x, rc.size.y])
	for r in rooms:                                         # 舱室里也能挂一块“飞船状态”（B 里点的；和办公楼同一套挑墙，用户 2026-12-28）
		if r.get("board", false):
			Plan.board_room(out, r, _geo(base, r))
	out["hull"] = _hull(base, out, fill)
	return out

## 舱室里的坐标怎么换到船上（给 Plan.board_room 用，和 _room 里摆家具一样）
static func _geo(base: Dictionary, r: Dictionary) -> Dictionary:
	var w: float = Plan.kinds()[r["kind"]]["w"]
	var side: String = r["side"]
	var s0: float = r["x"]
	var turn: float = TURN[side]
	var flip := _flip(side, s0, w)                          # 和 _room 一样：门在另一头的舱位整间左右翻过来
	var at := func(x: float, z: float) -> Vector2: return to_world(base, side, s0, w, w - x if flip else x, z)
	var put := func(t: Dictionary) -> Dictionary:
		var p: Vector2 = at.call(float(t["x"]), float(t["z"]))
		var q := t.duplicate(true)
		q["x"] = snappedf(p.x, 0.001)
		q["z"] = snappedf(p.y, 0.001)
		q["rot"] = fposmod((-1.0 if flip else 1.0) * float(t.get("rot", 0.0)) + turn, 360.0)
		return q
	return {"to": at, "put": put}

## 舱室要不要左右翻过来摆。舱室文件按“门开在左边那头”（站在走廊看进去，x 大的那头）写；
## 舱室的门要开在离这一边正中近的那头，正对舰桥的门（老板 2026-12-28）。近的是右边那头（x = 0）就翻过来。一样近（12 米的大舱，门本来就在正中）不翻
static func _flip(side: String, s0: float, w: float) -> bool:
	var u0 := s0 if side in ["south", "west"] else s0 + w      # x = 0 那头在沿边坐标上的位置（见 to_world）
	var uw := s0 + w if side in ["south", "west"] else s0
	return absf(u0) < absf(uw) - 0.01

const OUT := {"north": Vector2(0, -1), "south": Vector2(0, 1), "east": Vector2(1, 0), "west": Vector2(-1, 0)}

## 外壳（ship_hull.gd 照这个盖）：圆碟包住所有舱位（盖没盖都算），没盖的舱位用船体顶上，斜角凹槽、气闸外的对接通道和穿梭机
static func _hull(base: Dictionary, out: Dictionary, fill: Array) -> Dictionary:
	var s := size(base)
	var e := reach(base).y
	var c: float = s["c"]
	var deep: float = s["deep"]
	var h: float = float(base["height"])
	var r := Vector2(e, c + deep).length() + 0.7
	var bays := []
	var hl := hull(base)
	for k in [0, 2, 4, 6]:
		var p: Vector2 = (hl[k] + hl[(k + 1) % 8]) / 2.0
		var d := p.normalized()
		bays.append({"at": [p.x, p.y], "dir": [d.x, d.y]})
	var g: Dictionary = base["gate"]
	var back: Vector2 = OUT[g["side"]]                    # 船尾：气闸那一边
	var engines := []
	for a in [-28.0, 28.0]:                                # 船尾外缘两台引擎，避开气闸外的穿梭机
		var d := back.rotated(deg_to_rad(a)) * (r - 0.4)     # 引擎的原点在前端安装面，往外伸 4 米
		engines.append([snappedf(d.x, 0.01), snappedf(d.y, 0.01)])
	var spec := {"r": snappedf(r, 0.01), "top": [s["a"] + 0.75, h + 1.0, h + 0.65, 0.3], "deck": [-0.24, -0.65, -1.9], "fill": fill, "bays": bays,
		"engines": engines, "c": c, "deep": deep, "edge": e, "height": h + 0.2}
	var gk: Dictionary = Plan.kinds()[g["kind"]]
	if gk.has("outer"):
		var p := to_world(base, g["side"], float(g["x"]), float(gk["w"]), float(gk["outer"]["at"]), float(gk["d"]))
		var o: Vector2 = OUT[g["side"]]
		spec["dock"] = {"x": p.x + o.x * 0.1, "z": p.y + o.y * 0.1, "dir": [o.x, o.y], "length": 2.4}
	return spec

static func _room(base: Dictionary, out: Dictionary, r: Dictionary, others: Array) -> void:
	var k: Dictionary = Plan.kinds()[r["kind"]]
	var w: float = k["w"]
	var d: float = k["d"]
	var side: String = r["side"]
	var s0: float = r["x"]
	var o := k.duplicate(true)
	o.merge(r, true)
	var rc := box(base, side, s0, s0 + w, d)
	var flip := _flip(side, s0, w)
	o.merge({"x": rc.position.x, "z": rc.position.y, "w": rc.size.x, "d": rc.size.y, "sign": true, "accent": _accent(side, k.get("accent", ""), flip)}, true)
	var at := func(lx: float, lz: float) -> Vector2: return to_world(base, side, s0, w, w - lx if flip else lx, lz)
	var turn: float = TURN[side]
	var put := func(t: Dictionary, key: String) -> Dictionary:
		var p: Vector2 = at.call(float(t["x"]), float(t["z"]))
		var q := t.duplicate(true)
		q["x"] = snappedf(p.x, 0.001)
		q["z"] = snappedf(p.y, 0.001)
		q[key] = fposmod((-1.0 if flip else 1.0) * float(t.get(key, 0.0)) + turn, 360.0)      # 左右翻过来摆：朝向也跟着翻
		if t.has("from"):                                 # 玩的地方：从哪儿走过去
			var f: Vector2 = at.call(float(t["from"][0]), float(t["from"][1]))
			q["from"] = [snappedf(f.x, 0.001), snappedf(f.y, 0.001)]
		return q
	o["desks"] = k.get("desks", []).map(func(t): return put.call(t, "rot"))
	for t in ["props", "spots", "front", "back", "side", "outer", "meeting"]:
		o.erase(t)
	out["rooms"].append(o)
	if k.has("meeting"):                                     # 会议舱：会议桌摆在哪、几把椅子（meeting.gd 照这个摆）
		out["meeting"] = put.call(k["meeting"], "rot")
	for t in k.get("front", []):
		var p: Vector2 = at.call(float(t["at"]), 0.0)
		out["openings"].append(t.merged({"x": snappedf(p.x, 0.001), "z": snappedf(p.y, 0.001)}, true))
	for t in k.get("back", []):
		var p: Vector2 = at.call(float(t["at"]), d)
		out["openings"].append({"type": "window", "w": t["w"], "x": snappedf(p.x, 0.001), "z": snappedf(p.y, 0.001)})
	if k.has("outer"):                                       # 气闸外墙上接穿梭机的舱门
		var t: Dictionary = k["outer"]
		var p: Vector2 = at.call(float(t["at"]), d)
		out["openings"].append(t.merged({"x": snappedf(p.x, 0.001), "z": snappedf(p.y, 0.001)}, true))
	for lx in [0.0, w]:                                      # 两头：没挨着别的舱室就开窗
		var end: Vector2 = at.call(lx, 0.0)
		var u: float = end.x if side in ["north", "south"] else end.y      # 这一头在沿边坐标上的位置
		var touch: bool = others.any(func(n): return absf(float(n["x"]) - u) < 0.05 or absf(float(n["x"]) + width(n) - u) < 0.05)
		if touch:
			continue
		for t in k.get("side", []):
			var p: Vector2 = at.call(lx, float(t["at"]))
			out["openings"].append({"type": "window", "w": t["w"], "x": snappedf(p.x, 0.001), "z": snappedf(p.y, 0.001)})
	for t in k.get("props", []):
		out["props"].append(put.call(t, "rot"))
	for t in k.get("spots", []):
		out["spots"].append(put.call(t, "face").merged({"room": r["id"]}))

## 舱室文件里 accent 写的是 front/back/left/right，换成世界里的那面墙
static func _accent(side: String, a: String, flip := false) -> String:
	if a == "":
		return ""
	if flip and a in ["left", "right"]:                  # 左右翻过来摆的舱室，左墙、右墙对调
		a = "right" if a == "left" else "left"
	var faces := {"north": ["south", "north", "east", "west"], "south": ["north", "south", "west", "east"], "east": ["west", "east", "south", "north"], "west": ["east", "west", "north", "south"]}
	var face: Array = faces[side]
	return String(face[["front", "back", "left", "right"].find(a)]) if a in ["front", "back", "left", "right"] else ""

## 外墙上没盖舱室的一段：能盖就留一扇“可加舱室”的门，其余开窗（外面是矮矮的一层甲板，越过它看太空；老板 2026-12-28 嫌没窗的长墙空荡荡）
static func _gap(base: Dictionary, out: Dictionary, side: String, g: Vector2, door: bool) -> void:
	var a := g.x + 0.4
	if door and g.y - g.x >= 2.9:
		var p := on_wall(base, side, g.x + 1.05)
		out["openings"].append({"type": "reserved", "x": p.x, "z": p.y, "w": 1.0, "label": Lang.t("可加舱室"), "site": {"side": side, "x": snappedf(g.x, 0.01), "ring": true}})
		a = g.x + 1.9
	var b := g.y - 0.4
	var n := int((b - a + 0.8) / 3.0)
	for i in n:
		var p := on_wall(base, side, a + (b - a) * (i + 0.5) / n)
		out["openings"].append({"type": "window", "x": snappedf(p.x, 0.001), "z": snappedf(p.y, 0.001), "w": 2.0})
