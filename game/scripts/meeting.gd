class_name Meeting
extends Node3D
## 会议室：把几位员工叫来坐一圈，老板站在中间。
## ta 们夹着笔记本过来，屏幕和自己工位上的是同一个画面，手上的活不停；散会后各回各的工位，工位一直留着。
## 散会之前谁也不走。没活的时候会低头玩手机、和旁边的小声聊天，一有活就坐正。
var office: Node3D
var spec: Dictionary = {}          ## 布局里的 meeting：圆心、半径、座位数；没有会议室就是空的
var seats: Array = []              ## 从正中往两边排：{"a": 角度, "who": 员工编号, "lap": 桌上的笔记本}
var said := ""                     ## 上一次对大家说的话，写在白板上
var _in: Dictionary = {}           ## 员工编号 -> {"st", "a", "seat", "state": wait/hop/going/there/back, "act": phone/chat/空, "left": 这件事还做几秒}
var _set := Node3D.new()           ## 桌椅白板
var _board := SubViewport.new()
var _paper := Paper.new()
var _dirty := false
var _tick := 0.0
const R_LAPTOP := 1.95
const BIG := 1.16                  ## 笔记本放大一点，老板站在中间看得清
const R_SIGN := 1.665
const OPEN := -5.0                 ## 笔记本盖子的角度；老板在对面站着看，几乎竖直
const SHUT := 88.0

func _ready() -> void:
	add_child(_set)
	Pad.watch(redraw)                              # 换成手柄：屏幕上的“按 C”换成“按 LB+A”
	_board.size = Vector2i(1280, 720)
	_board.disable_3d = true
	_board.render_target_update_mode = SubViewport.UPDATE_ONCE
	_paper.size = Vector2(1280, 720)
	_paper.m = self
	_board.add_child(_paper)
	add_child(_board)

func exists() -> bool:
	return not spec.is_empty()

func _frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(spec.get("rot", 0.0))), Vector3(spec["x"], 0, spec["z"]))

## 角度 a 方向、离圆心 r 的地方
func _at(a: float, r: float, y := 0.0) -> Vector3:
	return _frame() * Vector3(sin(a) * r, y, cos(a) * r)

func _yaw(a: float) -> float:
	return deg_to_rad(spec.get("rot", 0.0)) + a

## 老板站的地方和面朝的方向
func stand() -> Array:
	return [_frame() * Vector3(0, 0, -0.35), _yaw(PI)]

func setup(layout: Dictionary) -> void:
	var now: Dictionary = layout.get("meeting", {})
	if now != spec:
		for id in _in.keys():                    # 会议室拆了或挪了
			release(id)
		spec = now
		_furnish()
	if exists():
		_block()

func _furnish() -> void:
	for c in _set.get_children():
		c.free()
	seats.clear()
	if not exists():
		return
	var t := Mats.prop("meeting_table")
	t.transform = _frame()
	_set.add_child(t)
	var n := int(spec["seats"])
	for i in n:                                  # 0 在正中（双数时偏一点），往两边排开
		var k := (i / 2 + 0.5) * (1 if i % 2 else -1) if n % 2 == 0 else float((i + 1) / 2 * (1 if i % 2 else -1))
		var a := deg_to_rad(k * float(spec["step"]))
		seats.append({"a": a, "who": "", "lap": null})
		var c := Mats.prop("chair")
		c.position = _at(a, spec["r"])
		c.rotation.y = _yaw(a + PI)
		_set.add_child(c)
	for i in 12:                                 # 老板走不过去的地方
		var a := deg_to_rad(-82.5 + 15.0 * i)
		var b := StaticBody3D.new()
		var s := CollisionShape3D.new()
		var h := BoxShape3D.new()
		h.size = Vector3(0.52, 1.2, 0.9)
		s.shape = h
		b.add_child(s)
		b.position = _at(a, 2.03, 0.6)
		b.rotation.y = _yaw(a)
		_set.add_child(b)
	var w := Mats.prop("whiteboard")
	var wall: Vector3 = _frame() * Vector3(0, 1.72, spec.get("wall", 3.7))
	w.position = wall
	w.rotation.y = _yaw(PI)
	(w.find_child("screen*", true, false) as MeshInstance3D).set_surface_override_material(0, Station.screen_material(_board))
	_set.add_child(w)
	redraw()

