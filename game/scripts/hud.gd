class_name Hud
extends CanvasLayer
signal assign(id: String, text: String, files: Array)
signal stop(id: String)
signal closed
signal move_desk(id: String)
signal fire(id: String)
signal go_home(id: String)
signal remote(id: String, on: bool)  ## 远程办公 / 回公司
signal model(id: String, model: String)
signal effort(id: String, level: String)
signal rename(id: String, name: String)
const EFFORTS := {"": "默认", "low": "低", "medium": "中", "high": "高", "xhigh": "很高", "max": "最高"}      ## 想多深（effort）
signal want_models(department: String)
signal answer(id: String, how: String)
signal set_auto(id: String, on: bool)
signal revoke(text: String)
signal seen(id: String)            ## 看过 ta 交付的东西了
var _font := ScreenView.FONT
var _prompt := PanelContainer.new()
var _prompt_row := HFlowContainer.new()
var _buddy := PanelContainer.new()
var _buddy_row := HFlowContainer.new()
var _status := Label.new()
var _toast := Label.new()
var _panel := PanelContainer.new()
var _screen := WorkView.new()
var _strip := ScrollContainer.new()
var _tiles := HBoxContainer.new()
var _info := Label.new()
var _folder := Button.new()
var _resync := button(Lang.t("同步原对话"), Lang.t("请回来的对话：ta 闲着时和原来的对话对齐一次。原对话在别处有新内容就读进来，ta 说的新内容就接回去"))
var _code := button(Lang.t("在外面看 ▸"), Lang.t("在游戏外打开 ta 的对话：VS Code 里看，或者在终端里接着聊"))
var _out := PopupMenu.new()          ## “在外面看”点开的两项
var _launch := button(Lang.t("打开"), Lang.t("用电脑上的程序打开。双击大图或小图也一样"))
var _pending := 0.0               ## 单击大图是放大或缩回：等一下，看是不是双击
var _prev := Button.new()
var _next := Button.new()
var _zoom := Panel.new()
var _big := WorkView.new()
var _big_info := Label.new()
var _read := HBoxContainer.new()    ## 放大看时右上角：单页 / 双页、缩小、放大、整页
var _single := Button.new()
var _press := Vector2.INF           ## 在大图上按下鼠标的位置；拖动了就不算点一下
var _dragged := false
var _seen_works: Array = []       ## 缩略图对应的清单
var _seen_at := ""                 ## 正显示的是哪一样、哪一页
var _title := Label.new()
var _rename := button(Lang.t("改名"), Lang.t("只改游戏里叫什么，ta 的对话不受影响"))
var _new_name := LineEdit.new()      ## 改名时盖在标题上的输入框
var _task := Label.new()
var _task_box := ScrollContainer.new()   ## 任务和排着的话太长时，在这一格里滚动，不把输入框挤出去
var _log := RichTextLabel.new()
var _steps := Button.new()          ## 显示 / 折起工作过程
var wide := false                   ## 对话放大：盖住左边看文件的那一块，输入框还在下面（用户 2026-12-28）
var _viewer := VBoxContainer.new()  ## 左边看文件的那一块（大图、文件名那一行、缩略图）
var _left: VBoxContainer
var _right: VBoxContainer
var _cols: HBoxContainer
var _narrow := Button.new()         ## 对话放大时：退回来，重新看文件
var _log_at := Vector2.INF          ## 在对话上按下鼠标的位置；拖动了是选字，不算点一下
var _wide_in := 0.0                 ## 单击对话以后等一下再放大，看是不是双击选词
var _views := {}                    ## 关面板时对话看到哪了：{员工: {"at", "wide", "scroll", "end"}}，几分钟内再打开回到这里（用户 2026-12-29）
var _scroll_back := {}              ## 这次打开要回到的位置（对话画出来以后再滚过去）
const VIEW_KEEP := 300000           ## 留几毫秒：5 分钟
var _link_at := 0                   ## 上次点对话里的链接是什么时候（毫秒）；点链接不算"点一下放大"
var _want := ""                     ## 点了不在清单上的文件，等后台找来再显示
var _refresh: Button                ## 再看一遍做过的东西
var _last: Dictionary = {}          ## 最近一次的记录，公式图回来时重画
var _redraw := -1.0
static var show_steps := false      ## 像 Claude Code 那样，平时只看对话，过程折成一行
var _entry := Entry.new()
var _attached: Array = []           ## 这句话要带的文件：{"path"} 或 {"name", "data"}（粘贴的图片）
var _drafts := {}                   ## 员工编号 -> {"text", "files"}：没发出去的话和附件，每位各存各的
var _last_id := ""                  ## 上一个面板是谁的
var _carry := {}                    ## 从别人那里带过来的：{"from", "text"}；在这里发出去了，那边的就不留了
var _chips := HFlowContainer.new()
var _clip := Button.new()
var _pick := FileDialog.new()
const ATTACH_MAX := 50 * 1024 * 1024
var _auto := Button.new()
var _hint := Label.new()
var looking := true
var minimal := false                   ## 极简模式：不画办公室，左边一列员工名单
var mini_view := MiniView.new()
var _dot: Panel
const KEYS := [["N", "人事"], ["C", "开会"], ["B", "盖房间"], ["O", "设置"], ["P", "许可"], ["F4", "排工位"], ["F11", "全屏"]]      ## 左下角那一条；键名跟着设备换（Pad.key）
var _stop := Button.new()
var _leave := Button.new()
var _fire := Button.new()
var _move := Button.new()
var _keys := Label.new()
var hire := HirePanel.new()
var record := RecordView.new()      ## 看远程电脑上一段对话的记录，盖在人事页上面
var asks := AskCard.new()
var meet := MeetingPanel.new()
var plan := PlanPanel.new()
var wardrobe := Wardrobe.new()
var mood := MoodPanel.new()
var saves := SavePanel.new()       ## 存档（设置里点“存档…”；第一次开游戏也会打开）
var _from_meet := false            ## 从会议面板点进来的，看完回到那里
var board := BoardPanel.new()      ## 对着墙上的公司看板按 E 打开的那份
var _from_board := false           ## 从看板点进来的，看完回到看板
var _home := Button.new()
var _remote_btn := Button.new()   ## 回公司：不在楼里的（下班了、远程工作）叫回来坐下。远程工作是下班的一种，不另设按钮（用户 2026-12-29）
var _model := Button.new()
var _models := PopupMenu.new()
var _ids: Array = []
var _grants_panel := PanelContainer.new()
var _grants_list := VBoxContainer.new()
var _grants: Array = []
var _st: Station
var _who: Dictionary = {}         ## 面板正在看的人
var _mode := "real"
var alone := false:                ## 一家能用的都没有（本机没装、也没加远程电脑）：左上角说一句
	set(v):
		alone = v
		_show_status()
var _online := false
var _budgets: Dictionary = {}
var _dirty := 0.0
var _asked_at := 0                  ## 上次要记录的时刻
var _drawn := ""                    ## 记录画到哪了：没变就不重画
var _toast_left := 0.0

func _sb(c: String, rad := 10, pad := 14) -> StyleBoxFlat:
	return box(c, rad, pad)

## 居中摆放，大小随内容自动收缩；right > 0 时靠右占这么宽
const ASKS := "改文件、运行命令、上网、看别的文件夹之前先问你"
const AUTO := "自己决定，不再一件件问。删东西、往外发布、改密钥和权限文件这类不好收回的事还会问"

static func centered(p: Control, root: Control, right := 0.0) -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if right > 0.0:
		c.anchor_left = 1.0
		c.offset_left = -right
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(p)
	root.add_child(c)

static func box(c: String, rad := 10, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(c)
	s.set_corner_radius_all(rad)
	s.set_content_margin_all(pad)
	return s

## 名字后面写的职位：领导就写领导，没有职位就空着
static func post(e: Dictionary) -> String:
	return Words.say(Lang.t("领导")) if e.get("role") == "lead" else Lang.t(String(e.get("title", "")))      # 战舰上叫指挥官；英文版里名单上的职位（研究员……）也换成英文

static func label(text: String, px := 17, color := "#26324a") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Color(color))
	return l

static func button(text: String, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, box({"normal": "#e6e0cf", "hover": "#d9d1bb", "pressed": "#26324a", "hover_pressed": "#33456b", "disabled": "#efebdf"}[st], 10, 11))
	for st in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(st, Color("#26324a"))
	for st in ["font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("#aaa694"))
	return b

func _lab(l: Label, sz: int, c: String) -> Label:
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(c))
	return l

