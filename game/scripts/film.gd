extends Node
## 宣传片的镜头（2026-12-30，你和另外两个）：promo.gd 在 --film=镜头名 时起它。
## 每个镜头是一条时间轴：cam() 写镜头关键帧（位置、朝向、俯仰、视角，中间平滑过渡；cut 是硬切），at() 写到点要做的事，
## 假鼠标 point()/click() 去点界面。配 --write-movie 和 --fixed-fps 30 逐帧渲染，每次跑出来一模一样，可以重拍。
## 时间都从素材第 0 秒算（节拍表里每个镜头前后各多拍 1 秒，所以镜头本身从第 1 秒开始）。--shape=v 是竖屏（1080×1920，单独构图）。
## 全是假员工、假作品（dev.gd、promo.gd），不连后台：本来要后台做的事（招人、派活、批请示）在这里直接改画面。

var dev
var office
var t := 0.0
var end := 0.0
var portrait := false
var _keys: Array = []          ## [秒, 位置, 朝向, 俯仰, 视角, 怎么过渡（"s" 平滑 / "l" 匀速 / "cut" 到点硬切）]
var _todo: Array = []          ## [秒, Callable]
var _cursor: Control
var _cur_a := Vector2(-80, -80)
var _cur_b := Vector2(-80, -80)
var _cur_t := Vector2(0, 0)    ## 从第几秒移到第几秒
var _press := -9.0             ## 上次点下去是第几秒（光标缩一下）
var _coming := {}              ## 正走过来的新人（坐下时打一行，对节拍）

class Arrow extends Control:
	var down := 0.0
	func _draw() -> void:
		var s := 1.0 - 0.18 * down
		var p := PackedVector2Array([Vector2(0, 0), Vector2(0, 30), Vector2(8, 23), Vector2(13, 35), Vector2(18, 33), Vector2(13, 21), Vector2(23, 21)])
		for i in p.size():
			p[i] *= s * 1.25
		draw_colored_polygon(p, Color("#1b2233"))
		var q := PackedVector2Array()
		var c := Vector2(6, 17) * s * 1.25
		for v in p:
			q.append(c + (v - c) * 0.78)
		draw_colored_polygon(q, Color.WHITE)
		if down > 0.0:
			draw_arc(Vector2.ZERO, 20.0 + 26.0 * (1.0 - down), 0, TAU, 32, Color(1, 1, 1, down * 0.8), 3.0)

func _init(d) -> void:
	dev = d
	office = d.office

func start(name: String) -> void:
	portrait = dev.opt("shape", "h") == "v"
	if portrait:                                      # 竖屏：画面铺满整个窗口（不按 16:9 留黑边），界面按宽度缩
		get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	office.player.set_physics_process(false)
	for c in Link.problem.get_connections():          # 不连后台：点界面时别冒“后台没有连上”
		Link.problem.disconnect(c["callable"])
	if dev._o.has("lounge"):                          # 娱乐间的人第一帧就送过去（dev.gd 要等第 20 帧，镜头开始时还在往沙发上爬）
		var spec: String = dev.opt("lounge", "")
		dev._o.erase("lounge")
		at(0.0, func():
			for x in spec.split(",", false):
				office.lounge.jump("e" + x.get_slice(":", 0), x.get_slice(":", 1)))
	office.hud._keys.modulate.a = 0.0               # 左下角的按键提示收起来（开门时 set_mini 会再把它显示出来，所以改透明）
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_cursor = Arrow.new()
	_cursor.position = _cur_a
	layer.add_child(_cursor)
	if not has_method("_" + name):
		push_error("没有这个镜头：" + name)
		get_tree().quit()
		return
	call("_" + name)
	_keys.sort_custom(func(a, b): return a[0] < b[0])
	_todo.sort_custom(func(a, b): return a[0] < b[0])
	_camera()