## 桌椅占的地方告诉寻路
func _block() -> void:
	var nav: Nav = office.room.nav
	for i in 31:
		var p := _at(deg_to_rad(-90 + 6.0 * i), 1.9)
		nav.props.append(Rect2(p.x - 0.31, p.z - 0.31, 0.62, 0.62))
	for s in seats:
		var p := _at(s["a"], spec["r"])
		nav.props.append(Rect2(p.x - 0.24, p.z - 0.24, 0.48, 0.48))
	nav.rebuild()

# ---- 谁在开会
func has(id: String) -> bool:
	return _in.has(id)

## 来开会的人（正往回走的不算），按座位从左到右
func list() -> Array:
	var ids := _in.keys().filter(func(id): return _in[id]["state"] != "back")
	ids.sort_custom(func(x, y): return seats[_in[x]["seat"]]["a"] > seats[_in[y]["seat"]]["a"])
	return ids

func there(id: String) -> bool:
	return _in.has(id) and _in[id]["state"] == "there"

## 叫 ta 来；返回空字符串表示在路上了，否则是原因
func summon(id: String) -> String:
	var st: Station = office._at(id)
	if not exists():
		return Lang.t("还没有会议室，按 %s 盖一间") % Pad.key("B")
	if st == null or not office.staff.has(id):
		return Lang.t("ta 不在公司")
	if office.lounge.is_home(id):
		return Lang.t("ta 额度用完回家了")
	if _in.has(id):
		if _in[id]["state"] == "back":
			return Lang.t("ta 正往回走，等 ta 坐下再叫")
		return ""
	var i := seats.find_custom(func(s): return s["who"] == "")
	if i < 0:
		return Lang.t("会议室坐满了")
	seats[i]["who"] = id
	_in[id] = {"st": st, "a": st.animal, "seat": i, "state": "wait", "act": "", "left": 0.0, "with": ""}
	redraw()
	return ""

## 截图用：直接坐好
func place(id: String) -> void:
	if summon(id) == "" and _in[id]["state"] == "wait":
		var o: Dictionary = _in[id]
		var st: Station = o["st"]
		office.lounge.drop(id)
		st.out = true
		st.meet = true
		var a: float = seats[o["seat"]]["a"]
		o["a"].global_position = _at(a, spec["r"], Station.SEAT.y)
		o["a"].rotation.y = _yaw(a + PI)
		_sit(id)

## 换场景清场：会开不成了，座位、桌上的笔记本都收掉（小动物由 office 一起撤掉）
func reset() -> void:
	for s in seats:
		s["who"] = ""
		if is_instance_valid(s.get("lap")):
			s["lap"].queue_free()
		s["lap"] = null
	_in.clear()
	redraw()

func release(id: String) -> void:
	if not _in.has(id):
		return
	var o: Dictionary = _in[id]
	var was: String = o["state"]
	if was == "back":
		return
	if was == "wait":
		_forget(id)
		return
	o["state"] = "back"
	redraw()
	if was == "going":
		_walk(id)
	elif was == "there":
		_calm(id)
		_pack(id)

func end() -> void:
	for id in _in.keys():
		release(id)

func _forget(id: String) -> void:
	seats[_in[id]["seat"]]["who"] = ""
	_in.erase(id)
	redraw()

