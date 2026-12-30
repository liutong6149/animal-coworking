class_name HirePanel
extends PanelContainer
## 人事面板：招新人 / 请回以前的对话 / 叫回下班的员工。默认全部随机，直接回车就能去选工位。
signal confirmed(who: Dictionary, auto: bool)      ## auto：工位由系统安排
signal cancelled
signal want_history(again: bool)  ## again：点了刷新，上次没连上的远程电脑也再试
signal read(m: Dictionary)         ## 看别处（远程电脑、WSL、另一个文件夹）这段对话的记录
signal sync_picked(on: bool)      ## 退出时要不要把新内容接回原对话
signal want_models(department: String)
signal recall(id: String)
signal dismiss(id: String)
signal talk(id: String)            ## 在岗员工：叫 ta 过来说话
signal restyle(id: String)         ## 在岗员工：换个样子
signal tool_path(department: String, path: String)      ## 没找到的那家：玩家自己选了程序文件
signal tools_rescan                ## 刚装好：重新找一遍（不用重开游戏）
var office: Node3D
var looks: Array[String] = []:
	set(v):
		looks = v
		_looks.looks = v
var deps: Dictionary = {}
var mock := false
var who: Dictionary = {}
var tab := "new"
var vendor := ""                   ## 以前的对话只看哪一家；空的是全部
var _reload: Button
var _vendors := HFlowContainer.new()
var far := FarBox.new()            ## 在哪里找对话：这台电脑的几处、远程电脑
var spots: Array = []              ## 能去上班的别处（远程电脑、WSL）的名字
var far_tools := {}                ## 那几处各装了哪几家：名字 → {claude, codex, gemini, opencode}；还没问到的没有
var _far_open := Hud.button(Lang.t("在哪里找对话"), Lang.t("加一个存对话的文件夹，或者用你自己的 ssh 连远程电脑") if Host.mac() else Lang.t("加一个存对话的文件夹、WSL，或者用你自己的 ssh 连远程电脑"))      # Mac 没有 WSL
var _spot_row: HBoxContainer       ## 新人在哪上班；没加过别处就不显示
var _room_row: HBoxContainer       ## 自动安排工位时坐哪间；能放工位的房间不止一间才显示
var _rooms_of: Array = [null]
var _spot_dir := LineEdit.new()
var _home_row: HBoxContainer       ## 新人在这台电脑上哪个文件夹干活（不填就是游戏给的自己的文件夹）
var _home_dir := LineEdit.new()
var _home_pick := FileDialog.new()
var _peek := Hud.button(Lang.t("看记录"), Lang.t("只看，不请 ta 来"))
var _seen: Dictionary = {}         ## 选中的那段（在别处的）
var _name := LineEdit.new()
var _blank := Hud.button(Lang.t("不取名"), Lang.t("不给 ta 名字、职位和人设，就是一段普通的对话"))
var _job: HBoxContainer            ## 职位那一行
var _typed := false                ## 名字是玩家自己打的，不替他改
var _just: Array = []              ## 这次打开面板刚招的几位的名字（后台还没回来，名单里还没有）：别再起一样的
var _title := LineEdit.new()
var _looks := LookRows.new()
var _pets := PetView.new(Vector2(320, 330))
var _go := Button.new()
var _dice: Button
var _auto: Button
var _here := false                 ## 对着一张空工位打开的，直接坐那里
var _bye: Button
var _form := VBoxContainer.new()
var _side := VBoxContainer.new()
var _find := LineEdit.new()
var _items := ItemList.new()
var _note := Label.new()
var _groups: Dictionary = {}
var _dep_row: HBoxContainer
var _tool_row: HBoxContainer       ## 有哪家没找到：“指定位置… / 重新找一遍”
var _tool_pick := FileDialog.new()
var _tool_dep := ""                ## 正在给哪家选程序
const FAR_DEPS := ["claude", "chatgpt", "gemini", "opencode"]   ## 在别处（远程电脑、WSL）干活能用的几家（Gemini、OpenCode：2026-12-29）
const FAR_RUN := {"claude": "claude", "chatgpt": "codex", "gemini": "gemini", "opencode": "opencode"}   ## 部门 → 远程电脑上问到的程序名
const TOOL_FILE := {"claude_code": "claude.exe", "codex": "codex.exe", "gemini_cli": "gemini.cmd / gemini.js", "opencode": "opencode.exe"}
const TOOL_FILE_MAC := {"claude_code": "claude", "codex": "codex", "gemini_cli": "gemini", "opencode": "opencode"}      ## Mac 上程序没有 .exe
var _model_row: HBoxContainer
var _effort_row: HBoxContainer     ## 想多深（effort）；这一家不能选就不显示
var _models_of := ""
var _spots_of: Array = [null]
var _past: Array = []
var _back := Hud.button("", Lang.t("那段对话正在别处开着时，不和那边一起写，先另开一条分支"))
var more: Dictionary = {}          ## 模型天天在变的那几家：现查来的名单
var _more := false                 ## 右边正列着全部模型
var _oops := ""
var _sure := 0.0
var words := Mats.read_json(Lang.data_file("res://data/names.json"))      ## 名字和职位
const TABS := [["new", "新人"], ["here", "在岗员工"], ["past", "以前的对话"], ["away", "下班的员工"]]

