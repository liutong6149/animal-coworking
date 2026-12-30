class_name Plan
extends RefCounted
## 平面图：把"走廊两侧挂了哪些房间"展开成带坐标的布局，也管新房间能盖在哪。
## 房间里面长什么样写在 data/rooms，坐标以走廊那面墙为准：x 沿走廊，z 往房间里。
## 南侧直接平移；北侧整间转 180 度，所以同一份文件两边都能用。
const DOOR := 1.0                  ## 预留的门宽
const FAR := [-60.0, 90.0]         ## 走廊最多伸到哪
static var _kinds: Dictionary = {}
static var scene := "office"       ## 现在是哪种场景（户型文件的 scene，不写是 office）；房间种类只列这个场景的

## 换了场景：房间种类重新按场景挑
static func use_scene(s: String) -> void:
	if s != scene:
		scene = s
		_kinds = {}

static func kinds() -> Dictionary:
	if _kinds.is_empty():
		var ids := Mats.list("res://data/rooms")
		for id in ids:
			var k := Mats.read_json("res://data/rooms/%s.json" % id)
			if String(k.get("scene", "office")) == scene:
				_kinds[id] = k
		var order := _kinds.keys()
		order.sort_custom(func(a, b): return _kinds[a]["order"] < _kinds[b]["order"])
		var sorted := {}
		for id in order:
			sorted[id] = _kinds[id]
		_kinds = sorted
	return _kinds

## 点在不在这间房里：多边形的房间（环形户型的舰桥、走廊）看 shape，挖掉 hole；别的看矩形
static func has(r: Dictionary, p: Vector2) -> bool:
	if r.has("shape"):
		return Geometry2D.is_point_in_polygon(p, r["shape"]) and not (r.has("hole") and Geometry2D.is_point_in_polygon(p, r["hole"]))
	return Rect2(r["x"], r["z"], r["w"], r["d"]).has_point(p)

static func width(r: Dictionary) -> float:
	return kinds()[r["kind"]]["w"]

static func depth(r: Dictionary) -> float:
	return kinds()[r["kind"]]["d"]

## 这一侧的房间，从西到东
static func on_side(rooms: Array, side: String) -> Array:
	var out := rooms.filter(func(r): return r["side"] == side)
	out.sort_custom(func(a, b): return a["x"] < b["x"])
	return out

## 走廊从哪到哪：至少是平面图里写的长度，房间盖出去了就跟着接长
static func span(base: Dictionary, rooms: Array) -> Vector2:
	var s := Vector2(base["corridor"]["x"][0], base["corridor"]["x"][1])
	for r in rooms:
		s = Vector2(minf(s.x, r["x"]), maxf(s.y, r["x"] + width(r)))
	return s

## 这一侧没盖房子的地方 [从, 到]；最后一段一直到走廊尽头，可以再往外盖
static func gaps(base: Dictionary, rooms: Array, side: String) -> Array[Vector2]:
	var s := span(base, rooms)
	var taken := on_side(rooms, side).map(func(r): return Vector2(r["x"], r["x"] + width(r)))
	if base["gate"]["side"] == side:
		taken.append(Vector2(base["gate"]["x"][0], base["gate"]["x"][1]))
	taken.sort_custom(func(a, b): return a.x < b.x)
	var out: Array[Vector2] = []
	var at := s.x
	for t: Vector2 in taken:
		if t.x - at > 0.05:
			out.append(Vector2(at, t.x))
		at = maxf(at, t.y)
	out.append(Vector2(at, s.y))              # 可能长度为 0：正好盖到头，但还能往外接
	return out

