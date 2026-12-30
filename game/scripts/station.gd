class_name Station
extends Node3D
## 一个工位。工位是家具，人是来坐的：名牌、显示器数量、私人物品都跟着来坐的人变，人走了就空着。
var id := ""
var occupant := ""                 ## 坐在这里或正走过来的人（员工或临时帮手的编号），空着就是 ""
var temp := false                  ## 给临时帮手临时支的桌子
var data: Dictionary = {}
var animal: Animal
var presence := "empty"           ## empty / arriving / here / leaving
var shown: Dictionary = {}        ## 屏幕上正显示的状态（比真实状态稍慢，保证每种画面看得清）
var viewer: Node3D                ## 玩家相机；站在正后方时员工会侧身让开
var big := false                    ## 领导用的大桌：只摆在领导的位置上（领导室、指挥官舱、舰桥离舰长最近的两台），跟着位置变，不跟人
var _shape: Array[Node] = []        ## 跟桌子大小变的那几样（大桌 / 隔板桌、名牌）
var _chair: Node3D
var _turn := 0.0                  ## 椅子转了多少
var _turn_to := 0.0
var watched := false              ## 面板正开着看这台屏幕
var out := false                   ## 人在娱乐间，工位还是 ta 的
var meet := false                 ## 在会议室：人虽然不在，活照干，屏幕照走
var eye := Vector3.INF            ## 会议桌上的笔记本在哪；站在它旁边也算走近了
var glance := false               ## 会议面板正开着，画面刷快一点
var works: Array = []             ## ta 做出来的图片和文件，最该看的在前
var slide := -1                   ## 轮到第几样；-1 是现在在做的事
var page := 0                     ## 这样东西的第几页
var pinned := false               ## 老板亲手翻到这里，先别自动换；人走开后恢复
var _slide_t := randf() * SLIDE
var _left := 0.0
var _near := false
var _queue: Array[Dictionary] = []
var _hold := 0.0
var _personal: Node3D             ## 来的时候摆出来、走的时候收走
var _equip: Node3D
var _tier := 0
var _screens: Array[ScreenView] = []
var _ports: Array[SubViewport] = []
var _plate: Label3D
var _plate_px := 0.0009
var _plate_accent := Mats.flat(Color.WHITE)
var _tick := 0.0
var _svg_done := ""
var _dep := BLANK
var _seen := ""
const SEAT := Vector3(0, 0.505, 0.55)
const BLANK := Color("#7A859C")
const TIER := {"haiku": 1, "sonnet": 2, "opus": 3, "fable": 4}
const SCREEN_PX := Vector2i(960, 537)
const MIN_SHOW := 1.6
const NEAR := 2.6                 ## 近于这个距离（米）才显示细节
const SLIDE := 9.0                ## 没人在旁边时，隔几秒自动换一样成果
const SHOW := 12                  ## 自动轮换只放最前面这几样
const EVERY := {"watched": 0.12, "near": 0.35, "far": 3.0}   ## 各种距离下隔几秒刷新一次屏幕

func _put(p: String, pos: Vector3, rot := 0.0, parent: Node3D = self, special := {}) -> Node3D:
	var n := Mats.prop(p, special)
	n.position = pos
	n.rotation_degrees.y = rot
	parent.add_child(n)
	return n

## 家具本身：不管谁来坐都一样
func build(is_big: bool) -> void:
	big = is_big
	_chair = _put("chair", SEAT * Vector3(1, 0, 1), 180)
	_put("deskpad", Vector3(0.03, 0.74, 0.20))
	_put("keyboard", Vector3(0, 0.745, 0.235))
	_put("mouse", Vector3(0.31, 0.745, 0.22), -8)
	_shape_parts()
	_plate_accent.set_shader_parameter("color", BLANK)
	equip(1)

