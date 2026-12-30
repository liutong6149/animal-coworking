class_name Seating
extends RefCounted
## 工位排在哪：默认位置写在每种房间的 desks 里。给新人自动找位子，也能把所有工位排回默认。
## 不分是哪家的员工，大家混着坐。
var layout: Dictionary
var nav: Nav

func room_at(p: Vector2) -> Dictionary:
	for r: Dictionary in layout["rooms"]:
		if Plan.has(r, p):                       # 多边形的房间（舰桥、环形走廊）按形状认
			return r
	return {}

## 默认位置，按房间在平面图里的先后；big 是领导用的大桌；room：只要这一间的
func slots(big: bool, room := "") -> Array:
	var out := []
	for r: Dictionary in layout["rooms"]:
		if room != "" and r["id"] != room:
			continue
		for d: Dictionary in r.get("desks", []):
			if d.get("big", false) == big:
				out.append({"x": float(d["x"]), "z": float(d["z"]), "rot": float(d["rot"])})
	return out

func _center() -> Vector2:
	for r: Dictionary in layout["rooms"]:
		if r.get("desks", []):
			return Vector2(r["x"] + r["w"] / 2.0, r["z"] + r["d"] / 2.0)
	return Vector2.ZERO

## 自动找位子：现成的空工位、默认位置，都没有就找一块空地。
## free 是现有的空工位 [{"id"}]，you 是老板站的地方（不往人身上放）
## room：只在这一间里找（空着就是哪里都行）
## other：用另一种大小的默认位置（领导的大桌位、普通工位）——自己那种都满了才借（用户 2026-12-29：领导室不是死的）
func find(big: bool, free: Array, ignore: String, you: Vector3, from: Vector3, room := "", open_ground := true, other := false) -> Dictionary:
	var here := func(x: float, z: float): return room == "" or room_at(Vector2(x, z)).get("id", "") == room
	free = free.filter(func(d): return here.call(d["x"], d["z"]) and not _by_door(d, big))      # 以前摆在门口的空工位不自动给新人用
	if free:
		return {"id": free[0]["id"]}
	var me := Vector2(you.x, you.z)
	var sz: bool = big != other                           # 新摆的桌子多大看位置：领导的位置是大桌，别处是普通桌（用户 2026-12-29）
	for s: Dictionary in slots(sz, room):
		if nav.why_not(s["x"], s["z"], s["rot"], sz, ignore) == "" and not Nav.footprint(s["x"], s["z"], s["rot"], sz)[0].grow(0.2).has_point(me) and not nav.would_block(s["x"], s["z"], s["rot"], sz, ignore, from):
			return s.merged({"big": sz})
	if not open_ground:
		return {}
	var r: Array = layout["rooms"].filter(func(x): return x["id"] == room)
	var spot: Dictionary = nav.free_spot(Vector2(r[0]["x"] + r[0]["w"] / 2.0, r[0]["z"] + r[0]["d"] / 2.0) if r else _center(), from, me, false)
	return spot.merged({"big": false}) if not spot.is_empty() and here.call(spot["x"], spot["z"]) else {}

## 没选房间时自动找位子（用户 2026-12-29）：先坐“优先”的房间（办公楼的大办公室、飞船的舰桥：房间文件写 "first": true），
## 再按房间里已经坐了几位从多到少，空房间排最后；每间先看现成空工位和默认位置，所有房间都满了才去找空地。
## seated：{房间 id: 坐了几位}
func find_any(big: bool, free: Array, ignore: String, you: Vector3, from: Vector3, seated: Dictionary) -> Dictionary:
	var order := rank(big, free, seated)
	for rid in order:                    # 先只用现成空工位和设计好的默认位置（舰桥 8 个、大办公室各 8 个）；空地上摆的控制台挤在舰长桌前面，不好看（飞船设计 2026-12-29）
		var s := find(big, free, ignore, you, from, rid, false)
		if s:
			return s
	for rid in rank(not big, [], seated):    # 自己那种默认位置都满了：借另一种的（普通员工坐进空着的领导室，领导坐普通工位）
		var s := find(big, [], ignore, you, from, rid, false, true)
		if s:
			return s
	for rid in order:
		var s := find(big, free, ignore, you, from, rid)
		if s:
			return s
	return find(big, free, ignore, you, from)                # 房间外（比如走廊）也没有就算了，照旧找

