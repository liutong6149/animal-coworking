class_name PlanPanel
extends PanelContainer
## 平面图（B）：上面是整栋楼的俯视图，点 ＋ 盖新房间，点已有的房间改名或拆掉。
## 点有人的工位（或按住拖一个框）选几位小动物，再点一间房，把他们的工位一起搬到那间的默认位置（用户 2026-12-29）。
## 只负责提要求，盖不盖得成由后台说了算；房间种类和大小都来自 data/rooms。
signal left
signal change(rooms: Array, drop: Array)
signal shift(rooms: Array, desks: Array)      ## 房间挪了位置，里面的工位跟着挪
signal arrange(desks: Array)                  ## 选中的几位搬到别的房间：[{"id","x","z","rot"}]
var office: Node3D
var pick: Dictionary = {}          ## 选中的：{"site": …} 或 {"room": 编号}
var chosen: Array[String] = []     ## 选中要搬的工位（有人坐的）
var _seen := ""                    ## 工位上次画的样子：变了（搬好了、有人走了）就重画
var _map := Map.new()
var _side := VBoxContainer.new()
var _name: LineEdit
var _sure: Button

func _lab(t: String, sz: int, c: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(c))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud.box("#f7f4ea", 18, 22))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_right = -60
	offset_top = 50
	offset_bottom = -50
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var t := _lab(Lang.t("平面图"), 28, "#26324a")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var x := Hud.button(Lang.t("离开"))
	Pad.label(x, Lang.t("离开"), "Esc")
	x.pressed.connect(func(): left.emit())
	top.add_child(x)
	v.add_child(top)
	_map.panel = self
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.size_flags_stretch_ratio = 1.35
	v.add_child(_map)
	_side.add_theme_constant_override("separation", 10)
	_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_side)

func open(site := {}) -> void:
	visible = true
	pick = {}
	chosen.clear()
	for s in Plan.sites(office.plan, office.rooms) if site else []:
		if s["side"] == site["side"] and absf(s["x"] - site["x"]) < 0.1:
			pick = {"site": s}
	refresh()

func close() -> void:
	visible = false

func room(id: String) -> Dictionary:
	for r in office.rooms:
		if r["id"] == id:
			return r
	return {}

func choose(what: Dictionary) -> void:
	if what.has("desk"):                         # 点工位：选上 / 取消，房间那边选的不动
		var id: String = what["desk"]
		if id in chosen:
			chosen.erase(id)
		else:
			chosen.append(id)
	else:
		pick = what
	refresh()

## 有人坐的工位：{工位编号: {"id","x","z","rot","big","who"}}
func seated() -> Dictionary:
	var out := {}
	for d in office._desk_list():
		if d["who"] != "":
			out[d["id"]] = d
	return out

## 框里的有人工位都选上（已经选了的留着）
func grab(box: Rect2) -> void:
	for id in seated():
		var st: Station = office.stations[id]
		if box.has_point(_map._to(st.position.x, st.position.z)) and not id in chosen:
			chosen.append(id)
	refresh()

func _process(_dt: float) -> void:
	if not visible:
		return
	var now := str(office._desk_list())
	if now != _seen:
		_seen = now
		refresh()

## 房间变了（自己盖的，或者后台发来的）
func refresh() -> void:
	if not visible:
		return
	if pick.has("room") and room(pick["room"]).is_empty():
		pick = {}
	if pick.has("site") and not Plan.sites(office.plan, office.rooms).any(func(s): return s["side"] == pick["site"]["side"] and s["x"] == pick["site"]["x"]):
		pick = {}
	var have := seated()
	chosen.assign(chosen.filter(func(id): return have.has(id)))      # 走了的、桌子撤了的不再算
	_map.queue_redraw()
	for c in _side.get_children():
		_side.remove_child(c)
		c.queue_free()
	_name = null
	_sure = null
	if chosen:
		_show_move(have)
	elif pick.has("site"):
		_show_kinds(pick["site"])
	elif pick.has("room"):
		_show_room(room(pick["room"]))
	elif pick.has("bridge"):
		_show_bridge()
	elif office.plan.has("ring"):                 # 环形户型（星际战舰）
		pass
	else:
		pass
	if not chosen and not pick.has("site"):
		pass

