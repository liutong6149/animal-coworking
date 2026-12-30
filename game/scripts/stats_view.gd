class_name StatsView
extends VBoxContainer
## 设置里的“统计”页：今天老板说了几句、跟几位员工说过话、员工面板开着多久（工作时长）；
## 一个月历，每天一格，颜色越深说得越多，点一天看那天的三个数；最后是开关（Prefs 的 stats，关了不计，以前的记录还在）。
## 数据在后台名册（_stats，存档会带上）：显示时发 {type: "stats"}，后台回
## {type: "stats", on, today: "2026-12-28", days: {"2026-12-28": {messages, sessions: [员工 id], seconds}}}
## 只有数字和员工 id，没有说了什么。
signal toggled(on: bool)
const WEEK := ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
const EMPTY := "#f1ece0"
const FULL := "#4a6fa8"
var days: Dictionary = {}
var today := ""
var month := Vector2i.ZERO          ## 正在看哪个月 (年, 月)
var picked := ""                    ## 点中的那天
var _nums: Array[Label] = []        ## 今天的三个数
var _title: Label
var _grid: GridContainer
var _next: Button
var _detail: Label
var _note: Label
var _switch: Array[Button] = []
var cells: Dictionary = {}          ## 日期 -> 那一格（测试看）

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_build()
	if not Link.stats.is_connected(got):
		Link.stats.connect(got)
	visibility_changed.connect(func(): if is_visible_in_tree(): ask())
	got({"today": local_today(), "days": {}, "on": WorkClock.on()})
	ask()

## 向后台要一次最新的数（先让计时器把攒着的秒数发出去）
func ask() -> void:
	if WorkClock.current:
		WorkClock.current.flush()
	if Link.online:                                  # 没连上就不发（发了会弹“后台没有连上”）
		Link.send({"type": "stats"})
	_note.text = "" if Link.online else Lang.t("后台没连上：连上以后才看得到记录")

static func local_today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]

## 时长：不到一分钟写秒，一小时以内写分钟，再多写几小时几分
static func span(s: float) -> String:
	var n := int(s)
	if n < 60:
		return Lang.t("%d 秒") % n
	if n < 3600:
		return Lang.t("%d 分钟") % (n / 60)
	return Lang.t("%d 小时 %d 分") % [n / 3600, (n % 3600) / 60]

## 格子里放得下的短写法
static func short(s: float) -> String:
	var n := int(s)
	if n < 60:
		return ""
	if n < 3600:
		return Lang.t("%d 分") % (n / 60)
	return Lang.t("%.1f 时") % (n / 3600.0)

