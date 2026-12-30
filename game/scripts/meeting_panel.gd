class_name MeetingPanel
extends PanelContainer
## 会议面板：上面点名字叫人来或请回去，中间是每位的实时屏幕，下面一句话说给选中的几位。
signal left                        ## 关掉
signal look(st: Station, e: Dictionary)      ## 细看其中一位
var office: Node3D
var _names := HFlowContainer.new()
var _grid := GridContainer.new()
var _empty := Label.new()
var _entry := Entry.new()
var _send := Button.new()
var _over := Button.new()
var _go := Button.new()
var _skip: Dictionary = {}         ## 这句话不说给谁；默认都说
var _tiles: Dictionary = {}        ## 员工编号 -> {"box", "name", "words", "view"}
var _who: Array = []               ## 名字那一排现在有谁
const COLS := 4

func _lab(sz: int, c: String) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(c))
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
	var t := _lab(28, "#26324a")
	t.text = Lang.t("会议室")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	_go = Hud.button(Lang.t("去会议室"), Lang.t("直接站到会议桌中间"))
	_go.pressed.connect(func():
		left.emit()
		office.go_to_meeting())
	top.add_child(_go)
	_over = Hud.button(Lang.t("散会"), Lang.t("大家各回各的工位"))
	_over.pressed.connect(func():
		office.meeting.end()
		refresh())
	top.add_child(_over)
	var x := Hud.button(Lang.t("离开"))
	Pad.label(x, Lang.t("离开"), "Esc")
	x.pressed.connect(func(): left.emit())
	top.add_child(x)
	v.add_child(top)
	_names.add_theme_constant_override("h_separation", 8)
	_names.add_theme_constant_override("v_separation", 8)
	v.add_child(_names)
	var mid := ScrollContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pad := VBoxContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	pad.add_child(_grid)
	_empty = _lab(20, "#6b7488")
	_empty.text = Lang.t("点上面的名字，叫 ta 来开会")
	pad.add_child(_empty)
	mid.add_child(pad)
	v.add_child(mid)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in ["normal", "focus"]:
		_entry.add_theme_stylebox_override(s, Hud.box("#ffffff", 10, 12))
	_entry.add_theme_color_override("font_color", Color("#26324a"))
	_entry.add_theme_color_override("font_placeholder_color", Color("#9aa3b5"))
	_entry.add_theme_color_override("caret_color", Color("#26324a"))
	_entry.sent.connect(func(_t): _say())
	bar.add_child(_entry)
	_send = Hud.button("")
	_send.pressed.connect(_say)
	_send.size_flags_vertical = Control.SIZE_SHRINK_END
	for s in ["normal", "hover"]:
		_send.add_theme_stylebox_override(s, Hud.box({"normal": "#e8703c", "hover": "#d9622f"}[s], 10, 11))
	for s in ["font_color", "font_hover_color"]:
		_send.add_theme_color_override(s, Color.WHITE)
	bar.add_child(_send)
	v.add_child(bar)
	var note := _lab(15, "#8a8f9c")
	note.visible = false                                 # 解释不要了（用户 2026-12-29）
	v.add_child(note)

func open() -> void:
	visible = true
	_who = []
	refresh()
	_entry.grab_focus.call_deferred()

func close() -> void:
	if not visible:
		return
	visible = false
	for id in _tiles:
		_glance(id, false)

func _glance(id: String, on: bool) -> void:
	var st: Station = office._at(id)
	if st:
		st.glance = on

## 选中的这几位
func to() -> Array:
	return office.meeting.list().filter(func(id): return not _skip.has(id))

func _say() -> void:
	var text := _entry.text.strip_edges()
	var ids := to()
	if text == "" or ids.is_empty():
		return
	var r: Array = office.meeting.say(text, ids)
	if r[0]:
		_entry.clear()
	office.hud.toast((Lang.t("说给了 %d 位") % r[0] if r[0] else Lang.t("没有说出去")) + (Lang.t("；%s 在忙，做完手上的就看") % Lang.t("、").join(r[1]) if r[1] else ""), 4.0)