## 能盖新房间的地方：{"side","x","room": 有多宽}。走廊尽头那块不限宽
static func sites(base: Dictionary, rooms: Array) -> Array[Dictionary]:
	if base.has("ring"):                                 # 环形户型（星际战舰）
		return RingPlan.sites(base, rooms)
	var least := INF
	for k in kinds().values():
		least = minf(least, k["w"])
	var out: Array[Dictionary] = []
	var s := span(base, rooms)
	for side in ["north", "south"]:
		var g := gaps(base, rooms, side)
		var gate: bool = base["gate"]["side"] == side and absf(float(base["gate"]["x"][0]) - s.x) < 0.05
		var west_open := g.size() > 1 and not on_side(rooms, side).is_empty() and not gate      # 西头也能往外接：靠着最西边那间往西盖
		if west_open and g[0].x > s.x + 0.05:                                                   # 西头已经有房间顶着：在它西边加一块
			out.append({"side": side, "x": snappedf(s.x - 1.0, 0.01), "end": snappedf(s.x, 0.01), "west": true, "room": s.x - FAR[0], "last": false})
		for i in g.size():
			var last := i == g.size() - 1
			if i == 0 and west_open and g[0].x <= s.x + 0.05:                                   # 走廊西头的空地：不管多窄，靠东边那间盖，不够就往西接长
				out.append({"side": side, "x": snappedf(g[0].x, 0.01), "end": snappedf(g[0].y, 0.01), "west": true, "room": g[0].y - FAR[0], "last": false})
				continue
			var w := FAR[1] - g[i].x as float if last else g[i].y - g[i].x
			if w >= least - 0.01:
				out.append({"side": side, "x": snappedf(g[i].x, 0.01), "room": w, "last": last})
	return out

## 新房间从哪里开始：西头的空地靠着东边那间盖
static func start(site: Dictionary, kind: String) -> float:
	if site.get("ring", false):
		return float(site["x"])
	return snappedf(float(site["end"]) - float(kinds()[kind]["w"]), 0.01) if site.get("west") else float(site["x"])

## 这间房左右能挪多远：[往西, 往东]（米，0 是挪不动）。只在两边都有东西顶着的空隙里挪，不会把走廊挪长
static func room_slack(base: Dictionary, rooms: Array, r: Dictionary) -> Vector2:
	if base.has("ring"):                                 # 环形户型的舱室暂时不左右挪
		return Vector2.ZERO
	var taken := on_side(rooms, r["side"]).filter(func(x): return x["id"] != r["id"]).map(func(x): return Vector2(x["x"], x["x"] + width(x)))
	if base["gate"]["side"] == r["side"]:
		taken.append(Vector2(base["gate"]["x"][0], base["gate"]["x"][1]))
	var w0 := -INF
	var e0 := INF
	for t: Vector2 in taken:
		if t.y <= r["x"] + 0.01:
			w0 = maxf(w0, t.y)
		elif t.x >= r["x"] + width(r) - 0.01:
			e0 = minf(e0, t.x)
	return Vector2(r["x"] - w0 if w0 > -INF else 0.0, e0 - r["x"] - width(r) if e0 < INF else 0.0)

## 能不能在这里盖这种房间；返回空字符串表示可以
static func why_not(rooms: Array, kind: String, site: Dictionary) -> String:
	if site.get("ring", false):
		return RingPlan.why_not(rooms, kind, site)
	var k: Dictionary = kinds()[kind]
	if k.has("most") and rooms.filter(func(r): return r["kind"] == kind).size() >= int(k["most"]):
		return Lang.t("只能有一间")
	if k["w"] > site["room"] + 0.01:
		return Lang.t("这里不够宽")
	if rooms.size() >= 24:
		return Lang.t("房间太多了")
	return ""

