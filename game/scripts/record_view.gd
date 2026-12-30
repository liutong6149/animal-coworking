class_name RecordView
extends PanelContainer
## 看远程电脑上一段对话的记录（只读）。那边正开着的，每隔一会儿自己更新，等于看着那边在做什么。
var _title := Hud.label("", 22)
var _sub := Hud.label("", 16, "#6b7488")
var _log := RichTextLabel.new()
var _steps := Hud.button(Lang.t("显示过程"), Lang.t("读了哪些文件、跑了哪些命令"))
var _again := Hud.button(Lang.t("刷新"))
var _of: Dictionary = {}           ## 正看着哪段：{"host", "id", "title", "folder", "at", "open"}
var _lines: Array = []
var _size := 0                     ## 上次读到多大；没变就不用再传
var _waiting := false
var _tick := 0.0
var _redraw := -1.0
const EVERY := 12.0                ## 那边正开着时，几秒看一次有没有新的

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud.box("#f7f4ea", 18, 22))
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(_title)
	_steps.toggle_mode = true
	_steps.toggled.connect(func(on: bool):
		_steps.text = Lang.t("隐藏过程") if on else Lang.t("显示过程")
		_draw_log())
	_again.pressed.connect(func(): _ask(true))
	var shut := Hud.button(Lang.t("关闭"))
	Pad.label(shut, Lang.t("关闭"), "Esc")
	shut.pressed.connect(close)
	for b in [_steps, _again, shut]:
		top.add_child(b)
	v.add_child(top)
	v.add_child(_sub)
	_log.selection_enabled = true
	_log.scroll_following = true
	_log.focus_mode = Control.FOCUS_CLICK
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_stylebox_override("normal", Hud.box("#1b2740", 12, 18))
	Md.style(_log)
	_log.meta_clicked.connect(func(m: Variant): if String(m).begins_with("http"): OS.shell_open(String(m)))      # 远程记录里的文件不在这台电脑上，只开网址
	v.add_child(_log)
	Link.remote_log.connect(_got)

func open(m: Dictionary) -> void:
	_of = m
	_lines = []
	_size = 0
	_waiting = false
	_log.clear()
	_title.text = m["title"]
	_say(Lang.t("正在读……"))
	var win := get_viewport().get_visible_rect().size
	custom_minimum_size = Vector2(minf(1150.0, win.x * 0.86), win.y * 0.86)
	visible = true
	_ask()

func close() -> void:
	visible = false
	_of = {}

func _say(what: String) -> void:
	_sub.text = Lang.t("%s　·　%s　·　%s%s") % [_of.get("host", ""), _of.get("cwd", _of.get("folder", "")), what, Lang.t("　·　那边正开着，有新内容会自己出来") if _of.get("open", false) else ""]

func _ask(full := false) -> void:
	if _waiting or _of.is_empty():
		return
	_waiting = true
	_tick = 0.0
	_again.disabled = true
	Link.send({"type": "remote_log", "host": _of["host"], "id": _of["id"], "seen": 0 if full else _size})

func _got(m: Dictionary) -> void:
	if not visible or m.get("id") != _of.get("id") or m.get("host") != _of.get("host"):
		return
	_waiting = false
	_again.disabled = false
	if m.get("error", "") != "":
		_say(m["error"])
		return
	if m.has("log"):
		_size = int(m["size"])
		_lines = m["log"]
		_draw_log()
	_say(Lang.t("最近 %d 条，%s 读到的") % [_lines.size(), ChatLog.clock(Time.get_unix_time_from_system() * 1000.0)] if _lines else Lang.t("没有可以看的内容"))

func _draw_log() -> void:
	_redraw = -1.0
	ChatLog.draw(_log, _lines, _steps.button_pressed)

## 公式排好的图回来了
func got_math() -> void:
	if visible and _lines:
		_redraw = 0.15

func _process(dt: float) -> void:
	if not visible:
		return
	if _redraw >= 0.0:
		_redraw -= dt
		if _redraw < 0.0:
			_draw_log()
	if _of.get("open", false) and not _waiting:
		_tick += dt
		if _tick > EVERY:
			_ask()