func _process(dt: float) -> void:
	t += dt
	_camera()
	while not _todo.is_empty() and _todo[0][0] <= t:
		var f: Callable = _todo.pop_front()[1]
		f.call()
	var u := clampf(inverse_lerp(_cur_t.x, _cur_t.y, t), 0.0, 1.0) if _cur_t.y > _cur_t.x else 1.0
	u = u * u * (3.0 - 2.0 * u)
	_cursor.position = _cur_a.lerp(_cur_b, u)
	var a: Arrow = _cursor
	a.down = clampf(1.0 - (t - _press) / 0.35, 0.0, 1.0)
	a.queue_redraw()
	for id in _coming.keys():                          # 对节拍用：新来的什么时候坐下
		var st = office._at(id)
		if st and st.presence == "here":
			print("FILM %s 坐下 %.2f 秒" % [id, t])
			_coming.erase(id)
	if end > 0.0 and t >= end:
		print("FILM 拍完 %.2f 秒" % t)
		get_tree().quit()

# ---- 写时间轴用的
## 镜头关键帧：第 sec 秒在 (x, y, z)（y 是眼睛高度），朝向 yaw、俯仰 pitch、视角 fov；how："s" 和上一帧之间平滑过渡，"l" 匀速，"cut" 上一帧一直停到这一秒再跳过来
func cam(sec: float, x: float, y: float, z: float, yaw: float, pitch: float, fov := 62.0, how := "s") -> void:
	_keys.append([sec, Vector3(x, y, z), yaw, pitch, fov, how])

func at(sec: float, f: Callable) -> void:
	_todo.append([sec, f])

## 假鼠标从现在的位置移到 target（控件，或者返回位置的 Callable），从第 a 秒移到第 b 秒
func point(a: float, b: float, target) -> void:
	at(a, func():
		_cur_a = _cursor.position
		_cur_b = _where(target)
		_cur_t = Vector2(a, b))

## 第 sec 秒点一下（光标缩一下、冒一圈），顺便做 f
func click(sec: float, f := Callable()) -> void:
	at(sec, func():
		_press = t
		if f.is_valid():
			f.call())

func hide_cursor(sec: float) -> void:
	at(sec, func():
		_cur_a = Vector2(-80, -80)
		_cur_b = _cur_a)

func _where(target) -> Vector2:
	if target is Callable:
		return target.call()
	if target is Control and is_instance_valid(target):
		var r: Rect2 = target.get_global_rect()
		return r.position + r.size * Vector2(0.55, 0.62)
	return target if target is Vector2 else Vector2(-80, -80)

func _camera() -> void:
	if _keys.is_empty():
		return
	var i := 0
	while i + 1 < _keys.size() and _keys[i + 1][0] <= t:
		i += 1
	var a: Array = _keys[i]
	var p: Vector3 = a[1]
	var yaw: float = a[2]
	var pitch: float = a[3]
	var fov: float = a[4]
	if i + 1 < _keys.size() and t > a[0] and _keys[i + 1][5] != "cut":
		var b: Array = _keys[i + 1]
		var u := clampf((t - a[0]) / maxf(0.001, b[0] - a[0]), 0.0, 1.0)
		if b[5] == "s":
			u = u * u * (3.0 - 2.0 * u)
		p = p.lerp(b[1], u)
		yaw = rad_to_deg(lerp_angle(deg_to_rad(yaw), deg_to_rad(b[2]), u))
		pitch = lerpf(pitch, b[3], u)
		fov = lerpf(fov, b[4], u)
	office.player.position = p - Vector3(0, 1.5, 0)
	office.player.rotation_degrees.y = yaw
	office.player.cam.rotation_degrees.x = pitch
	office.player.cam.fov = fov

# ---- 拍片时替后台做的事
## 新来一位：从 (x, z) 走进来，坐到自己的工位（promo 的 --crowd 第 i 位，写成 later 的）
func arrive(sec: float, i: int, x: float, z: float, kind := "idle", more := {}) -> void:
	at(sec, func():
		office.layout["spawn"] = [x, z]
		var e: Dictionary = PROMO.person(dev, i, kind)
		e.merge(more, true)
		_coming[e["id"]] = true
		office.on_employee(e, false))

## 改一位员工的状态（照后台发来的样子：干什么活、屏幕上写到哪）
func work(sec: float, id: String, more: Dictionary) -> void:
	at(sec, func():
		var e: Dictionary = office.staff[id].duplicate(true)
		e.merge(more, true)
		office.on_employee(e, false))