func _build() -> void:
	add_child(Hud.label(Lang.t("今天"), 16, "#6b7488"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for cap in [Lang.t("对话条数"), Lang.t("对话的员工"), Lang.t("工作时长")]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Hud.box("#ebe5d5", 12, 10))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		var n := Hud.label("0", 24, "#26324a")
		v.add_child(n)
		v.add_child(Hud.label(cap, 13, "#6b7488"))
		p.add_child(v)
		row.add_child(p)
		_nums.append(n)
	add_child(row)
	# 月历：上一月、几年几月、下一月、回到本月
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var prev := Hud.button("‹", Lang.t("上个月"))
	prev.pressed.connect(func(): turn(-1))
	_title = Hud.label("", 18, "#26324a")
	_title.custom_minimum_size.x = 150
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next = Hud.button("›", Lang.t("下个月"))
	_next.pressed.connect(func(): turn(1))
	var back := Hud.button(Lang.t("回到本月"))
	back.pressed.connect(func():
		month = _ym(today)
		picked = today
		refresh())
	for c in [prev, _title, _next, back]:
		head.add_child(c)
	add_child(head)
	_grid = GridContainer.new()
	_grid.columns = 7
	_grid.add_theme_constant_override("h_separation", 5)
	_grid.add_theme_constant_override("v_separation", 4)
	add_child(_grid)
	_detail = Hud.label("", 16, "#26324a")
	add_child(_detail)
	# 开关
	var sw := HBoxContainer.new()
	sw.add_theme_constant_override("separation", 8)
	var cap := Hud.label(Lang.t("记录"), 16, "#6b7488")
	cap.custom_minimum_size.x = 72
	sw.add_child(cap)
	for x in [[Lang.t("开"), true], [Lang.t("关"), false]]:
		var b := Hud.button(x[0], Lang.t("关掉以后不再计数，以前的记录还在"))
		b.toggle_mode = true
		b.pressed.connect(func(): set_on(x[1]))
		sw.add_child(b)
		_switch.append(b)
	_note = Hud.label("", 14, "#8a8473")
	sw.add_child(_note)
	add_child(sw)
	add_child(Hud.label("", 12, "#8a8473"))
	(get_child(get_child_count() - 1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func set_on(on: bool) -> void:
	Prefs.keep("stats", on)
	Link.send({"type": "prefs", "prefs": Prefs.all()})      # 后台从设置里知道开没开
	if not on and WorkClock.current:
		WorkClock.current.got = 0.0
	toggled.emit(on)
	refresh()

func got(m: Dictionary) -> void:
	days = m.get("days", {}) if m.get("days") is Dictionary else {}
	today = String(m.get("today", local_today()))
	if month == Vector2i.ZERO:
		month = _ym(today)
	if picked == "":
		picked = today
	refresh()

func turn(by: int) -> void:
	var y := month.x
	var mo := month.y + by
	if mo < 1:
		mo = 12
		y -= 1
	elif mo > 12:
		mo = 1
		y += 1
	month = Vector2i(y, mo)
	refresh()

static func _ym(day: String) -> Vector2i:
	var p := day.split("-")
	return Vector2i(int(p[0]), int(p[1])) if p.size() >= 2 else Vector2i(2026, 1)

func _one(day: String) -> Dictionary:
	var d = days.get(day, {})
	return d if d is Dictionary else {}

func refresh() -> void:
	var on := WorkClock.on()
	for b in _switch:
		b.set_pressed_no_signal((b == _switch[0]) == on)
	if Link.online:
		_note.text = "" if on else Lang.t("关着：不计数，以前的记录还在")
	var t := _one(today)
	_nums[0].text = str(int(t.get("messages", 0)))
	_nums[1].text = str((t.get("sessions", []) as Array).size() if t.get("sessions") is Array else 0)
	_nums[2].text = span(float(t.get("seconds", 0)))
	_title.text = Lang.t("%d 年 %d 月") % [month.x, month.y]
	_next.disabled = month >= _ym(today)
	for c in _grid.get_children():
		c.queue_free()
		_grid.remove_child(c)
	cells.clear()
	for w in WEEK:
		var l := Hud.label(Lang.t(w), 13, "#8a8473")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 76
		_grid.add_child(l)
	var first := Time.get_unix_time_from_datetime_dict({"year": month.x, "month": month.y, "day": 1, "hour": 12})
	var lead := (int(Time.get_datetime_dict_from_unix_time(first)["weekday"]) + 6) % 7      # 周一排第一
	var count := 31
	while count > 28 and int(Time.get_datetime_dict_from_unix_time(first + (count - 1) * 86400)["month"]) != month.y:
		count -= 1
	var top := 1
	for n in range(1, count + 1):
		top = maxi(top, int(_one("%04d-%02d-%02d" % [month.x, month.y, n]).get("messages", 0)))
	for i in lead:
		_grid.add_child(Control.new())
	for n in range(1, count + 1):
		var day := "%04d-%02d-%02d" % [month.x, month.y, n]
		var d := _one(day)
		var msgs := int(d.get("messages", 0))
		var secs := float(d.get("seconds", 0))
		var k := 0.0 if msgs == 0 and secs < 60 else 0.18 + 0.82 * clampf(float(msgs) / top, 0.0, 1.0)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(76, 44)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.text = str(n) + ("\n" + Lang.t("%d 条") % msgs if msgs > 0 else "")      # 格子里只写几号和条数；时长在悬停提示和下面那行里
		if msgs > 0 or secs >= 60:
			b.tooltip_text = Lang.t("对话 %d 条，跟 %d 位员工，工作 %s") % [msgs, (d.get("sessions", []) as Array).size() if d.get("sessions") is Array else 0, span(secs)]
		b.add_theme_font_size_override("font_size", 12)
		var col := Color(EMPTY).lerp(Color(FULL), k)
		var ink := Color.WHITE if k > 0.55 else Color("#26324a")
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var s := Hud.box((col.darkened(0.08) if st.begins_with("hover") else col).to_html(false), 7, 4)
			if day == picked:
				s.border_color = Color("#e07a3a")
				s.set_border_width_all(3)
			elif day == today:
				s.border_color = Color("#26324a")
				s.set_border_width_all(2)
			b.add_theme_stylebox_override(st, s)
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(st, ink)
		b.disabled = day > today
		b.pressed.connect(func():
			picked = day
			refresh())
		_grid.add_child(b)
		cells[day] = b
	var p := _one(picked)
	var pd := picked.split("-")
	if pd.size() == 3:
		if p.is_empty():
			_detail.text = Lang.t("%d 月 %d 日：没有记录") % [int(pd[1]), int(pd[2])]
		else:
			_detail.text = Lang.t("%d 月 %d 日：对话 %d 条，跟 %d 位员工，工作 %s") % [int(pd[1]), int(pd[2]), int(p.get("messages", 0)), (p.get("sessions", []) as Array).size() if p.get("sessions") is Array else 0, span(float(p.get("seconds", 0)))]
