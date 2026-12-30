class_name AskCard
extends PanelContainer
## 有员工举手：平时只在右上角留一个小条，不挡画面；和举手的那位说话时，才打开卡片写清楚 ta 想做什么，
## 按 1/2/3/4 或点按钮答复。按 H 也能随时打开
signal answered(id: String, how: String)
var tag := PanelContainer.new()    ## 收起来以后的小条
var folded := true
var who := ""                      ## 正在和谁说话：ta 的请示直接打开
var _tag_text := Label.new()
var _list: Array[Dictionary] = []
var _title := Label.new()
var _what := Label.new()
var _detail := RichTextLabel.new()
var _always := Label.new()
var _more := Label.new()
var _btns: Array[Button] = []
var _fresh := 0.0                  ## 卡片刚换时先不接按键，免得连按误批
const HOW := ["once", "always", "no", "auto"]

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud.box("#fff7e2", 16, 20))
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 400
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	for l in [[_title, 24, "#26324a"], [_what, 20, "#b3541e"], [null, 0, ""], [_always, 16, "#6b7488"], [_more, 16, "#6b7488"]]:
		if l[0] == null:
			_detail.custom_minimum_size.y = 60
			_detail.add_theme_font_size_override("normal_font_size", 16)
			_detail.add_theme_color_override("default_color", Color("#26324a"))
			_detail.add_theme_stylebox_override("normal", Hud.box("#ffffff", 8, 10))
			v.add_child(_detail)
			continue
		l[0].add_theme_font_size_override("font_size", l[1])
		l[0].add_theme_color_override("font_color", Color(l[2]))
		l[0].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		(top if l[0] == _title else v).add_child(l[0])
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var later := Hud.button(Lang.t("先放着"), Lang.t("收到右上角，ta 会一直等着；再按 H 打开"))
	Pad.label(later, Lang.t("先放着"), "H")           # 手柄：Back
	later.pressed.connect(func(): fold(true))
	top.add_child(later)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	for i in 4:
		var words: String = [Lang.t("这次允许"), Lang.t("以后都允许"), Lang.t("不行"), Lang.t("改成自动，不用再一件件问我")][i]
		var b := Hud.button(words, Lang.t(Hud.AUTO) if i == 3 else "")
		Pad.label(b, words, str(i + 1), true)          # “1 这次允许”；手柄：A / Y / X / RB+Y
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): key(i))
		(bar if i < 3 else v).add_child(b)
		_btns.append(b)
	v.add_child(bar)
	v.move_child(_btns[3], -1)
	visible = false
	tag.add_theme_stylebox_override("panel", Hud.box("#fff7e2", 10, 11))
	tag.mouse_filter = Control.MOUSE_FILTER_STOP
	tag.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tag.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			fold(false))
	_tag_text.add_theme_font_size_override("font_size", 17)
	_tag_text.add_theme_color_override("font_color", Color("#b3541e"))
	tag.add_child(_tag_text)
	tag.visible = false
	Pad.watch(func(): if not _list.is_empty(): _show())      # 换了手柄 / 键盘：小条上的“按 H / Back”、“用滚轮 / 十字键”跟着换

func add(a: Dictionary) -> void:
	_list.append(a)
	if who != "" and a.get("who") == who:          # 正对着 ta：打开，排到最前面
		about(who)
		return
	if _list.size() == 1:
		folded = true
	_show()

func done(id: String) -> void:
	_list = _list.filter(func(a): return a["id"] != id)
	_show()

func clear() -> void:
	_list.clear()
	_show()

## 收起 / 打开。收起后 ta 还举着手等
func fold(yes: bool) -> void:
	folded = yes
	_show()

## 走到某位员工面前细看：ta 在等答复就打开 ta 的那张，不是 ta 的就收起来，免得挡着
func about(id: String) -> void:
	who = id
	var mine := _list.filter(func(a): return a.get("who") == id)
	folded = mine.is_empty()
	if mine:
		_list.erase(mine[0])
		_list.push_front(mine[0])
	_show()

## 不和谁说话了：收起来
func away() -> void:
	who = ""
	fold(true)

func _show() -> void:
	visible = not _list.is_empty() and not folded
	tag.visible = not _list.is_empty() and folded
	if tag.visible:
		_tag_text.text = Lang.t("%s%s 举手等你答复 · 按 %s 查看") % [_list[0]["name"], Lang.t(" 等 %d 件事") % _list.size() if _list.size() > 1 else "", Pad.key("H")]
	if not visible:
		return
	var a := _list[0]
	if a["id"] != get_meta("id", ""):
		set_meta("id", a["id"])
		_fresh = 0.6
	_title.text = Lang.t("%s 举手了") % a["name"]
	_what.text = a["title"]
	_detail.text = a["detail"]
	var n: int = _detail.get_parsed_text().count("\n") + 1 + int(a["detail"].length() / 44.0)
	_detail.custom_minimum_size.y = clampf(n * 24.0 + 20, 48, 300)
	_always.text = a["always"] if a["always"] else Lang.t("这件事只能一次一次批准。")
	_btns[1].disabled = a["always"] == ""
	_btns[3].visible = a.get("auto", true)
	_more.text = ((Lang.t("内容较长，用十字键上下翻看。") if Pad.on else Lang.t("内容较长，用滚轮往下看。")) if n > 11 else "") + (Lang.t("后面还有 %d 件事在等。") % (_list.size() - 1) if _list.size() > 1 else "") + ("" if a.get("auto", true) else Lang.t("删除东西、碰 .claude / .git / .ssh 这类放设置和钥匙的地方，就算选了“自动”也会问你。"))
	_more.visible = _more.text != ""

func _process(dt: float) -> void:
	_fresh -= dt

## 走路时鼠标锁在正中，滚轮也能翻这张卡片
func _input(ev: InputEvent) -> void:
	if visible and ev is InputEventMouseButton and ev.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		scroll(1 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		get_viewport().set_input_as_handled()
	elif visible and ev is InputEventPanGesture and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:      # Mac 触控板双指滑
		_detail.get_v_scroll_bar().value += ev.delta.y * 20.0
		get_viewport().set_input_as_handled()

## 往下（1）/ 往上（-1）翻一点；手柄走路时用十字键上下（pad.gd）
func scroll(d: int) -> void:
	_detail.get_v_scroll_bar().value += 60.0 * d

## 返回是否用掉了这次按键
func key(i: int) -> bool:
	if not visible:
		return false
	if _fresh <= 0.0 and not _btns[i].disabled and _btns[i].visible:
		_fresh = 0.6
		answered.emit(_list[0]["id"], HOW[i])
	return true
