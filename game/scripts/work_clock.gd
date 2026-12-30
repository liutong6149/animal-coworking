class_name WorkClock
extends Node
## 工作统计里的“工作时长”：员工面板（按 E 打开的对话；极简模式右边那块也是它）开着的时间。
## 窗口不在前台、或者 IDLE 秒没碰键盘鼠标手柄，就不算（免得挂机算成工作）。
## 攒着，每 EVERY 秒把整秒数发给后台（{type: "worktime", seconds}），后台记到今天（名册 _stats，存档会带上）。
## 设置里关掉统计（Prefs 的 stats）就不计、不发。
const IDLE := 300.0
const EVERY := 60.0
static var current: WorkClock       ## 统计页打开时先让它把攒的发出去，看到的数就是最新的
var office: Node
var focused := func() -> bool: return DisplayServer.window_is_focused()     # 测试里换掉（无窗口时总是不在前台）
var idle := 0.0                     ## 多久没碰键盘鼠标了
var got := 0.0                      ## 攒着还没发的秒数
var _left := EVERY

func _init(o: Node = null) -> void:
	office = o
	current = self

func _exit_tree() -> void:
	flush()
	if current == self:
		current = null

func _input(e: InputEvent) -> void:
	if e is InputEventKey or e is InputEventMouseButton or e is InputEventMouseMotion or e is InputEventJoypadButton or e is InputEventJoypadMotion or e is InputEventScreenTouch:
		idle = 0.0

static func on() -> bool:
	return bool(Prefs.take("stats", true))

## 现在算不算在工作：开着员工面板、窗口在前台、最近碰过键盘鼠标
func working() -> bool:
	return office != null and office.hud != null and office.hud._panel.visible and focused.call() and idle < IDLE

func tick(dt: float) -> void:
	idle += dt
	if on() and working():
		got += dt
	_left -= dt
	if _left <= 0.0:
		_left = EVERY
		flush()

func _process(dt: float) -> void:
	tick(dt)

## 把攒的整秒数发给后台；没连上就先攒着，下次再发
func flush() -> void:
	if not on():
		got = 0.0
		return
	var n := int(got)
	if n >= 1 and Link.online:
		Link.send({"type": "worktime", "seconds": n})
		got -= n
