class_name Rest
extends CanvasLayer
## 休息页：像动森的开机画面。镜头随便跟着一只小动物，或者在窗边看看风景，过一阵换一个；按任意键回办公室。
## 员工照常干活、闲逛，这里只管镜头。办公室还没有员工时，放一只来串门的小动物走一走。
signal left
var office: Node3D
var cam := Camera3D.new()
var on := false
var shot: Dictionary = {}          ## {"kind": "pet"/"view", "left": 还剩几秒, ...}
var _guest: Animal
var _last: Object                  ## 上一个跟的，免得连着两次
var _views := 0                    ## 连着看了几次窗外
var _age := 0.0
var _cut := -1.0                   ## 换镜头：0 到 1，走到一半时换
var _going := false
var _first := false                ## 刚打开游戏：等员工到齐再拉开幕布
var _veil := ColorRect.new()
var _hint := Label.new()
var _blur := CameraAttributesPractical.new()
const STAY := {"pet": [16.0, 24.0], "view": [12.0, 17.0]}
const FADE := 1.3                  ## 换一次镜头几秒
const PASS := [KEY_F11, KEY_PRINT, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE, KEY_MEDIAPLAY, KEY_MEDIANEXT, KEY_MEDIAPREVIOUS, KEY_MEDIASTOP]

func _ready() -> void:
	layer = 5
	visible = false
	office.add_child(cam)
	cam.near = 0.05
	cam.attributes = _blur
	_blur.dof_blur_far_transition = 3.5
	_blur.dof_blur_amount = 0.07
	_veil.color = Color("#131a2b")
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_bottom", 56)
	add_child(root)
	var low := _hint
	low.size_flags_vertical = Control.SIZE_SHRINK_END
	low.add_theme_font_override("font", ScreenView.new_font())
	low.add_theme_font_size_override("font_size", 28)
	low.add_theme_color_override("font_color", Color.WHITE)
	low.add_theme_color_override("font_outline_color", Color("#1b2740e0"))
	low.add_theme_constant_override("outline_size", 14)
	low.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(low)

func start(first := false) -> void:
	on = true
	_going = false
	visible = true
	_age = 0.0
	_views = 0
	shot = {}
	cam.current = true
	_first = first and not office.met
	_hint.set_meta("first", first)
	_veil.color.a = 1.0
	_cut = 0.5                          # 从全黑开始淡入
	if not _first:
		_change()

## 直接收场；平时按键后会先暗一下
func stop() -> void:
	if not on:
		return
	on = false
	visible = false
	shot = {}
	if is_instance_valid(_guest):
		_guest.queue_free()
	_guest = null
	left.emit()

func _input(ev: InputEvent) -> void:
	if not on or not (ev is InputEventKey or ev is InputEventMouseButton or ev is InputEventJoypadButton):
		return
	if ev is InputEventKey and (ev.keycode in PASS or Keys.fullscreen(ev)):      # 全屏快捷键（F11、Alt+Enter、Mac 的 ⌃⌘F）照样能用
		return
	get_viewport().set_input_as_handled()
	if ev.pressed and not ev.is_echo() and _age > 0.4 and not _going and not (ev is InputEventMouseButton and ev.button_index > MOUSE_BUTTON_MIDDLE):
		_going = true
		_cut = 0.0

func _process(dt: float) -> void:
	if not on:
		return
	_age += dt
	var wait: Array = office.staff.values().filter(func(e): return e.get("status") == "waiting").map(func(e): return e["name"])
	_hint.text = (Lang.t("按任意键进入办公室") if _hint.get_meta("first") else Lang.t("按任意键回到办公室")) + (Lang.t("　·　%s 举手等你答复") % Lang.t("、").join(wait.slice(0, 3)) if wait else "")
	_hint.modulate.a = 0.82 + 0.18 * sin(_age * 2.4)
	if _first and not _going:
		if not office.met and _age < 5.0:
			return
		_first = false
		_change()
	if _cut >= 0.0:
		var was := _cut
		_cut += dt / (FADE * (0.4 if _going else 1.0))
		_veil.color.a = clampf(1.0 - absf(_cut - 0.5) * 2.0, 0.0, 1.0) * 1.15
		if was < 0.5 and _cut >= 0.5:
			if _going:
				stop()
				return
			_change()
		if _cut >= 1.0:
			_cut = -1.0
			_veil.color.a = 0.0
	elif shot.is_empty() or shot["left"] <= 0.0 or shot["kind"] == "pet" and not _ok(shot["who"]):
		_cut = 0.0
	if not shot.is_empty():
		shot["left"] -= dt
		if shot["kind"] == "view":
			_pan(dt)
		elif _ok(shot["who"]):
			_follow(dt, false)

