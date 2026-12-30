class_name Pad
extends Node
## 手柄：走路时左摇杆走、右摇杆看、按下左摇杆跑；按钮换成键盘上对应的键，游戏其他地方不用管手柄。
## 开着面板时，摇杆挪鼠标、A 点一下、右摇杆上下滚，所以面板上每个按钮都能用。
##   按下右摇杆=空格 坐下/站起来
##   A=E 细看/互动  B=Esc 返回  X=F 逗一逗  Y=N 人事  Start=O 设置  Back=H 看请示  十字键=方向键
##   按住 LB / RB 再按别的键：键盘上剩下的那些（开会、盖房间、挪工位、F1–F5……，见 LB_KEYS、RB_KEYS；2026-12-29 补全）
##   摆工位、挪工位时：A=放下  B=取消  X=转 90°  Y=自动安排  LB/RB=往左/往右转
##   有人举手、卡片开着时：A=这次允许  Y=以后都允许  X=不行  RB+Y=设成自动（权限大，故意要两个键）
##   开着面板看大图时：LB/RB=缩小/放大
## 设置“通用”页里的键位表是 help() 生成的，改了映射记得改 ROWS。
## 屏幕上的按键提示跟着最近用的设备走（2026-12-29）：on 是现在用手柄；Pad.key("E") 把键名换成当前设备的写法，
## Pad.label(按钮, 文字, 键) 登记带键的按钮，Pad.watch(函数) 登记要重画的提示；切换时一起换。
static var on := false               ## 最近用的是手柄（不是键盘鼠标）
static var _labels: Array = []       ## Pad.label 登记的按钮（WeakRef）
static var _watch: Array[Callable] = []
var _warp_at := -10.0                ## 手柄上次挪鼠标的时刻：那之后一会儿的鼠标移动是它自己挪出来的，不算换回鼠标
var office: Node3D
var device := -1                   ## 用哪个手柄；没插就是 -1
var _run := false
var _scroll := 0.0
var _held := {}                    ## LB、RB 现在按着没有
var _down := {}                    ## 按下时翻成了哪个键：松开时送同一个键
var cursor := Vector2(-1, -1)        ## 开着面板时手柄的鼠标在哪；-1 是还没用过，从真鼠标那里接着
var _last_click := -10.0           ## 上次 A 点下去的时刻和地方：很快在同一处再点一下就是双击（看文件时双击用电脑上的程序打开）
var _last_at := Vector2.ZERO
var _click := false                ## A 在面板上按下了（送了鼠标左键按下）：松开时一定要送松开，不然窗口以为左键一直按着，之后点哪都不灵
const DEAD := 0.18                 ## 摇杆中间这一圈不算
const LOOK := 2.6                  ## 右摇杆推到底，每秒转多少（弧度）
const CURSOR := 1100.0             ## 开着面板时，摇杆推到底鼠标每秒走多少像素
const LB := JOY_BUTTON_LEFT_SHOULDER
const RB := JOY_BUTTON_RIGHT_SHOULDER
const KEYS := {JOY_BUTTON_A: KEY_E, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_X: KEY_F, JOY_BUTTON_Y: KEY_N, JOY_BUTTON_START: KEY_O, JOY_BUTTON_BACK: KEY_H,
	JOY_BUTTON_RIGHT_STICK: KEY_SPACE, JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT}
## 按住 LB：开会、盖房间、挪工位、下班、许可、全屏、叫回工位、撤掉空工位
const LB_KEYS := {JOY_BUTTON_A: KEY_C, JOY_BUTTON_Y: KEY_B, JOY_BUTTON_X: KEY_M, JOY_BUTTON_B: KEY_G, JOY_BUTTON_BACK: KEY_P, JOY_BUTTON_START: KEY_F11, JOY_BUTTON_DPAD_UP: KEY_R, JOY_BUTTON_DPAD_DOWN: KEY_X}
## 按住 RB：换装、排工位、换装潢、换昼夜、换天气
const RB_KEYS := {JOY_BUTTON_A: KEY_F3, JOY_BUTTON_X: KEY_F4, JOY_BUTTON_Y: KEY_F1, JOY_BUTTON_B: KEY_F2, JOY_BUTTON_DPAD_UP: KEY_F5}
## 摆工位、挪工位（placer）：放下、取消、转 90°、自动安排
const PLACE := {JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_X: KEY_R, JOY_BUTTON_Y: KEY_Q}
const ASK := {JOY_BUTTON_A: KEY_1, JOY_BUTTON_Y: KEY_2, JOY_BUTTON_X: KEY_3}
const ASK_RB := {JOY_BUTTON_Y: KEY_4}  ## 设成自动