## 屏幕上的画一点点画出来：从第 a 秒到第 b 秒，从 p0 画到 p1（按整行加，SVG 不会断在半截）
func draw_svg(a: float, b: float, id: String, svg: String, p0: float, p1: float, step := 0.35) -> void:
	var lines := svg.split("\n")
	var s := a
	while s <= b + 0.001:
		var u := lerpf(p0, p1, (s - a) / maxf(0.001, b - a))
		var n := clampi(int(round(lines.size() * u)), 1, lines.size())
		var body := "\n".join(lines.slice(0, n)) + ("" if n == lines.size() else "\n</svg>")
		work(s, id, {"body": body})
		s += step

## 在员工面板的输入框里一个字一个字打出来
func type_in(a: float, b: float, text: String) -> void:
	for k in text.length():
		var n := k + 1
		at(lerpf(a, b, float(n) / text.length()), func(): office.hud._entry.text = text.left(n))

func _btn(words: String, root: Node) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(words) and (b as Button).is_visible_in_tree():
			return b
	return null

const PROMO := preload("res://scripts/promo.gd")
const TASK := (      ## 派活镜头里打的那句话
	"画一只喝可乐的小熊")
## 喝可乐的小熊（派活镜头里画出来的那张；一行一样东西，画的时候按行加）
const BEAR := """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 300">
<rect width="400" height="300" fill="#fff1d6"/>
<circle cx="338" cy="58" r="28" fill="#ffd36b"/>
<ellipse cx="200" cy="296" rx="240" ry="44" fill="#cde9b7"/>
<ellipse cx="184" cy="222" rx="82" ry="70" fill="#a8744f"/>
<ellipse cx="184" cy="236" rx="48" ry="40" fill="#ecc9a2"/>
<circle cx="136" cy="74" r="21" fill="#a8744f"/>
<circle cx="232" cy="74" r="21" fill="#a8744f"/>
<circle cx="136" cy="74" r="10" fill="#e7b18d"/>
<circle cx="232" cy="74" r="10" fill="#e7b18d"/>
<circle cx="184" cy="128" r="62" fill="#a8744f"/>
<ellipse cx="184" cy="150" rx="29" ry="21" fill="#ecc9a2"/>
<ellipse cx="184" cy="141" rx="10" ry="7" fill="#3b2418"/>
<path d="M175 156 Q184 163 193 156" stroke="#3b2418" stroke-width="3" fill="none" stroke-linecap="round"/>
<circle cx="162" cy="118" r="7" fill="#2b1c14"/>
<circle cx="206" cy="118" r="7" fill="#2b1c14"/>
<circle cx="148" cy="146" r="9" fill="#f29b9b" opacity="0.55"/>
<circle cx="220" cy="146" r="9" fill="#f29b9b" opacity="0.55"/>
<rect x="246" y="166" width="46" height="76" rx="9" fill="#d9483b"/>
<rect x="246" y="192" width="46" height="16" fill="#ffffff"/>
<rect x="241" y="156" width="56" height="13" rx="6" fill="#f3f3f3"/>
<path d="M279 157 L291 104 L309 99" stroke="#3aa0ff" stroke-width="7" fill="none" stroke-linecap="round" stroke-linejoin="round"/>
<ellipse cx="250" cy="210" rx="19" ry="15" fill="#a8744f"/>
<circle cx="318" cy="128" r="6" fill="#bfe3ff"/>
<circle cx="332" cy="108" r="4" fill="#bfe3ff"/>
</svg>"""
const ASK := {      ## 举手请示的那张卡（假的）
	"id": "q9", "who": "e2", "name": "奶糖", "title": "想运行一条命令", "detail": "跑一遍参数扫描，看看结果对不对\n\npython scan.py --n 8\n\n所在文件夹：D:\\work\\scan", "always": "以后都允许：运行 python 开头的命令"}

func _bear(task: String) -> Dictionary:
	return dev.work("小熊.svg", BEAR, "image", task)

## 派活、画画、交付：给 id 派 task，屏幕上从第 a 秒画到第 b 秒，第 b 秒交付
func paint(id: String, task: String, a: float, b: float, p0 := 0.15) -> void:
	work(a - 0.6, id, {"status": "working", "kind": "think", "task": task, "label": "在想", "file": "", "body": "", "result": ""})
	work(a, id, {"kind": "draw", "label": "在画 小熊.svg", "file": "小熊.svg"})
	draw_svg(a, b - 0.4, id, BEAR, p0, 0.95)
	at(b, func():
		var e: Dictionary = office.staff[id].duplicate(true)
		e.merge({"status": "done", "kind": "done", "label": "交付了", "result": "画好了。", "body": BEAR}, true)
		office.on_employee(e, false)
		office.on_works(id, [_bear(task)]))