func _shape_parts() -> void:
	for n in _shape:
		n.free()
	_shape.clear()
	if big:
		_shape.append(_put("exec_desk", Vector3.ZERO))
		_shape.append(_put("desk_sign", Vector3(0, 0.74, -0.38), 180, self, {"accent2": _plate_accent}))
		_label(Vector3(0, 0.80, -0.396), 180, 0.00062, -12)
	else:
		_shape.append(_put("partition", Vector3(0, 0, -0.44)))
		_shape.append(_put("partition_side", Vector3(-0.86, 0, 0.03), 90))
		_shape.append(_put("partition_side", Vector3(0.86, 0, 0.03), 90))
		_shape.append(_put("desk", Vector3.ZERO))
		_shape.append(_put("drawer", Vector3(0.52, 0, 0.06)))
		_shape.append(_put("nameplate", Vector3(-0.42, 1.21, -0.44), 0, self, {"accent": _plate_accent}))
		_label(Vector3(-0.41, 1.295, -0.428), 0, 0.0009)
	_shape.append(_plate)

## 换大小（挪到领导的位置上变大桌，挪走变回普通桌）：桌子、名牌、显示器重摆，人和屏幕上的东西照旧
func resize(is_big: bool) -> void:
	if is_big == big:
		return
	big = is_big
	_shape_parts()
	var t := maxi(_tier, 1)
	_tier = -1
	equip(t)
	for s in _screens:
		s.color = _dep
	_unpack(presence == "here", true)
	if presence == "here" and not data.is_empty():
		_name()
	else:
		_plate.text = ""
	if not shown.is_empty():
		var cur := shown
		shown = {}
		_show(cur)

## 跟着人变的部分：显示器数量看模型档次，还有私人物品
func equip(tier: int) -> void:
	if tier == _tier:
		return
	_tier = tier
	if _equip:
		for s in _equip.find_children("screen*", "MeshInstance3D", true, false):    # 先摘掉屏幕的画面材质再删，不然引擎删节点时会去查已经释放的材质，控制台报 "Parameter material is null"（2026-12-28）
			(s as MeshInstance3D).set_surface_override_material(0, null)
		_equip.free()
	for p in _ports:
		p.free()
	_ports.clear()
	_screens.clear()
	_equip = Node3D.new()
	add_child(_equip)
	_personal = Node3D.new()
	_equip.add_child(_personal)
	if big:
		for x in [[-0.39, 13.0], [0.39, -13.0]] if tier > 1 else [[0.0, 0.0]]:
			_wire(_put("monitor", Vector3(x[0], 0.74, -0.14), x[1], _equip))
		_put("plant", Vector3(-0.88, 0.74, -0.18), 40, _personal)
		_put("mug", Vector3(-0.60, 0.74, 0.20), 200, _personal)
		_put("notebook", Vector3(-0.80, 0.74, 0.16), 14, _personal)
		_put("papers", Vector3(0.66, 0.74, 0.18), -10, _personal)
		_glow(_put("lamp", Vector3(0.90, 0.74, -0.24), -30, _personal))
	else:
		if tier < 2:
			_wire(_put("monitor", Vector3(0.05, 0.74, -0.15), 0, _equip))
			_put("speaker", Vector3(0.52, 0.74, -0.2), -14, _personal)
			_put("penpot", Vector3(-0.42, 0.74, -0.10), 0, _personal)
			_put("notebook", Vector3(-0.66, 0.74, 0.22), 14, _personal)
		else:
			_wire(_put("monitor", Vector3(-0.35, 0.74, -0.14), 12, _equip))
			_wire(_put("monitor", Vector3(0.40, 0.74, -0.14), -12, _equip))
			_put("penpot", Vector3(0.71, 0.74, 0.10), 0, _personal)
		_put("plant", Vector3(-0.68, 0.74, -0.12 if tier < 2 else 0.12), 40, _personal)
		_put("coaster", Vector3(-0.50, 0.74, 0.20), 0, _personal)
		_put("mug", Vector3(-0.50, 0.746, 0.20), 200, _personal)
		_put("papers", Vector3(0.58, 0.74, 0.20), -10, _personal)
		_put("pinboard", Vector3(-0.44, 0.98, -0.415), 0, _personal)
		_glow(_put("lamp", Vector3(0.72, 0.74, -0.24), -30, _personal))
	for c in _personal.get_children():
		c.set_meta("s", c.scale)
		c.scale = Vector3.ONE * 0.001

func _glow(lamp: Node3D) -> void:
	Room._lamp(lamp, Vector3(0, 0.33, -0.13))