func _ready() -> void:
	var th := Theme.new()
	th.default_font = _font
	th.default_font_size = 18
	var root := Control.new()
	root.theme = th
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var dot := Panel.new()
	_dot = dot
	mini_view.visible = false
	root.add_child(mini_view)              # 放在最底下：别的面板、提问、提示都盖在它上面
	dot.add_theme_stylebox_override("panel", _sb("#ffffffcc", 3, 0))
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE      # 鼠标锁定时事件都落在正中，准星不能挡
	dot.size = Vector2(5, 5)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	root.add_child(dot)
	# 靠近提示
	for x in [[_prompt, _prompt_row, "#1b2740e6"], [_buddy, _buddy_row, "#a8486ae6"]]:
		var p: PanelContainer = x[0]
		p.add_theme_stylebox_override("panel", _sb(x[2], 12, 12))
		p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		p.grow_horizontal = Control.GROW_DIRECTION_BOTH
		p.grow_vertical = Control.GROW_DIRECTION_BEGIN
		p.position.y -= 70
		x[1].add_theme_constant_override("h_separation", 18)
		x[1].add_theme_constant_override("v_separation", 8)
		p.add_child(x[1])
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.visible = false
		root.add_child(p)
	_lab(_status, 17, "#ffffff")
	_status.add_theme_stylebox_override("normal", _sb("#1b2740cc", 10, 10))
	_status.position = Vector2(20, 20)
	root.add_child(_status)
	_lab(_toast, 20, "#ffffff")
	_toast.add_theme_stylebox_override("normal", _sb("#1b2740e6", 10, 12))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.position.y = 24
	_toast.visible = false
	root.add_child(_toast)
	_lab(_hint, 20, "#ffffff")
	_hint.text = Lang.t("点一下画面，用鼠标转动视角")
	_hint.add_theme_stylebox_override("normal", _sb("#1b2740e6", 10, 12))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.position.y += 60
	_hint.visible = false
	root.add_child(_hint)
	# 细看面板
	_panel.add_theme_stylebox_override("panel", _sb("#f7f4ea", 18, 22))
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 90
	_panel.offset_right = -90
	_panel.offset_top = 60
	_panel.offset_bottom = -60
	_panel.visible = false
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 14)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.15
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	head.add_child(_lab(_title, 28, "#26324a"))
	_new_name.visible = false
	_new_name.max_length = 14
	_new_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_name.placeholder_text = Lang.t("新名字，回车改好，Esc 不改了")
	_new_name.add_theme_font_size_override("font_size", 22)
	for s in ["normal", "focus"]:
		_new_name.add_theme_stylebox_override(s, _sb("#ffffff", 10, 8))
	_new_name.add_theme_color_override("font_color", Color("#26324a"))
	_new_name.text_submitted.connect(func(t: String):
		_naming(false)
		if t.strip_edges() and t.strip_edges() != String(_who.get("name", "")):
			rename.emit(_who["id"], t.strip_edges()))
	_new_name.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			_naming(false)
			_new_name.accept_event())
	head.add_child(_new_name)
	_rename.pressed.connect(func(): _naming(not _new_name.visible))
	head.add_child(_rename)
	left.add_child(head)
	_build_viewer(left, root)
	_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_task_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_task_box.add_child(_lab(_task, 18, "#4b566d"))
	_task.resized.connect(_fit_task)
	left.add_child(_task_box)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_entry.placeholder_text = Lang.t("给 ta 派个任务，回车发送，Shift+回车换行")
	_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry.add_theme_stylebox_override("normal", _sb("#ffffff", 10, 12))
	_entry.add_theme_stylebox_override("focus", _sb("#ffffff", 10, 12))
	_entry.add_theme_color_override("font_color", Color("#26324a"))
	_entry.add_theme_color_override("font_placeholder_color", Color("#9aa3b5"))
	_entry.add_theme_color_override("caret_color", Color("#26324a"))
	_entry.sent.connect(func(t: String):
		assign.emit(_who["id"], t.strip_edges() if t.strip_edges() else Lang.t("看一下这些文件。"), _attached.duplicate())
		_attached.clear()
		_show_chips()
		_drafts.erase(_who["id"])
		if _carry:                                    # 带过来的话在这里发出去了：原来那位那里也不留
			_drafts.erase(_carry["from"])
			_carry = {}
		_entry.clear())
	_entry.can_send_empty = func() -> bool: return not _attached.is_empty()
	_entry.pasted.connect(_on_paste)
	Link.works_fresh.connect(func(m: Dictionary): _works_fresh.call_deferred(m))      # 等新清单先到
	Link.clipfiles.connect(func(files: Array):
		if files.is_empty():
			toast(Lang.t("剪贴板里没有图片或文件"), 2.5)
		else:
			attach(files))
	_chips.add_theme_constant_override("h_separation", 6)
	_chips.add_theme_constant_override("v_separation", 6)
	_chips.visible = false
	left.add_child(_chips)
	_clip.text = Lang.t("＋ 文件")
	_clip.tooltip_text = Keys.text(Lang.t("带上文件或图片。也可以 Ctrl+V 粘贴，或者把文件拖进窗口"))      # Mac 上写 ⌘V
	_clip.focus_mode = Control.FOCUS_NONE
	_clip.size_flags_vertical = Control.SIZE_SHRINK_END
	_clip.pressed.connect(func():
		_pick.popup_file_dialog())
	_pick.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_pick.access = FileDialog.ACCESS_FILESYSTEM
	_pick.use_native_dialog = true
	_pick.title = Lang.t("带上文件")
	_pick.files_selected.connect(func(paths): attach(Array(paths)))
	add_child(_pick)
	bar.add_child(_clip)
	bar.add_child(_entry)
	_stop.text = Lang.t("停下")
	_stop.pressed.connect(func(): stop.emit(_who["id"]))
	_stop.size_flags_vertical = Control.SIZE_SHRINK_END      # 输入框长高时，按钮留在底下
	bar.add_child(_stop)
	left.add_child(bar)
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", 10)
	_model.text = Lang.t("模型 · effort")
	_model.pressed.connect(_ask_model)
	_move.text = Lang.t("挪工位")
	_move.pressed.connect(func(): move_desk.emit(_who["id"]))
	_home.text = Lang.t("下班")
	_home.pressed.connect(func():
		var id: String = _who["id"]
		close()
		go_home.emit(id))
	_remote_btn.pressed.connect(func(): remote.emit(_who["id"], false))
	_fire.text = Lang.t("请 ta 离职")
	_fire.pressed.connect(_ask_fire)
	var x := _leave
	Pad.label(x, Lang.t("离开"), "Esc")
	x.pressed.connect(close)
	_auto.pressed.connect(func(): set_auto.emit(_who["id"], not _who.get("auto", false)))
	_out.add_item(Lang.t("在 VS Code 里看（ta 的文件夹，对话列表里有 ta）"), 0)
	_out.add_item(Lang.t("在终端里接着聊（claude --resume）"), 1)
	_out.add_theme_font_size_override("font_size", 17)
	_out.id_pressed.connect(func(i):
		if i == 0:
			toast(Opener.folder(String(_who.get("dir", "")), String(_who.get("code", ""))))
		else:
			toast(Opener.terminal(String(_who.get("dir", "")), String(_who.get("resume", "")), String(_who.get("config", ""))), 6.0))
	add_child(_out)
	_code.pressed.connect(func():
		_out.set_item_disabled(1, String(_who.get("resume", "")) == "")
		var r := _code.get_global_rect()
		_out.position = Vector2i(r.position + Vector2(0, -_out.get_contents_minimum_size().y - 8))
		_out.popup())
	_resync.pressed.connect(func():
		Link.send({"type": "resync", "id": _who["id"]})
		toast(Lang.t("正在同步……"), 2.0))
	for b in [_model, _auto, _move, _remote_btn, _home, _fire, _code, _resync]:
		more.add_child(b)
	more.add_spacer(false)
	more.add_child(x)
	left.add_child(more)
	add_child(_models)
	_models.add_theme_font_size_override("font_size", 17)
	_models.add_theme_stylebox_override("panel", _sb("#ffffff", 10, 10))
	_models.add_theme_stylebox_override("hover", _sb("#efeadb", 8, 4))
	for c in ["font_color", "font_hover_color"]:
		_models.add_theme_color_override(c, Color("#26324a"))
	_models.add_theme_color_override("font_separator_color", Color("#6b7488"))
	_models.transparent_bg = true
	_models.index_pressed.connect(func(i):
		if _ids[i].begins_with("effort:"):
			effort.emit(_who["id"], _ids[i].trim_prefix("effort:"))
		elif _ids[i]:
			model.emit(_who["id"], _ids[i]))
	for b in [_stop, x, _move, _remote_btn, _home, _fire, _model, _auto, _code, _clip, _resync]:
		for st in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(st, _sb({"normal": "#26324a", "hover": "#3a4b6e", "pressed": "#1b2740", "disabled": "#b9bfcc"}[st], 10, 11))
	for st in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		for b in [_code, _resync]:
			b.add_theme_color_override(st, Color.WHITE)
	_resync.add_theme_color_override("font_disabled_color", Color("#eef0f5"))
	h.add_child(left)
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_stylebox_override("normal", _sb("#1b2740", 12, 18))
	Md.style(_log)
	_log.resized.connect(func(): if _last: _redraw = 0.1)
	_log.gui_input.connect(_on_log_input)
	_log.meta_clicked.connect(_on_link)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	_left = left
	_right = right
	_cols = h
	var top := HBoxContainer.new()
	Pad.label(_narrow, Lang.t("⇤ 显示文件"), "← →")       # 方向键 / 十字键也能退回来（_turn_key）
	_narrow.tooltip_text = Lang.t("退出对话放大，重新看 ta 做的文件")
	_narrow.focus_mode = Control.FOCUS_NONE
	_narrow.add_theme_font_size_override("font_size", 14)
	for st in ["normal", "hover", "pressed"]:
		_narrow.add_theme_stylebox_override(st, _sb({"normal": "#e8703c", "hover": "#f08752", "pressed": "#c95a2b"}[st], 8, 5))
	_narrow.visible = false
	_narrow.pressed.connect(func(): set_wide(false))
	top.add_child(_narrow)
	top.add_spacer(false)
	_steps.toggle_mode = true
	_steps.button_pressed = show_steps
	_steps.text = Lang.t("隐藏过程") if show_steps else Lang.t("显示过程")
	_steps.tooltip_text = Lang.t("ta 读了哪些文件、跑了哪些命令、命令输出了什么")
	_steps.focus_mode = Control.FOCUS_NONE
	_steps.add_theme_font_size_override("font_size", 14)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		_steps.add_theme_stylebox_override(st, _sb({"normal": "#26324a", "hover": "#3a4b6e", "pressed": "#4a5d86", "hover_pressed": "#566a96"}[st], 8, 5))
	_steps.toggled.connect(func(on: bool):
		show_steps = on
		_steps.text = Lang.t("隐藏过程") if on else Lang.t("显示过程")
		if _last:
			_draw_log())
	top.add_child(_steps)
	right.add_child(top)
	right.add_child(_log)
	h.add_child(right)
	_panel.add_child(h)
	root.add_child(_panel)
	centered(hire, root)
	centered(record, root)
	root.add_child(meet)
	root.add_child(board)
	board.left.connect(close)
	root.add_child(plan)
	plan.left.connect(close)
	centered(wardrobe, root)
	wardrobe.left.connect(close)
	centered(mood, root)
	mood.left.connect(close)
	centered(saves, root)
	saves.left.connect(close)
	mood.want_saves.connect(func():
		mood.close()
		saves.open())
	meet.left.connect(close)
	meet.look.connect(func(st: Station, e: Dictionary):
		meet.close()
		_from_meet = true
		open(st, e)
		Link.send({"type": "detail", "id": e["id"]}))
	_build_grants(root)
	centered(asks, root, 480.0)
	var corner := MarginContainer.new()
	corner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["margin_top", "margin_right"]:
		corner.add_theme_constant_override(s, 20)
	asks.tag.size_flags_horizontal = Control.SIZE_SHRINK_END
	asks.tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	corner.add_child(asks.tag)
	root.add_child(corner)
	asks.answered.connect(func(id, how): answer.emit(id, how))
	_lab(_keys, 16, "#ffffff")
	_keys.text = _key_bar()
	Pad.watch(func(): _keys.text = _key_bar())          # 换成手柄：变成 Y 人事、LB+A 开会……
	Pad.watch(_big_info_text)
	_keys.add_theme_stylebox_override("normal", _sb("#1b274099", 10, 9))
	_keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_keys.position += Vector2(20, -20)
	root.add_child(_keys)
	root.move_child(_keys, mini_view.get_index() + 1)       # 垫在各个面板底下：设置面板很高时，按键说明不会盖住最底下那排按钮
	root.add_child(_zoom)
	asks.get_parent().move_to_front()
	_toast.move_to_front()
	_show_status()