# ---- 拍什么
func _ok(a: Variant) -> bool:
	return is_instance_valid(a) and a.is_visible_in_tree() and not office.room.room_at(Vector2(a.global_position.x, a.global_position.z)).is_empty()

func pets() -> Array:
	var out := []
	for id in office.staff.keys() + office.helpers.keys():
		var st: Station = office._at(id)
		var a = st.animal if st else (office._free[id]["a"] if office._free.has(id) else null)
		if _ok(a):
			out.append(a)
	return out

func _change() -> void:
	if shot.has("desk") and is_instance_valid(shot["desk"]):
		shot["desk"].glance = false
	var who := pets()
	if who.is_empty():
		_visitor()
		if _ok(_guest):
			who = [_guest]
	elif is_instance_valid(_guest):
		_guest.queue_free()
		_guest = null
	var spots := views()
	shot = {}
	if who and (spots.is_empty() or _views > 0 or randf() < 0.62):
		who.shuffle()
		who.sort_custom(func(a, b): return a != _last and b == _last)       # 刚跟过的排最后
		for a in who:
			if _film(a):
				return
	if spots:
		_look_out(spots.pick_random())
	elif who:
		_film(who[0], true)

## 跟一只小动物：挑一个看得清、不穿墙的角度
func _film(a: Animal, force := false) -> bool:
	var c := _head(a)
	var face := atan2(a.global_basis.z.x, a.global_basis.z.z)
	var best := {}
	for i in 40:
		var off := randf_range(-PI, PI)
		var d := randf_range(1.55, 2.3)
		var up := randf_range(0.18, 0.62)
		var to := _spot(c, face + off, d, up)
		var room := office.room as Room
		if room.room_at(Vector2(to.x, to.z)).is_empty() or room.nav.props.any(func(r): return r.grow(0.1).has_point(Vector2(to.x, to.z))) or room.nav.walls.any(func(r): return r.grow(0.15).has_point(Vector2(to.x, to.z))):
			continue
		# 头顶、下巴都要露出来：只差一点就被屏幕挡住的角度不要
		if [0.0, 0.14, -0.14].any(func(y): return _clear(c + Vector3(0, y, 0), to) < c.distance_to(to) - 0.15):
			continue
		var good := cos(off) + randf() * 0.7            # 尽量拍到脸
		if best.is_empty() or good > best["good"]:
			best = {"good": good, "off": off, "d": d, "up": up}
	if best.is_empty():
		if not force:
			return false
		best = {"off": PI, "d": 1.7, "up": 0.5}
	_last = a
	_views = 0
	shot = {"kind": "pet", "who": a, "left": randf_range(STAY["pet"][0], STAY["pet"][1]), "yaw": face + best["off"], "d": best["d"], "up": best["up"], "drift": [-1.0, 1.0].pick_random() * randf_range(0.012, 0.03), "at": c}
	for st: Station in office.stations.values():
		if st.animal == a and not st.out:
			shot["desk"] = st
			st.glance = true                         # 离得近，屏幕按近看的样子画
	cam.fov = 42.0
	_blur.dof_blur_far_enabled = true
	_follow(0.0, true)
	return true

func _head(a: Animal) -> Vector3:
	return a.head_top() - Vector3(0, 0.22, 0)

func _spot(c: Vector3, yaw: float, d: float, up: float) -> Vector3:
	return c + Vector3(sin(yaw) * d, up, cos(yaw) * d)