func _label(p: Vector3, yaw: float, px: float, pitch := 0.0) -> void:
	_plate = Label3D.new()
	_plate.font = ScreenView.new_font()
	_plate.font_size = 96
	_plate.pixel_size = px
	_plate_px = px
	_plate.outline_size = 0
	_plate.position = p
	_plate.rotation_degrees = Vector3(pitch, yaw, 0)
	add_child(_plate)

func _wire(m: Node3D) -> void:
	var port := SubViewport.new()
	port.size = SCREEN_PX
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	port.disable_3d = true
	var v := ScreenView.new()
	v.size = SCREEN_PX
	port.add_child(v)
	add_child(port)
	_ports.append(port)
	_screens.append(v)
	(m.find_child("screen*", true, false) as MeshInstance3D).set_surface_override_material(0, screen_material(port))

static func screen_material(port: SubViewport) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = port.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func texture() -> Texture2D:
	return _ports[0].get_texture()

## 有人要来坐：先按 ta 的档次换好设备
func take(e: Dictionary, dep_color: Color) -> void:
	occupant = e["id"]
	presence = "arriving"
	_queue.clear()
	shown = {}
	works = []
	pinned = false
	out = false
	meet = false
	eye = Vector3.INF
	equip(int(e.get("tier", TIER.get(e["model"], 2))) if not temp else 1)
	update_data(e, dep_color)

func update_data(e: Dictionary, dep_color: Color) -> void:
	data = e
	_dep = dep_color
	_name()
	for s in _screens:
		s.color = dep_color
	# 同一种活动直接更新内容；换活动时排队，每种至少停留一会儿
	var tail: Dictionary = _queue[-1] if not _queue.is_empty() else shown
	if not tail.is_empty() and tail["kind"] == e["kind"] and tail.get("file", "") == e.get("file", ""):
		if _queue.is_empty():
			_show(e)
		else:
			_queue[-1] = e
	else:
		# "在想"只是间隙，排队时被后面的动作顶掉
		if not _queue.is_empty() and _queue[-1]["kind"] == "think":
			_queue.pop_back()
		_queue.append(e)
		if _queue.size() > 4:
			_queue.remove_at(0)
	if shown.is_empty():
		_next()