# ---- 展开成坐标
static func expand(base: Dictionary, rooms: Array) -> Dictionary:
	if base.has("ring"):
		return RingPlan.expand(base, rooms)
	var s := span(base, rooms)
	var z: Array = base["corridor"]["z"]
	var out := base.duplicate(true)
	var hall := {"id": "corridor", "name": base["corridor"]["name"], "x": s.x, "z": z[0], "w": s.y - s.x, "d": z[1] - z[0], "floor": base["corridor"]["floor"], "no_desks": true, "lights": [maxi(1, roundi((s.y - s.x) / 3.9)), 1]}
	out["rooms"] = [hall]
	out["openings"] = []
	out["spots"] = []
	out.erase("windows")
	var ends := (z[0] + z[1]) / 2.0 as float
	for x in [s.x, s.y]:
		out["openings"].append({"type": "window", "x": x, "z": ends, "w": 1.7})
	var gate: Dictionary = base["gate"]
	for o: Dictionary in gate["openings"]:
		out["openings"].append(o.merged({"x": gate["x"][0] + o["at"], "z": z[1] if gate["side"] == "south" else z[0]}))
	var can := sites(base, rooms)
	for side in ["north", "south"]:
		var zc: float = z[0] if side == "north" else z[1]
		var row := on_side(rooms, side)
		for i in row.size():
			_room(out, row[i], zc, row[i - 1] if i > 0 else {}, row[i + 1] if i < row.size() - 1 else {})
		_links(out, row, zc)
		_boards(out, row, zc)
		for g in gaps(base, rooms, side):
			_gap(out, g, zc, can.any(func(c): return c["side"] == side and absf(c["x"] - g.x) < 0.06))      # 真能盖的地方才留门
	out["props"] = out["props"].filter(func(p): return not _in_way(p, out["openings"], z))
	return out

const LINK := 1.1                  ## 两间房之间那扇门多宽
const SOFT := ["big_plant", "plant", "floor_lamp", "beanbag", "rug"]      ## 挡在门口时挪走就好的小东西
## 挨着的两间房之间开一扇门，不用绕走廊。门开在两边都空着的地方（避开工位、家具、玻璃墙），尽量靠走廊那头。
## 房间种类里写 "link": false 的（老板办公室）不开
static func _links(out: Dictionary, row: Array, zc: float) -> void:
	for i in row.size() - 1:
		var a: Dictionary = row[i]
		var b: Dictionary = row[i + 1]
		var wall: float = a["x"] + width(a)
		if absf(b["x"] - wall) > 0.05 or not kinds()[a["kind"]].get("link", true) or not kinds()[b["kind"]].get("link", true):
			continue
		var north: bool = a["side"] == "north"
		var deep := func(z: float) -> float: return zc - z if north else z - zc
		var long := minf(depth(a), depth(b))
		var busy := []                                  # 墙边被占着的一段 [从, 到]（离走廊多远）
		var soft := []                                  # 挡在门口也不要紧的小东西：开门时挪走
		for r in out["rooms"]:
			for d in r.get("desks", []) if r.get("id") in [a["id"], b["id"]] else []:
				for f: Rect2 in Nav.footprint(float(d["x"]), float(d["z"]), float(d.get("rot", 0.0)), d.get("big", false)):
					if f.position.x < wall + 1.3 and f.end.x > wall - 1.3:      # 门前要留出 Nav.apron 那一块（往屋里 1.2 米、两边各 0.2 米）
						var z0: float = deep.call(f.position.y)
						var z1: float = deep.call(f.end.y)
						busy.append(Vector2(minf(z0, z1) - 0.25, maxf(z0, z1) + 0.25))
		for p in out["props"] + out["spots"]:
			if p.has("y") or deep.call(p["z"]) <= 0.0:
				continue
			if SOFT.has(p.get("prop", "")):
				soft.append(p)
			elif absf(float(p["x"]) - wall) < 1.0:
				busy.append(Vector2(deep.call(p["z"]) - 0.6, deep.call(p["z"]) + 0.6))
		var glass := []                                 # 两间大办公室之间的玻璃墙：门可以开在玻璃上，切掉那一块
		for o in out["openings"]:
			if absf(float(o["x"]) - wall) < 0.01:
				if o["type"] == "glass":
					glass.append(o)
				else:
					busy.append(Vector2(deep.call(o["z"]) - o["w"] / 2.0 - 0.15, deep.call(o["z"]) + o["w"] / 2.0 + 0.15))
		var best := -1.0
		var t := LINK / 2.0 + 0.35
		while t <= long - LINK / 2.0 - 0.35 + 0.001:
			var lo := t - LINK / 2.0
			var hi := t + LINK / 2.0
			if not busy.any(func(v): return v.x < hi and v.y > lo) and (best < 0.0 or absf(t - 1.6) < absf(best - 1.6)):
				best = t
			t += 0.1
		if best <= 0.0:
			continue
		var lo := best - LINK / 2.0
		var hi := best + LINK / 2.0
		for o in glass:                                  # 门占到的那块玻璃切掉，剩下的两头还是玻璃
			var g0: float = deep.call(o["z"]) - o["w"] / 2.0
			var g1: float = deep.call(o["z"]) + o["w"] / 2.0
			if g0 >= hi or g1 <= lo:
				continue
			out["openings"].erase(o)
			for part: Vector2 in [Vector2(g0, lo - 0.12), Vector2(hi + 0.12, g1)]:
				if part.y - part.x >= 0.5:
					var c: float = (part.x + part.y) / 2.0
					out["openings"].append({"type": "glass", "x": o["x"], "z": snappedf(zc - c if north else zc + c, 0.001), "w": snappedf(part.y - part.x, 0.001)})
		out["openings"].append({"type": "door", "x": snappedf(wall, 0.001), "z": snappedf(zc - best if north else zc + best, 0.001), "w": LINK, "link": true})
		for p in soft:                                   # 门口的盆栽、落地灯挪走
			if absf(float(p["x"]) - wall) < 1.2 and deep.call(p["z"]) > lo - 0.6 and deep.call(p["z"]) < hi + 0.6:
				out["props"].erase(p)

