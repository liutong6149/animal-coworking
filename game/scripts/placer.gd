class_name Placer
extends Node3D
## 摆放工位：半透明的样子跟着视线走，绿色能放，红色不能放。给人找位子时，对准空工位就是坐那里。
signal placed(spot: Dictionary)    ## {"x","z","rot"} 新位置，或 {"id"} 现有的空工位
signal cancelled
signal auto                        ## 懒得找，请系统安排
var office: Node3D
var nav: Nav
var player: Player
var active := false
var big := false
var can_sit := false
var ignore := ""
var reason := ""
var note := ""
var sit := ""                      ## 正对着的空工位
var rot := 0.0
var pos := Vector2.ZERO
var _pan := 0.0                    ## 触控板滑动攒的量
var _blocked := Vector3.INF        ## 试过会把路堵死的位置
var _ghost: Station
var _mat := StandardMaterial3D.new()
const SNAP := 0.25

func _init() -> void:
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS      # 只画最前面一层，看得清轮廓
	_mat.emission_enabled = true
	_mat.emission_energy_multiplier = 0.45

func start(is_big: bool, may_sit: bool, ignore_id := "", start_rot := 0.0) -> void:
	stop()
	big = is_big
	can_sit = may_sit
	ignore = ignore_id
	note = ""
	_blocked = Vector3.INF
	rot = start_rot
	_ghost = Station.new()
	add_child(_ghost)
	_ghost.build(big)
	_ghost.set_process(false)
	for c in _ghost._personal.get_children():
		c.scale = c.get_meta("s")
	for n in _ghost.find_children("*", "Node3D", true, false):
		if n is MeshInstance3D:
			for i in n.mesh.get_surface_count():
				n.set_surface_override_material(i, _mat)
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif n is Label3D or n is Light3D:
			n.queue_free()
	active = true
	_update()

func stop() -> void:
	active = false
	if _ghost:
		_ghost.queue_free()
		_ghost = null

func message() -> String:
	if note != "":
		return note
	var click := Pad.key("左键", "place") if Pad.on else Lang.t("左键")      # 键名跟着设备换（手柄：A 放下、B 取消、X 转、Y 自动安排，见 pad.gd）
	var cancel := Pad.key("右键", "place") if Pad.on else Lang.t("右键")
	if sit != "":
		return Lang.t("%s：让 ta 坐这个空工位 · %s 取消") % [click, cancel]
	if reason != "":
		return Lang.t("放不了：") + reason + Lang.t(" · %s 自动安排") % Pad.key("Q", "place")
	var turn := Pad.key("R", "place") if Pad.on else Lang.t("R 或滚轮")
	return Lang.t("%s 放下 · %s 转方向 · %s 自动安排 · %s 取消") % [click, turn, Pad.key("Q", "place"), cancel] + (Lang.t("　（对准空工位可以直接坐）") if can_sit else "")

func _update() -> void:
	var o := player.cam.global_position
	var f := -player.cam.global_basis.z
	var d := 3.0
	if f.y < -0.05:
		d = minf(o.y / -f.y, 9.0)
	var hit := o + f * d
	sit = ""
	if can_sit:
		for st: Station in office.stations.values():
			if st.occupant == "" and not st.temp and st.id != ignore and nav.desks[st.id][0].has_point(Vector2(hit.x, hit.z)):
				sit = st.id
				_ghost.global_transform = st.global_transform.scaled_local(Vector3.ONE * 1.02)
	if sit == "":
		pos = Vector2(snappedf(hit.x, SNAP), snappedf(hit.z, SNAP))
		reason = nav.why_not(pos.x, pos.y, rot, big, ignore)
		if reason == "" and Nav.footprint(pos.x, pos.y, rot, big)[0].grow(0.2).has_point(Vector2(o.x, o.z)):
			reason = Lang.t("你正站在这里")
		if reason == "" and _blocked == Vector3(pos.x, rot, pos.y):
			reason = Lang.t("会把路堵死")
		_ghost.scale = Vector3.ONE
		_ghost.position = Vector3(pos.x, 0.005, pos.y)
		_ghost.rotation_degrees.y = rot
	else:
		reason = ""
	_mat.albedo_color = Color(0.45, 0.7, 1.0, 0.72) if sit != "" else (Color(0.35, 0.85, 0.5, 0.72) if reason == "" else Color(0.95, 0.35, 0.3, 0.72))
	_mat.emission = Color(_mat.albedo_color, 1.0)

func _process(_dt: float) -> void:
	if active:
		_update()

func _unhandled_input(ev: InputEvent) -> void:
	if not active or not player.looking:      # 鼠标放开时，第一下点击只用来重新控制视角
		return
	var used := true
	if ev is InputEventMouseButton and ev.pressed:
		match ev.button_index:
			MOUSE_BUTTON_WHEEL_UP: rot = fposmod(rot + 90, 360)
			MOUSE_BUTTON_WHEEL_DOWN: rot = fposmod(rot - 90, 360)
			MOUSE_BUTTON_LEFT: _confirm()
			MOUSE_BUTTON_RIGHT: _cancel()
			_: used = false
	elif ev is InputEventPanGesture:               # Mac 触控板双指滑：和滚轮一样转方向（攒够一段转 90°）
		_pan += ev.delta.y
		if absf(_pan) >= 3.0:
			rot = fposmod(rot + (90.0 if _pan < 0.0 else -90.0), 360)
			_pan = 0.0
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_R: rot = fposmod(rot + 90, 360)
			KEY_Q: auto.emit()
			KEY_ENTER, KEY_KP_ENTER: _confirm()
			KEY_ESCAPE: _cancel()
			_: used = false
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()

func _confirm() -> void:
	_update()
	if reason != "":
		return
	if sit != "":
		var id := sit
		stop()
		placed.emit({"id": id})
		return
	if nav.would_block(pos.x, pos.y, rot, big, ignore, office._spawn()):
		_blocked = Vector3(pos.x, rot, pos.y)
		return
	stop()
	placed.emit({"x": pos.x, "z": pos.y, "rot": rot})

func _cancel() -> void:
	stop()
	cancelled.emit()
