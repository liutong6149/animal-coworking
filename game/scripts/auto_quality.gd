class_name AutoQuality
extends Node
## 自动选画质（2026-12-30，老板定的：新玩家默认“自动”，玩家手动选了某一档就照玩家的，不再自动调）。
## 开门后在正常的画面里量几秒（不在休息页、窗口在最前面、不在极简模式；开门、换场景、换档后先等几秒）：
## 每帧显卡用了多少毫秒，按 PLAN.md 量过的三档比例估一估别的档要多少，挑预计用不到七成预算的最高一档。
## 之后一直看着：十几秒平均帧数低于目标的八成、而且是显卡忙不过来，就降一档；很宽裕才升一档。
## 防抖：调过一次至少等半分钟；这次开门降下来过的那档不再升回去；一次开门最多换几次档。
## 实际用的那档记在设置的 quality_auto 里，下次开门先用它（设置里的 quality 还是 "auto"）。
## 没风扇的笔记本（MacBook Air，Power.fanless）：不掉帧也会发烫，所以要省着点——默认 30 帧（Power.default_fps），挑出来的再低一档，最高到标准。
const ORDER := ["low", "medium", "high"]                    ## 由低到高，和 data/quality 的文件名一样
const COST := {"low": 0.43, "medium": 1.0, "high": 1.65}     ## 每帧显卡时间的比例（RTX 3080 Ti 2560×1440：省电 4.3、标准 10.0、精细 16.5 毫秒）
const SETTLE := 3.0          ## 开门、换场景、换档以后先等这么久再量
const FIRST := 4.0           ## 第一次挑档量几秒
const WINDOW := 12.0         ## 掉帧、宽裕都看这么长一段
const SLOW := 0.8            ## 平均帧数低于目标的这么多算掉帧
const BUSY := 0.7            ## 显卡用了预算的这么多以上才算显卡忙不过来（处理器卡的话降画质也没用）
const PICK := 0.7            ## 第一次挑档：预计用不到预算的这么多
const ROOM := 0.6            ## 升档：换上去以后预计还用不到预算的这么多
const COOL := 30.0           ## 换过一次以后至少等这么久
const MOST := 4              ## 一次开门最多换几次档（第一次挑的也算）

signal changed(level: String)          ## 换了一档（设置页上“自动”旁边的字跟着改）
var office: Node
var on := false                        ## 玩家用的是“自动”
var level := "medium"                  ## 现在实际用的那档
var changes := 0                       ## 这次开门换过几次
var fake := false                      ## 测试：不量真的，由 feed() 喂
var _wait := SETTLE
var _picked := false
var _cool := 0.0
var _dropped := {}                     ## 这次开门从哪几档降下来过
var _dt: Array[float] = []
var _gpu: Array[float] = []
var _span := 0.0
var _since := 0.0

func _init(o: Node = null) -> void:
	office = o

## 开始自动：first 是先用哪档（上次自动选到的，没有就猜一个）。again：本来就是自动（比如从极简模式回来），换回现在这档，不重新计数
func start(first: String, again := false) -> void:
	if not (again and on):
		changes = 0
		_dropped = {}
		_picked = false
		_cool = 0.0
		level = ORDER[mini(ORDER.find(first if first in ORDER else "medium"), top())]
	on = true
	_measure(true)
	settle()
	office.use_level(level)

func stop() -> void:
	on = false                                         # 显卡计时不关：别的地方（--cost、--bench）也在用
	_reset()

## 开门、换场景、换档之后：先等几秒再量（载入的那几秒不算）
func settle() -> void:
	_wait = SETTLE
	_reset()

func _reset() -> void:
	_dt.clear()
	_gpu.clear()
	_span = 0.0
	_since = 0.0

func _measure(v: bool) -> void:
	if not fake and office and office.is_inside_tree():
		RenderingServer.viewport_set_measure_render_time(office.get_viewport().get_viewport_rid(), v)