func _key_bar() -> String:
	var parts: Array = KEYS.map(func(x): return "%s %s" % [Pad.key(x[0]), Lang.t(x[1])])
	if Lang.english():                             # 英文长：分两行
		return "   ".join(parts.slice(0, 4)) + "\n" + "   ".join(parts.slice(4))
	return "   ".join(parts)

## 准星对着什么，能按哪些键
func prompt(name_: String, keys: Array) -> void:
	_fill(_prompt, _prompt_row, Words.say(name_), keys)

## 对着小动物时，上面再多一行：摸头、给糖、请咖啡
func prompt_buddy(name_: String, keys: Array) -> void:
	_fill(_buddy, _buddy_row, name_, keys)
	_buddy.position.y = _prompt.position.y - (_buddy.size.y + 10 if _prompt.visible else 0.0)

## 一排按键提示：太长就折成几行（最宽占屏幕的 70%），按键和它的说明不拆开
func _fill(box_: PanelContainer, row: Container, name_: String, keys: Array) -> void:
	box_.visible = name_ != ""
	keys = keys.map(func(x): return [Pad.key(x[0]), x[1]]).filter(func(x): return x[0] != "")      # 键名跟着设备换；手柄上没有的（双击……）不写
	var k := name_ + str(keys)
	if k == box_.get_meta("k", "") or name_ == "":
		return
	box_.set_meta("k", k)
	for c in row.get_children():
		c.free()
	var n := _lab(Label.new(), 20, "#ffffff")
	n.text = name_
	row.add_child(n)
	for x in keys:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 7)
		var b := _lab(Label.new(), 18, "#1b2740")
		b.text = " %s " % x[0]
		b.add_theme_stylebox_override("normal", _sb("#f4f1e6", 5, 2))
		pair.add_child(b)
		var t := _lab(Label.new(), 18, "#c9d3e8")
		t.text = x[1]
		pair.add_child(t)
		row.add_child(pair)
	var want := 0.0
	for c in row.get_children():
		want += (c as Control).get_combined_minimum_size().x + 18.0
	row.custom_minimum_size.x = minf(want, get_viewport().get_visible_rect().size.x * 0.7)
	box_.reset_size()
	_center.call_deferred(box_)

## 宽度变了以后放回屏幕正中
func _center(box_: PanelContainer) -> void:
	box_.reset_size()
	await get_tree().process_frame                 # 折行要排过一遍才知道有多高
	box_.reset_size()
	var w := box_.size.x
	box_.offset_left = -w / 2.0
	box_.offset_right = w / 2.0
	if box_ == _prompt:
		_buddy.position.y = _prompt.position.y - (_buddy.size.y + 10 if _prompt.visible else 0.0)