## 从小动物往镜头看，多远会被挡住
func _clear(from: Vector3, to: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [office.player.get_rid()]
	var hit: Dictionary = office.get_world_3d().direct_space_state.intersect_ray(q)
	return from.distance_to(hit["position"]) if hit else from.distance_to(to)

func _follow(dt: float, jump: bool) -> void:
	var a: Animal = shot["who"]
	var c := _head(a)
	shot["at"] = c if jump else (shot["at"] as Vector3).lerp(c, 1.0 - exp(-5.0 * dt))
	if a.mode == Animal.Mode.WALK:                     # 走起来就绕到斜后方跟着
		var back := atan2(a.global_basis.z.x, a.global_basis.z.z) + PI
		shot["yaw"] = lerp_angle(shot["yaw"], back + 0.45 * signf(angle_difference(back, shot["yaw"])), 1.0 - exp(-1.3 * dt))
	else:
		shot["yaw"] += shot["drift"] * dt
	var want := _spot(shot["at"], shot["yaw"], shot["d"], shot["up"])
	var reach := _clear(shot["at"], want)
	var full: float = (shot["at"] as Vector3).distance_to(want)
	if reach < full:                                   # 前面有墙：把镜头收近一点
		want = (shot["at"] as Vector3).move_toward(want, maxf(0.75, reach - 0.22))
	shot["hid"] = shot.get("hid", 0.0) + dt if reach < minf(full, 0.75) else 0.0
	if shot["hid"] > 1.0:                             # 一直被挡着：换一个
		shot["left"] = 0.0
	cam.global_position = want if jump else cam.global_position.lerp(want, 1.0 - exp(-3.2 * dt))
	cam.look_at(shot["at"] + Vector3(0, 0.1, 0))
	_blur.dof_blur_far_distance = cam.global_position.distance_to(shot["at"]) + 0.9

## 能看风景的窗：窗中心、朝屋里的方向、窗宽，还有人能站的位置
func views() -> Array:
	var out := []
	var l: Dictionary = office.room.layout
	for o in l["openings"]:
		if o["type"] != "window" and not o.get("outside", false):
			continue
		if o["w"] < 1.5:
			continue
		for r in l["rooms"]:
			var rc := Rect2(r["x"], r["z"], r["w"], r["d"])
			var p := Vector2(o["x"], o["z"])
			for e in [[absf(p.y - rc.position.y), Vector2(0, 1)], [absf(p.y - rc.end.y), Vector2(0, -1)], [absf(p.x - rc.position.x), Vector2(1, 0)], [absf(p.x - rc.end.x), Vector2(-1, 0)]]:
				if e[0] < 0.05 and rc.grow(0.05).has_point(p) and rc.has_point(p + e[1] * 0.5) and office.room.room_at(p - e[1] * 0.5).is_empty():
					for d in [1.15, 0.95, 0.75]:
						var s: Vector2 = p + e[1] * d
						if not office.room.nav.props.any(func(x): return x.grow(0.05).has_point(s)) and not office.room.nav.desks.values().any(func(x): return x.slice(1).any(func(y): return y.grow(0.1).has_point(s))):
							out.append({"win": p, "in": e[1], "d": d, "w": o["w"]})
							break
	return out

func _look_out(v: Dictionary) -> void:
	_views += 1
	var stay := randf_range(STAY["view"][0], STAY["view"][1])
	shot = {"kind": "view", "left": stay, "all": stay, "v": v, "way": [-1.0, 1.0].pick_random(), "t": 0.0}
	cam.fov = 46.0
	_blur.dof_blur_far_enabled = false
	_pan(0.0)

## 站在窗边慢慢挪一步，看看左右
func _pan(dt: float) -> void:
	shot["t"] += dt
	var v: Dictionary = shot["v"]
	var k: float = shot["way"] * (shot["t"] / shot["all"] * 2.0 - 1.0)
	var n: Vector2 = v["in"]
	var side := Vector2(-n.y, n.x)
	var s: Vector2 = v["win"] + n * v["d"] + side * k * minf(0.4, v["w"] * 0.16)
	var t: Vector2 = v["win"] - n * 9.0 + side * k * 2.2
	cam.global_position = Vector3(s.x, 1.5, s.y)
	cam.look_at(Vector3(t.x, 1.62, t.y))

## 还没有员工：来串门的小动物，在屋里随便走走
func _visitor() -> void:
	if is_instance_valid(_guest):
		return
	var a := Animal.new()
	_guest = a
	office.add_child(a)
	var id: String = office.looks.pick_random()
	a.setup(id, office.deps.values().pick_random()["dress"] if office.deps else {}, Style.random(id))
	a.global_position = _somewhere(office._spawn())
	_stroll(a)

## 屋里随便一个走得到的地方，离 from 远一点
func _somewhere(from: Vector3) -> Vector3:
	for i in 60:
		var r: Dictionary = office.room.layout["rooms"].pick_random()
		var p := Vector3(randf_range(r["x"] + 0.7, r["x"] + r["w"] - 0.7), 0, randf_range(r["z"] + 0.7, r["z"] + r["d"] - 0.7))
		if office.room.nav.is_free(p) and p.distance_to(from) > 2.5 and office.room.nav.reachable(from, p):
			return p
	return office.player.global_position

func _stroll(a: Animal) -> void:
	if not is_instance_valid(a) or a != _guest:
		return
	a.walk(office.room.nav.path(a.global_position, _somewhere(a.global_position)), false, func():
		a.standing = true
		await get_tree().create_timer(randf_range(2.0, 5.0)).timeout
		if is_instance_valid(a):
			_stroll(a))