const BOARD := 2.7                 ## 公司看板占多宽的墙（屏幕 2.5 米，两边留一点）
## 这间房要不要公司看板：房间里写了 board 就照它，没写就看这种房间默认有没有
static func wants_board(r: Dictionary) -> bool:
	return bool(r.get("board", kinds()[r["kind"]]["props"].any(func(p): return p["prop"] == "wall_screen")))

## 公司看板挂在哪面墙：先看这种房间原来定的位置，再在四面墙上找一段没有门窗玻璃、下面没有高家具的实墙；
## 都找不到，就把一面墙上的玻璃或窗户（不动门）换成普通墙再挂。挡住的挂画拿掉
static func _boards(out: Dictionary, row: Array, zc: float) -> void:
	for r in row:
		if wants_board(r):
			board_room(out, r, {"to": func(x: float, z: float) -> Vector2: return _to(r, zc, x, z), "put": func(d: Dictionary) -> Dictionary: return _put(r, zc, d)})

## 给一间房挑墙挂看板。geo：{"to": 房间里的一点 → 全局, "put": 房间里的一样东西 → 全局（带朝向）}；办公楼和战舰（ring_plan）各给各的。
## 挂上了返回 true，四面墙都挂不了返回 false
static func board_room(out: Dictionary, r: Dictionary, geo: Dictionary) -> bool:
	var k: Dictionary = kinds()[r["kind"]]
	var w: float = k["w"]
	var d: float = k["d"]
	var first: Array = k["props"].filter(func(p): return p["prop"] == "wall_screen")
	var tries := []                                  # [墙, 沿着墙的位置（房间里的坐标）]
	for p in first:
		tries.append(["front" if p["z"] < 0.5 else "back" if p["z"] > d - 0.5 else "left" if p["x"] < 0.5 else "right", float(p["x"]) if p["z"] < 0.5 or p["z"] > d - 0.5 else float(p["z"])])
	for wall in ["back", "right", "left", "front"]:
		var long: float = w if wall in ["front", "back"] else d
		var u := BOARD / 2.0 + 0.1
		while u <= long - BOARD / 2.0 - 0.1 + 0.001:
			tries.append([wall, u])
			u += 0.1
	var pick := []
	var best := INF
	for t in tries:                                  # 实墙（代价 0）先到先得；没有实墙，挑要换掉的窗、玻璃最少的那一段
		var c := _board_cost(out, r, geo, t[0], t[1])
		if c >= 0.0 and c < best - 0.001:
			best = c
			pick = t
			if c == 0.0:
				break
	if pick:
		_board_wall(out, r, geo, pick[0], pick[1])
	return not pick.is_empty()