## 员工面板里的对话记录（派活以后一步步多起来）
func log_steps(sec: float, id: String, task: String, steps: Array) -> void:
	at(sec, func():
		var l := [{"t": 1798300000000.0, "kind": "task", "label": task, "detail": ""}]
		for s in steps:
			l.append({"t": 1798300001000.0, "kind": s[0], "label": s[1], "detail": ""})
		office.hud.set_detail({"id": id, "task": task, "result": "", "log": l}))

# ==== 横屏镜头（节拍表：shots/h/NN_*.mp4；括号里是这个镜头在素材里的秒数，镜头本身从 1 秒开始）

## 1 清晨飞过掀掉屋顶的办公楼，小动物们进门坐下（8.67 秒；3.22 秒进鼓点）
func _h1() -> void:
	end = 8.67
	cam(0.0, -4.0, 8.8, 9.0, -6.0, -45.0, 60.0)
	cam(8.67, 9.5, 8.2, 8.6, 6.0, -43.0, 60.0, "l")
	arrive(0.4, 7, 6.0, 2.7)
	arrive(1.0, 6, 8.6, 2.7)
	arrive(1.6, 9, 9.5, 2.8)
	arrive(2.2, 8, 12.5, 2.7)
	arrive(2.8, 10, 11.5, 2.8)

## 2 招人：按 N 打开人事页，“全部随机”点几下换形象，选一家，“自动安排工位”；新来的从门口走到工位坐下（15.33 秒；坐下落在 12.1 秒）
func _h2() -> void:
	end = 15.33
	var hp = office.hud.hire
	cam(0.0, 1.5, 2.6, 2.9, 54.0, -16.0, 56.0)
	cam(6.6, 1.5, 2.6, 2.9, 54.0, -16.0, 56.0)
	cam(12.3, -3.2, 2.05, 2.95, 48.0, -24.0, 54.0)
	cam(15.33, -3.4, 2.0, 2.9, 46.0, -24.0, 52.0, "l")
	at(1.2, func(): office.start_hire())
	point(1.6, 2.2, func(): return _where(hp._dice))
	click(2.4, func(): hp.randomize_all())
	click(3.1, func(): hp.randomize_all())
	click(3.8, func(): hp.randomize_all())
	point(4.3, 4.9, func(): return _where(hp._groups["department"]["chatgpt"]))
	click(5.1, func(): hp._groups["department"]["chatgpt"].pressed.emit())
	point(5.6, 6.1, func(): return _where(hp._auto))
	click(6.3)
	at(6.5, func():
		var who: Dictionary = hp.who.duplicate(true)
		var e: Dictionary = PROMO.person(dev, 3, "idle")
		e.merge({"name": hp._name.text, "title": hp._title.text, "look": who.get("look", "cat"), "style": who.get("style", {}), "department": "chatgpt", "model": "sol"}, true)
		hp.close()
		office._resume()
		office.player.set_physics_process(false)
		office.layout["spawn"] = [float(dev.opt("from_x", "1.3")), float(dev.opt("from_z", "2.5"))]
		_coming[e["id"]] = true
		office.on_employee(e, false))
	hide_cursor(6.7)

## 3 派活：走到工位前打开面板，打“画一只喝可乐的小熊”，面板里过程在跑；关上面板看屏幕上一点点画出来，交付时画出现，镜头推近（19.77 秒；交付在 14.33 秒）
func _h3() -> void:
	end = 19.77
	var task: String = TASK
	cam(0.0, 2.3, 1.7, 0.7, 40.0, -10.0, 60.0)
	cam(2.9, -0.55, 1.62, -1.35, 21.0, -21.0, 60.0)
	cam(9.0, -0.55, 1.62, -1.35, 21.0, -21.0, 60.0)
	cam(11.2, -1.65, 1.75, -1.55, -6.0, -24.0, 56.0)
	cam(14.33, -1.7, 1.75, -1.58, -7.0, -24.0, 52.0, "l")
	cam(18.0, -1.75, 1.75, -1.6, -8.0, -25.0, 34.0)
	at(3.0, func(): office.open(office._at("e1")))
	type_in(3.4, 5.6, task)
	at(5.9, func(): office.hud._entry.clear())
	log_steps(5.9, "e1", task, [["think", "在想"]])
	paint("e1", task, 6.6, 14.33)
	log_steps(6.6, "e1", task, [["think", "在想"], ["write", "在画 小熊.svg"]])
	at(9.0, func():
		office.hud.close()
		office._resume()
		office.player.set_physics_process(false))