## 目标帧数：设置里的帧数上限（不限的按 60）
func target() -> float:
	var cap := int(Prefs.take("fps", Power.default_fps()))
	return float(cap) if cap > 0 else 60.0

func budget() -> float:
	return 1000.0 / target()

func fps() -> float:
	return _dt.size() / _span if _span > 0.0 else 0.0

func _process(dt: float) -> void:
	if not on or fake:
		return
	if Power.minimal or office.power.away or office.power.hidden or office.rest.on:      # 休息页、切到别的窗口、极简模式：画面不是平常的样子，不量
		settle()
		return
	feed(dt, RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))

## 喂一帧：这一帧 dt 秒，显卡用了 gpu 毫秒（量不到是 0）
func feed(dt: float, gpu: float) -> void:
	if not on:
		return
	if _wait > 0.0:
		_wait -= dt
		return
	_cool = maxf(0.0, _cool - dt)
	_dt.append(dt)
	_gpu.append(gpu)
	_span += dt
	_since += dt
	while _dt.size() > 1 and _span - _dt[0] >= WINDOW:
		_span -= _dt.pop_front()
		_gpu.pop_front()
	if not _picked:
		if _span >= FIRST:
			_picked = true
			var l := _first_pick()
			print("自动画质：量了 %.0f 秒，%.0f 帧/秒，显卡每帧 %.1f 毫秒（目标 %.0f 帧）→ %s" % [_span, fps(), _median(_gpu), target(), l])      # 写进游戏日志，玩家说卡时好查
			_to(l)
		return
	if _since < 1.0 or _span < WINDOW - 0.5 or _cool > 0.0 or changes >= MOST:
		return
	_since = 0.0
	var l := _judge()
	if l != level:
		print("自动画质：最近 %.0f 秒平均 %.0f 帧/秒，显卡每帧 %.1f 毫秒（目标 %.0f 帧）→ %s" % [_span, fps(), _median(_gpu), target(), l])
	_to(l)

## 第一次：按量到的显卡时间估每档要多少，挑预计用不到七成预算的最高一档
func _first_pick() -> String:
	var g := _median(_gpu)
	if g <= 0.0:                                       # 量不到显卡时间：只看帧数
		return ORDER[mini(ORDER.find(_step(-1) if fps() < SLOW * target() else level), top())]
	var best := 0
	for i in ORDER.size():
		if g * COST[ORDER[i]] / COST[level] <= PICK * budget():
			best = i
	return ORDER[clampi(best - lean(), 0, top())]

## 没风扇的笔记本比挑出来的再低一档
func lean() -> int:
	return 1 if Power.fanless() else 0

## 最高用到哪档（下标）：没风扇的笔记本最高到标准
func top() -> int:
	return ORDER.size() - 1 - lean()

## 平常：持续掉帧而且是显卡忙不过来就降一档；很宽裕、上面那档这次没降下来过才升一档
func _judge() -> String:
	var f := fps()
	var g := _median(_gpu)
	if f < SLOW * target() and (g <= 0.0 or g >= BUSY * budget()):
		return _step(-1)
	var up := _step(1)
	if up != level and ORDER.find(up) <= top() and not _dropped.has(up) and g > 0.0 and g * COST[up] / COST[level] <= ROOM * budget() and f >= 0.95 * target():
		return up
	return level

func _step(d: int) -> String:
	return ORDER[clampi(ORDER.find(level) + d, 0, ORDER.size() - 1)]

func _to(l: String) -> void:
	if l == level:
		return
	if ORDER.find(l) < ORDER.find(level):
		_dropped[level] = true
	level = l
	changes += 1
	_cool = COOL
	Prefs.keep("quality_auto", l)
	office.use_level(l)
	settle()
	changed.emit(l)

static func _median(a: Array[float]) -> float:
	if a.is_empty():
		return 0.0
	var s: Array[float] = a.duplicate()
	s.sort()
	return s[int(s.size() / 2.0)]