func _cap(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color("#6b7488"))
	l.custom_minimum_size.x = 64
	return l

func _field(l: LineEdit, hint: String, max_len := 12) -> LineEdit:
	l.placeholder_text = hint
	l.max_length = max_len
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in ["normal", "focus"]:
		l.add_theme_stylebox_override(s, Hud.box("#ffffff", 10, 11))
	l.add_theme_color_override("font_color", Color("#26324a"))
	l.add_theme_color_override("font_placeholder_color", Color("#9aa3b5"))
	l.add_theme_color_override("caret_color", Color("#26324a"))
	l.text_submitted.connect(func(_t): go())
	return l

func _choice(key: String, items: Array, into: HBoxContainer, picked := Callable()) -> void:
	var g := ButtonGroup.new()
	_groups[key] = {}
	for it in items:
		var b := Hud.button(it[1], it[2] if it.size() > 2 else "")
		b.toggle_mode = true
		b.button_group = g
		b.disabled = it.size() > 3 and it[3]
		b.pressed.connect(func():
			if picked.is_valid():
				picked.call(it[0])
			else:
				who[key] = it[0]
				_refresh())
		into.add_child(b)
		_groups[key][it[0]] = b

func _row(caption: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(_cap(caption))
	return h

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud.box("#f7f4ea", 18, 24))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	add_child(h)
	# 左：3D 预览
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.add_child(_pets)
	_looks.changed.connect(_set_look)
	left.add_child(_looks)
	h.add_child(left)
	# 中：选项
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.custom_minimum_size.x = 540
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_choice("tab", TABS.map(func(x): return [x[0], Lang.t(x[1])]), tabs, show_tab)
	v.add_child(tabs)
	_form.add_theme_constant_override("separation", 14)
	var r1 := _row(Lang.t("名字"))
	r1.add_child(_field(_name, Lang.t("名字"), 14))
	_name.text_changed.connect(func(_t): _typed = true)
	_blank.toggle_mode = true
	_blank.toggled.connect(func(_on): _refresh())
	r1.add_child(_blank)
	_form.add_child(r1)
	var r2 := _row(Lang.t("职位"))
	r2.add_child(_field(_title, Lang.t("职位")))
	_form.add_child(r2)
	_job = r2
	_spot_row = _row(Lang.t("在哪干活"))
	_form.add_child(_spot_row)
	_field(_spot_dir, Lang.t("那边的文件夹（可不填）"), 300)
	_form.add_child(_spot_dir)
	_home_row = _row(Lang.t("文件夹"))
	_field(_home_dir, Lang.t("不填：游戏给 ta 一个自己的文件夹"), 300)
	_home_dir.tooltip_text = Lang.t("填你的项目文件夹，ta 的对话就记在那里，在那个文件夹打开 Claude Code 能看到；改文件会先问你")
	_home_row.add_child(_home_dir)
	var pick_home := Hud.button(Lang.t("选…"))
	pick_home.pressed.connect(func(): _home_pick.popup_file_dialog())
	_home_row.add_child(pick_home)
	_home_pick.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_home_pick.access = FileDialog.ACCESS_FILESYSTEM
	_home_pick.use_native_dialog = true
	_home_pick.title = Lang.t("新人在哪个文件夹干活")
	_home_pick.dir_selected.connect(func(p): _home_dir.text = p)
	add_child(_home_pick)
	_form.add_child(_home_row)
	_dep_row = _row(Lang.t("哪家的"))
	_form.add_child(_dep_row)
	_tool_row = _row(Lang.t("没找到"))
	_form.add_child(_tool_row)
	_tool_pick.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_tool_pick.access = FileDialog.ACCESS_FILESYSTEM
	_tool_pick.use_native_dialog = true
	if OS.get_name() == "Windows":
		_tool_pick.filters = PackedStringArray(["*.exe, *.cmd, *.js ; " + Lang.t("程序")])
	_tool_pick.file_selected.connect(func(p): tool_path.emit(_tool_dep, p))
	add_child(_tool_pick)
	_model_row = _row(Lang.t("模型"))
	_form.add_child(_model_row)
	_effort_row = _row("effort")
	_form.add_child(_effort_row)
	_room_row = _row(Lang.t("坐哪间"))
	_form.add_child(_room_row)
	var r3 := _row(Lang.t("请示"))
	_choice("auto", [[false, Lang.t("每次问我"), Lang.t(Hud.ASKS)], [true, Lang.t("自动"), Lang.t(Hud.AUTO)]], r3)
	_form.add_child(r3)
	v.add_child(_form)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", 16)
	_note.add_theme_color_override("font_color", Color("#6b7488"))
	_note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_back.toggle_mode = true
	_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_back.toggled.connect(func(on):
		set_sync(on)
		sync_picked.emit(on))
	set_sync(true)
	v.add_child(_note)
	v.add_child(_back)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_dice = Hud.button(Lang.t("全部随机"))
	_dice.pressed.connect(randomize_all)
	bar.add_child(_dice)
	_peek.pressed.connect(func(): read.emit(_seen))
	bar.add_child(_peek)
	_bye = Hud.button(Lang.t("请 ta 离职"))
	_bye.pressed.connect(_dismiss)
	bar.add_child(_bye)
	var no := Hud.button(Lang.t("取消"))
	Pad.label(no, Lang.t("取消"), "Esc")
	no.pressed.connect(func(): cancelled.emit())
	bar.add_child(no)
	# 主按钮橙色、放最右、回车就是它：能自动安排工位时是“自动安排”，别的时候是 _go（用户 2026-12-29）
	_go = Hud.button(Lang.t("自己选工位"))
	_go.pressed.connect(func(): submit())
	bar.add_child(_go)
	_auto = Hud.button(Lang.t("自动安排工位"), Lang.t("排到下一个默认位置"))
	Pad.label(_auto, Lang.t("自动安排工位"), Lang.t("回车"))          # 手柄上没有回车：只写字
	_auto.pressed.connect(func(): submit(true))
	bar.add_child(_auto)
	_paint()
	v.add_child(bar)
	h.add_child(v)
	# 右：列表（以前的对话 / 下班的员工）
	_side.custom_minimum_size.x = 470
	_side.add_theme_constant_override("separation", 10)
	_field(_find, Lang.t("搜标题或文件夹"), 40)
	_find.text_changed.connect(func(_t): _fill())
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	_find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_find)
	_reload = Hud.button(Lang.t("刷新"), Lang.t("重新看一遍电脑上有哪些以前的对话（刚聊过的新对话也会出来）"))
	_reload.pressed.connect(func():
		_reload.text = Lang.t("刷新中…")
		_reload.disabled = true
		want_history.emit(true))
	top.add_child(_reload)
	_far_open.toggle_mode = true
	_far_open.toggled.connect(func(on):
		far.visible = on
		if on:
			far.ask.emit("find", {})
		_room_for_list())
	top.add_child(_far_open)
	_side.add_child(top)
	far.visible = false
	_side.add_child(far)
	for s in ["h_separation", "v_separation"]:
		_vendors.add_theme_constant_override(s, 6)
	_side.add_child(_vendors)
	_items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items.fixed_icon_size = Vector2i.ZERO
	_items.focus_mode = Control.FOCUS_NONE
	_items.add_theme_stylebox_override("panel", Hud.box("#ffffff", 10, 8))
	_items.add_theme_stylebox_override("selected", Hud.box("#26324a", 8, 6))
	_items.add_theme_stylebox_override("hovered", Hud.box("#efeadb", 8, 6))
	_items.add_theme_stylebox_override("hovered_selected", Hud.box("#33456b", 8, 6))
	_items.add_theme_color_override("font_hovered_selected_color", Color.WHITE)
	_items.add_theme_color_override("font_color", Color("#26324a"))
	_items.add_theme_color_override("font_hovered_color", Color("#26324a"))
	_items.add_theme_color_override("font_selected_color", Color.WHITE)
	_items.add_theme_font_size_override("font_size", 16)
	_items.add_theme_constant_override("v_separation", 9)
	_items.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_items.item_selected.connect(func(i): _pick(_items.get_item_metadata(i)))
	_items.item_activated.connect(func(_i): if tab == "here": submit())          # 双击：叫过来
	_side.add_child(_items)
	h.add_child(_side)
	visible = false