## 选了几位：列出能搬去的房间，点哪间就把他们的工位一起排到那间的默认位置
func _show_move(have: Dictionary) -> void:
	var names: Array = chosen.map(func(id): return String(office.staff.get(have[id]["who"], {}).get("name", "?")))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var t := _lab(Lang.t("选了 %d 位：%s") % [chosen.size(), Lang.t("、").join(names)], 20, "#26324a")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var none := Hud.button(Lang.t("全不选"))
	none.pressed.connect(func():
		chosen.clear()
		refresh())
	top.add_child(none)
	_side.add_child(top)
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	_side.add_child(g)
	var list: Array = chosen.map(func(id): return have[id])
	var bigs: Array = list.map(func(d): return bool(d["big"]))
	for r: Dictionary in office.seating.layout["rooms"]:
		var desks: Array = r.get("desks", [])
		if desks.is_empty():
			continue                             # 没有默认工位的房间（娱乐间、走廊……）
		var res: Dictionary = office.seating.assign(list, r["id"], office._spawn())
		var full := res.has("short")
		var same := list.all(func(d): return office.seating.room_at(Vector2(float(d["x"]), float(d["z"]))).get("id", "") == r["id"])      # 都在这间：等于原地重新排
		var b := Hud.button("%s\n%s" % [r["name"], Lang.t("已满（空的默认位置 %d 个，要 %d 个）") % [res["free"], res["need"]] if full else Lang.t("就在这间，重新排到默认位置") if same else Lang.t("搬到这间")])
		b.set_meta("room", r["id"])
		b.disabled = full
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(230, 64)
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func(): move_to(r["id"]))
		g.add_child(b)

## 把选中的几位搬到这间的默认位置；满了就不动，说一声
func move_to(id: String) -> bool:
	var have := seated()
	var list: Array = chosen.filter(func(x): return have.has(x)).map(func(x): return have[x])
	if list.is_empty():
		return false
	var res: Dictionary = office.seating.assign(list, id, office._spawn())
	var r: Array = office.seating.layout["rooms"].filter(func(x): return x["id"] == id)
	var called: String = r[0]["name"] if r else ""
	if res.has("short"):
		office.hud.toast(Lang.t("%s已满：空的默认位置 %d 个，要 %d 个，没有挪") % [called, res["free"], res["need"]], 5.0)
		return false
	arrange.emit(res["moves"])
	office.hud.toast(Lang.t("%d 位的工位搬到%s") % [list.size(), called], 4.0)
	chosen.clear()
	refresh()
	return true

static func _size(k: Dictionary) -> String:
	return Lang.t("%s × %s 米") % [("%.1f" % k["w"]).trim_suffix(".0"), ("%.1f" % k["d"]).trim_suffix(".0")]

func _show_kinds(site: Dictionary) -> void:
	if site.get("ring", false):
		_side.add_child(_lab(Lang.t("%s边 · 最宽 %s 米") % [RingPlan.side_name(site["side"]), ("%.1f" % site["room"]).trim_suffix(".0")], 20, "#26324a"))
	else:
		_side.add_child(_lab(Lang.t("在走廊%s盖一间：") % (Lang.t("北侧") if site["side"] == "north" else Lang.t("南侧")), 20, "#26324a"))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var g := HFlowContainer.new()
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	sc.add_child(g)
	_side.add_child(sc)
	var ks := Plan.kinds()
	for id in ks:
		if id == "boss" or ks[id].get("fixed", false):      # 老板办公室、舰桥、气闸不能另盖
			continue
		var k: Dictionary = ks[id]
		var no := Plan.why_not(office.rooms, id, site)
		var b := Hud.button("%s\n%s" % [k["name"], no if no else k["note"]], _size(k))
		b.set_meta("kind", id)
		b.disabled = no != ""
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(268, 74)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 16)
		var s := Hud.box(k.get("map", "#e6e0cf"), 10, 12)
		b.add_theme_stylebox_override("normal", s)
		var h := s.duplicate() as StyleBoxFlat
		h.set_border_width_all(3)
		h.border_color = Color("#e8703c")
		b.add_theme_stylebox_override("hover", h)
		b.pressed.connect(func(): add_room(id, site))
		g.add_child(b)

func add_room(kind: String, site: Dictionary) -> void:
	if Plan.why_not(office.rooms, kind, site):
		return
	var called: String = Plan.kinds()[kind]["name"]
	var n := 1
	while office.rooms.any(func(r): return r["name"] == (called if n == 1 else "%s %d" % [called, n])):
		n += 1
	var r := {"id": "r%x%02x" % [int(Time.get_unix_time_from_system()), randi() % 256], "kind": kind, "name": called if n == 1 else "%s %d" % [called, n], "side": site["side"], "x": Plan.start(site, kind)}
	pick = {"room": r["id"]}
	change.emit(_copy() + [r], [])