## 房间文件写了 "first": true 的（大办公室、舰桥）
func first(rid: String) -> bool:
	for r: Dictionary in layout["rooms"]:
		if r["id"] == rid:
			return Plan.kinds().get(String(r.get("kind", "")), {}).get("first", false)
	return false

## 自动安排时房间的先后（见 find_any）
func rank(big: bool, free: Array, seated: Dictionary) -> Array:
	var has_free := {}
	for d in free:
		has_free[room_at(Vector2(d["x"], d["z"])).get("id", "")] = true
	var list := []
	for i in layout["rooms"].size():
		var r: Dictionary = layout["rooms"][i]
		if not (r.get("desks", []).any(func(d): return d.get("big", false) == big) or has_free.has(r["id"])):
			continue
		var first: bool = Plan.kinds().get(String(r.get("kind", "")), {}).get("first", false)
		list.append([(1 if first else 0) if big else (0 if first else 1), -int(seated.get(r["id"], 0)), i, r["id"]])      # 领导反过来：先领导室 / 指挥官舱，再舰桥（用户 2026-12-29）
	list.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]))))
	return list.map(func(x): return x[3])

## 能放工位的房间（有默认工位的那几种）：[{"id","name"}]
func desk_rooms(big := false) -> Array:
	return layout["rooms"].filter(func(r): return r.get("desks", []).any(func(d): return d.get("big", false) == big)).map(func(r): return {"id": r["id"], "name": r["name"]})

## 平面图里选了几位，一起搬到 room 的默认位置（用户 2026-12-29）。list 是他们的工位 [{"id","x","z","rot","big"}]。
## 先把这几张都“拆掉”再排（所以选同一间就是重新排一个默认位），一张都不放空地；
## 返回 {"moves": [{"id","x","z","rot"}]}，放不下返回 {"short": 还差几张, "need": 要几张, "free": 有几个空的默认位}
func assign(list: Array, room: String, from: Vector3) -> Dictionary:
	var keep := nav.desks.duplicate()
	for d in list:
		nav.desks.erase(d["id"])
	nav.rebuild()
	var out := []
	var short := 0
	var free := 0
	for big in [true, false]:                    # 大桌先排：领导办公室的默认位少
		var mine: Array = list.filter(func(d): return bool(d["big"]) == big)
		if mine.is_empty():
			continue
		var ok: Array = slots(big, room).filter(func(s): return nav.why_not(s["x"], s["z"], s["rot"], big) == "")
		free += ok.size() if ok.size() >= mine.size() else ok.size() + slots(not big, room).filter(func(s): return nav.why_not(s["x"], s["z"], s["rot"], not big) == "").size()
		for d in mine:                           # 已经在这间某个默认位上的，先留在原处
			var here: Array = ok.filter(func(s): return _same(s, d))
			if here:
				ok.erase(here[0])
				_take(out, d, here[0], big)
		for d in mine:
			if out.any(func(m): return m["id"] == d["id"]):
				continue
			var sz: bool = big
			var fit: Array = ok.filter(func(s): return nav.why_not(s["x"], s["z"], s["rot"], big) == "")      # 刚排进去的会挡住旁边的
			if fit.is_empty():                   # 这间没有这种位置了：借另一种，桌子跟着位置变（领导搬进小工作舱坐普通桌，普通员工坐空着的领导大桌；用户 2026-12-29）
				sz = not big
				fit = slots(sz, room).filter(func(s): return nav.why_not(s["x"], s["z"], s["rot"], sz) == "")
			if fit.is_empty():
				short += 1
				continue
			ok.erase(fit[0])
			_take(out, d, fit[0], sz)
	nav.rebuild()
	var bad := short == 0 and nav.cut_off(from)
	nav.desks = keep
	nav.rebuild()
	if short or bad:
		return {"short": maxi(short, 1), "need": list.size(), "free": free}
	return {"moves": out}