func _set_look(id: String, style: Dictionary) -> void:
	who["look"] = id
	who["style"] = style
	_looks.put(id, style)
	_pets.wear(id, deps.get(who.get("department", ""), {}).get("dress", {}), style)

func randomize_all() -> void:
	who["department"] = who.get("department", "claude")
	if not who.has("resume"):
		_name.text = _free_name()
		_typed = false
		_title.text = words["titles"].pick_random()
	_looks.dice()
	_refresh()

## 挑一个没人用的名字
func _free_name() -> String:
	var used: Array = (office.staff.values() + office.helpers.values()).map(func(e): return e["name"]) + _just
	var free: Array = words["names"].filter(func(n): return not n in used)
	return free.pick_random() if free else ""

func _mini() -> bool:
	return office != null and office.get("minimal") == true

func _plain() -> bool:
	return tab == "new" and _blank.button_pressed

## 每家有自己的模型档位，换一家就换一排，衣服也跟着换
func _refresh() -> void:
	var list: Array = office.seating.desk_rooms() if office and office.seating else []
	if list != _rooms_of:
		_rooms_of = list.duplicate(true)
		for c in _room_row.get_children().slice(1):
			c.free()
		_choice("room", [["", Lang.t("随便"), Lang.t("自动安排时哪间有空坐哪间")]] + list.map(func(r): return [r["id"], _cut(r["name"], 8), Lang.t("自动安排工位时坐这一间")]), _room_row)
	if not list.any(func(r): return r["id"] == who.get("room", "")):
		who["room"] = ""
	_room_row.visible = list.size() > 1 and not _here and tab in ["new", "past"]
	if _spots_of != spots:
		_spots_of = spots.duplicate()
		for c in _spot_row.get_children().slice(1):
			c.free()
		_choice("place", [["", Lang.t("这台电脑")]] + spots.map(func(n): return [n, "🖥 " + _cut(n, 14), Lang.t("在那边干活，用那边装好的 Claude Code、Codex、Gemini 或 OpenCode")]), _spot_row, _set_place)
	if tab == "new" and (mock or not who.get("place", "") in spots):      # 模拟模式能加远程电脑，但员工不去那边（重开以后才是真的）
		who["place"] = ""
	var fake: bool = who.get("department", "") == "demo"      # “模拟”员工（2026-12-29）：假装干活，没有文件夹、远程电脑、模型档次和 effort
	if fake:
		who["place"] = ""
	var away: bool = tab == "new" and who.get("place", "") != ""
	_spot_row.visible = tab == "new" and not spots.is_empty() and not mock      # 选着“模拟”也显示：点远程电脑就换成那边装了的一家（2026-12-29）
	_spot_dir.visible = away
	_home_row.visible = tab == "new" and not away and not fake
	_dep_row.visible = tab == "new"
	_tool_row.visible = _dep_row.visible and not away and not _lacking().is_empty()
	# 在别处（远程电脑、WSL）干活：看那边装了哪几家，不看这台电脑（2026-12-29）；还没问到就都让点
	for k in _groups.get("department", {}):
		var look := _dep_look(k, away)
		var b: Button = _groups["department"][k]
		b.text = look[0]
		b.tooltip_text = look[1]
		b.disabled = look[2]
	if away and (not who.get("department", "") in FAR_DEPS or _dep_look(who["department"], true)[2]):
		var can: Array = FAR_DEPS.filter(func(k): return deps.has(k) and not _dep_look(k, true)[2])
		who["department"] = can[0] if can else "claude"
	_set_look(who["look"], who.get("style", {}))
	var models: Array = deps.get(who["department"], {}).get("models", [])
	if _models_of != who["department"]:
		_models_of = who["department"]
		for c in _model_row.get_children().slice(1):
			c.free()
		_more = false
		_choice("model", models.map(func(m): return [m["id"], "%s %s" % [m["name"], m["id"]], m.get("note", "")]) + ([["more", Lang.t("更多…"), Lang.t("现查一下还能用哪些")]] if deps[who["department"]].get("more", false) else []), _model_row, _set_model)
		for c in _effort_row.get_children().slice(1):
			c.free()
		var levels: Array = deps[who["department"]].get("efforts", [])
		_effort_row.visible = not levels.is_empty()
		_choice("effort", ([""] + levels).map(func(k): return [k, Lang.t(Hud.EFFORTS.get(k, k)), Lang.t("%s：想得越深越慢、越费额度") % k if k else Lang.t("按模型自己的来")]), _effort_row)
		if not who.get("effort", "") in levels:
			who["effort"] = ""
	_model_row.visible = not fake
	if fake:
		_effort_row.visible = false
	var known: bool = models.any(func(m): return m["id"] == who.get("model")) or _groups["model"].has("more") and "/" in String(who.get("model", ""))
	if models and not known:
		var mid := models.filter(func(m): return int(m["tier"]) == 2)
		who["model"] = (mid[0] if mid else models[0])["id"]
	who["auto"] = who.get("auto", false)
	who["effort"] = who.get("effort", "")
	for k in ["model", "department", "auto", "effort", "place", "room"]:
		for v in _groups[k]:
			_groups[k][v].set_pressed_no_signal(who.get(k) == v)
	if _groups["model"].has("more"):
		var own: bool = not _groups["model"].has(who["model"])
		_groups["model"]["more"].set_pressed_no_signal(own)
		_groups["model"]["more"].text = String(who["model"]).get_file().left(22) if own else Lang.t("更多…")
	_name.visible = not _plain()
	_job.visible = not _plain()
	_blank.visible = tab == "new"
	_blank.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _plain() else Control.SIZE_FILL
	if tab == "new":
		_note.text = _about()
		_show_side()