## 看板挂在 wall 墙上 u 处：这段墙在全局里的位置。返回 [沿 x 的墙?, 墙线坐标, 从, 到, 看板的属性]
static func _board_at(r: Dictionary, geo: Dictionary, wall: String, u: float) -> Array:
	var k: Dictionary = kinds()[r["kind"]]
	var w: float = k["w"]
	var d: float = k["d"]
	var t: Dictionary = {"front": {"x": u, "z": 0.15, "rot": 0.0}, "back": {"x": u, "z": d - 0.15, "rot": 180.0}, "left": {"x": 0.15, "z": u, "rot": 90.0}, "right": {"x": w - 0.15, "z": u, "rot": -90.0}}[wall]
	var p: Dictionary = geo["put"].call({"prop": "wall_screen", "x": t["x"], "z": t["z"], "y": 1.62, "rot": t["rot"]})
	var a: Vector2 = geo["to"].call((u - BOARD / 2.0) if wall in ["front", "back"] else (0.0 if wall == "left" else w), (u - BOARD / 2.0) if wall in ["left", "right"] else (0.0 if wall == "front" else d))
	var b: Vector2 = geo["to"].call((u + BOARD / 2.0) if wall in ["front", "back"] else (0.0 if wall == "left" else w), (u + BOARD / 2.0) if wall in ["left", "right"] else (0.0 if wall == "front" else d))
	var along_x: bool = absf(a.y - b.y) < 0.01               # 按全局里墙的走向算：战舰东西两边的舱室转了 90 度，前后墙是沿 z 的（用户 2026-12-28：大工作舱的看板压在窗上）
	return [along_x, a.y if along_x else a.x, minf(a.x, b.x) if along_x else minf(a.y, b.y), maxf(a.x, b.x) if along_x else maxf(a.y, b.y), p]

## 挂在这里要付的代价：-1 挂不了（压着门、下面有高家具、挡工位）；0 是整段实墙；
## 否则是要换成墙的窗户长度，房间之间的玻璃墙算三倍（尽量留着透明的）
static func _board_cost(out: Dictionary, r: Dictionary, geo: Dictionary, wall: String, u: float) -> float:
	var s := _board_at(r, geo, wall, u)
	var along_x: bool = s[0]
	var cost := 0.0
	for o in out["openings"]:
		var on: float = o["z"] if along_x else o["x"]
		var at: float = o["x"] if along_x else o["z"]
		if absf(on - s[1]) < 0.01 and at + o["w"] / 2.0 > s[2] and at - o["w"] / 2.0 < s[3]:
			if o["type"] != "window" and o["type"] != "glass":
				return -1.0
			var cut: float = minf(at + o["w"] / 2.0, s[3] + 0.1) - maxf(at - o["w"] / 2.0, s[2] - 0.1)
			cost += cut * (1.0 if o["type"] == "window" else 3.0)
	for q in out["props"]:                              # 看板前面的东西：有用的（小动物要在那儿玩、另一块看板）挂不了；装饰的拿掉，多算一点代价
		match _in_front(q, s, out, r):
			2: return -1.0
			1: cost += 0.3
	for rr in out["rooms"]:                             # 工位前面挂看板会挡屏幕
		if rr.get("id") == r["id"]:
			for dk in rr.get("desks", []):
				var gap: float = absf(float(dk["z"] if along_x else dk["x"]) - s[1])
				var at: float = dk["x"] if along_x else dk["z"]
				if at > s[2] - 0.6 and at < s[3] + 0.6 and gap < 1.3:
					return -1.0
	return cost