func _ready() -> void:
	Input.joy_connection_changed.connect(func(_d, _on): _pick())
	_pick()
	get_tree().node_added.connect(_hook)
	var todo: Array[Node] = [get_tree().root]
	while todo:
		var n: Node = todo.pop_back()
		_hook(n)
		todo.append_array(n.get_children(true))

## 下拉框、菜单这些小窗口开着时，按键先送到它们那里、到不了这里，A、B 按了没反应、退不出去（老板 2026-12-30）：接过来。
## A 照样是在鼠标那里点一下（点进小窗口里），B 收起小窗口；别的键不管，免得下拉框开着时打开别的面板
func _hook(n: Node) -> void:
	if n is Window and n != get_tree().root and not n.has_meta("pad"):
		n.set_meta("pad", true)
		n.window_input.connect(func(ev: InputEvent): _from_popup(ev, n))

func _from_popup(ev: InputEvent, w: Window) -> void:
	if not ev is InputEventJoypadButton:
		return
	device = ev.device
	use(true)
	if ev.button_index == JOY_BUTTON_B:
		if ev.pressed:
			w.hide()
	elif ev.button_index == JOY_BUTTON_A:
		_input(ev)

## 插拔以后：正在用的那个还在就不换；没有了才挑第一个。真正用哪个，看谁发来了按键或摇杆（_input），
## 电脑上可能有虚拟手柄、方向盘之类占着 0 号（老板 2026-12-29 蓝牙连 Xbox 手柄没反应）
func _pick() -> void:
	var l := Input.get_connected_joypads()
	if device in l:
		return
	device = l[0] if l else -1

func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var v := Vector2(Input.get_joy_axis(device, x), Input.get_joy_axis(device, y))
	var n := v.length()
	if n < DEAD:
		return Vector2.ZERO
	return v / n * pow((minf(n, 1.0) - DEAD) / (1.0 - DEAD), 1.6)      # 轻推慢、推到底快

## 现在是不是在用鼠标点面板
func _menu() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and (office.hud.is_open() or not office.player.looking)

func _process(dt: float) -> void:
	var p: Player = office.player
	if device < 0:
		p.pad_move = Vector2.ZERO
		return
	var l := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	var r := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if office.rest.on:
		p.pad_move = Vector2.ZERO
		return
	if _menu():
		p.pad_move = Vector2.ZERO
		var c := l if l.length() > r.length() * 1.5 or absf(r.y) < 0.3 else Vector2(r.x, 0)
		var vp := get_viewport()
		var win := vp.get_visible_rect().size
		if cursor.x < 0.0:                             # 真鼠标可能在窗口外面（老板 2026-12-30：看板上右摇杆滚不动，滚轮送到了窗口外）
			cursor = vp.get_mouse_position()
			if not Rect2(Vector2.ZERO, win).has_point(cursor):
				cursor = win / 2
		cursor = cursor.clamp(Vector2.ZERO, win - Vector2.ONE)
		if c != Vector2.ZERO:
			var was := cursor
			cursor = (cursor + c * CURSOR * dt).clamp(Vector2.ZERO, win - Vector2.ONE)
			vp.warp_mouse(cursor)
			_warp_at = Time.get_ticks_msec() / 1000.0
			if _click:                                 # 按着 A 挪：拖动（拖看板、拖大图、选字）
				_drag(cursor - was)
		_scroll -= dt
		if absf(r.y) > 0.3 and _scroll <= 0.0:          # 右摇杆上下：滚动
			_scroll = 0.12 / absf(r.y)
			wheel(r.y > 0.0)
		return
	cursor = Vector2(-1, -1)
	p.pad_move = l if not p.frozen else Vector2.ZERO
	p.pad_run = _run
	if r != Vector2.ZERO and not p.frozen:
		p.rotation.y -= r.x * LOOK * dt
		p.cam.rotation.x = clampf(p.cam.rotation.x - r.y * LOOK * 0.75 * dt, -1.4, 1.4)