## 一家的按钮：[字, 鼠标放上去的话, 点不了]。away：新人在别处上班，看那边装没装
func _dep_look(k: String, away: bool) -> Array:
	var d: Dictionary = deps.get(k, {})
	var name: String = d.get("name", k)
	if not away:
		var ok: bool = d.get("available", false) or mock
		return [name if ok else name + (Lang.t("（没有安装）") if d.get("missing") else Lang.t("（筹备中）")), d.get("how", ""), not ok]
	if k == "demo":
		return [name, "", false]
	var t: Dictionary = far_tools.get(who.get("place", ""), {})
	if not k in FAR_DEPS or not t.is_empty() and not t.get(FAR_RUN[k], false):
		return [name + Lang.t("（那边没装）"), Lang.t("%s 上没找到 %s") % [who["place"], name], true]
	return [name, "", false]

func _set_place(n: String) -> void:
	who["place"] = n
	if n != "" and who.get("department", "") == "demo":
		who["department"] = "claude"
	_refresh()

func _set_dep(k: String) -> void:
	who["department"] = k
	if k == "demo":
		who["place"] = ""
	_refresh()

func set_far_tools(t: Dictionary) -> void:
	far_tools = t
	if visible and tab == "new" and who.get("place", "") != "":
		_refresh()

func _about() -> String:
	var d: Dictionary = deps.get(who["department"], {})
	if who.get("place", "") != "":
		return ""
	return "\n".join(["", d.get("login", ""), d.get("about", "")].filter(func(x): return x != ""))

func _set_model(id: String) -> void:
	_more = id == "more"
	if _more:
		_find.clear()
		_oops = ""
		want_models.emit(who["department"])
	else:
		who["model"] = id
	_refresh()
	if _more:
		_fill()

