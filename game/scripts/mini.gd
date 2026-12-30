class_name MiniView
extends Control
## 极简模式：不画办公室，只留左边一列——员工名单和几个菜单。点一位，右边打开和 ta 说话的那个面板。
## 在设置（O）里切换，存在 Prefs 的 mini。
signal pick(id: String)            ## 点了一位员工
signal menu(what: String)          ## hire / grants / mood
const WIDE := 340.0                ## 左边这一列多宽；对话面板从它右边开始
var office: Node3D
var _list := VBoxContainer.new()
var _status := Hud.label("", 15, "#4b566d")
var _empty := Hud.label(Lang.t("从左边选一位员工"), 20, "#6b7488")
var _sign := ""                    ## 名单上次长什么样；没变就不重画
var _tick := 0.0
var current := ""                  ## 正在和谁说话（高亮）

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP           # 点到这里的不会落到 3D 里去
	var bg := Panel.new()
	bg.add_theme_stylebox_override("panel", Hud.box("#ebe6d8", 0, 0))
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", Hud.box("#f7f4ea", 0, 18))
	side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	side.offset_right = WIDE
	add_child(side)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	side.add_child(v)
	v.add_child(Hud.label(Lang.t("动物工友会"), 24))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for m in [["hire", Lang.t("招人 N"), Lang.t("招新人、请回以前的对话、叫回下班的员工")], ["grants", Lang.t("许可 P"), Lang.t("以后都允许的那些")], ["mood", Lang.t("设置 O"), Lang.t("声音、画质；也能换回办公室")]]:
		var b := Hud.button(m[1], m[2])
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func(): menu.emit(m[0]))
		row.add_child(b)
	v.add_child(row)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	v.add_child(HSeparator.new())
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	sc.add_child(_list)
	v.add_child(sc)
	var keys := Hud.label("", 14, "#8a93a6")         # 键名跟着设备、系统换（Pad.key：手柄写手柄键，Mac 上 F11 写成 ⌃⌘F）
	var fill := func(): keys.text = _keyline([["N", Lang.t("招人")], ["P", Lang.t("许可")], ["O", Lang.t("设置")], ["H", Lang.t("请示")]]) + "
" + _keyline([["Esc", Lang.t("关掉对话")], ["F11", Lang.t("全屏")]])
	fill.call()
	Pad.watch(fill)
	v.add_child(keys)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_empty.custom_minimum_size.x = 560
	_empty.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_empty.grow_vertical = Control.GROW_DIRECTION_BOTH
	_empty.position.x += WIDE / 2.0
	add_child(_empty)

## 一个词说 ta 现在怎样，和要不要你管
static func doing(e: Dictionary, budgets: Dictionary) -> String:
	if Hud.offsite(e) and not e.get("status", "") in ["working", "waiting", "done", "error"] and not Board.asks(e):      # 不在楼里、手上没活：下班了（在干活的照常显示在忙、举手）
		return Lang.t("下班了")
	if Board.asks(e):
		return Lang.t("✋ 举手等你")
	if e.get("kind") == "bg":
		return Lang.t("⏳ 等结果")
	match String(e.get("status", "")):
		"working": return Lang.t("在忙")
		"done": return Lang.t("交付了")
		"error": return Lang.t("出错了")
	return Lang.t("💤 额度用完，休息") if Hud.out(budgets.get(Hud.purse(e), {})) else Lang.t("空闲")

## 排在名单里的先后：举手等你 → 交付了、出错了 → 在忙（含等结果）→ 空闲 → 额度用完休息 → 下班
static func rank(e: Dictionary, budgets: Dictionary) -> int:
	var s := doing(e, budgets)
	if Lang.t("举手") in s:
		return 0
	if s == Lang.t("交付了") or s == Lang.t("出错了"):
		return 1
	if s == Lang.t("在忙") or Lang.t("等结果") in s:
		return 2
	if s == Lang.t("空闲"):
		return 3
	return 4 if s.begins_with("💤") else 5

func refresh(force := false) -> void:
	if not visible or office == null:
		return
	_status.text = office.hud._status.text
	var people: Array = office.staff.values()
	people.sort_custom(func(a, b): return [rank(a, office.budgets), String(a["name"])] < [rank(b, office.budgets), String(b["name"])])      # 要你管的、在忙的排前面（用户 2026-12-28）
	var sign := str(people.map(func(e): return [e["id"], e["name"], doing(e, office.budgets), String(e.get("task", "")).left(40), e.get("subs", []).size()])) + current
	if sign == _sign and not force:
		return
	_sign = sign
	for c in _list.get_children():
		c.queue_free()
	if people.is_empty():
		_list.add_child(Hud.label(Lang.t("还没有员工。按 %s 招一位。") % Pad.key("N"), 16, "#6b7488"))
	for e in people:
		_list.add_child(_row(e))
	_empty.visible = not office.hud.is_open()

func _row(e: Dictionary) -> Button:
	var d: Dictionary = office.deps.get(e.get("department", ""), {})
	var state := doing(e, office.budgets)
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.custom_minimum_size = Vector2(WIDE - 40, 62)
	var subs: int = e.get("subs", []).filter(func(s): return not s.get("colleague", false) and s.get("status") == "working").size()
	var task := String(e.get("task", "")).replace("\n", " ")
	b.text = Lang.t("●  %s　%s　%s\n     %s") % [e["name"], String(d.get("name", "")), state, (task.left(26) + ("…" if task.length() > 26 else "")) if task else Hud.post(e)]
	if subs:
		b.text += Lang.t("　带着 %d 个帮手") % subs
	b.tooltip_text = task if task else String(e.get("from", ""))
	var on: bool = e["id"] == current
	var base := "#26324a" if on else "#ffffff" if e.get("presence", "here") == "here" else "#efeadb"
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, Hud.box({"normal": base, "hover": "#33456b" if on else "#f3e6d4", "pressed": "#26324a"}[st], 10, 10))
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, Color.WHITE if on or st == "font_pressed_color" else Color("#26324a") if e.get("presence", "here") == "here" else Color("#8a93a6"))
	b.add_theme_font_size_override("font_size", 16)
	var dot := Label.new()                               # 各家的颜色：盖在按钮开头那个点上
	dot.text = "●"
	dot.add_theme_color_override("font_color", Color(d.get("color", "#6b7488")))
	dot.add_theme_font_size_override("font_size", 16)
	dot.position = Vector2(10, 8)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(dot)
	if Lang.t("举手") in state or state == Lang.t("交付了"):
		b.add_theme_color_override("font_color", Color("#c2562a") if not on else Color.WHITE)
	b.pressed.connect(func(): pick.emit(e["id"]))
	return b

func _process(dt: float) -> void:
	if not visible:
		return
	_tick += dt
	if _tick > 0.5:
		_tick = 0.0
		refresh()

## 一行按键说明：“N 招人　P 许可……”，手柄上没有的键不写
static func _keyline(pairs: Array) -> String:
	return "　".join(pairs.filter(func(x): return Pad.key(x[0]) != "").map(func(x): return "%s %s" % [Pad.key(x[0]), x[1]]))
