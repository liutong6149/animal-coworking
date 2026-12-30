class_name Stall
extends Node
## 卡顿记录：另开一个线程盯着主线程。画面停住超过 LIMIT 秒，就把当时在做什么写进 user://logs/stall.txt。
## 记录里只有动作的名字，没有任务内容。
const LIMIT := 0.7
const KEEP := 200_000               ## 记录文件最大字节数，超过就重新开始
static var _marks: Array = []
static var _lock := Mutex.new()
static var worst := 0.0             ## 测试用：最长停了几秒
static var phase := ""              ## 主线程现在在哪一步：卡住时写进记录，一看就知道卡在哪
static var _phase_at := 0
var _beat := 0
var _thread := Thread.new()
var _stop := false

## 主线程走到哪一步了（只记最后一个，不攒）
static func at(what: String) -> void:
	phase = what
	_phase_at = Time.get_ticks_msec()

## 记一笔"刚才在做什么"
static func mark(what: String) -> void:
	_lock.lock()
	_marks.append([Time.get_ticks_msec(), what])
	if _marks.size() > 14:
		_marks.pop_front()
	_lock.unlock()

func _ready() -> void:
	_beat = Time.get_ticks_msec()
	RenderingServer.frame_pre_draw.connect(_drawing)
	RenderingServer.frame_post_draw.connect(_drawn)
	_thread.start(_watch)

func _process(_dt: float) -> void:
	_beat = Time.get_ticks_msec()
	at("游戏逻辑")

func _drawing() -> void:
	at("显卡画这一帧")

func _drawn() -> void:
	at("一帧画完，等下一帧")

func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_drawing)
	RenderingServer.frame_post_draw.disconnect(_drawn)
	_stop = true
	_thread.wait_to_finish()

func _watch() -> void:
	var from := 0
	var long := false
	while not _stop:
		OS.delay_msec(100)
		var late := Time.get_ticks_msec() - _beat
		if from == 0 and late > LIMIT * 1000:
			from = _beat
			long = false
			_write("停住了（开始游戏 %.1f 秒后）。%s。停在：%s。之前在做：\n%s" % [from / 1000.0, _memory(), _where(), _recent(from)])
		elif from != 0 and not long and late > 15000:      # 卡了很久：再记一次，看是不是还停在同一步
			long = true
			_write("还卡着（%.0f 秒了）。%s。停在：%s" % [late / 1000.0, _memory(), _where()])
		elif from != 0 and late < LIMIT * 1000:
			var sec := (Time.get_ticks_msec() - from) / 1000.0
			worst = maxf(worst, sec)
			_write("恢复了，一共停了 %.1f 秒" % sec)
			from = 0

## 整台电脑还剩多少内存、这个游戏用了多少：剩得很少就是内存不够，不是程序卡住
func _memory() -> String:
	var m := OS.get_memory_info()
	return "电脑内存 %.1f GB 里空着 %.1f GB（连硬盘上的备用内存还能用 %.1f GB），游戏用了 %.1f GB，用了显存 %.1f GB" % [m["physical"] / 1e9, m["free"] / 1e9, m["available"] / 1e9, OS.get_static_memory_usage() / 1e9, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1e9]

func _where() -> String:
	return "%s（%.1f 秒前进去的）" % [phase if phase else "不知道", (Time.get_ticks_msec() - _phase_at) / 1000.0]

func _recent(at: int) -> String:
	_lock.lock()
	var out := ""
	for m in _marks:
		out += "    %6.1f 秒前  %s\n" % [(at - m[0]) / 1000.0, m[1]]
	_lock.unlock()
	return out

func _write(text: String) -> void:
	var p := "user://logs/stall.txt"
	var f := FileAccess.open(p, FileAccess.READ_WRITE) if FileAccess.file_exists(p) else FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return
	if f.get_length() > KEEP:
		f.resize(0)
	f.seek_end()
	f.store_string("[%s] %s\n" % [Time.get_datetime_string_from_system(false, true), text])
	f.close()
	if not OS.get_cmdline_user_args().is_empty():
		print("STALL ", text)