## 远程电脑那一块展开时，整个面板长高一点，别把下面的对话列表挤没了
func _room_for_list() -> void:
	_items.custom_minimum_size.y = 210.0 if far.visible else 0.0

func _show_side() -> void:
	_side.visible = tab != "new" or _more
	_find.visible = tab == "past" or _more
	if _reload:
		_reload.visible = tab == "past" and not _more
	_far_open.visible = tab == "past" and not _more            # 模拟模式也显示：本机一家都没装的人在这里加远程电脑（2026-12-29）
	far.visible = _far_open.visible and _far_open.button_pressed
	_room_for_list()
	_vendors.visible = tab == "past" and not _more
	_find.placeholder_text = Lang.t("搜模型") if _more else Lang.t("搜标题或文件夹")

func set_models(department: String, items: Array, oops := "") -> void:
	if items:
		more[department] = items
	_oops = oops
	if visible and _more and who.get("department") == department:
		_fill()

## 哪家的：一家一个按钮，没装的、筹备中的点不了；下面一行给没找到的“指定位置… / 重新找一遍”
func _fill_deps() -> void:
	for c in _dep_row.get_children().slice(1):
		c.free()
	_choice("department", deps.values().map(func(d): return [d["id"], d["name"] if d["available"] or mock else d["name"] + (Lang.t("（没有安装）") if d.get("missing") else Lang.t("（筹备中）")), d.get("how", ""), not (d["available"] or mock)]), _dep_row, _set_dep)
	if who.get("department", "") != "" and _groups["department"].has(who["department"]):
		_groups["department"][who["department"]].set_pressed_no_signal(true)
	for c in _tool_row.get_children().slice(1):
		c.free()
	for d in _lacking():
		var b := Hud.button(Lang.t("指定 %s 的位置…") % d["name"], Lang.t("已经装了？选它的程序文件（%s），游戏核对能运行就记下，下次开门还在") % (TOOL_FILE_MAC if Host.mac() else TOOL_FILE).get(d.get("runtime", ""), Lang.t("程序")))
		b.set_meta("dep", d["id"])
		b.pressed.connect(func():
			_tool_dep = d["id"]
			_tool_pick.title = Lang.t("%s 的程序在哪") % d["name"]
			_tool_pick.popup_file_dialog())
		_tool_row.add_child(b)
	var again := Hud.button(Lang.t("重新找一遍"), Lang.t("刚装好的不用重开游戏"))
	again.pressed.connect(func(): tools_rescan.emit())
	_tool_row.add_child(again)

## 没找到程序的那几家（模拟模式不管）
func _lacking() -> Array:
	return [] if mock else deps.values().filter(func(d): return d.get("missing", false))

## 后台说哪家装没装变了：面板开着就重画这一行，选的那家还能用就留着
func refresh_deps() -> void:
	if not visible:
		return
	var had: String = who.get("department", "")
	_fill_deps()
	if had != "" and who.get("place", "") == "" and not (deps.get(had, {}).get("available", false) or mock):      # 在别处上班的不看这台电脑
		var can: Array = deps.values().filter(func(d): return d["available"] or mock)
		if can:
			who["department"] = can[0]["id"]
			_groups["department"][who["department"]].set_pressed_no_signal(true)
	_models_of = ""
	if tab == "new":
		_refresh()
	_note.text = _about() if tab == "new" else _note.text

func open(here := false) -> void:
	_here = here
	_just = []
	who = {}
	_fill_deps()
	who = {}
	var can: Array = deps.values().filter(func(d): return d["available"] or mock)
	if can and not can.has(deps.get("claude")):
		who["department"] = can[0]["id"]
	_blank.set_pressed_no_signal(false)
	_models_of = ""
	randomize_all()
	_find.clear()
	_home_dir.clear()
	visible = true
	_pets.on(true)
	show_tab("new")
	want_history.emit(false)

func close() -> void:
	visible = false
	_pets.on(false)

func show_tab(t: String) -> void:
	tab = t
	for k in _groups["tab"]:
		_groups["tab"][k].set_pressed_no_signal(k == t)
	who.erase("resume")
	who.erase("id")
	who.erase("far")
	who.erase("place")
	_spot_row.visible = t == "new" and not spots.is_empty()
	_spot_dir.visible = false
	_home_row.visible = t == "new"
	_room_row.visible = _rooms_of.size() > 1 and not _here and t in ["new", "past"]
	_peek.visible = false
	_more = false
	var staff_tab := t in ["away", "here"]
	_form.visible = not staff_tab
	_show_side()
	_looks.visible = not staff_tab
	_back.visible = t == "past"
	_dep_row.visible = t == "new"                      # 以前的对话是哪家的就回哪家
	_tool_row.visible = t == "new" and not _lacking().is_empty()
	_dice.visible = not staff_tab
	_bye.visible = staff_tab
	_bye.text = Lang.t("换个样子") if t == "here" else Lang.t("请 ta 离职")
	_auto.visible = not staff_tab and not _here
	Pad.label(_go, Lang.t("坐这张工位") if _here else Lang.t("叫 ta 过来说话") if t == "here" else Lang.t("叫回来") if t == "away" else Lang.t("自己选工位"), Lang.t("回车"))      # 对着空工位打开的：在岗、下班的都能挪 / 叫过来坐这张
	if _mini():                                        # 极简模式：没有办公室可走，工位自动安排
		_auto.visible = false
		Pad.label(_go, Lang.t("和 ta 说话") if t == "here" else Lang.t("叫回来") if t == "away" else Lang.t("招进来"), Lang.t("回车"))
	_paint()
	if t == "new":
		_refresh()
	_name.visible = not _plain()
	_job.visible = not _plain()
	_blank.visible = t == "new"
	if t == "new" and _title.text.strip_edges() == "":     # 刚才选过旧对话（旧对话不填职位），职位也换回来
		_title.text = words["titles"].pick_random()
	if t == "new" and not _typed:                     # 刚才选过旧对话，名字换回来
		_name.text = _free_name()
	_note.text = {"new": _about(), "past": "", "away": "", "here": ""}[t]
	_fill()