func _input(ev: InputEvent) -> void:
	if ev is InputEventJoypadMotion:               # 哪个手柄的摇杆推得明显，就换成用它（轻微的漂移、扳机不算）
		if ev.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y] and absf(ev.axis_value) > 0.5:
			device = ev.device
			use(true)
		return
	if not ev is InputEventJoypadButton:           # 真的键盘、鼠标（手柄自己发出的打着 DEVICE_ID_EMULATION）：提示换回键盘
		if ev.device != InputEvent.DEVICE_ID_EMULATION and (ev is InputEventKey and ev.pressed or ev is InputEventMouseButton and ev.pressed
				or ev is InputEventMouseMotion and ev.relative.length() > 8.0 and Time.get_ticks_msec() / 1000.0 - _warp_at > 0.4):
			use(false)
		return
	device = ev.device                             # 谁按的键就用谁
	if ev.pressed:
		use(true)
	var b: JoyButton = ev.button_index
	if b == JOY_BUTTON_LEFT_STICK:
		_run = ev.pressed
		return
	if office.rest.on:                             # 休息页：任意键回去，它自己会接手柄
		return
	if b in [LB, RB]:                              # 肩键：按住当前缀；摆工位时转向，看大图时缩放
		_held[b] = ev.pressed
		get_viewport().set_input_as_handled()
		if ev.pressed and office.placer.active:
			_mouse(MOUSE_BUTTON_WHEEL_DOWN if b == LB else MOUSE_BUTTON_WHEEL_UP)
		elif ev.pressed and _menu() and office.hud._zoom.visible:
			_key(KEY_MINUS if b == LB else KEY_EQUAL, true)
			_key(KEY_MINUS if b == LB else KEY_EQUAL, false)
		return
	if b == JOY_BUTTON_A and (_click if not ev.pressed else _menu() and not office.placer.active):
		_click = ev.pressed                        # 按下、松开成对送，中间面板关了也照样松开
		_mouse(MOUSE_BUTTON_LEFT, ev.pressed)
		get_viewport().set_input_as_handled()
		return
	if office.hud.asks.visible and not _menu() and b in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN] and not _held.get(LB, false) and not _held.get(RB, false):
		if ev.pressed:                             # 走路时举手卡片开着：十字键上下翻卡片（鼠标锁着时滚轮也是翻它）
			office.hud.asks.scroll(1 if b == JOY_BUTTON_DPAD_DOWN else -1)
		get_viewport().set_input_as_handled()
		return
	var lb: bool = _held.get(LB, false)
	var rb: bool = _held.get(RB, false)
	var k: Key = KEY_NONE
	if not ev.pressed:                             # 松开：送按下时那个键
		k = _down.get(b, KEY_NONE)
		_down.erase(b)
	elif office.placer.active:
		k = PLACE.get(b, KEY_NONE)
	elif office.hud.asks.visible and not lb and (b in ASK or (rb and b in ASK_RB)):
		k = ASK_RB[b] if rb and b in ASK_RB else ASK[b]
	elif lb:
		k = LB_KEYS.get(b, KEY_NONE)
	elif rb:
		k = RB_KEYS.get(b, KEY_NONE)
	else:
		k = KEYS.get(b, KEY_NONE)
	if k == KEY_NONE:
		return
	if ev.pressed:
		_down[b] = k
	get_viewport().set_input_as_handled()
	_key(k, ev.pressed)

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.device = InputEvent.DEVICE_ID_EMULATION     # 手柄发出来的，不算玩家换回了键盘
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

