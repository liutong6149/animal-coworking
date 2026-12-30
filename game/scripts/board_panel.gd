class_name BoardPanel
extends PanelContainer
## 对着墙上的公司看板按 E 打开的这份：内容和墙上一样，人多了放不下就上下拖动（或滚轮）看后面的；
## 点一位就打开 ta 的面板，和在 ta 工位前按 E 一样，ta 不用走过来（用户 2026-12-28）。看完关掉面板回到这里。
signal left                        ## 关掉
signal pick(id: String)            ## 点了哪一位
var board: Board
var _view := Board.BoardView.new()
var _scroll := ScrollContainer.new()
var _press := false                ## 左键按着
var _moved := 0.0                  ## 按下以后拖了多远；拖过一点就算拖动，松开不算点
var _tick := 0.0
const DRAG := 8.0

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud.box("#16213A", 18, 18))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_right = -60
	offset_top = 40
	offset_bottom = -40
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var hint := Label.new()
	hint.visible = false                                 # 解释不要了（用户 2026-12-29）
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color("#9fb0cf"))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(hint)
	var x := Hud.button(Lang.t("离开"))
	Pad.label(x, Lang.t("离开"), "Esc")
	x.pressed.connect(func(): left.emit())
	top.add_child(x)
	v.add_child(top)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_view.tall = true
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.mouse_filter = Control.MOUSE_FILTER_PASS          # 滚轮交给外面的滚动框
	_view.gui_input.connect(_on_input)
	_view.mouse_exited.connect(func(): _hover(""))
	_scroll.add_child(_view)
	v.add_child(_scroll)

## keep：看完某一位回来，停在刚才翻到的地方
func open(b: Board, keep := false) -> void:
	board = b
	_view.b = b
	_view.hot = ""
	_press = false
	visible = true
	refresh()
	if not keep:
		_scroll.scroll_vertical = 0

func close() -> void:
	visible = false
	_press = false

func refresh() -> void:
	if board == null:
		return
	_view.custom_minimum_size.y = _view.needed()
	_view.queue_redraw()

## 能往下拖多少（测试用）
func room_below() -> float:
	return maxf(0.0, _view.custom_minimum_size.y - _scroll.size.y)

func scroll_to(y: float) -> void:
	_scroll.scroll_vertical = int(y)

## 这一位的卡片在看板上的位置（看板自己的坐标，测试用）
func card_of(id: String) -> Rect2:
	for c in _view.cards():
		if c[0] == id:
			return c[1]
	return Rect2()

func _process(dt: float) -> void:
	if not visible:
		return
	_tick += dt
	if _tick > 0.5:                                # 状态一直在变：半秒重画一次
		_tick = 0.0
		refresh()

func _hover(id: String) -> void:
	if id != _view.hot:
		_view.hot = id
		_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_ARROW
		_view.queue_redraw()

func _on_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_press = true
			_moved = 0.0
		elif _press:
			_press = false
			if _moved < DRAG:
				click(ev.position)
		_view.accept_event()
	elif ev is InputEventMouseMotion:
		if _press and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_moved += absf(ev.relative.y) + absf(ev.relative.x)
			_scroll.scroll_vertical -= int(ev.relative.y)
			_view.accept_event()
		_hover(_view.at(ev.position))

## 点在看板上的这一点（看板自己的坐标）
func click(p: Vector2) -> void:
	var id := _view.at(p)
	if id != "":
		pick.emit(id)