func set_sync(on: bool) -> void:
	_back.set_pressed_no_signal(on)
	_back.text = Lang.t("接着原对话说：") + (Lang.t("开") if on else Lang.t("关"))

func set_history(items: Array) -> void:
	_past = items
	if _reload:
		_reload.text = Lang.t("刷新")
		_reload.disabled = false
	if visible and tab == "past":
		_fill()

## 加了哪些能去上班的别处
func set_spots(names: Array) -> void:
	spots = names
	if visible and tab == "new" and _spots_of != spots:
		_refresh()

func refresh_away() -> void:
	if not visible:
		return
	if tab == "away":
		_fill()

func _fill() -> void:
	_items.clear()
	if tab == "past":
		_vendor_buttons()
		var q := _find.text.strip_edges().to_lower()
		for p in _past:
			if vendor != "" and _group(p) != vendor:
				continue
			if q == "" or q in (p["title"] + " " + p["folder"]).to_lower():
				var d: Dictionary = deps.get(p.get("department", "claude"), {})
				var tags := (Lang.t("⚠ 正开着　") if p.get("open") else "") + (Lang.t("只能看　") if p.get("gone") else "") + (Lang.t("👤 已有员工　") if p.get("taken") else "") + (Lang.t("🆕 游戏里有新内容　") if p.get("newer") else "") + (Lang.t("🧩 游戏分出的那份　") if p.get("copy") else "")
				_line(Lang.t("%s%s　%s　%s　·　%s") % [tags, ("🖥 " if p.get("far", true) else "📁 ") + _cut(p["host"], 9) if p.has("host") else String(d.get("name", "")), _day(p["at"]), _cut(p["title"], 18 - tags.length() / 2), _cut(p["folder"], 14)], p, Color(d.get("color", "#26324a")))
		if _items.item_count == 0:
			_line(Lang.t("没有找到") if q else Lang.t("没有找到以前的对话"), {})
	elif _more:
		var q := _find.text.strip_edges().to_lower()
		for m in more.get(who["department"], []):
			if q == "" or q in (m["name"] + " " + m["id"]).to_lower():
				_line(Lang.t("%s　·　%s") % [_cut(m["name"], 17), Lang.t("免费") if m["free"] else m["id"].get_slice("/", 0) + Lang.t(" 按量计费")], m, Color("#3E9C86" if m["free"] else "#D9A03F"))
				if m["id"] == who["model"]:
					_items.select(_items.item_count - 1)
		if _items.item_count == 0:
			_line(_oops if _oops else Lang.t("没有找到") if more.has(who["department"]) else Lang.t("正在问 OpenCode…"), {})
	elif tab == "here":
		for e in office.staff.values().filter(func(x): return x.get("presence", "here") == "here" and not Hud.wfh(x)):      # 远程工作的在“下班的员工”那页
			var d: Dictionary = deps.get(e.get("department", "claude"), {})
			_line(Lang.t("　").join([e["name"], Hud.post(e), _doing(e)].filter(func(x): return x != "")), e, Color(d.get("color", "#26324a")))
		if _items.item_count == 0:
			_line(Lang.t("还没有员工，去“新人”那里招一位"), {})
	elif tab == "away":
		for e in office.away_staff():
			_line(Lang.t("　").join([e["name"], Hud.post(e), Lang.t("远程工作") if Hud.busy_off(e) else "", e["model"].get_file()].filter(func(x): return x != "")), e)
		if _items.item_count == 0:
			_line(Lang.t("大家都在公司"), {})
	_ready_to_go(tab == "new")
	_bye.disabled = true
	var chosen = who["far"]["id"] if who.has("far") else who.get("resume")
	for i in _items.item_count if tab == "past" and chosen else 0:       # 名单补齐时，选好的那条不丢
		if _items.get_item_metadata(i).get("id") == chosen:
			_items.select(i)
			_ready_to_go(true)
	if tab == "here" and _items.item_count and not _items.get_item_metadata(0).is_empty():
		_items.select(0)
		_pick(_items.get_item_metadata(0))
	if tab == "away" and not office.away_staff().is_empty():
		_items.select(0)
		_pick(office.away_staff()[0])

## 归在哪一组：哪一家的，或者哪台远程电脑的
func _group(p: Dictionary) -> String:
	return "@" + p["host"] if p.has("host") else String(p.get("department", "claude"))