## 4 举手请示：一位举手，卡片弹出，点“这次允许”，放下手接着干（10.9 秒；卡片 1.0 秒，点允许 5.45 秒）
func _h4() -> void:
	end = 10.9
	cam(0.0, 1.9, 1.7, -0.7, 28.0, -16.0, 60.0)
	cam(2.0, 1.45, 1.62, -1.35, 22.0, -19.0, 58.0)
	cam(10.9, 1.4, 1.6, -1.45, 22.0, -20.0, 54.0, "l")
	work(1.0, "e2", {"status": "waiting", "kind": "waiting", "task": "跑一遍参数扫描", "label": "想运行一条命令，等你点头"})
	at(1.0, func(): office.hud.asks.add(ASK))
	at(2.0, func(): office.hud.asks.about("e2"))      # 走到跟前：卡片打开
	point(2.6, 3.5, func(): return _where(office.hud.asks._btns[0]))
	click(5.45, func():
		office.hud.asks.done(ASK["id"]))
	work(5.5, "e2", {"status": "working", "kind": "run", "label": "跑参数扫描", "body": "python scan.py --n 8", "output": "0 0\n1 1\n2 4\n3 9\n4 16\n5 25"})
	hide_cursor(6.2)

## 5 一起干活：会议室里几位围着桌子；5.44 秒切到办公室，一排屏幕在跑（10.9 秒）
func _h5() -> void:
	end = 10.9
	at(0.0, func():
		for id in ["e5", "e6", "e7", "e8", "e9", "e10"]:
			office.meeting.place(id)
		office.meeting.phone("e5", INF)
		office.meeting.chat("e6", "e10"))
	cam(0.0, -4.2, 1.9, 11.5, -43.0, -15.0, 60.0)
	cam(5.44, -4.35, 1.85, 9.4, -70.0, -14.0, 60.0, "l")
	cam(5.44, -5.0, 1.8, -0.35, 0.0, -15.0, 58.0, "cut")
	cam(10.9, 0.4, 1.8, -0.35, 0.0, -15.0, 58.0, "l")

## 6 摸鱼：摸头冒小花 → 喝咖啡 → 打乒乓 → 沙发上打游戏，一小节换一个（10.87 秒）
func _h6() -> void:
	end = 10.87
	cam(0.0, 3.3, 1.25, 7.5, -90.0, -11.0, 50.0)
	cam(3.22, 3.45, 1.22, 7.5, -90.0, -11.0, 46.0, "l")
	at(1.3, func(): office.player.hand.go("pet", office._at("e8").animal))
	cam(3.22, 9.0, 1.6, 7.0, 125.0, -15.0, 60.0, "cut")
	cam(5.44, 8.7, 1.6, 7.2, 118.0, -15.0, 60.0, "l")
	cam(5.44, 9.5, 1.5, 9.7, 0.0, -12.0, 58.0, "cut")
	cam(7.66, 9.3, 1.5, 9.6, 3.0, -12.0, 56.0, "l")
	cam(7.66, 6.0, 1.6, 7.5, 90.0, -10.0, 58.0, "cut")
	cam(10.87, 5.7, 1.55, 7.5, 90.0, -10.0, 54.0, "l")

## 7 换场景（办公楼这一半）：窗外 1.0 秒下雨、3.23 秒下雪、5.46 秒入夜灯亮；9.9 秒以后接 h7s（星舰）
func _h7() -> void:
	end = 10.4
	cam(0.0, 8.5, 1.8, -0.2, 0.0, -15.0, 58.0)
	cam(10.4, 8.5, 1.75, -0.9, 0.0, -13.0, 54.0, "l")
	at(1.0, func(): office.set_weather("rain"))
	at(3.23, func(): office.set_weather("snow"))
	at(5.46, func(): office.set_time("evening"))