## 名牌只在人坐着的时候写名字
func _name() -> void:
	var on := presence == "here"
	_plate.text = ("%s  %s" % [data["name"], Hud.post(data)]).strip_edges() if on else ""
	var wide := ScreenView.FONT.get_string_size(_plate.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * _plate_px
	_plate.pixel_size = _plate_px * minf(1.0, (0.40 if big else 0.52) / maxf(wide, 0.01))      # 名字太长就写小一点
	_plate_accent.set_shader_parameter("color", _dep if on else BLANK)

func _next() -> void:
	if _queue.is_empty():
		return
	_show(_queue.pop_front())
	_hold = MIN_SHOW

func _show(e: Dictionary) -> void:
	var other: bool = shown.get("kind") != e["kind"]
	if other or shown.get("file") != e.get("file"):
		_tick = 99.0                      # 换了一件事，马上刷新一次
	if e.get("status") == "working" and shown.get("status", "") not in ["working", "waiting"]:
		pinned = false                    # 开工了，回到现场
	shown = e
	if other and e["kind"] in ["done", "idle"] and not pinned:
		_rest()
	for i in _screens.size():
		var d := e
		if i == 1:
			d = e.duplicate()
			if e.get("status") == "working":
				d["kind"] = "plan"      # 副屏放计划
		_screens[i].e = d
	_sync()

## 正在画的图：只在屏幕刷新时才重新转换，省显卡也省处理器
func _update_art() -> void:
	var body: String = shown.get("body", "")
	if shown.get("kind") == "draw" and String(shown.get("file", "")).get_extension().to_lower() == "svg":
		if body != _svg_done:
			_svg_done = body
			var tex := Art.from_svg(body)
			if tex:
				_screens[0].live_art = tex
	elif shown.get("kind") != "think" or body == "":
		_screens[0].live_art = null

# ---- 成果：没人看时自动轮换，走近后可以自己翻
func set_works(list: Array) -> void:
	if list == works:
		return
	var cur: Dictionary = works[slide] if pinned and slide >= 0 and slide < works.size() else {}
	works = list
	_tick = 99.0
	if pinned and slide >= 0:
		slide = works.find_custom(func(w): return w["file"] == cur.get("file"))
		pinned = slide >= 0
	if not pinned:
		_rest()

## 自动时停在哪：这次交付了东西就放它；只交了文字就先放汇报；平时放最前面那样
func _rest() -> void:
	page = 0
	_slide_t = 0.0
	slide = -1 if works.is_empty() or _only_words() else 0

func _only_words() -> bool:
	return shown.get("kind") == "done" and (works.is_empty() or works[0].get("task", "") != shown.get("task", ""))

## 屏幕上现在放的是第几样；-1 是现场
func showing() -> int:
	return slide if slide >= 0 and (pinned or _screens[0].showing_work()) else -1

func _hold_at(i: int) -> void:
	slide = i
	page = 0
	pinned = true
	_left = 0.0
	_apply_works()
	_tick = 99.0

func turn_to(i: int) -> void:
	_hold_at(clampi(i, -1, works.size() - 1))

## 换一样（左右）。有正在做的事或汇报时，它也算一样
func turn(d: int) -> void:
	if works.is_empty():
		return
	var low := 0 if shown.get("kind", "idle") == "idle" else -1
	turn_to(posmod(showing() - low + d, works.size() - low) + low)

## 翻页（上下）；翻过头就换下一样
func flip(d: int) -> void:
	var i := showing()
	if i < 0:
		turn(d)
		return
	var step := 2 if Works.spread(works[i]) else 1
	var to := page + d * step
	if to < 0 or to >= Works.total(works[i]):
		turn(d)
		return
	_hold_at(i)
	page = to
	_apply_works()

func _advance() -> void:
	var n := works.size()
	var see := range(n).filter(func(i): return Works.visual(works[i]))
	var list: Array = (see if see else range(n)).slice(0, SHOW)
	if _only_words():
		list.push_front(-1)
	var to: int = list[(list.find(slide) + 1) % list.size()]
	Stall.mark(Lang.t("屏幕轮换"))
	if to < 0 or Works.ready(works[to], 0, ScreenView.PX):      # 没读好就先不换，免得闪一下空白
		slide = to
		page = 0
		_slide_t = 0.0
		_tick = 99.0

func _apply_works() -> void:
	slide = clampi(slide, -1, works.size() - 1)
	for i in _screens.size():
		var v := _screens[i]
		v.pinned = pinned
		v.count = works.size()
		v.side = i > 0
		var j := slide
		if i > 0:                         # 副屏放另一样；只有一样又已经在主屏上，就不重复
			var main := _screens[0].showing_work()
			j = -1 if works.is_empty() or main and works.size() == 1 else (maxi(slide, 0) + int(main)) % works.size()
		v.work = works[j] if j >= 0 else {}
		v.index = j
		v.page = page if i == 0 else 0

func _sync() -> void:
	var k: String = shown.get("kind", "idle") if presence == "here" else "idle"
	if animal and out and not meet:
		animal.bubble.show_kind("idle")
	elif animal:
		animal.kind = k
		animal.bubble.show_kind(k if presence == "here" else String(data.get("kind", "idle")))

## 从娱乐间回来，坐好接着干
func back() -> void:
	out = false
	_hold = 0.3
	_sync()

func _process(dt: float) -> void:
	var on := presence == "here" and (not out or meet)
	if on:
		_hold -= dt
	if _hold <= 0.0 and not _queue.is_empty() and on:
		_next()
	if animal and not out:
		var v := to_local(viewer.global_position) if viewer else Vector3(9, 0, 9)
		animal.aside = presence == "here" and absf(v.x) < 0.5 and v.z > 0.8 and v.z < 2.4
	if _turn != _turn_to:
		_turn = _turn_to if absf(_turn - _turn_to) < 0.004 else lerpf(_turn, _turn_to, 1.0 - exp(-7.0 * dt))
		_chair.rotation.y = PI + _turn
		if animal and presence == "here" and not out:
			animal.rotation.y = global_rotation.y + PI + _turn
	_tick += dt
	var near := watched or glance or viewer == null or viewer.global_position.distance_to(eye) < NEAR or viewer.global_position.distance_to(to_global(Vector3(0, 1, 0))) < (NEAR + 0.3 if _near else NEAR)
	if near != _near or _seen != presence:
		_tick = 99.0
	_near = near
	_seen = presence
	if near:
		_left = 0.0
	else:
		_left += dt
		if pinned and _left > 4.0:
			pinned = false
			_rest()
		_slide_t += dt
		if not pinned and _slide_t > SLIDE and works.size() + int(_only_words()) > 1 and presence == "here":
			_advance()
	if _screens[0].wants or _screens[-1].wants:
		_tick += dt * 8.0                 # 图还没读好：勤看几眼
	if _tick < EVERY["watched" if watched else ("near" if near else "far")]:
		return
	_update_art()
	_apply_works()
	for i in _screens.size():
		_screens[i].t += minf(_tick, 3.0)
		_screens[i].detail = near
		_screens[i].visible = presence == "here"
		_screens[i].queue_redraw()
		_ports[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	_tick = 0.0

## 整张桌子删掉之前（撤工位、换场景……不管从哪条路）先摘掉屏幕的画面材质，免得引擎报 "Parameter material is null"（同 equip 里那处，2026-12-29）
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _equip and is_instance_valid(_equip):
		for s in _equip.find_children("screen*", "MeshInstance3D", true, false):
			(s as MeshInstance3D).set_surface_override_material(0, null)

## 桌子凭空出现或撤走时弹一下
func pop(show: bool) -> void:
	scale = Vector3.ONE * (0.01 if show else 1.0)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * (1.0 if show else 0.01), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT if show else Tween.EASE_IN)
	if not show:
		tw.tween_callback(queue_free)

func _unpack(show_items: bool, instant: bool) -> void:
	var i := 0
	for c in _personal.get_children():
		var goal: Vector3 = c.get_meta("s") if show_items else Vector3.ONE * 0.001
		if instant:
			c.scale = goal
		else:
			create_tween().tween_property(c, "scale", goal, 0.35).set_delay(0.22 * i).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT if show_items else Tween.EASE_IN)
		i += 1