## 看板叫什么：办公楼是“公司看板”，战舰是“飞船状态”（户型的 board_name）
func board_name() -> String:
	return String(office.plan.get("board_name", Lang.t("公司看板")))

## 舰桥：固定的，不能拆、不能改名，只能去掉或挂回“飞船状态”（记在这台电脑的设置里）
func _show_bridge() -> void:
	var on: bool = Prefs.take("board_bridge", true)
	_side.add_child(_lab(Lang.t("舰桥"), 22, "#26324a"))
	_side.add_child(_lab(Lang.t("固定的，不能拆、不能改名。北墙上挂着%s。") % board_name() if on else Lang.t("固定的，不能拆、不能改名。现在没挂%s。") % board_name(), 18, "#4b566d"))
	var b := Hud.button((Lang.t("去掉") if on else Lang.t("挂回")) + board_name())
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func():
		Prefs.keep("board_bridge", not on)
		office.rebuild()
		refresh())
	_side.add_child(b)

func _copy() -> Array:
	return office.rooms.map(func(r): return {"id": r["id"], "kind": r["kind"], "name": r["name"], "side": r["side"], "x": r["x"]}.merged({"board": r["board"]} if r.has("board") else {}))

## 这间屋子里的工位：{"free": 空的编号, "names": 有人坐的名字}
func desks_in(r: Dictionary) -> Dictionary:
	var out := {"free": [], "names": []}
	for id in office.stations:
		var st: Station = office.stations[id]
		if not st.temp and office.seating.room_at(Vector2(st.position.x, st.position.z)).get("id", "") == r["id"]:
			if st.occupant == "":
				out["free"].append(id)
			else:
				out["names"].append(st.data.get("name", Lang.t("有人")))
	return out

func _show_room(r: Dictionary) -> void:
	var k: Dictionary = Plan.kinds()[r["kind"]]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	_name = LineEdit.new()
	_name.text = r["name"]
	_name.max_length = 12
	_name.custom_minimum_size.x = 260
	for s in ["normal", "focus"]:
		_name.add_theme_stylebox_override(s, Hud.box("#ffffff", 10, 11))
	_name.add_theme_color_override("font_color", Color("#26324a"))
	_name.add_theme_color_override("caret_color", Color("#26324a"))
	_name.text_submitted.connect(func(_t): rename())
	h.add_child(_name)
	var b := Hud.button(Lang.t("改名"))
	Pad.label(b, Lang.t("改名"), Lang.t("回车"))
	b.pressed.connect(rename)
	h.add_child(b)
	_sure = Hud.button(Lang.t("拆掉这间"))
	_sure.pressed.connect(tear)
	h.add_child(_sure)
	var on := Plan.wants_board(r)                          # 战舰的舱室也能挂（叫“飞船状态”，用户 2026-12-28）
	var bd := Hud.button((Lang.t("去掉") if on else Lang.t("挂一块")) + board_name(), Lang.t("挂在一段实墙上；墙上都是玻璃或窗时，会把一段换成普通墙；哪面墙都挂不下就不挂，会说一声"))
	bd.pressed.connect(func():
		var list := _copy()
		for x in list:
			if x["id"] == r["id"]:
				x["board"] = not on
		if not on and not Plan.expand(office.plan, list)["props"].any(func(q): return q["prop"] == "wall_screen" and q.get("room", "") == r["id"]):
			office.hud.toast(Lang.t("%s里找不到一段能挂%s的墙（门、高家具、工位前面都不挂）") % [r["name"], board_name()], 5.0)
			return
		change.emit(list, []))
	h.add_child(bd)
	var room_gap := Plan.room_slack(office.plan, office.rooms, r)
	for way in ([] if office.plan.has("ring") else [-1, 1]):      # 环形户型的舱室不左右挪，按钮不放
		var far := room_gap.x if way < 0 else room_gap.y
		var m := Hud.button(Lang.t("← 往西靠") if way < 0 else Lang.t("往东靠 →"), Lang.t("挪过去挤掉中间的空隙，里面的工位和人一起挪"))
		m.disabled = far < 0.05
		m.pressed.connect(func(): slide(r["id"], far * way))
		h.add_child(m)
	_side.add_child(h)
	var d := desks_in(r)
	var note := Lang.t("%s，%s。%s。") % [k["name"], _size(k), k["note"]]
	if r["kind"] == "boss":
		_sure.disabled = true
		note += Lang.t("\n这是你自己的房间，不能拆。")
	elif d["names"]:
		_sure.disabled = true
		note += Lang.t("\n%s的工位在这里，先把工位挪走（选上他们搬到别的房间，或者对着工位按 M）才能拆。") % Lang.t("、").join(d["names"])
	elif d["free"]:
		note += Lang.t("\n拆的时候，里面 %d 张空工位一起撤掉。") % d["free"].size()
	_side.add_child(_lab(note, 18, "#4b566d"))
	if d["names"]:
		var all := Hud.button(Lang.t("选上这间的 %d 位") % d["names"].size())
		all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		all.pressed.connect(func(): pick_room(r["id"]))
		_side.add_child(all)