# ---- 看成果：大图、左右箭头、一排缩略图
func _build_viewer(left: VBoxContainer, root: Control) -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _sb("#111a2c", 12, 8))
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(_screen)
	_screen.clip_contents = true
	_screen.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_screen.gui_input.connect(_on_view_input)
	_screen.set_meta("wheel", true)                  # 滚轮是翻页：手柄右摇杆在这上面也送滚轮（pad.gd wheel）
	var sides := HBoxContainer.new()
	sides.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for x in [[_prev, "‹", -1], [_next, "›", 1]]:
		var b: Button = x[0]
		b.text = x[1]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_font_size_override("font_size", 34)
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, _sb({"normal": "#1b2740b0", "hover": "#e8703c", "pressed": "#c95a2b"}[st], 24, 14))
		b.pressed.connect(func(): _st.turn(x[2]))
		sides.add_child(b)
		if x[2] < 0:
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sides.add_child(gap)
	frame.add_child(sides)
	_viewer.add_theme_constant_override("separation", 14)
	_viewer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_viewer)
	left = _viewer                                 # 下面三样都放进看文件的这一块，对话放大时一起藏起来
	left.add_child(frame)
	var row := HBoxContainer.new()
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_lab(_info, 17, "#26324a"))
	_folder = button(Lang.t("在文件夹里显示"))
	_folder.pressed.connect(func():
		var i := _st.showing()
		if i >= 0:
			OS.shell_show_in_file_manager(_st.works[i]["file"]))
	_launch.pressed.connect(launch)
	row.add_child(_launch)
	row.add_child(_folder)
	_refresh = button(Lang.t("刷新"))
	_refresh.tooltip_text = Lang.t("再看一遍 ta 做过的东西：文件改过的换成新的；在远程电脑上干活的，去那边把改过的拿回来")
	_refresh.pressed.connect(func():
		if _who.has("id"):
			Link.send({"type": "works_refresh", "id": _who["id"], "far": true})
			toast(Lang.t("在刷新 %s 做过的东西…") % _who.get("name", "")))
	row.add_child(_refresh)
	left.add_child(row)
	_strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_strip.custom_minimum_size.y = 84
	_tiles.add_theme_constant_override("separation", 8)
	_strip.add_child(_tiles)
	left.add_child(_strip)
	# 点一下大图，铺满窗口看
	_zoom.add_theme_stylebox_override("panel", _sb("#0c1220f5", 0, 0))
	_zoom.set_anchors_preset(Control.PRESET_FULL_RECT)
	_zoom.visible = false
	_big.set_anchors_preset(Control.PRESET_FULL_RECT)
	_big.offset_left = 30
	_big.offset_right = -30
	_big.offset_top = 24
	_big.offset_bottom = -64
	_big.px = 3200
	_big.clip_contents = true
	_big.gui_input.connect(_on_big_input)
	_big.set_meta("wheel", true)
	_zoom.add_child(_big)
	Works.single = Prefs.take("single_page", false)
	_read.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_read.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_read.position += Vector2(-36, 30)
	_read.add_theme_constant_override("separation", 6)
	_single.toggle_mode = true
	_single.button_pressed = Works.single
	_single.text = Lang.t("单页") if Works.single else Lang.t("双页")
	_single.tooltip_text = Lang.t("多页的文件：一页一页看，还是像书一样两页并排（D）")
	_single.toggled.connect(func(on): _set_single(on))
	_read.add_child(_single)
	for b in [[Lang.t("－"), Keys.text(Lang.t("缩小（Ctrl+滚轮、减号）")), 1.0 / 1.4], [Lang.t("＋"), Keys.text(Lang.t("放大（Ctrl+滚轮、加号）；放大后按住拖动")), 1.4], [Lang.t("整页"), Lang.t("回到整页（0）"), 0.0]]:
		var x := Button.new()
		x.text = b[0]
		x.tooltip_text = b[1]
		x.pressed.connect(func(): _zoom_by(b[2]))
		_read.add_child(x)
	for x in _read.get_children():
		x.focus_mode = Control.FOCUS_NONE
		x.add_theme_font_size_override("font_size", 17)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			x.add_theme_stylebox_override(st, _sb({"normal": "#26324acc", "hover": "#3a4b6e", "pressed": "#4a5d86", "hover_pressed": "#566a96"}[st], 8, 7))
	_zoom.add_child(_read)
	_lab(_big_info, 19, "#ffffff")
	_big_info.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_big_info.offset_top = -48
	_big_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom.add_child(_big_info)

func _on_view_input(ev: InputEvent) -> void:
	if ev is InputEventPanGesture:                 # Mac 触控板双指上下滑：翻页（触控板不发滚轮，发的是这个）
		_pan_flip(ev.delta.y)
		return
	if not ev is InputEventMouseButton or not ev.pressed:
		return
	match ev.button_index:
		MOUSE_BUTTON_LEFT when ev.double_click:
			_pending = 0.0
			launch()
		MOUSE_BUTTON_LEFT:
			_pending = 0.28
		MOUSE_BUTTON_WHEEL_UP: _st.flip(-1)
		MOUSE_BUTTON_WHEEL_DOWN: _st.flip(1)

## 放大看的大图：Ctrl+滚轮放大缩小，放大后按住拖动、滚轮上下挪；没放大时滚轮翻页。点一下回去，双击用电脑上的程序打开
func _on_big_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var up: bool = ev.button_index == MOUSE_BUTTON_WHEEL_UP
		if ev.ctrl_pressed or Keys.mac() and ev.meta_pressed:      # Mac 上 ⌘+滚轮
			_big.zoom_at(ev.position, 1.15 if up else 1.0 / 1.15)
		elif _big.zoom > 1.0:
			_big.drag(Vector2(0, 90 if up else -90))
		else:
			_st.flip(-1 if up else 1)
		_big_info_text()
		_big.accept_event()
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed and ev.double_click:
			_pending = 0.0
			_press = Vector2.INF
			launch()
		elif ev.pressed:
			_press = ev.position
			_dragged = false
		elif _press != Vector2.INF:
			if not _dragged:
				_pending = 0.28                       # 点一下：回到面板
			_press = Vector2.INF
	elif ev is InputEventMouseMotion and _press != Vector2.INF and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if _dragged or ev.position.distance_to(_press) > 5.0:
			_dragged = true
			_big.drag(ev.relative)
	elif ev is InputEventMagnifyGesture:           # 触控板双指捏合：放大缩小
		_big.zoom_at(ev.position, ev.factor)
		_big_info_text()
		_big.accept_event()
	elif ev is InputEventPanGesture:               # 触控板双指滑：放大了就挪，没放大就翻页
		if _big.zoom > 1.0:
			_big.drag(-ev.delta * 12.0)
		else:
			_pan_flip(ev.delta.y)
		_big.accept_event()

## 触控板一次滑动会连着来很多小段：攒够一段再翻一页
var _pan := 0.0
func _pan_flip(dy: float) -> void:
	_pan += dy
	if absf(_pan) >= 3.0 and is_instance_valid(_st):
		_st.flip(1 if _pan > 0.0 else -1)
		_pan = 0.0
		_big_info_text()

func _zoom_by(k: float) -> void:
	if k <= 0.0:
		_big.fit()
	else:
		_big.zoom_at(_big.size / 2, k)
	_big_info_text()

func _set_single(on: bool) -> void:
	Works.single = on
	Prefs.keep("single_page", on)
	_single.set_pressed_no_signal(on)
	_single.text = Lang.t("单页") if on else Lang.t("双页")
	_seen_at = ""

func _big_info_text() -> void:
	if not _zoom.visible or not is_instance_valid(_st):
		return
	var n := Works.total(_st.works[_st.showing()]) if _st.showing() >= 0 else 1
	var bigger := Lang.t("　%s 缩放") % "LB / RB" if Pad.on else Keys.text(Lang.t("　Ctrl+滚轮放大"))      # 手柄：LB/RB 缩放（pad.gd）；Mac 上写 ⌘
	_big_info.text = _info.text + Lang.t("　　　← → 换一样") + (Lang.t("　↑ ↓ 翻页") if n > 1 else "") + (Lang.t("　放大 %d%%，按住拖动") % roundi(_big.zoom * 100) if _big.zoom > 1.0 else bigger) + Lang.t("　%s 返回") % Pad.key("Esc")

## 用电脑上的程序打开正显示的这一样，窗口弹在游戏外面
func launch() -> void:
	var i := _st.showing()
	if i >= 0:
		toast(Opener.open(_st.works[i]["file"]))

