class_name WindowMode
extends Node
## 窗口 / 全屏（老板 2026-12-30）：设置“画面”页可以选，记进设置，下次开门照旧。
## 快捷键：F11；Windows 再加 Alt+Enter，Mac 再加 ⌃⌘F（Keys.fullscreen）。面板开着、在打字、在休息页时也认（用 _input，抢在输入框前面）。
## Mac 的绿色按钮、系统的全屏切换不经过这里：每隔一会儿看一眼窗口现在是不是全屏，变了就记下来、通知设置页。
signal changed(full: bool)
static var me: WindowMode
var _was := false
var _tick := 0.0
var watch := true                  ## 测试时不看真窗口（无头运行时窗口永远是“窗口”）

func _ready() -> void:
	me = self
	_was = full_now()

## 开门时按设置摆好窗口（测试时不动窗口）
func start(apply: bool) -> void:
	watch = apply
	if apply and Prefs.take("window", "windowed") == "full" and not full_now():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_was = full_now()

static func full_now() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

## 设置里点的、快捷键按的：换过去并记下来
static func set_full(on: bool) -> void:
	Prefs.keep("window", "full" if on else "windowed")
	if on != full_now():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	if me:
		me._was = on
		me._tick = -1.5                            # 系统换全屏有动画（Mac 约 0.7 秒）：等它换完再看，免得把刚选的又改回去
		me._settle()
		me.changed.emit(on)

## 现在记着的是不是全屏（窗口真的状态由系统定，测试里窗口不会变，看这个）
static func wanted() -> bool:
	return Prefs.take("window", "windowed") == "full"

func toggle() -> void:
	set_full(not wanted())

func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and Keys.fullscreen(ev):
		toggle()
		get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	_tick += dt
	if not watch or _tick < 0.4:
		return
	_tick = 0.0
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		return
	var f := full_now()
	if f != _was:                                  # 绿色按钮、系统菜单、别的办法换的：照着记
		_was = f
		Prefs.keep("window", "full" if f else "windowed")
		_settle()
		changed.emit(f)

## 换了窗口 / 全屏：请自动画质等几秒再量（切换那一下的卡顿不算掉帧，点数变了按新大小判断；飞船设计 2026-12-30 要的）
func _settle() -> void:
	var o := get_parent()
	if o and "auto_q" in o and o.auto_q:
		o.auto_q.settle()