## 对这几位说同一句话。返回 [发给了几位, 没空的人的名字]
func say(text: String, ids: Array) -> Array:
	var busy := []
	var n := 0
	for id in ids:
		var e: Dictionary = office.staff.get(id, {})
		if e.is_empty():
			continue
		if e["status"] in ["working", "waiting"]:          # 在忙的也说给 ta：后台记下来，做完手上的接着做（用户 2026-12-29：原来是跳过）
			busy.append(e["name"])
		Link.send({"type": "assign", "id": id, "text": text, "queue": true})
		n += 1
	if n:
		said = text
		redraw()
	return [n, busy]

# ---- 走路、坐下、开电脑
func _process(dt: float) -> void:
	for id in _in.keys():
		var o: Dictionary = _in[id]
		var st: Station = o["st"]
		if o["state"] == "there":
			_fidget(id, dt)
		if o["state"] != "wait":
			continue
		if st.occupant != id:
			_forget(id)
		elif st.presence == "here":
			if office.lounge.is_out(id):
				office.lounge.recall(id)
			else:
				_leave(id)
	_tick += dt
	if _dirty and _tick > 0.4:
		_dirty = false
		_tick = 0.0
		_paper.queue_redraw()
		_board.render_target_update_mode = SubViewport.UPDATE_ONCE

func redraw() -> void:
	_dirty = true

# ---- 等着的时候
func _free(id: String) -> bool:
	return there(id) and not office.staff.get(id, {}).get("status", "") in ["working", "waiting"] and not (_in[id]["st"] as Station).watched and _in[id]["a"].react == ""

func _fidget(id: String, dt: float) -> void:
	var o: Dictionary = _in[id]
	if not _free(id):                                # 有活了、老板点开了 ta，或者正被摸头
		_calm(id)
		o["left"] = randf_range(20, 45)              # 刚忙完的先坐一会儿
		return
	if o["act"] == "chat" or not office.lounge.auto:
		return
	o["left"] -= dt
	if o["left"] > 0.0:
		return
	if o["act"]:
		_calm(id)
		return
	var near := _beside(id).filter(func(x): return _free(x) and _in[x]["act"] != "chat")
	if near and randf() < 0.45:
		chat(id, near.pick_random())
	elif randf() < 0.75:
		phone(id, randf_range(12, 35))
	else:
		o["left"] = randf_range(8, 20)

## 左右紧挨着的那两位（中间不能隔着别人）
func _beside(id: String) -> Array:
	var ids := list().filter(func(x): return there(x))
	var i := ids.find(id)
	return ids.slice(maxi(0, i - 1), i) + ids.slice(i + 1, i + 2)

func phone(id: String, sec: float) -> void:
	var o: Dictionary = _in[id]
	o["act"] = "phone"
	o["left"] = sec
	(o["a"] as Animal).start_play("phone", ["phone"], false)

## 和旁边那位小声聊几句：转过去一点，没有台词
func chat(id: String, to: String) -> void:
	for p in [[id, to], [to, id]]:
		_calm(p[0])
		var o: Dictionary = _in[p[0]]
		var a: Animal = o["a"]
		o["act"] = "chat"
		o["with"] = p[1]
		a.start_play("chat", [], false)
		var d: Vector3 = _in[p[1]]["a"].global_position - a.global_position
		var home := _yaw(seats[o["seat"]]["a"] + PI)
		_turn(a, home + clampf(angle_difference(home, atan2(d.x, d.z)), -0.7, 0.7))
	office.lounge.converse(id, _in[id]["a"], to, _in[to]["a"], func(): _calm(id))

## 收起手机、结束聊天，转回来坐正
func _calm(id: String) -> void:
	var o: Dictionary = _in[id]
	var was: String = o["act"]
	if was == "":
		return
	o["act"] = ""
	o["left"] = randf_range(6, 20)
	var a: Animal = o["a"]
	a.relax()
	_turn(a, _yaw(seats[o["seat"]]["a"] + PI))
	if was == "chat":
		office.lounge.hush(id)
		if _in.has(o["with"]):
			_calm(o["with"])

func _turn(a: Animal, yaw: float) -> void:
	a.create_tween().tween_property(a, "rotation:y", a.rotation.y + angle_difference(a.rotation.y, yaw), 0.35).set_trans(Tween.TRANS_SINE)