## 坐着转椅子，面向某处；不给就转回来对着桌子
func swivel(to := Vector3.INF) -> void:
	_turn_to = 0.0
	if to != Vector3.INF:
		var d := to_local(to) - SEAT
		_turn_to = clampf(wrapf(atan2(d.x, d.z) - PI, -PI, PI), -2.05, 2.05)

func side_point() -> Vector3:
	return to_global(Vector3(-0.42, 0, 1.12))

## 直接坐好（开局，或者桌子被挪动时）
func seat_now(a: Animal) -> void:
	animal = a
	a.global_position = to_global(SEAT)
	a.rotation.y = global_rotation.y + PI
	a.mode = Animal.Mode.SEATED
	presence = "here"
	_unpack(true, true)
	_name()
	_sync()

## 走到工位 -> 跳上椅子 -> 摆出私人物品，名牌写上名字
func arrive(a: Animal, path: Array[Vector3]) -> void:
	animal = a
	presence = "arriving"
	_sync()
	a.hurry(path)
	a.walk(path, true, func():
		a.set_carry(false)
		a.pace = 1.0
		_unpack(true, false)
		a.hop(to_global(SEAT), global_rotation.y + PI, func():
			a.mode = Animal.Mode.SEATED
			presence = "here"
			_name()
			_sync()))

## 路上桌子被挪了：改道
func reroute(path: Array[Vector3]) -> void:
	if presence == "arriving" and animal.mode == Animal.Mode.WALK:
		arrive(animal, path)

## 收拾物品 -> 跳下椅子 -> 人交还给办公室安排，桌子空出来
func depart(done: Callable) -> void:
	presence = "leaving"
	_unpack(false, false)
	_name()
	_sync()
	var a := animal
	get_tree().create_timer(2.2).timeout.connect(func():
		a.hop(side_point(), global_rotation.y + PI * 0.5, func():
			a.set_carry(true)
			animal = null
			occupant = ""
			presence = "empty"
			data = {}
			shown = {}
			works = []
			_queue.clear()
			done.call(a)))