func _show_works() -> void:
	if not is_instance_valid(_st) or _st.data.get("id", "") != _who["id"]:      # 人搬走或下班了
		return
	var list := _st.works
	if list != _seen_works:
		_seen_works = list
		_seen_at = ""
		for c in _tiles.get_children():
			c.free()
		for i in range(-1, list.size()) if not list.is_empty() else []:
			_tiles.add_child(_tile(i, {} if i < 0 else list[i]))
	_strip.visible = not list.is_empty()
	var i := _st.showing()
	var at := "%d|%d|%d" % [i, _st.page, Works.total(list[i]) if i >= 0 else 0]
	if at == _seen_at:
		return
	_seen_at = at
	_prev.visible = not list.is_empty()
	_next.visible = _prev.visible
	_folder.visible = i >= 0
	_launch.visible = i >= 0 and Opener.way(list[i]["file"]) != ""
	for c in _tiles.get_children():
		var on: bool = c.get_meta("i") == i
		c.add_theme_stylebox_override("panel", _sb("#e8703c" if on else "#d9d3c2", 8, 3))
		if on:
			_strip.ensure_control_visible.call_deferred(c)
	if i < 0:
		_screen.put({}, 0, _st.texture())
		_info.text = Lang.t("现在的屏幕") + (Lang.t("　·　点下面的小图，看 ta 做过的 %d 样东西") % list.size() if not list.is_empty() else "")
		if _zoom.visible:                                # 放大的也是实时的屏幕（同一张会动的画）
			_big.put({}, 0, _st.texture())
			_read.visible = false
			_single.visible = false
			_big_info_text()
		return
	var w: Dictionary = list[i]
	_screen.put(w, _st.page)
	var n := Works.total(w)
	var last := mini(n, _st.page + (2 if Works.spread(w) else 1))
	_info.text = Lang.t("%d / %d　%s%s　·　%s　·　%s%s") % [i + 1, list.size(), w["name"], Lang.t("　第 %s 页，共 %d 页") % [str(last) if last == _st.page + 1 else "%d–%d" % [_st.page + 1, last], n] if n > 1 else "", Lang.t(Works.NAMES[w["kind"]]), Works.when(w), Lang.t("　·　%s做的") % w["by"] if w.get("by") else ""]
	if _zoom.visible:
		_big.put(w, _st.page)
		_read.visible = true
		_single.visible = n > 1 and Works.readable(w) == false
		_big_info_text()

func _tile(i: int, w: Dictionary) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_meta("i", i)
	p.tooltip_text = Lang.t("现在的屏幕") if i < 0 else w["name"]
	var v := WorkView.new()
	v.custom_minimum_size = Vector2(108, 62)
	v.clip_contents = true
	v.px = 256
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.put(w, 0, _st.texture() if i < 0 else null)
	p.add_child(v)
	p.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.double_click:
				launch()                              # 开第一下选中的那个：选中后这排图可能已经滚动了
			else:
				_st.turn_to(i))
	return p

## 方向键翻页；正在打字时留给输入框
func _turn_key(k: Key) -> bool:
	var typing := (get_viewport().gui_get_focus_owner() == _entry and _entry.text != "" or _new_name.visible) and not _zoom.visible      # 改名时方向键是挪光标
	if typing or not is_instance_valid(_st):
		return false
	if wide and not _zoom.visible and k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN]:
		set_wide(false)                              # 对话放大着、看不见文件：方向键（手柄十字键）先把文件露出来（老板 2026-12-30 手柄点不到“显示文件”）
		return true
	if _st.works.is_empty():
		return false
	match k:
		KEY_LEFT: _st.turn(-1)
		KEY_RIGHT: _st.turn(1)
		KEY_UP, KEY_PAGEUP: _st.flip(-1)
		KEY_DOWN, KEY_PAGEDOWN: _st.flip(1)
		_: return false
	return true

# ---- 已经给出的许可：随时能看、能收回
func _build_grants(root: Control) -> void:
	_grants_panel.add_theme_stylebox_override("panel", _sb("#f7f4ea", 18, 24))
	_grants_list.add_theme_constant_override("separation", 10)
	_grants_list.custom_minimum_size.x = 640
	_grants_panel.add_child(_grants_list)
	_grants_panel.visible = false
	centered(_grants_panel, root)

func set_grants(list: Array) -> void:
	_grants = list
	if _grants_panel.visible:
		open_grants()

func open_grants() -> void:
	for c in _grants_list.get_children():
		c.free()
	var t := _lab(Label.new(), 28, "#26324a")
	t.text = Lang.t("一直允许的事")
	_grants_list.add_child(t)
	var n := _lab(Label.new(), 16, "#6b7488")
	n.text = "" if _grants else Lang.t("还没有")
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_grants_list.add_child(n)
	for g in _grants:
		var h := HBoxContainer.new()
		var l := _lab(Label.new(), 18, "#26324a")
		l.text = g
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var b := button(Lang.t("收回"))
		b.pressed.connect(func(): revoke.emit(g))
		h.add_child(b)
		_grants_list.add_child(h)
	var x := button(Lang.t("关闭"))
	Pad.label(x, Lang.t("关闭"), "Esc")
	x.pressed.connect(close)
	_grants_list.add_child(x)
	_grants_panel.visible = true

func toast(t: String, sec := 2.6) -> void:
	_toast.text = Words.say(t)              # 战舰上老板叫舰长、领导叫指挥官
	_toast.visible = true
	_toast_left = sec

func set_mode(m: String) -> void:
	_mode = m
	_show_status()

func set_online(v: bool) -> void:
	_online = v
	_show_status()

## 各家的额度，用过哪家才显示哪家
func set_budgets(b: Dictionary) -> void:
	_budgets = b
	_show_status()

func _show_status() -> void:
	var s := Lang.t("后台没有连上")
	if _online:
		s = Lang.t("模拟模式") if _mode == "mock" else Lang.t("真实模式")
		if alone and _mode != "mock":
			s += "\n" + Lang.t("没找到能用的 agent：按 %s 看看") % Pad.key("N")
		for d in _budgets if _mode != "mock" else {}:
			var b: Dictionary = _budgets[d]
			if Hud.out(b):                             # 用完了：说几点恢复
				s += Lang.t("\n%s 额度用完%s") % [_payer(d), Lang.t("，%s 恢复") % Hud.when(float(b["until"])) if b.get("until") else ""]
				continue
			if b.get("fiveHour") == null:
				continue
			s += Lang.t("\n%s 额度已用：5 小时 %d%%") % [_payer(d), roundi(b["fiveHour"] * 100)]
			if b.get("sevenDay") != null:
				s += Lang.t(" · 本周 %d%%") % roundi(b["sevenDay"] * 100)
			var ago := (Time.get_unix_time_from_system() * 1000.0 - float(b.get("at", 0))) / 60000.0
			if b.get("at") and ago >= 3.0:                  # 上次开门时看到的：说一声是多久以前的
				s += Lang.t("（%s前）") % (Lang.t("%d 分钟") % ago if ago < 90 else Lang.t("%d 小时") % roundi(ago / 60.0) if ago < 48 * 60 else Lang.t("%d 天") % roundi(ago / 1440.0))
	_status.text = s

## 额度是谁的：“claude”是这台电脑登录的；“claude@my-server”是那边登录的
func _payer(d: String) -> String:
	var k := d.get_slice("@", 0)
	return String(hire.deps.get(k, {}).get("name", k)).get_slice(" ", 0) + (Lang.t("（%s）") % d.substr(k.length() + 1) if "@" in d else "")

static func purse(e: Dictionary) -> String:
	return e.get("purse", e.get("department", ""))

## 这一家的额度现在是不是用完了（过了恢复时间就不算）
static func out(b: Dictionary) -> bool:
	return b.get("out", false) and (b.get("until") == null or float(b["until"]) > Time.get_unix_time_from_system() * 1000.0)

## 毫秒时间 → “15:30”“明天 3:00”“1月2日 9:00”
static func when(ms: float) -> String:
	var tz: int = Time.get_time_zone_from_system()["bias"] * 60
	var d := Time.get_datetime_dict_from_unix_time(int(ms / 1000.0) + tz)
	var now := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) + tz)
	var tomorrow := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) + tz + 86400)
	var hm := "%d:%02d" % [d["hour"], d["minute"]]
	if d["day"] == now["day"] and d["month"] == now["month"]:
		return hm
	if d["day"] == tomorrow["day"] and d["month"] == tomorrow["month"]:
		return Lang.t("明天 ") + hm
	return Lang.t("%d月%d日 %s") % [d["month"], d["day"], hm]

## 远程办公：在岗、能干活，但没有工位，不在楼里（自己选的，或者这边坐不下）
static func wfh(e: Dictionary) -> bool:
	if e.get("presence", "here") != "here" or e.get("gone", false) or e.get("role", "") == "helper":
		return false
	var d = e.get("desk")
	return not (d is String and d != "")