func _leave(id: String) -> void:
	var o: Dictionary = _in[id]
	var st: Station = o["st"]
	Stall.mark(Lang.t("去开会"))
	office.lounge.drop(id)
	o["a"] = st.animal
	o["state"] = "hop"
	st.out = true
	st.meet = true
	st.swivel()
	var a: Animal = o["a"]
	a.aside = false
	a.hop(st.side_point(), st.global_rotation.y + PI * 0.5, func():
		a.hold("laptop_shut", true)
		_walk(id))

func _walk(id: String) -> void:
	var o: Dictionary = _in[id]
	var a: Animal = o["a"]
	var st: Station = o["st"]
	var nav: Nav = office.room.nav
	if o["state"] == "back":
		var way := nav.path(a.global_position, st.side_point())
		a.hurry(way, 9.0)
		a.walk(way, false, func():
			a.hold("laptop_shut", false)
			a.hop(st.to_global(Station.SEAT), st.global_rotation.y + PI, func():
				a.pace = 1.0
				a.mode = Animal.Mode.SEATED
				st.meet = false
				st.back()
				_forget(id)))
		return
	o["state"] = "going"
	var s: Dictionary = seats[o["seat"]]
	var to := nav.path(a.global_position, _at(s["a"], spec["r"] + 0.6))
	a.hurry(to, 9.0)
	a.walk(to, false, func(): a.hop(_at(s["a"], spec["r"], Station.SEAT.y), _yaw(s["a"] + PI), func(): _sit(id)))

func _sit(id: String) -> void:
	var o: Dictionary = _in[id]
	var a: Animal = o["a"]
	a.pace = 1.0
	a.mode = Animal.Mode.SEATED
	if o["state"] == "back":                     # 屁股还没坐热就散会了
		_stand_up(id)
		return
	o["state"] = "there"
	o["left"] = randf_range(12, 30)
	a.hold("laptop_shut", false)
	a.keen = true
	_open(id)
	(o["st"] as Station)._sync()
	redraw()