const LOW := ["rug", "yoga_mat"]   ## 贴着地的，不挡看板
## 大件家具大概有多长的一半（米），算挡不挡看板用；没写的按 0.35（盆栽、落地灯这种）
const HALF := {"grow_rack": 0.8, "bookshelf": 0.9, "buffet": 0.9, "sofa": 1.0, "coffee_bar": 1.1, "dining_table": 0.9, "pingpong": 1.4, "treadmill": 1.0, "tv_stand": 0.8, "filing_cabinet": 0.5, "snack_machine": 0.5, "dumbbell_rack": 0.8, "bench": 0.9, "whiteboard": 0.9}
## 这样东西挡不挡这块看板：0 不在跟前；1 在跟前、是装饰的，挂的时候拿掉；2 在跟前、有用（附近有小动物玩的位置，或是另一块看板），这里挂不了。
## s 是 _board_at 的结果。只看这间房这一侧：墙那边隔壁的不算
static func _in_front(q: Dictionary, s: Array, out: Dictionary, r: Dictionary) -> int:
	var along_x: bool = s[0]
	var p: Dictionary = s[4]
	var side: float = signf(float(p["z"] if along_x else p["x"]) - s[1])
	var off: float = float(q["z"] if along_x else q["x"]) - s[1]
	var at: float = q["x"] if along_x else q["z"]
	var wall: bool = q.has("y") and float(q["y"]) > 0.5
	var h: float = HALF.get(q["prop"], 0.35)              # 东西有多大：长条的架子、桌子边上一截也会挡住看板
	if signf(off) != side or at <= s[2] - 0.15 - h or at >= s[3] + 0.15 + h or absf(off) >= (0.4 if wall else 0.9 + h):
		return 0
	if q["prop"] == "wall_screen":
		return 2
	if q["prop"] in LOW or (wall and float(q["y"]) >= 2.6):        # 地毯、吊灯不挡
		return 0
	var here := Vector2(float(q["x"]), float(q["z"]))
	if out.get("spots", []).any(func(sp): return sp.get("room", "") == r["id"] and Vector2(float(sp["x"]), float(sp["z"])).distance_to(here) < 1.3):
		return 2                                         # 小动物要在这儿看书、浇花、喝咖啡
	return 1

static func _board_wall(out: Dictionary, r: Dictionary, geo: Dictionary, wall: String, u: float) -> void:
	var s := _board_at(r, geo, wall, u)
	var along_x: bool = s[0]
	for o in out["openings"].duplicate():               # 挡着的玻璃、窗换成墙，剩下的两头还留着
		var on: float = o["z"] if along_x else o["x"]
		var at: float = o["x"] if along_x else o["z"]
		var lo: float = at - o["w"] / 2.0
		var hi: float = at + o["w"] / 2.0
		if absf(on - s[1]) >= 0.01 or hi <= s[2] or lo >= s[3]:
			continue
		out["openings"].erase(o)
		for part: Vector2 in [Vector2(lo, s[2] - 0.1), Vector2(s[3] + 0.1, hi)]:
			if part.y - part.x >= 0.8:                # 太窄的一截不留，像个缝
				var c: float = (part.x + part.y) / 2.0
				out["openings"].append(o.merged({"x": snappedf(c, 0.001) if along_x else o["x"], "z": o["z"] if along_x else snappedf(c, 0.001), "w": snappedf(part.y - part.x, 0.001)}, true))
	for q in out["props"].duplicate():                  # 看板前面装饰的东西（盆栽、落地灯、挂画……）都拿掉；墙那边隔壁的不动（用户 2026-12-28）
		if _in_front(q, s, out, r) == 1:
			out["props"].erase(q)
	out["props"].append((s[4] as Dictionary).merged({"room": r["id"]}))

## 房间里的一点 -> 全局
static func _to(r: Dictionary, zc: float, x: float, zz: float) -> Vector2:
	return Vector2(r["x"] + width(r) - x, zc - zz) if r["side"] == "north" else Vector2(r["x"] + x, zc + zz)

static func _put(r: Dictionary, zc: float, d: Dictionary, turn := "rot") -> Dictionary:
	var p := _to(r, zc, d["x"], d["z"])
	var o := d.duplicate(true)
	o["x"] = snappedf(p.x, 0.001)
	o["z"] = snappedf(p.y, 0.001)
	if r["side"] == "north":
		o[turn] = fposmod(d.get(turn, 0.0) + 180.0, 360.0)
	if d.has("from"):
		var f := _to(r, zc, d["from"][0], d["from"][1])
		o["from"] = [f.x, f.y]
	return o