## 不在楼里：远程办公或下班了（都能照常说话、派活——只是小动物不在工位上；用户 2026-12-29）
static func offsite(e: Dictionary) -> bool:
	if e.is_empty() or e.get("gone", false) or e.get("role", "") == "helper":
		return false
	return e.get("presence", "here") != "here" or wfh(e)

## 远程工作：下班了（不在楼里）却在干活——被老板或同事派了活（用户 2026-12-29：远程工作是下班的一种状态）
static func busy_off(e: Dictionary) -> bool:
	return offsite(e) and e.get("status", "") in ["working", "waiting"]

## 面板开着的是谁（没开是空的）
func showing() -> String:
	return String(_who.get("id", "")) if _panel.visible else ""

## 面板开着的这位换了工位（远程 ↔ 公司里）：跟着换，屏幕和做过的东西接着看；没有了就关掉
func swap_station(id: String, st: Station) -> void:
	if not _panel.visible or _who.get("id", "") != id:
		return
	if st == null:
		close()
		return
	if is_instance_valid(_st):
		_st.watched = false
	_st = st
	st.watched = true
	_seen_works = []
	_seen_at = ""
	refresh(_who)

func is_open() -> bool:
	return _panel.visible or hire.visible or _grants_panel.visible or meet.visible or plan.visible or wardrobe.visible or mood.visible or board.visible or saves.visible

## 换个模型接着干，记忆还在
func _ask_model() -> void:
	var d: String = _who["department"]
	if hire.deps.get(d, {}).get("more", false):
		want_models.emit(d)
	_list_models()
	var r := _model.get_global_rect()
	_models.position = Vector2i(r.position + Vector2(0, -_models.get_contents_minimum_size().y - 8))
	_models.popup()

func _list_models() -> void:
	var d: Dictionary = hire.deps.get(_who["department"], {})
	var models: Array = d.get("models", [])
	_models.clear()
	_ids = []
	for m in models:
		_models.add_radio_check_item(Lang.t("%s %s") % [m["name"], m["id"]])
		_ids.append(m["id"])
	if d.get("more", false):
		_models.add_separator(Lang.t("别的") if hire.more.has(d["id"]) else Lang.t("正在问还有哪些…"))
		_ids.append("")
		for m in hire.more.get(d["id"], []):
			if not models.any(func(x): return x.get("model") == m["id"]):
				_models.add_radio_check_item(Lang.t("%s　%s") % [m["name"], Lang.t("免费") if m["free"] else Lang.t("按量计费")])
				_ids.append(m["id"])
	if d.get("efforts"):
		_models.add_separator("effort")
		_ids.append("")
		for k in [""] + d["efforts"]:
			_models.add_radio_check_item(Lang.t(EFFORTS.get(k, k)))
			_ids.append("effort:" + k)
	for i in _ids.size():
		_models.set_item_checked(i, _ids[i] == _who["model"] or _ids[i] == "effort:" + String(_who.get("effort", "")))
	_models.max_size = Vector2i(700, 520)

func set_models(m: Dictionary) -> void:
	hire.set_models(m["department"], m["items"], m.get("error", ""))
	if _models.visible and _who["department"] == m["department"]:
		var bottom := _models.position.y + _models.size.y
		_list_models()
		_models.reset_size()
		_models.position.y = maxi(8, bottom - _models.size.y)

var _sure := 0.0
func _ask_fire() -> void:
	if _sure > 0.0:
		_sure = 0.0
		var id: String = _who["id"]
		close()
		fire.emit(id)
	else:
		_sure = 3.0
		_fire.text = Lang.t("再点一次确认")

func sticky(t: String) -> void:
	_toast.text = t
	_toast.visible = t != ""
	_toast_left = 0.0

## 关面板时把没发的话存到这位名下（原样带过来、没动过的不算 ta 的）
func _park() -> void:
	var id: String = _who.get("id", "")
	if id == "":
		return
	var bar := _log.get_v_scroll_bar()
	_views[id] = {"at": Time.get_ticks_msec(), "wide": wide, "mini": minimal, "scroll": bar.value, "end": bar.value >= bar.max_value - bar.page - 4.0}
	_last_id = id
	var moved: bool = _carry and _entry.text == _carry["text"] and _attached.is_empty()
	if (_entry.text.strip_edges() == "" and _attached.is_empty()) or moved:
		_drafts.erase(id)
	else:
		_drafts[id] = {"text": _entry.text, "files": _attached.duplicate()}

## 开面板：先拿 ta 自己没发的话；ta 没有，就把上一位没发的带过来（问错人时不用重打）
func _unpark(id: String) -> void:
	var mine: Dictionary = _drafts.get(id, {})
	var from: Dictionary = _drafts.get(_last_id, {}) if _last_id != id else {}
	_carry = {}
	if mine:
		_entry.text = mine["text"]
		_attached = mine["files"].duplicate()
	elif from and from["text"].strip_edges() != "":
		_entry.text = from["text"]
		_attached = []
		_carry = {"from": _last_id, "text": from["text"]}
	else:
		_entry.text = ""
		_attached = []
	_entry.set_caret_line(_entry.get_line_count() - 1)
	_entry.set_caret_column(_entry.get_line(_entry.get_line_count() - 1).length())
	_show_chips()

func open(st: Station, e: Dictionary) -> void:
	if _panel.visible and _who.get("id", "") != e.get("id", ""):
		_park()
	_st = st
	_unpark(String(e.get("id", "")))
	_who = e
	st.watched = true
	var seen: Dictionary = _views.get(String(e.get("id", "")), {})
	if seen and Time.get_ticks_msec() - int(seen["at"]) > VIEW_KEEP:
		seen = {}
	_scroll_back = seen if seen and not seen["end"] else {}          # 上次停在最底下的，照常跟着最新的
	set_wide(bool(seen["wide"]) if seen and seen.get("mini") == minimal else minimal)  # 极简模式：对话占满右边，像聊天软件；要看屏幕点“缩小对话”（用户 2026-12-28：东西挤在左边）。几分钟内再打开：回到上次放大没放大
	_seen_works = []
	_seen_at = ""
	for c in _tiles.get_children():
		c.free()
	_log.clear()
	_last = {}
	_drawn = ""
	_panel.visible = true
	var helper: bool = e["role"] == "helper"
	for c in [_entry, _stop, _move, _remote_btn, _home, _fire, _model, _auto]:
		c.visible = not helper
	_model.visible = not helper and e.get("department") != "demo"      # “模拟”员工没有模型和 effort 可换
	_code.visible = not helper and e.get("department") == "claude" and String(e.get("dir", "")) != ""
	_move.visible = not helper and not minimal        # 挪工位要在办公室里摆
	_rename.visible = not helper                      # 临时帮手做完就走，不用改名
	_naming(false)
	_refresh.visible = not helper
	_want = ""
	if not helper and not e.get("far", false):          # 打开时顺手看一眼本地文件有没有改过（远程的要点“刷新”才去拿）
		Link.send({"type": "works_refresh", "id": e["id"], "quiet": true})
	refresh(e)
	_show_works()
	_entry.grab_focus.call_deferred()
	mini_view.current = String(e.get("id", ""))
	mini_view.refresh(true)

## 改名的输入框：开着时盖住标题
func _naming(on: bool) -> void:
	_new_name.visible = on
	_title.visible = not on
	_rename.text = Lang.t("不改了") if on else Lang.t("改名")
	if on:
		_new_name.text = String(_who.get("name", ""))
		_new_name.grab_focus()
		_new_name.select_all()
	else:
		_entry.grab_focus.call_deferred()

## 极简模式开关：左边一列名单，对话面板放在它右边；办公室里才用得上的提示都收起来
func set_mini(on: bool) -> void:
	minimal = on
	mini_view.visible = on
	_panel.offset_left = MiniView.WIDE + 20.0 if on else 90.0
	_panel.offset_right = -20.0 if on else -90.0
	_panel.offset_top = 20.0 if on else 60.0
	_panel.offset_bottom = -20.0 if on else -60.0
	_status.visible = not on
	_dot.visible = not on
	_keys.visible = not on                  # 极简模式的按键说明写在左边那一列底下
	mood.set_mini(on)
	for p in [_prompt, _buddy, _hint]:
		p.visible = false
	mini_view.refresh(true)