## 以前的对话：按哪一家分开看。只列有对话的那几家
func _vendor_buttons() -> void:
	var have := {}
	for p in _past:
		have[_group(p)] = have.get(_group(p), 0) + 1
	if vendor != "" and not have.has(vendor):
		vendor = ""
	for c in _vendors.get_children():
		c.free()
	for v in [""] + deps.keys().filter(func(k): return have.has(k)) + have.keys().filter(func(k): return k.begins_with("@")):
		var b := Hud.button((Lang.t("全部 %d") % _past.size()) if v == "" else "%s %d" % ["🖥 " + _cut(v.substr(1), 14) if v.begins_with("@") else deps[v]["name"], have[v]])
		b.toggle_mode = true
		b.button_pressed = v == vendor
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(func():
			vendor = v
			_fill.call_deferred())
		_vendors.add_child(b)

func _line(t: String, meta: Dictionary, dot := Color.TRANSPARENT) -> void:
	var i := _items.add_item(t, _dot(dot) if dot.a > 0.0 else null)
	_items.set_item_metadata(i, meta)
	_items.set_item_disabled(i, meta.is_empty())
	var full := String(meta.get("title", "")) if tab == "past" else ""          # 以前的对话：标题太长显示不全，鼠标放上去看完整的标题和文件夹（用户 2026-12-29）
	_items.set_item_tooltip_enabled(i, full != "")
	if full != "":
		_items.set_item_tooltip(i, full + ("\n" + String(meta["folder"]) if String(meta.get("folder", "")) != "" else ""))

## 各家颜色的小圆点
var _dots: Dictionary = {}
func _dot(c: Color) -> Texture2D:
	if not _dots.has(c):
		var g := GradientTexture2D.new()
		g.width = 14
		g.height = 14
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		g.gradient = Gradient.new()
		g.gradient.offsets = PackedFloat32Array([0.0, 0.78, 0.95])
		g.gradient.colors = PackedColorArray([c, c, Color(c, 0.0)])
		_dots[c] = g
	return _dots[c]

## 按显示宽度截短：汉字算 1，英文算半个
func _cut(s: String, n: float) -> String:
	var w := 0.0
	for i in s.length():
		w += 1.0 if s.unicode_at(i) > 255 else 0.55
		if w > n:
			return s.left(i) + "…"
	return s

func _day(ms: float) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(ms / 1000.0) + Time.get_time_zone_from_system()["bias"] * 60)
	return "%02d-%02d" % [d["month"], d["day"]]

func _pick(m: Dictionary) -> void:
	if m.is_empty():
		return
	_ready_to_go(true)
	if tab == "past":
		_far_picked(m)
		if m.get("gone"):
			return
		if m.has("host"):
			who["place"] = m["host"]
		who["resume"] = m["id"]
		who["department"] = m.get("department", "claude")
		who["model"] = m["model"]
		_title.text = ""                              # 不拿文件夹名当职位：文件夹叫 claude 的 Codex 对话会被看成 Claude
		if not _typed:                                 # 名字从对话标题里取
			_name.text = m["nick"] if m.get("nick") else _free_name()
		var n := int(m["tokens"] / 10000.0)
		if m.get("far"):
			_note.text = Lang.t("“%s”\n在 %s 的 %s 里接着做：看文件、跑命令都发生在那台电脑上，做好的图和文件会拿一份回来。\n直接在原来的对话里说，在那边打开就能看到。") % [m["title"], m["host"], m["cwd"]]
		else:
			_note.text = Lang.t("“%s”\n%s") % [m["title"], m["cwd"]]
		if n > 10:
			_note.text += Lang.t("\n很长（约 %d 万 token），第一句比较费额度") % n
		if m.get("copy"):
			_note.text += Lang.t("\n🧩 游戏以前分出的那份，内容最全")
		if m.get("newer"):
			_note.text += Lang.t("\n🆕 游戏里有还没接回的新内容")
		if m.get("taken"):
			_note.text += Lang.t("\n👤 已经有员工在用（%s），再请一位会另开分支") % Lang.t("、").join(m["taken"])
		if m.get("open") and m.get("far"):
			_note.text += Lang.t("\n⚠ 那边正开着，派活会先另开分支")
		elif m.get("open"):
			if m.get("department", "claude") == "claude":
				_note.text += Lang.t("\n⚠ 正在别处开着，派活会先另开分支")
			else:
				_note.text += Lang.t("\n⚠ 被 Codex 桌面版占着：先在托盘里退出 ChatGPT 再派活")
		_refresh()
	elif tab == "new":
		who["model"] = m["id"]
		_refresh()
	elif tab == "here":
		who["id"] = m["id"]
		who["department"] = m["department"]
		_bye.disabled = false
		_bye.text = Lang.t("换个样子")
		_set_look(m["look"], m["style"] if m.get("style") else {})
		var st: Station = office._at(m["id"])
		var at := Lang.t("在会议室") if office.meeting.has(m["id"]) else (Lang.t("在%s") % office.lounge.place(m["id"])) if st and st.out and office.lounge.is_out(m["id"]) else Lang.t("在工位上")
		_note.text = Lang.t("%s　%s，%s。\n%s") % [m["name"], at, _doing(m), (Lang.t("现在的任务：") + _cut(String(m.get("task", "")), 60)) if m.get("task") else Lang.t("做过 %d 件事。") % int(m.get("tasksDone", 0))]
	elif tab == "away":
		who["id"] = m["id"]
		_bye.disabled = false
		_bye.text = Lang.t("请 ta 离职")
		who["department"] = m["department"]
		_set_look(m["look"], m["style"] if m.get("style") else {})
		_note.text = (Lang.t("%s 在远程工作。做过 %d 件事。%s") if Hud.busy_off(m) else Lang.t("%s 下班了。做过 %d 件事。%s")) % [m["name"], int(m.get("tasksDone", 0)), Lang.t("\n做过的东西：") + Lang.t("、").join(office.works.get(m["id"], []).slice(0, 3).map(func(w): return w["name"])) if office.works.get(m["id"], []) else ""]