## 摆好笔记本和名牌，屏幕就是工位主屏的画面
func _open(id: String) -> void:
	var o: Dictionary = _in[id]
	var st: Station = o["st"]
	var s: Dictionary = seats[o["seat"]]
	var tint := Mats.flat(st._dep)
	var lap := Node3D.new()
	lap.position = _at(s["a"], R_LAPTOP, 0.74)
	lap.rotation.y = _yaw(s["a"])
	lap.scale = Vector3.ONE * BIG
	_set.add_child(lap)
	lap.add_child(Mats.prop("laptop_base"))
	var lid := Mats.prop("laptop_lid", {"accent": tint})
	lid.position = Vector3(0, 0.020, -0.138)
	lid.rotation_degrees.x = SHUT
	for m in lid.find_children("screen*", "MeshInstance3D", true, false):
		m.set_surface_override_material(0, Station.screen_material(st._ports[0]))
	lap.add_child(lid)
	lid.create_tween().tween_property(lid, "rotation_degrees:x", OPEN, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var sign_ := Mats.prop("desk_sign", {"accent2": tint})
	sign_.scale = Vector3.ONE * 0.72 / BIG
	sign_.position = lap.transform.affine_inverse() * _at(s["a"], R_SIGN, 0.74)
	sign_.rotation.y = PI
	lap.add_child(sign_)
	var t := Label3D.new()
	t.text = st.data["name"]
	t.font = ScreenView.FONT
	t.font_size = 96
	t.pixel_size = 0.00066 * minf(1.0, 5.0 / t.text.length())
	t.outline_size = 0
	t.position = Vector3(0, 0.060, 0.0185)
	t.rotation_degrees.x = -12
	sign_.add_child(t)
	s["lap"] = lap
	s["lid"] = lid
	st.eye = lap.global_position + Vector3(0, 0.15, 0)

func _pack(id: String) -> void:
	var s: Dictionary = seats[_in[id]["seat"]]
	var lap: Node3D = s["lap"]
	s["lap"] = null
	(_in[id]["st"] as Station).eye = Vector3.INF
	if not is_instance_valid(lap):
		_stand_up(id)
		return
	var tw := (s["lid"] as Node3D).create_tween()
	tw.tween_property(s["lid"], "rotation_degrees:x", SHUT, 0.35)
	tw.tween_callback(func():
		lap.queue_free()
		_stand_up(id))

func _stand_up(id: String) -> void:
	var o: Dictionary = _in[id]
	var a: Animal = o["a"]
	a.keen = false
	var s: Dictionary = seats[o["seat"]] if o["seat"] < seats.size() else {}
	var to := _at(s["a"], spec["r"] + 0.6) if s and exists() else a.global_position * Vector3(1, 0, 1)
	a.hop(to, a.rotation.y, func():
		a.hold("laptop_shut", true)
		_walk(id))

## 工位挪了，正往回走的改道
func replan() -> void:
	for id in _in:
		if _in[id]["state"] == "back" and _in[id]["a"].mode == Animal.Mode.WALK:
			_walk(id)

## 老板正看着哪位（在会议室里不用走到跟前）
func looked_at(o: Vector3, f: Vector3) -> Station:
	var best := 0.30
	var got: Station = null
	for id in _in:
		if _in[id]["state"] == "there":
			var st: Station = _in[id]["st"]
			var to := st.eye + Vector3(0, 0.10, 0) - o
			if to.length() < 5.0 and f.angle_to(to) < best:
				best = f.angle_to(to)
				got = st
	return got

## 白板：说了什么，每个人进行到哪
class Paper extends ScreenView:
	var m: Meeting
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#FCFDFE"))
		var ink := Color("#26324A")
		var ids: Array = m.list() if m.exists() else []
		_txt(Vector2(56, 82), Lang.t("今天开会"), 44, ink)
		draw_line(Vector2(56, 104), Vector2(250, 104), Color("#F0733F"), 6)
		var y := 176.0
		if m.said:
			for l in _wrap(m.said, 40, size.x - 120, 3):
				_txt(Vector2(56, y), l, 40, Color("#2B5FB8"))
				y += 56
		else:
			_txt(Vector2(56, y), (Lang.t("按 %s 叫人来，再对大家说要做什么") if ids.is_empty() else Lang.t("人齐了就按 %s，对大家说要做什么")) % Pad.key("C"), 34, Color("#8A93A6"))
			y += 56
		y += 24
		var h := minf(74.0, (size.y - y - 20) / maxf(1.0, ids.size()))
		for id in ids:
			var e: Dictionary = m.office.staff.get(id, {})
			if e.is_empty():
				continue
			var k := h / 74.0
			var kind: String = e["kind"]
			draw_circle(Vector2(74, y + h * 0.42), 13 * k, Color(TINT.get(kind, "#6E7F9E")))
			var w := _w(e["name"], int(34 * k))
			_txt(Vector2(104, y + h * 0.58), e["name"], int(34 * k), ink)
			_txt(Vector2(124 + w, y + h * 0.58), m.words(e), int(29 * k), Color("#5A6478"), size.x - w - 190)
			y += h

## 一句话说清 ta 进行到哪
func words(e: Dictionary) -> String:
	match e.get("status", "idle"):
		"done": return Lang.t("做完了：") + String(e.get("result", ""))
		"error": return Lang.t("出错了：") + String(e.get("result", ""))
		"waiting": return Lang.t("举手等你：") + String(e.get("label", ""))
		"working": return String(e["say"]) if e.get("say") else Lang.t(ScreenView.NAMES.get(e["kind"], "")) + (Lang.t("　") + String(e["label"]) if e.get("label") else "")
	return Lang.t("有空") if not e.get("task") else Lang.t("有空，上次做的是：") + String(e["task"])