## 所有工位排回默认。list 是 [{"id","x","z","rot","big"}]，排不下返回空
func tidy(list: Array, from: Vector3) -> Array:
	var keep := nav.desks.duplicate()
	for d in list:
		nav.desks.erase(d["id"])
	var out := []
	var none := []
	for big in [true, false]:            # 先排领导（大桌位：领导室、舰桥离舰长最近的两台），再排大家：一间坐满了再去下一间（用户 2026-12-29）
		var mine := list.filter(func(d): return d["big"] == big)
		var want := packed(big).filter(func(s): return nav.why_not(s["x"], s["z"], s["rot"], big) == "").slice(0, mine.size())
		var left := []
		for d in mine:                   # 已经坐在要用的那几个默认位置上的不动
			var at := want.filter(func(s): return _same(s, d))
			if at:
				_take(out, d, at[0], big)
				want.erase(at[0])
			else:
				left.append(d)
		for d in left:
			if want:
				_take(out, d, want.pop_front(), big)
			else:
				none.append(d)
	var still := []
	for d in none:                       # 自己那种默认位置不够：借另一种空着的
		var spare := packed(not d["big"]).filter(func(s): return nav.why_not(s["x"], s["z"], s["rot"], not d["big"]) == "")
		if spare:
			_take(out, d, spare[0], not d["big"])
		else:
			still.append(d)
	var bad := false
	for d in still:
		nav.rebuild()
		var s := nav.free_spot(_center(), from, Vector2(INF, INF), false)
		if s.is_empty():
			bad = true
			break
		_take(out, d, s, false)
	nav.rebuild()
	bad = bad or nav.cut_off(from)
	nav.desks = keep
	nav.rebuild()
	return [] if bad else out

## 排工位（F4）用的默认位置先后：先“优先”的房间（大办公室、舰桥），再按房间能坐几位从多到少，同样多按平面图里的先后
func packed(big: bool) -> Array:
	var order := []
	for i in layout["rooms"].size():
		var r: Dictionary = layout["rooms"][i]
		var n: int = r.get("desks", []).filter(func(d): return d.get("big", false) == big).size()
		if n:
			order.append([(1 if first(r["id"]) else 0) if big else (0 if first(r["id"]) else 1), -n, i, r["id"]])      # 领导：先领导室 / 指挥官舱，再舰桥
	order.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]))))
	var out := []
	for x in order:
		out += slots(big, x[3])
	return out

## 排到 s：桌子大小跟着位置（sz：领导的位置是大桌）
func _take(out: Array, d: Dictionary, s: Dictionary, sz: bool) -> void:
	out.append({"id": d["id"], "x": s["x"], "z": s["z"], "rot": s["rot"], "big": sz})
	nav.desks[d["id"]] = Nav.footprint(s["x"], s["z"], s["rot"], sz)

## 这里是不是领导的位置（大桌的默认位置）
func big_at(s: Dictionary) -> bool:
	return slots(true).any(func(x): return _same(x, s))

## 现成的空工位是不是摆在门口：压到门前那块的不行；不在默认位置上、又紧挨着门的也不行
func _by_door(d: Dictionary, big: bool) -> bool:
	var r: float = d.get("rot", 0.0)
	return nav.blocks_door(d["x"], d["z"], r, big) or (nav.near_door(d["x"], d["z"], r, big) and not slots(big).any(func(s): return _same(s, {"x": d["x"], "z": d["z"], "rot": r})))

static func _same(a: Dictionary, b: Dictionary) -> bool:
	return absf(a["x"] - b["x"]) < 0.01 and absf(a["z"] - b["z"]) < 0.01 and absf(angle_difference(deg_to_rad(a["rot"]), deg_to_rad(b["rot"]))) < 0.01