func close() -> void:
	if _panel.visible:
		_park()
	if _panel.visible and _who.get("role") != "helper" and _who.get("status") in ["done", "error"]:
		seen.emit(_who["id"])
	_panel.visible = false
	_zoom.visible = false
	asks.away()
	_pending = 0.0
	_grants_panel.visible = false
	plan.close()
	wardrobe.close()
	mood.close()
	saves.close()
	if is_instance_valid(_st):
		_st.watched = false
	if _from_board:                                # 从看板点进去的：回到看板，停在刚才翻到的地方
		_from_board = false
		board.open(board.board, true)
		return
	board.close()
	if _from_meet:
		_from_meet = false
		meet.open()
		return
	meet.close()
	mini_view.current = ""
	mini_view.refresh(true)
	closed.emit()

func refresh(e: Dictionary) -> void:
	meet.refresh()
	if not _panel.visible or _who["id"] != e["id"]:
		return
	_who = e
	var job: String = Lang.t(String(e["title"])) + (Words.say(Lang.t("（领导）")) if e["role"] == "lead" and e["title"] not in ["", "领导"] else "")
	_title.text = " · ".join([e["name"], job if job else post(e), "🖥 " + e["place"] if e.get("far") else "", String(e["model"]).get_file(), "effort " + e["effort"] if e.get("effort") else ""].filter(func(x): return x != ""))
	_task.text = (Lang.t("%s：%s") % [e["by"] + Lang.t("派的活") if e.get("by") else Lang.t("任务"), e["task"]]) if e.get("task") else (Lang.t("接着以前的对话“%s”") % e["from"] if e.get("from") else Lang.t("现在没有任务。"))
	if e.get("next"):
		_task.text += Lang.t("\n接下来：") + String(e["next"]).replace("\n", Lang.t("；"))
	if e.get("link"):
		_task.text += "\n" + e["link"]
	var busy: bool = e.get("status") in ["working", "waiting"]
	_stop.disabled = not busy
	_stop.text = Lang.t("不等了") if e.get("kind") == "bg" else Lang.t("停下")          # 只在等后台的测试、训练：点了算这一轮交付
	_stop.tooltip_text = Lang.t("ta 这一轮已经说完了，只在等后台的事（测试、训练）。不等了：这一轮算交付，后台那些也停掉") if e.get("kind") == "bg" else ""
	_auto.text = Lang.t("请示：自动") if e.get("auto") else Lang.t("请示：每次问我")
	_auto.tooltip_text = Lang.t("点一下换成") + (Lang.t("“每次问我”：") + Lang.t(ASKS) if e.get("auto") else Lang.t("“自动”：") + Lang.t(AUTO))
	_entry.placeholder_text = Lang.t("不同意的话，在这里告诉 ta 该怎么做") if e.get("status") == "waiting" else Lang.t("ta 在忙。写下来，做完手上的就接着做") if busy else Lang.t("给 ta 派个任务，回车发送，Shift+回车换行")
	_fire.disabled = busy
	_home.disabled = false                         # 在干活也能下班：离开楼里接着干（用户 2026-12-29）
	if e.get("role") != "helper":
		var off: bool = e.get("presence", "here") != "here"
		_remote_btn.text = Lang.t("回公司")
		_remote_btn.visible = Hud.offsite(e)         # 不在楼里的才有；下班的给 ta 说句话就远程工作了
		_home.visible = not off
		_move.visible = not minimal and not Hud.offsite(e)
	_resync.visible = String(e.get("from", "")) != "" and e.get("role") != "helper"
	_resync.disabled = busy
	if _dirty <= 0.0:                               # 边写边显示时一秒变好多次：最多一秒要一次记录
		_dirty = 0.15 if Time.get_ticks_msec() - _asked_at > 1000 else 1.0 - (Time.get_ticks_msec() - _asked_at) / 1000.0

## 带上文件：paths 是电脑上的路径。返回带上了几个
func attach(paths: Array) -> int:
	var n := 0
	for p in paths:
		var f := String(p)
		if not FileAccess.file_exists(f):
			continue
		if _attached.any(func(a): return a.get("path") == f):
			continue
		var h := FileAccess.open(f, FileAccess.READ)
		if h and h.get_length() > ATTACH_MAX:
			toast(Lang.t("%s 超过 50 MB，没带上") % f.get_file(), 3.0)
			continue
		_attached.append({"path": f})
		n += 1
	_show_chips()
	if n == 0 and not paths.is_empty():
		toast(Lang.t("没有能带上的文件（文件夹带不了）"), 2.5)
	return n

## Ctrl+V：剪贴板里是图就存成图带上；不是字的，问后台是不是在资源管理器里复制的文件
## 刚才那句没发出去：放回输入框（还在和 ta 说话、框里没写新的），不然记进 ta 的草稿
func unsend(id: String, text: String, files: Array) -> void:
	var t := "" if text == Lang.t("看一下这些文件。") and not files.is_empty() else text
	if is_open() and _who.get("id") == id and _entry.text.strip_edges() == "" and _attached.is_empty():
		_entry.text = t
		_attached = files.duplicate()
		_show_chips()
	elif not _drafts.has(id):
		_drafts[id] = {"text": t, "files": files.duplicate()}

func _on_paste(what: String) -> void:
	if what == "image":
		var img := DisplayServer.clipboard_get_image()
		if img == null or img.is_empty():
			return
		var png := img.save_png_to_buffer()
		var t := Time.get_datetime_dict_from_system()
		_attached.append({"name": Lang.t("粘贴的图片 %02d%02d%02d.png") % [t["hour"], t["minute"], t["second"]], "data": Marshalls.raw_to_base64(png), "size": Vector2i(img.get_width(), img.get_height())})
		_show_chips()
	else:
		Link.send({"type": "clipfiles"})

func _show_chips() -> void:
	for c in _chips.get_children():
		c.free()
	for i in _attached.size():
		var a: Dictionary = _attached[i]
		var b := Button.new()
		var name_: String = String(a.get("path", "")).get_file() if a.has("path") else a["name"]
		b.text = "%s %s  ✕" % ["🖼" if name_.get_extension().to_lower() in ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg"] else "📄", name_.left(28)]
		b.tooltip_text = Lang.t("点一下拿掉")
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, _sb({"normal": "#e6e0cf", "hover": "#efc9b8", "pressed": "#efc9b8"}[st], 8, 5))
		for st in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(st, Color("#26324a"))
		b.pressed.connect(func():
			_attached.remove_at(i)
			_show_chips.call_deferred())                  # 按钮自己的信号里不能删掉自己
		_chips.add_child(b)
	_chips.visible = not _attached.is_empty()

## 最多 4 行高，再多就在格子里滚动
func _fit_task() -> void:
	var line := _task.get_line_height() + _task.get_theme_constant("line_spacing")
	_task_box.custom_minimum_size.y = minf(_task.get_combined_minimum_size().y, line * 4.0 + 4.0)

func set_detail(d: Dictionary) -> void:
	if not _panel.visible or _who["id"] != d["id"]:
		return
	var log: Array = d.get("log", [])
	var sig := "%s|%d|%s|%d" % [d["id"], log.size(), str(log[-1]["t"]) if log else "", String(log[-1]["label"]).length() if log else 0]
	_last = d
	if sig == _drawn:
		return
	_drawn = sig
	_draw_log()

## 公式排好的图回来了
func got_math(m: Dictionary) -> void:
	if not Md.got(m):
		return
	record.got_math()
	if _panel.visible and _last:
		_redraw = 0.15                              # 一下子回来好几张，攒一攒再重画

func _draw_log() -> void:
	_redraw = -1.0
	ChatLog.draw(_log, _last.get("log", []), show_steps)
	if _scroll_back and not _last.get("log", []).is_empty():      # 几分钟内再打开：滚回上次看到的地方（记录到了、排版好了再滚）
		var to: float = _scroll_back["scroll"]
		_scroll_back = {}
		_log.scroll_following = false
		await get_tree().process_frame
		await get_tree().process_frame
		_log.get_v_scroll_bar().value = to
		_log.scroll_following = true

## 对话放大 / 退回来：把右边那一列挪到左边看文件那块的位置，输入框和按钮还在下面
func set_wide(on: bool) -> void:
	_wide_in = 0.0
	if on == wide:
		return
	wide = on
	_narrow.visible = on
	_viewer.visible = not on
	_right.get_parent().remove_child(_right)
	if on:
		_left.add_child(_right)
		_left.move_child(_right, _viewer.get_index() + 1)
	else:
		_cols.add_child(_right)
	_redraw = 0.1                                  # 宽度变了，排版重来