## 选上这间里所有有人的工位
func pick_room(id: String) -> void:
	for d in seated():
		var st: Station = office.stations[d]
		if office.seating.room_at(Vector2(st.position.x, st.position.z)).get("id", "") == id and not d in chosen:
			chosen.append(d)
	refresh()

## 整间房挪 dx 米（沿走廊），里面的工位一起挪
func slide(id: String, dx: float) -> void:
	var r := room(id)
	if r.is_empty() or absf(dx) < 0.05:
		return
	var list := _copy()
	for x in list:
		if x["id"] == id:
			x["x"] = snappedf(x["x"] + dx, 0.01)
	var moved := []
	for d in office.stations:
		var st: Station = office.stations[d]
		if not st.temp and office.seating.room_at(Vector2(st.position.x, st.position.z)).get("id", "") == id:
			moved.append({"id": d, "x": snappedf(st.position.x + dx, 0.001), "z": st.position.z, "rot": snappedf(st.rotation_degrees.y, 0.01)})
	shift.emit(list, moved)

func rename() -> void:
	var n := _name.text.strip_edges()
	var list := _copy()
	for r in list:
		if r["id"] == pick["room"] and n and r["name"] != n:
			r["name"] = n
			change.emit(list, [])

func tear() -> void:
	if not _sure.has_meta("asked"):
		_sure.set_meta("asked", true)
		_sure.text = Lang.t("再点一次就拆")
		return
	var r := room(pick["room"])
	var d := desks_in(r)
	if d["names"].is_empty() and r["kind"] != "boss":
		change.emit(_copy().filter(func(x): return x["id"] != r["id"]), d["free"])


