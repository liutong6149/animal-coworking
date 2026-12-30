class_name Power
extends Node
## 省显卡：限制每秒画几帧；窗口不在最前面时少画，最小化时 3D 画面干脆不画。
## 员工照常干活，声音照常放；一点回窗口马上恢复。
var away := false                  ## 玩家正在用别的窗口
var hidden := false                ## 最小化了
var watch := true                  ## 测试时关掉：隐藏桌面上的窗口从来不在最前面
var _tick := 0.0
const AWAY := 15
const HIDDEN := 5
const MINIMAL := 30                   ## 极简模式最多每秒画几帧：只有名单和对话，用不着更多（不限帧时也按这个）
static var minimal := false           ## 极简模式：办公室不画
static var _fanless := -1             ## 是不是没风扇的笔记本（-1 还没看过；测试时直接设 0 / 1）
## 新款 MacBook Air 的型号（Apple 芯片 M2 以后型号写成 MacNN,N，看不出是哪种）：M2 13 寸、M2 15 寸、M3 13/15 寸、M4 13/15 寸
const AIRS := ["Mac14,2", "Mac14,15", "Mac15,12", "Mac15,13", "Mac16,12", "Mac16,13"]

## 没风扇的笔记本（MacBook Air）：默认每秒 30 帧、自动画质再低一档，省电不烫手（老板 2026-12-30）。MacBook Pro、台式机照常
static func fanless() -> bool:
	if _fanless < 0:
		_fanless = 1 if OS.get_name() == "macOS" and _is_air(OS.get_model_name()) else 0
	return _fanless == 1

static func _is_air(model: String) -> bool:
	if model.begins_with("MacBookAir") or model in AIRS:
		return true
	if not model.begins_with("Mac") or not model.trim_prefix("Mac").left(1).is_valid_int():
		return false                                  # MacBookPro、iMac、Macmini、MacPro 这些名字里就写着
	var out := []                                     # 表里没有的新型号：问系统要名字（只问一次，零点几秒）
	OS.execute("/usr/sbin/system_profiler", ["SPHardwareDataType"], out)
	return "MacBook Air" in "\n".join(out)

## 帧数上限的默认值（玩家没在设置里选过时）：没风扇的笔记本 30，别的 60
static func default_fps() -> String:
	return "30" if fanless() else "60"

func _ready() -> void:
	apply()

func _notification(what: int) -> void:
	if not watch or what not in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN]:
		return
	away = what == NOTIFICATION_APPLICATION_FOCUS_OUT
	if not away:
		hidden = false
	apply()

func _process(dt: float) -> void:
	_tick += dt
	if not watch or _tick < 0.4:
		return
	_tick = 0.0
	var h := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED
	if h != hidden:
		hidden = h
		apply()

func apply() -> void:
	var cap := int(Prefs.take("fps", default_fps()))        # 0 是不限，跟着显示器走；没选过的按这台电脑定（MacBook Air 30）
	if minimal:
		cap = MINIMAL if cap == 0 else mini(cap, MINIMAL)
	if hidden:
		cap = HIDDEN
	elif away and Prefs.take("rest", true):
		cap = AWAY if cap == 0 else mini(cap, AWAY)
	Engine.max_fps = cap
	if is_inside_tree():
		get_viewport().disable_3d = hidden or minimal