static func _room(out: Dictionary, r: Dictionary, zc: float, west: Dictionary, east: Dictionary) -> void:
	var k: Dictionary = kinds()[r["kind"]]
	var w: float = k["w"]
	var d: float = k["d"]
	var north: bool = r["side"] == "north"
	var to := {"front": "south" if north else "north", "back": "north" if north else "south", "left": "east" if north else "west", "right": "west" if north else "east"}
	var o := k.duplicate(true)
	o.merge(r, true)
	o.merge({"z": zc - d if north else zc, "w": w, "d": d, "sign": true, "accent": to.get(k.get("accent", ""), "")}, true)
	o["desks"] = k["desks"].map(func(t): return _put(r, zc, t))
	for t in ["props", "spots", "front", "back", "side"]:
		o.erase(t)
	out["rooms"].append(o)
	for t in k["front"]:
		var p := _to(r, zc, t["at"], 0)
		out["openings"].append(t.merged({"x": p.x, "z": p.y}))
	for t in k["back"]:
		var p := _to(r, zc, t["at"], d)
		out["openings"].append({"type": "window", "w": t["w"], "x": p.x, "z": p.y})
	for e in [[west, r["x"]], [east, r["x"] + w]]:
		var n: Dictionary = e[0]
		var near := not n.is_empty() and absf((n["x"] + width(n) if n["x"] < r["x"] else n["x"]) - e[1]) < 0.05
		if near:                                         # 挨着别的房间：相通的（会开门的）中间是整面玻璃，看得见隔壁；老板办公室那种不开门的是实墙
			if e[0] == east and k.get("link", true) and kinds()[n["kind"]].get("link", true):
				var long := minf(depth(r), depth(n)) - 0.6
				var mid := 0.3 + long / 2.0
				out["openings"].append({"type": "glass", "w": snappedf(long, 0.001), "x": e[1], "z": snappedf(zc - mid if r["side"] == "north" else zc + mid, 0.001)})
			continue
		for t in k["side"]:
			if not near or t["at"] + t["w"] / 2.0 < depth(n) - 0.2:
				out["openings"].append({"type": "glass" if near else "window", "w": t["w"], "x": e[1], "z": _to(r, zc, 0, t["at"]).y})
	for t in k["props"]:
		if t["prop"] == "wall_screen":                  # 公司看板：等门窗都定了再挑墙挂（_boards）
			continue
		out["props"].append(_put(r, zc, t))
	for t in k.get("spots", []):
		out["spots"].append(_put(r, zc, t, "face").merged({"room": r["id"]}))
	for t in ["boss_desk", "meeting"]:
		if k.has(t):
			out[t] = _put(r, zc, k[t])
			o.erase(t)

## 走廊边没有房间的一段：能盖房间、也够宽，就留一扇"可加房间"的门，其余开窗
static func _gap(out: Dictionary, g: Vector2, zc: float, door := true) -> void:
	var a := g.x + 0.35
	if door and g.y - g.x >= 3.0:
		out["openings"].append({"type": "reserved", "x": g.x + 1.05, "z": zc, "w": DOOR, "label": Lang.t("可加房间")})
		a = g.x + 1.9
	var n := int((g.y - 0.35 - a + 0.7) / 2.9)
	for i in n:
		out["openings"].append({"type": "window", "x": a + (g.y - 0.35 - a) * (i + 0.5) / n, "z": zc, "w": 2.2})

## 走廊里的摆设会不会挡住门，或者挂在门窗上
static func _in_way(p: Dictionary, openings: Array, z: Array) -> bool:
	if p["z"] < z[0] or p["z"] > z[1]:
		return false
	for o in openings:
		if absf(o["z"] - p["z"]) < 0.75 and absf(o["x"] - p["x"]) < o["w"] / 2.0 + 0.32 and (o["z"] == z[0] or o["z"] == z[1]):
			if p.has("y") or o["type"] == "door" or o["type"] == "reserved" and p["prop"] == "bench":
				return true
	return false