## 俯视图：北在上。鼠标指着哪块，哪块亮起来
class Map extends Control:
	var panel: PlanPanel
	var _over: Dictionary = {}
	var _k := 1.0                  ## 一米画多少像素
	var _o := Vector2.ZERO
	var _press := Vector2(-1, -1)  ## 按下的地方（拖框用）
	var _drag := Rect2()           ## 正在拖的框

	func _ready() -> void:
		mouse_exited.connect(func():
			_over = {}
			queue_redraw())

	func _to(x: float, z: float) -> Vector2:
		return _o + Vector2(x, z) * _k

	func _box(x: float, z: float, w: float, d: float) -> Rect2:
		return Rect2(_to(x, z), Vector2(w, d) * _k)

	func _ring() -> bool:
		return panel.office.plan.has("ring")

	func site_rect(s: Dictionary) -> Rect2:
		if _ring():
			var base: Dictionary = panel.office.plan
			var rc := RingPlan.box(base, s["side"], s["x"], s["x"] + minf(s["room"], 6.0), RingPlan.size(base)["deep"]).grow(-0.25)
			return _box(rc.position.x, rc.position.y, rc.size.x, rc.size.y)
		var z: Array = panel.office.plan["corridor"]["z"]
		var w := minf(s["room"], 4.4)
		var x0: float = float(s["end"]) - w if s.get("west") else float(s["x"])
		return _box(x0 + 0.25, z[0] - 4.25 if s["side"] == "north" else z[1] + 0.25, w - 0.5, 4.0)

	func room_rect(r: Dictionary) -> Rect2:
		if _ring():
			var rc := RingPlan.box(panel.office.plan, r["side"], r["x"], r["x"] + Plan.width(r), Plan.depth(r))
			return _box(rc.position.x, rc.position.y, rc.size.x, rc.size.y)
		var z: Array = panel.office.plan["corridor"]["z"]
		var d := Plan.depth(r)
		return _box(r["x"], z[0] - d if r["side"] == "north" else z[1], Plan.width(r), d)

	func _fit() -> void:
		if _ring():                                    # 环形：整艘船放进来，四边各留一圈舱室的位置
			var s := RingPlan.size(panel.office.plan)
			var half: float = s["c"] + s["deep"] + 0.6
			_k = minf(size.x, size.y) / (half * 2.0)
			_o = size / 2.0
			return
		var base: Dictionary = panel.office.plan
		var s := Plan.span(base, panel.office.rooms)
		var z: Array = base["corridor"]["z"]
		var north := 4.4
		var south := 4.4
		for r in panel.office.rooms:
			if r["side"] == "north":
				north = maxf(north, Plan.depth(r))
			else:
				south = maxf(south, Plan.depth(r))
		var w := s.y - s.x + 9.0                              # 两头留出“往外接”的那一块
		var h: float = z[1] - z[0] + north + south + 0.6
		_k = minf(size.x / w, size.y / h)
		_o = Vector2((size.x - w * _k) / 2.0 - (s.x - 2.0) * _k, (size.y - h * _k) / 2.0 - (z[0] - north - 0.3) * _k)

	func _at(p: Vector2) -> Dictionary:
		for id in panel.seated():                       # 有人的工位：点了是选人
			var st: Station = panel.office.stations[id]
			if p.distance_to(_to(st.position.x, st.position.z)) < maxf(0.8 * _k, 9.0):
				return {"desk": id}
		for r in panel.office.rooms:
			if room_rect(r).has_point(p):
				return {"room": r["id"]}
		for s in Plan.sites(panel.office.plan, panel.office.rooms):
			if site_rect(s).has_point(p):
				return {"site": s}
		if _ring() and Geometry2D.is_point_in_polygon(p, _poly(RingPlan.octagon(RingPlan.size(panel.office.plan)["a"]))):
			return {"bridge": true}                              # 舰桥：不能拆，只能去掉 / 挂上“飞船状态”
		return {}

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			if _press.x >= 0 and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) and (_drag.has_area() or ev.position.distance_to(_press) > 8.0):
				_drag = Rect2(_press, Vector2.ZERO).expand(ev.position)      # 按住拖：框选
				queue_redraw()
				return
			var now := _at(ev.position)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if now else Control.CURSOR_ARROW
			if now != _over:
				_over = now
				queue_redraw()
		elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_press = ev.position
				_drag = Rect2()
				return
			var box := _drag
			_press = Vector2(-1, -1)
			_drag = Rect2()
			if box.has_area():
				panel.grab(box)
			else:
				panel.choose(_at(ev.position))
			queue_redraw()

	## 选中的工位描一圈橙色，正在拖的框画虚线
	func _marks() -> void:
		var orange := Color("#e8703c")
		for id in panel.chosen:
			if panel.office.stations.has(id):
				var st: Station = panel.office.stations[id]
				var c := _to(st.position.x, st.position.z)
				draw_circle(c, maxf(0.75 * _k, 8.0), Color(orange, 0.28))
				draw_arc(c, maxf(0.75 * _k, 8.0), 0, TAU, 28, orange, 3.0)
		if _drag.has_area():
			draw_rect(_drag, Color(orange, 0.12))
			for e in [[_drag.position, _drag.position + Vector2(_drag.size.x, 0)], [_drag.position + Vector2(_drag.size.x, 0), _drag.end], [_drag.end, _drag.position + Vector2(0, _drag.size.y)], [_drag.position + Vector2(0, _drag.size.y), _drag.position]]:
				draw_dashed_line(e[0], e[1], orange, 2.0, 6.0)

	func _write(r: Rect2, t: String, sz: int, c: Color, up := 0.0) -> void:
		var f := ScreenView.FONT
		while sz > 9 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > r.size.x - 6:
			sz -= 1
		var at := Vector2(r.position.x, r.get_center().y + sz * 0.36 - up)
		draw_string_outline(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, sz, 5, Color(1, 1, 1, 0.55))
		draw_string(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, sz, c)

	func _poly(pts: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in pts:
			out.append(_to(p.x, p.y))
		return out

	## 环形户型（星际战舰）：舰桥、环形走廊、气闸是固定的，外圈四条边上是舱室和能盖的空位
	func _draw_ring() -> void:
		var office: Node3D = panel.office
		var base: Dictionary = office.plan
		var ink := Color("#26324a")
		draw_style_box(Hud.box("#1d2638", 14, 0), Rect2(Vector2.ZERO, size))
		var s := RingPlan.size(base)
		var hall := _poly(RingPlan.hull(base))
		draw_colored_polygon(hall, Color("#dfe5ee"))
		draw_polyline(hall + PackedVector2Array([hall[0]]), ink, 2.0)
		var oct := _poly(RingPlan.octagon(s["a"]))
		var bk: Dictionary = Plan.kinds().get("ship_bridge", {})
		draw_colored_polygon(oct, Color(bk.get("map", "#AFC3DA")))
		draw_polyline(oct + PackedVector2Array([oct[0]]), ink, 2.0)
		_write(Rect2(_to(-s["a"], -1.0), Vector2(s["a"] * 2.0, 2.0) * _k), bk.get("name", Lang.t("舰桥")), 17, ink)
		var g: Dictionary = base["gate"]
		var gk: Dictionary = Plan.kinds()[g["kind"]]
		var gr := RingPlan.box(base, g["side"], g["x"], g["x"] + float(gk["w"]), float(gk["d"]))
		var gb := _box(gr.position.x, gr.position.y, gr.size.x, gr.size.y)
		draw_rect(gb, Color(gk.get("map", "#D8C7A6")))
		draw_rect(gb, ink, false, 2.0)
		_write(gb, Lang.t("%s · 大门") % gk["name"], 14, ink)
		for r in office.rooms:
			var b := room_rect(r)
			var on: bool = panel.pick.get("room", "") == r["id"]
			var c := Color(Plan.kinds()[r["kind"]].get("map", "#e6e0cf"))
			draw_rect(b, c.lightened(0.25) if _over.get("room", "") == r["id"] else c)
			draw_rect(b, Color("#e8703c") if on else ink, false, 4.0 if on else 2.0)
		for o in office.layout["openings"]:              # 门：开在哪面墙上就顺着那面墙画
			if o["type"] in ["door", "reserved"]:
				var flat: bool = absf(o["z"]) >= absf(o["x"])
				var dir := Vector2(1, 0) if flat else Vector2(0, 1)
				if o.has("along"):                           # 斜墙上的门（舰桥四个斜角）
					dir = Vector2(float(o["along"][0]), float(o["along"][1]))
				var h: Vector2 = dir * float(o["w"]) / 2.0
				draw_line(_to(o["x"] - h.x, o["z"] - h.y), _to(o["x"] + h.x, o["z"] + h.y), Color("#F3E3C6") if o["type"] == "door" else Color("#e8703c"), 4.0)
		for id in office.stations:
			var st: Station = office.stations[id]
			if st.temp:
				continue
			draw_set_transform(_to(st.position.x, st.position.z), -st.rotation.y)
			var w := (2.0 if st.big else 1.6) * _k
			draw_rect(Rect2(-w / 2.0, -0.4 * _k, w, 0.8 * _k), Color.WHITE if st.occupant == "" else st._dep)
			draw_rect(Rect2(-w / 2.0, -0.4 * _k, w, 0.8 * _k), Color(ink, 0.7), false, 1.0)
			draw_set_transform(Vector2.ZERO)
		for r in office.rooms:
			_write(room_rect(r), Lang.named(r["name"]), 15, ink)
		for t in Plan.sites(base, office.rooms):
			var b := site_rect(t)
			var on: bool = panel.pick.has("site") and panel.pick["site"]["side"] == t["side"] and panel.pick["site"]["x"] == t["x"]
			var over: bool = _over.has("site") and _over["site"]["side"] == t["side"] and _over["site"]["x"] == t["x"]
			draw_rect(b, Color(1, 1, 1, 0.75 if on or over else 0.25))
			for e in [[b.position, b.position + Vector2(b.size.x, 0)], [b.position + Vector2(b.size.x, 0), b.end], [b.end, b.position + Vector2(0, b.size.y)], [b.position + Vector2(0, b.size.y), b.position]]:
				draw_dashed_line(e[0], e[1], Color("#e8703c"), 3.0 if on else 2.0, 7.0)
			_write(b, Lang.t("＋"), 30, Color("#e8703c"), 8.0)
			_write(b, Lang.t("盖新舱室"), 13, Color("#c2562a"), -18.0)
		var p: Vector3 = office.player.position
		var me := _to(p.x, p.z)
		draw_circle(me, 6.0, Color("#e8703c"))
		draw_arc(me, 6.0, 0, TAU, 24, Color.WHITE, 2.0)
		_marks()

	func _draw() -> void:
		_fit()
		if _ring():
			_draw_ring()
			return
		var office: Node3D = panel.office
		var base: Dictionary = office.plan
		var ink := Color("#26324a")
		draw_style_box(Hud.box("#cfe6b8", 14, 0), Rect2(Vector2.ZERO, size))
		var s := Plan.span(base, office.rooms)
		var z: Array = base["corridor"]["z"]
		var hall := _box(s.x, z[0], s.y - s.x, z[1] - z[0])
		draw_rect(hall, Color("#F3E3C6"))
		draw_rect(hall, ink, false, 2.0)
		_write(hall, Lang.t("走廊"), 15, Color("#9a8a68"))
		var gate: Dictionary = base["gate"]
		var g := _box(gate["x"][0], z[1] if gate["side"] == "south" else z[0] - 1.2, gate["x"][1] - gate["x"][0], 1.2)
		_write(g, Lang.t("▲ 大门"), 14, ink)
		for r in office.rooms:
			var b := room_rect(r)
			var on: bool = panel.pick.get("room", "") == r["id"]
			var c := Color(Plan.kinds()[r["kind"]].get("map", "#e6e0cf"))
			draw_rect(b, c.lightened(0.25) if _over.get("room", "") == r["id"] else c)
			draw_rect(b, Color("#e8703c") if on else ink, false, 4.0 if on else 2.0)
		for r in office.layout["rooms"]:                 # 门
			for o in office.layout["openings"]:
				if o["type"] == "door" and r["id"] != "corridor" and (absf(o["z"] - z[0]) < 0.01 or absf(o["z"] - z[1]) < 0.01):
					draw_line(_to(o["x"] - o["w"] / 2.0, o["z"]), _to(o["x"] + o["w"] / 2.0, o["z"]), Color("#F3E3C6"), 4.0)
			break
		for o in office.layout["openings"]:              # 两间房之间的门
			if o.get("link"):
				draw_line(_to(o["x"], o["z"] - o["w"] / 2.0), _to(o["x"], o["z"] + o["w"] / 2.0), Color("#F3E3C6"), 4.0)
		for id in office.stations:
			var st: Station = office.stations[id]
			if st.temp:
				continue
			draw_set_transform(_to(st.position.x, st.position.z), -st.rotation.y)
			var w := (2.0 if st.big else 1.6) * _k
			draw_rect(Rect2(-w / 2.0, -0.4 * _k, w, 0.8 * _k), Color.WHITE if st.occupant == "" else st._dep)
			draw_rect(Rect2(-w / 2.0, -0.4 * _k, w, 0.8 * _k), Color(ink, 0.7), false, 1.0)
			draw_set_transform(Vector2.ZERO)
		for r in office.rooms:
			_write(room_rect(r), Lang.named(r["name"]), 15, ink)
		for t in Plan.sites(base, office.rooms):
			var b := site_rect(t)
			var on: bool = panel.pick.has("site") and panel.pick["site"]["side"] == t["side"] and panel.pick["site"]["x"] == t["x"]
			var over: bool = _over.has("site") and _over["site"]["side"] == t["side"] and _over["site"]["x"] == t["x"]
			draw_rect(b, Color(1, 1, 1, 0.75 if on or over else 0.4))
			for e in [[b.position, b.position + Vector2(b.size.x, 0)], [b.position + Vector2(b.size.x, 0), b.end], [b.end, b.position + Vector2(0, b.size.y)], [b.position + Vector2(0, b.size.y), b.position]]:
				draw_dashed_line(e[0], e[1], Color("#e8703c"), 3.0 if on else 2.0, 7.0)
			_write(b, Lang.t("＋"), 30, Color("#e8703c"), 8.0)
			_write(b, Lang.t("盖新房间"), 13, Color("#c2562a"), -18.0)
		var p: Vector3 = office.player.position
		var me := _to(p.x, p.z)
		draw_circle(me, 6.0, Color("#e8703c"))
		draw_arc(me, 6.0, 0, TAU, 24, Color.WHITE, 2.0)
		_marks()
