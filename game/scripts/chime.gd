class_name Chime
extends Node
## 提醒音（2026-12-28，用户要的）：员工举手等你点头响“叮、叮”，交付了（或出错了）响一个往上走的小和弦。不说话，轻轻的。
## 音量在设置里（O）“提醒音”那一条调，拉到 0 就是关；存在设置里（chime）。
## 回同事带来的话的那一轮（chat）交付不响，免得同事之间一聊就叮个不停；一下子好几件一起来，1.2 秒里只响一声。
## 声音由 art/scripts/chimes.py 合成，换 game/assets/sounds/chime 里的同名 wav 就换声音。
const FILES := {"ask": "res://assets/sounds/chime/ask.wav", "done": "res://assets/sounds/chime/done.wav"}
var volume := 0.6:
	set(v):
		volume = clampf(v, 0.0, 1.0)
var rung: Array = []               ## 响过哪几声（测试用）
var _p := AudioStreamPlayer.new()
var _last: Dictionary = {}         ## 员工编号 -> 上一次的状态
var _quiet := 0.0

func _ready() -> void:
	add_child(_p)
	Ambience.bus("Chime")              # 自己一条混音线，不跟着窗外的环境音走
	_p.bus = "Chime"
	volume = float(Prefs.take("chime", 0.6))
	Link.snapshot.connect(func(m: Dictionary):
		for e in m.get("employees", []):
			_last[String(e.get("id", ""))] = String(e.get("status", "")))
	Link.ask.connect(func(_a): ring("ask"))
	Link.employee.connect(_on_employee)

func _on_employee(e: Dictionary) -> void:
	var id := String(e.get("id", ""))
	var now := String(e.get("status", ""))
	var was := String(_last.get(id, ""))
	_last[id] = now
	if was in ["working", "waiting"] and now in ["done", "error"] and not e.get("chat", false):
		ring("done")

func set_volume(v: float) -> void:
	volume = v
	Prefs.keep("chime", volume)

## 响一声；音量是 0（关了）或者刚响过就不响
func ring(kind: String) -> void:
	if volume <= 0.001 or _quiet > 0.0 or not FILES.has(kind):
		return
	_quiet = 1.2
	rung.append(kind)
	_p.stream = load(FILES[kind])
	_p.volume_db = linear_to_db(volume) * 1.4 - 4.0
	_p.play()

## 设置里拖音量条时试听（不算进提醒，不管刚响过没有；拖得快时 0.4 秒最多一声）
var _heard := 0.0
func preview() -> void:
	if volume <= 0.001 or _heard > 0.0:
		return
	_heard = 0.4
	_p.stream = load(FILES["done"])
	_p.volume_db = linear_to_db(volume) * 1.4 - 4.0
	_p.play()

func _process(dt: float) -> void:
	_quiet = maxf(0.0, _quiet - dt)
	_heard = maxf(0.0, _heard - dt)