## 在鼠标所在的地方点一下（down 为空：按下再松开，滚轮用）
func _mouse(b: MouseButton, down: Variant = null) -> void:
	var vp := get_viewport()
	for d in ([true, false] if down == null else [down]):
		var e := InputEventMouseButton.new()
		e.device = InputEvent.DEVICE_ID_EMULATION
		e.button_index = b
		e.pressed = d
		e.position = cursor if cursor.x >= 0.0 else vp.get_mouse_position()
		e.global_position = e.position
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if d and b == MOUSE_BUTTON_LEFT else 0
		if d and b == MOUSE_BUTTON_LEFT:
			var now := Time.get_ticks_msec() / 1000.0
			e.double_click = now - _last_click < 0.45 and e.position.distance_to(_last_at) < 8.0
			_last_click = -10.0 if e.double_click else now
			_last_at = e.position
		vp.push_input(e, true)                    # 直接交给窗口，面板上的按钮马上收到

## 按着 A 挪鼠标：送一条带左键的鼠标移动（真窗口自己发的那条不带左键，拖不动东西）
func _drag(rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.device = InputEvent.DEVICE_ID_EMULATION
	e.position = cursor
	e.global_position = cursor
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(e, true)

## 右摇杆上下：滚鼠标底下那块能滚的；鼠标不在能滚的东西上，就滚屏幕上最大那块（看板、名单、对话……）。
## 直接挪滚动条，不送滚轮：不会顺手改了鼠标底下的滑块。看文件、看大图那两块认滚轮翻页、缩放（打了 "wheel" 标记），照样送滚轮
func wheel(down: bool) -> void:
	if get_viewport().get_embedded_subwindows().any(func(w: Window): return w.visible):      # 下拉框开着：滚它（滚轮按位置送进小窗口）
		_mouse(MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP)
		return
	var under: Control = null
	var big: Control = null
	var most := 0.0
	var h: Hud = office.hud
	var todo: Array[Node] = [h._zoom if h._zoom.visible else h.record if h.record.visible else h]      # 盖在上面的那层：只滚它
	while todo:
		var n: Node = todo.pop_back()
		if n is CanvasItem and not (n as CanvasItem).visible or n is Window:
			continue
		if n is Control and (n.has_meta("wheel") or _room(n) > 0.0):
			var r: Rect2 = n.get_global_rect()
			if r.has_point(cursor) and (under == null or under.is_ancestor_of(n)):
				under = n
			if _room(n) > 0.0 and r.get_area() > most:
				most = r.get_area()
				big = n
		todo.append_array(n.get_children())
	var to: Control = under if under else big
	if to == null or to.has_meta("wheel"):
		_mouse(MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP)
		return
	var bar := _bar(to)
	bar.value += maxf(bar.page / 8.0, 40.0) * (1.0 if down else -1.0)

## 能往下滚多少（滚不动是 0）
static func _room(c: Node) -> float:
	var bar := _bar(c)
	return bar.max_value - bar.page if bar and bar.max_value - bar.page > 1.0 else 0.0

static func _bar(c: Node) -> ScrollBar:
	if c is ScrollContainer and c.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED or c is RichTextLabel and c.scroll_active or c is ItemList:
		return c.get_v_scroll_bar()
	return null

## 设置“通用”页里的手柄键位表：[按键, 做什么]，两组一行；最后两行是摆工位、有人举手时
const ROWS := [["A", "细看 / 互动"], ["B", "返回"], ["X", "逗一逗"], ["Y", "人事"], ["Start", "设置"], ["Back", "看请示"],
	["按左摇杆", "跑"], ["按右摇杆", "坐下 / 站起来"], ["十字键", "翻看成果"], ["LB+A", "开会"], ["LB+Y", "盖房间"], ["LB+X", "挪工位"],
	["LB+B", "下班"], ["LB+Back", "许可"], ["LB+Start", "全屏"], ["LB+↑", "叫回工位"], ["LB+↓", "撤掉空工位"], ["RB+A", "换装"],
	["RB+X", "排工位"], ["RB+Y", "换装潢"], ["RB+B", "换昼夜"], ["RB+↑", "换天气"]]
const MODES := [["开着面板", "左摇杆挪鼠标 · A 点 · 按住 A 挪是拖 · 右摇杆上下滚动 · B 返回"], ["摆工位", "A 放下 · B 取消 · X / LB / RB 转向 · Y 自动安排"],
	["有人举手", "A 允许 · Y 以后都允许 · X 不行 · RB+Y 自动 · 十字键上下翻看"]]
static func help() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.add_child(Hud.label(Lang.t("手柄"), 16, "#6b7488"))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 3)
	for r in ROWS:
		g.add_child(Hud.label(Lang.t(r[0]), 14, "#26324a"))
		g.add_child(Hud.label(Lang.t(r[1]), 14, "#6b7488"))
	v.add_child(g)
	for r in MODES:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		h.add_child(Hud.label(Lang.t(r[0]), 14, "#26324a"))
		h.add_child(Hud.label(Lang.t(r[1]), 14, "#6b7488"))
		v.add_child(h)
	return v