## 选中的在不在别处：能看记录；工作的文件夹已经没了的（旧电脑拷来的）只能看，招人要填的都收起来
func _far_picked(m: Dictionary) -> void:
	var on: bool = m.get("gone", false)
	_seen = m
	_peek.visible = m.has("host") and not on
	_form.visible = not on
	_looks.visible = not on
	_back.visible = not on and not m.get("far", false)
	_dice.visible = not on and not _peek.visible       # 按钮排得下
	_auto.visible = not on and not _here
	Pad.label(_go, Lang.t("看记录") if on else Lang.t("招进来") if _mini() else Lang.t("坐这张工位") if _here else Lang.t("自己选工位"), Lang.t("回车"))
	_auto.visible = _auto.visible and not _mini()
	_paint()
	for k in ["resume", "far", "place"]:
		who.erase(k)
	if on:
		who["far"] = m
		_note.text = Lang.t("“%s”\n%s · %s\n文件夹不在这台电脑上，只能看记录") % [m["title"], m["host"], m["cwd"]]

## 一个词说 ta 现在怎样
func _doing(e: Dictionary) -> String:
	return {"working": Lang.t("在忙"), "waiting": Lang.t("举手等你"), "done": Lang.t("交付了"), "error": Lang.t("出错了")}.get(e.get("status", ""), Lang.t("空闲"))

func _dismiss() -> void:
	if tab == "here":
		if who.has("id"):
			restyle.emit(who["id"])
		return
	if _sure > 0.0:
		_sure = 0.0
		dismiss.emit(who["id"])
	else:
		_sure = 3.0
		_bye.text = Lang.t("再点一次确认")

func _process(dt: float) -> void:
	if _sure > 0.0:
		_sure -= dt
		if _sure <= 0.0:
			_bye.text = Lang.t("请 ta 离职")

## 哪个是主按钮（橙色、最右、回车）：“自动安排工位”在就是它，不在就是 _go
func _paint() -> void:
	var main: Button = _auto if _auto.visible else _go
	for b in [_go, _auto]:
		var on: bool = b == main
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
		b.add_theme_stylebox_override("normal", Hud.box("#e8703c" if on else "#e6e0cf", 10, 11))
		b.add_theme_stylebox_override("hover", Hud.box("#d9622f" if on else "#d9d1bb", 10, 11))
		for c in ["font_color", "font_hover_color"]:
			b.add_theme_color_override(c, Color.WHITE if on else Color("#26324a"))
	if _auto.visible:
		Pad.label(_go, Lang.t("自己选工位"), "")      # 不是主按钮：不带键名；走 Pad.label，换设备时才不会被改回旧字

## 回车：主按钮
func go() -> void:
	submit(_auto.visible)

func _ready_to_go(ok: bool) -> void:
	_go.disabled = not ok
	_auto.disabled = not ok

func submit(auto := false) -> void:
	if not visible or _go.disabled:
		return
	if tab == "past" and who.has("far"):
		read.emit(who["far"])
		return
	if tab == "away":
		close()
		recall.emit(who["id"])
		return
	if tab == "here":
		if who.has("id"):
			close()
			talk.emit(who["id"])
		return
	if tab == "new" and who.get("place", "") != "":
		who["folder"] = _spot_dir.text.strip_edges()
	elif tab == "new" and _home_dir.text.strip_edges() != "":
		who["folder"] = _home_dir.text.strip_edges()
	if _plain():
		who["plain"] = true
	else:
		who["name"] = _name.text.strip_edges()
		who["title"] = _title.text.strip_edges()
	var stay: bool = (auto or _mini()) and not _here      # 自动安排的：人事页不关，换个样子接着招下一位（用户 2026-12-30）
	if not stay:
		close()
	var sent := who.duplicate(true)
	confirmed.emit(sent, auto)
	if stay and visible:                               # 没能自动安排（要自己找地方）时 office 会把面板收起来
		_again(sent)

## 招完一位不关面板：以前的对话那条标上“已有员工”、取消选中；名字、职位、样子都换一副新的
func _again(sent: Dictionary) -> void:
	var name := String(sent.get("name", ""))
	if name != "":
		_just.append(name)
	if tab == "past" and sent.has("resume"):
		for p in _past:
			if p.get("id") == sent["resume"] and name != "":
				p["taken"] = (p["taken"] if p.get("taken") is Array else []) + [name]
		for k in ["resume", "far", "place", "model"]:
			who.erase(k)
		_items.deselect_all()
		_fill()
		_note.text = ""
	_typed = false
	randomize_all()