func refresh() -> void:
	if not visible:
		return
	var m: Meeting = office.meeting
	var here: Array = office.staff.values().filter(func(e): return e.get("presence", "here") == "here")
	if here.map(func(e): return e["id"]) != _who:
		_who = here.map(func(e): return e["id"])
		for c in _names.get_children():
			c.free()
		for e in here:
			var b := Hud.button("")
			b.toggle_mode = true
			b.set_meta("id", e["id"])
			b.pressed.connect(_call.bind(e["id"], b))
			_names.add_child(b)
	var ids := m.list()
	for b in _names.get_children():
		var e: Dictionary = office.staff[b.get_meta("id")]
		b.set_pressed_no_signal(e["id"] in ids)
		b.text = "%s · %s" % [e["name"], Lang.t(ScreenView.NAMES.get(e["kind"], "空闲")) if e["status"] != "idle" else Lang.t("空闲")]
		b.tooltip_text = Lang.t("请 ta 回工位") if e["id"] in ids else Lang.t("叫 ta 来开会")
	for id in _tiles.keys():
		if not id in ids:
			_glance(id, false)
			_tiles[id]["box"].queue_free()
			_tiles.erase(id)
	for id in ids:
		if not _tiles.has(id):
			_tiles[id] = _tile(id)
		_fill(id)
	for i in ids.size():
		_grid.move_child(_tiles[ids[i]]["box"], i)
	_grid.columns = clampi(ids.size(), 2, COLS)      # 人少就放大
	for id in ids:
		_tiles[id]["view"].custom_minimum_size.y = {2: 390, 3: 262}.get(_grid.columns, 195 if ids.size() <= COLS else 150)
	_empty.visible = ids.is_empty()
	_over.disabled = ids.is_empty()
	var n := to().size()
	_send.text = Lang.t("说给 %d 位") % n
	_send.disabled = n == 0
	_entry.placeholder_text = Lang.t("对大家说一句话，回车发送") if n == ids.size() else Lang.t("只说给选中的 %d 位，回车发送") % n

func _call(id: String, b: Button) -> void:
	if b.button_pressed:
		var no: String = office.meeting.summon(id)
		_skip.erase(id)
		if no:
			office.hud.toast(no)
	else:
		office.meeting.release(id)
	refresh()
	_entry.grab_focus()

func _tile(id: String) -> Dictionary:
	var st: Station = office._at(id)
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := WorkView.new()
	view.custom_minimum_size = Vector2(200, 170)
	view.clip_contents = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.put({}, 0, st.texture())
	v.add_child(view)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := _lab(18, "#26324a")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(n)
	var b := Hud.button(Lang.t("细看"))
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(func(): look.emit(office._at(id), office.staff[id]))
	row.add_child(b)
	v.add_child(row)
	var w := _lab(15, "#4b566d")
	w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w.max_lines_visible = 3
	w.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	w.custom_minimum_size.y = 66
	w.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	v.add_child(w)
	p.add_child(v)
	p.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _skip.has(id):
				_skip.erase(id)
			else:
				_skip[id] = true
			refresh())
	_grid.add_child(p)
	_glance(id, true)
	return {"box": p, "name": n, "words": w, "view": view}

func _fill(id: String) -> void:
	var t: Dictionary = _tiles[id]
	var e: Dictionary = office.staff[id]
	var s := Hud.box("#ffffff" if not _skip.has(id) else "#ece7d8", 12, 10)
	s.set_border_width_all(3)
	s.border_color = Color("#e8703c") if not _skip.has(id) else Color("#ece7d8")
	t["box"].add_theme_stylebox_override("panel", s)
	t["name"].text = "%s%s" % [e["name"], "" if office.meeting.there(id) else Lang.t("（在路上）")]
	t["words"].text = office.meeting.words(e)
	t["view"].modulate.a = 1.0 if not _skip.has(id) else 0.55

func _process(_dt: float) -> void:
	if visible and _tiles.keys().any(func(id): return Lang.t("在路上") in _tiles[id]["name"].text and office.meeting.there(id)):
		refresh()