## 7 换场景（星舰这一半，接在 h7 的 9.9 秒后面）：舰桥，2.7 秒切到工作舱窗外的星云（5.43 秒）
func _h7s() -> void:
	end = 5.43
	cam(0.0, -2.2, 1.8, 3.4, -24.0, -8.0, 66.0)
	cam(2.7, -1.9, 1.78, 3.0, -25.0, -8.0, 62.0, "l")
	cam(2.7, 8.9, 2.4, -0.8, -90.0, -14.0, 60.0, "cut")
	cam(5.43, 9.2, 2.35, -0.8, -90.0, -13.0, 56.0, "l")

## 9 标题画面底下的全景（4.6 秒，字由剪辑加）
func _h9() -> void:
	end = 4.6
	cam(0.0, 4.0, 17.5, 16.5, 0.0, -56.0, 60.0)
	cam(4.6, 4.0, 15.8, 14.6, 0.0, -55.0, 60.0, "l")

# ==== 竖屏镜头（1080×1920；shots/v/NN_*.mp4）

## 1 钩子：画“啪”地出现在显示器上（4.17 秒；画在 2.09 秒出现）
func _v1() -> void:
	end = 4.17
	cam(0.0, -0.85, 1.5, -1.7, 18.0, -21.0, 64.0)
	cam(4.17, -0.95, 1.45, -1.85, 18.0, -20.0, 54.0, "l")
	paint("e1", TASK, 0.6, 2.09, 0.45)

## 2 新来的小动物走到工位坐下（5.2 秒；坐下落在 3.12 秒）
func _v2() -> void:
	end = 5.2
	cam(0.0, -2.6, 1.95, 3.1, 50.0, -24.0, 70.0)
	cam(5.2, -3.1, 1.9, 2.85, 48.0, -25.0, 64.0, "l")
	arrive(0.0, 3, float(dev.opt("from_x", "-2.25")), float(dev.opt("from_z", "2.4")))

## 3 打一句话派活 → 屏幕在跑 → 交付（7.37 秒）：前 3.1 秒是手机上打字（phone_film.mjs v3），这里是后面 4.27 秒——屏幕上在画，2.19 秒交付
func _v3b() -> void:
	end = 4.27
	cam(0.0, -1.55, 1.72, -1.5, -5.0, -23.0, 66.0)
	cam(4.27, -1.7, 1.66, -1.65, -7.0, -24.0, 52.0, "l")
	paint("e1", TASK, 0.6, 2.19, 0.25)

## 4 摸头冒小花（5.33 秒；小花在 3.16 秒冒出来）
func _v4() -> void:
	end = 5.33
	cam(0.0, 3.3, 1.25, 7.5, -90.0, -11.0, 66.0)
	at(0.9, func():                                  # 娱乐间的座位每次随机：等坐好了，按 ta 真坐的地方对准（竖屏窄，偏一点就出画）
		var z: float = office._at("e8").animal.global_position.z
		_keys = [[0.9, Vector3(3.3, 1.25, z), -90.0, -11.0, 66.0, "cut"], [5.33, Vector3(3.5, 1.22, z), -90.0, -11.0, 60.0, "l"]])
	at(float(dev.opt("pet_at", "2.4")), func(): office.player.hand.go("pet", office._at("e8").animal))

## 5 下雪的夜晚窗外（2.63 秒后接 v5s 星舰）
func _v5() -> void:
	end = 3.1
	cam(0.0, 8.5, 1.8, -0.3, 0.0, -14.0, 70.0)
	cam(3.1, 8.5, 1.75, -0.8, 0.0, -13.0, 64.0, "l")

func _v5s() -> void:
	end = 2.6
	cam(0.0, 9.0, 2.2, -0.8, -90.0, -10.0, 70.0)
	cam(2.6, 9.3, 2.15, -0.8, -90.0, -10.0, 64.0, "l")

## 7 标题画面底下的全景（竖屏，4.47 秒）
func _v7() -> void:
	end = 4.47
	cam(0.0, 1.0, 17.0, 13.0, 0.0, -60.0, 72.0)
	cam(4.47, 1.0, 15.5, 11.8, 0.0, -59.0, 72.0, "l")
