class_name Player
extends CharacterBody3D
var cam := Camera3D.new()
var hand := Hand.new()
var frozen := false:
	set(v):
		frozen = v
		_held.clear()
var looking := false              ## 鼠标是否在控制视角
var grab_mouse := true            ## 测试时设为 false：只走逻辑，不碰真实鼠标
var pad_move := Vector2.ZERO       ## 手柄左摇杆（pad.gd 填）
var pad_run := false
var seated := false                ## 坐着：不走，只能转头看；按空格或走路键站起来
var _stand_at := Vector3.ZERO
const SPEED := 2.4
const WALK := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]
## 现在按着的走路键，自己记，只记走路时按下的。不问 Input：打中文时输入法会吞掉"松开"，那边会以为一直按着
var _held := {}

func _ready() -> void:
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.24
	s.height = 1.5
	c.shape = s
	c.position.y = 0.75
	add_child(c)
	cam.position.y = 1.5
	cam.fov = 62
	cam.near = 0.03
	add_child(cam)
	hand.cam = cam
	add_child(hand)

## 坐下：at 是座位上的一点，face 是脸朝的方向，h 是座面多高
func sit(at: Vector3, face: Vector3, h: float) -> void:
	if seated:
		return
	_stand_at = global_position
	seated = true
	_held.clear()
	velocity = Vector3.ZERO
	global_position = Vector3(at.x, global_position.y, at.z)
	rotation.y = atan2(-face.x, -face.z)
	cam.rotation.x = -0.12
	create_tween().tween_property(cam, "position:y", h + 0.68, 0.35).set_trans(Tween.TRANS_SINE)

func stand() -> void:
	if not seated:
		return
	seated = false
	global_position = _stand_at                    # 回到坐下前站的地方，不会卡在椅子里
	create_tween().tween_property(cam, "position:y", 1.5, 0.3).set_trans(Tween.TRANS_SINE)

func look(v: bool) -> void:
	looking = v
	if grab_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if v else Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held.clear()
		if looking:
			look(false)

func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.pressed:
		_held.erase(ev.physical_keycode)

func _on(k: Key) -> float:
	return 1.0 if _held.has(k) else 0.0

func _unhandled_input(ev: InputEvent) -> void:
	if frozen:
		return
	if ev is InputEventKey and ev.pressed and ev.physical_keycode in WALK:
		if seated and ev.physical_keycode != KEY_SHIFT:
			stand()
		_held[ev.physical_keycode] = true
	elif ev is InputEventMouseMotion and looking:
		rotation.y -= ev.relative.x * 0.0022
		cam.rotation.x = clampf(cam.rotation.x - ev.relative.y * 0.0022, -1.4, 1.4)
	elif ev is InputEventMouseButton and ev.pressed:
		look(true)

func _physics_process(dt: float) -> void:
	if seated:
		if pad_move.length() > 0.5:                # 手柄推摇杆也站起来
			stand()
		return
	var d := (Vector2(_on(KEY_D) - _on(KEY_A), _on(KEY_S) - _on(KEY_W)).normalized() + pad_move).limit_length(1.0)
	var run := 1.7 if _held.has(KEY_SHIFT) or pad_run else 1.0
	var v := global_basis * Vector3(d.x, 0, d.y) * SPEED * run
	velocity = velocity.lerp(Vector3(v.x, 0, v.z), 1.0 - exp(-12.0 * dt))
	move_and_slide()