## 单击对话（不是拖着选字、不是双击选词）就放大
func _on_log_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	if ev.pressed:
		_wide_in = 0.0
		_log_at = Vector2.INF if ev.double_click else ev.position
	elif _log_at != Vector2.INF:
		if not wide and ev.position.distance_to(_log_at) < 5.0 and _log.get_selected_text() == "" and Time.get_ticks_msec() - _link_at > 500:      # 点的是链接就不放大
			_wide_in = 0.32
		_log_at = Vector2.INF

## 点了对话里的链接：网址用浏览器开；文件在 ta 做过的东西里就显示在左边，不在就请后台找（ta 的文件夹里真有才加进来）
func _on_link(meta: Variant) -> void:
	_link_at = Time.get_ticks_msec()
	_wide_in = 0.0
	var s := String(meta).strip_edges()
	if s.begins_with("http://") or s.begins_with("https://"):
		OS.shell_open(s)
		toast(Lang.t("在浏览器里打开了"))
		return
	if not is_instance_valid(_st) or not _who.has("id"):
		return
	var p := local_path(s, String(_who.get("dir", "")))
	if p != "" and DirAccess.dir_exists_absolute(p):           # 指向文件夹：在资源管理器里打开（2026-12-28 用户要的）
		toast(Opener.explore(p))
		return
	if p != "" and FileAccess.file_exists(p) and not Md.is_file(p):      # 游戏里显示不了的文件：打开它所在的文件夹，选中它
		toast(Opener.reveal(p))
		return
	var away := String(_who.get("place", "")) != "" and String(_who.get("dir", "")).begins_with("/")      # 在远程电脑上干活的
	if away and not Md.is_file(s) and (p == "" or not FileAccess.file_exists(p)):
		toast(Lang.t("%s 在 ta 干活的那台电脑（%s）上，这里打不开。可以用面板上的“在外面看”连过去") % [s.trim_suffix("/").get_file(), _who["place"]])
		return
	var i := find_work(_st.works, s)
	if i >= 0:
		_show_link(i)
	elif _who.get("role") == "helper":
		toast(Lang.t("%s 不在做过的东西里") % s.get_file())
	else:
		_want = s
		Link.send({"type": "works_refresh", "id": _who["id"], "add": [s]})
		toast(Lang.t("在找 %s…") % s.get_file())

## 链接指的是这台电脑上的哪里：绝对路径照用，相对路径按 ta 干活的文件夹算；file:///、Git Bash 的 /e/x、~ 也认。看不出来返回空
static func local_path(link: String, dir: String) -> String:
	if Host.mac():                                     # Mac：/ 开头就是绝对路径（file:///Users/… 留着开头的 /），没有盘符、没有 Git Bash 的 /e/x
		var m := link.strip_edges()
		if m.begins_with("file://"):
			m = m.trim_prefix("file://").uri_decode()
		if m.begins_with("~/"):
			m = OS.get_environment("HOME") + m.substr(1)
		if m == "" or m.begins_with("//"):
			return ""
		if not m.begins_with("/"):
			if dir == "":
				return ""
			m = dir.trim_suffix("/") + "/" + m.trim_prefix("./")
		return m.simplify_path()
	var q := link.strip_edges().trim_prefix("file:///").trim_prefix("file://").replace("\\", "/")
	var g := RegEx.create_from_string("^/([a-zA-Z])/").search(q)
	if g:
		q = g.get_string(1) + ":/" + q.substr(3)
	if q.begins_with("~/"):
		q = OS.get_environment("USERPROFILE").replace("\\", "/") + q.substr(1)
	if q == "" or q.begins_with("//"):
		return ""
	if not RegEx.create_from_string("^[A-Za-z]:/").search(q):
		if dir == "" or q.begins_with("/"):
			return ""
		q = dir.replace("\\", "/").trim_suffix("/") + "/" + q.trim_prefix("./")
	return q.simplify_path()

func _show_link(i: int) -> void:
	if wide:
		set_wide(false)
	_st.turn_to(i)

## 链接指的是清单上的哪一样：整条路径、路径的后半截（相对路径）都算；只有文件名的，挑最新的那个同名的
static func find_work(list: Array, link: String) -> int:
	var q := link.trim_prefix("file:///").trim_prefix("file://").replace("\\", "/").to_lower()
	var g := RegEx.create_from_string("^/([a-z])/").search(q)          # Git Bash 写法 /e/x
	if g:
		q = g.get_string(1) + ":/" + q.substr(3)
	q = q.trim_prefix("./")
	if q == "" or q.ends_with("/"):
		return -1
	var bare := not "/" in q
	var named := -1
	for i in list.size():
		for f: String in [String(list[i]["file"]), String(list[i].get("far", ""))]:
			var p := f.replace("\\", "/").to_lower()
			if p == "":
				continue
			if p == q or p.ends_with("/" + q.trim_prefix("/")):
				return i
			if bare and named < 0 and p.get_file() == q:
				named = i
	return named

func _works_fresh(m: Dictionary) -> void:
	if String(m.get("id", "")) != String(_who.get("id", "")) or not _panel.visible:
		return
	var asked: Array = m.get("add", [])
	if _want != "" and _want in asked:
		var w := _want
		_want = ""
		var i := find_work(_st.works, w)
		if i >= 0:
			_show_link(i)
			toast(Lang.t("找到了 %s") % w.get_file())
		else:
			var p := local_path(w, String(_who.get("dir", "")))
			if p != "" and FileAccess.file_exists(p):                # 文件在，只是游戏里显示不了（比如在 ta 的文件夹外面）：打开它所在的文件夹
				toast(Opener.reveal(p).replace(Lang.t("在游戏里显示不了"), Lang.t("在游戏里显示不了（不在 ta 做过的东西里）")))
			else:
				toast(Lang.t("%s 不在 ta 做过的东西里，ta 的文件夹里也没找到（可能是写错了路径）") % w.get_file())
	elif asked.is_empty():
		var n := int(m.get("n", 0))
		toast(Lang.t("有 %d 样换成了新的") % n if n > 0 else Lang.t("都是最新的"))

func _process(dt: float) -> void:
	if _wide_in > 0.0:
		_wide_in -= dt
		if _wide_in <= 0.0 and _panel.visible:
			set_wide(true)
	if _redraw >= 0.0:
		_redraw -= dt
		if _redraw < 0.0 and _panel.visible and _last:
			_draw_log()
	if _sure > 0.0:
		_sure -= dt
	elif _fire.text != Lang.t("请 ta 离职"):
		_fire.text = Lang.t("请 ta 离职")
	_hint.visible = not looking and not is_open() and not minimal
	if _pending > 0.0:
		_pending -= dt
		if _pending <= 0.0 and _panel.visible:
			_zoom.visible = not _zoom.visible and is_instance_valid(_st)      # “现在的屏幕”也能点开放大看（用户 2026-12-29）
			_seen_at = ""
	if _panel.visible:
		_show_works()
	if _toast_left > 0.0 and visible:          # 在休息页时先留着，回来再说
		_toast_left -= dt
		_toast.visible = _toast_left > 0.0
	if _dirty > 0.0:
		_dirty -= dt
		if _dirty <= 0.0 and _panel.visible:
			_asked_at = Time.get_ticks_msec()
			Link.send({"type": "detail", "id": _who["id"]})

func _input(ev: InputEvent) -> void:
	# 用 _input 抢在输入框前面处理，否则第一下 Esc 只会退出输入框
	if ev is InputEventKey and ev.pressed and _panel.visible and _turn_key(ev.keycode):
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and _zoom.visible and ev.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT, KEY_0, KEY_KP_0, KEY_D]:
		match ev.keycode:
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: _zoom_by(1.4)
			KEY_MINUS, KEY_KP_SUBTRACT: _zoom_by(1.0 / 1.4)
			KEY_0, KEY_KP_0: _zoom_by(0.0)
			KEY_D: _set_single(not Works.single)
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE and is_open():
		if _zoom.visible:
			_zoom.visible = false
			_seen_at = ""
		elif record.visible:
			record.close()
		elif hire.visible:
			hire.cancelled.emit()
		elif _new_name.visible:                 # 正在改名：先只是不改了
			_naming(false)
		else:
			close()
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and hire.visible and not record.visible and not (get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit):
		get_viewport().set_input_as_handled()
		hire.go()