# ---- 屏幕上的按键提示跟着设备走
## 键盘上的键 -> 手柄上的写法（和上面的映射一致）；没写的（回车、双击、Ctrl+V……）手柄没有，提示里不显示
const PAD_NAMES := {"E": "A", "Esc": "B", "F": "X", "N": "Y", "O": "Start", "H": "Back", "C": "LB+A", "B": "LB+Y", "M": "LB+X", "G": "LB+B", "P": "LB+Back",
	"F11": "LB+Start", "R": "LB+↑", "X": "LB+↓", "F3": "RB+A", "F4": "RB+X", "F1": "RB+Y", "F2": "RB+B", "F5": "RB+↑", "1": "A", "2": "Y", "3": "X", "4": "RB+Y",
	"← →": "← →", "↑ ↓": "↑ ↓", "空格": "RS", "Shift": "LS"}
## 摆工位、挪工位时（placer）不一样的几个
const PLACE_NAMES := {"R": "X", "Q": "Y", "回车": "A", "Esc": "B", "左键": "A", "右键": "B"}

## 换设备：提示马上重画
static func use(pad: bool) -> void:
	if pad == on:
		return
	on = pad
	_labels = _labels.filter(func(w): return w.get_ref() != null)
	for w in _labels:
		_apply(w.get_ref())
	_watch = _watch.filter(func(f): return f.is_valid())
	for f in _watch:
		f.call()

## 键名换成现在这个设备的写法；手柄上没有的返回空。ctx 写 "place"：摆工位时
static func key(k: String, ctx := "") -> String:
	if not on:
		return Keys.name(k)                        # 键盘：Mac 上 F1–F5、F11 写成 ⌘1–⌘5、⌃⌘F（keys.gd）
	var raw := "空格" if k == Lang.t("空格") else "回车" if k == Lang.t("回车") else k
	if ctx == "place" and raw in PLACE_NAMES:
		return PLACE_NAMES[raw]
	return PAD_NAMES.get(raw, "")

## 按钮、标签上带键的字：“文字 (键)”，front 时“键 文字”（举手卡片）；手柄上没有这个键就只写文字。换设备时自己重写
static func label(c: Control, text: String, k: String, front := false) -> void:
	c.set_meta("pad_label", [text, k, front])
	_apply(c)
	if not _labels.any(func(w): return w.get_ref() == c):
		_labels.append(weakref(c))

static func _apply(c: Object) -> void:
	var m: Array = c.get_meta("pad_label")
	var k := key(m[1])
	c.text = m[0] if k == "" else (k + " " + m[0] if m[2] else "%s (%s)" % [m[0], k])

## 换设备时要重画的提示（左下角那一条、看大图时那一行……）
static func watch(f: Callable) -> void:
	_watch.append(f)
