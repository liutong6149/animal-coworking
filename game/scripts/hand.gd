class_name Hand
extends Node3D
## 老板的手：摸头、递糖、递咖啡。只有一只卡通手套，没有胳膊（胳膊肘的位置只能靠猜，歪了比没有更别扭）。平时收在画面外。
var cam: Camera3D
var busy := false
var _a: Animal
var _what := ""
var _t := 0.0
var _given := false
var _last := ""
var _model: Node3D
var _fingers: Node3D
var _item: Node3D
const IN := 0.38
const OUT := 0.34
const STAY := {"pet": 1.8, "candy": 0.55, "coffee": 0.55}
const ITEM := {"candy": "lollipop", "coffee": "mug"}
const HEAD := 0.21                 ## 脑袋大概多圆，手沿着这个弧来回揉
const RUB := 6.5

func _ready() -> void:
	top_level = true
	visible = false
	_model = Mats.prop("hand")
	add_child(_model)
	_fingers = Mats.prop("hand_fingers")
	_fingers.position = Vector3(0, 0, 0.040)
	_model.add_child(_fingers)
	for m in find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## 随机逗一下：不和上次一样；手里还有糖或咖啡的不再给；打盹的只摸头
func any(a: Animal) -> bool:
	return go(pick(a), a)

func pick(a: Animal) -> String:
	if a.play == "nap":
		return "pet"
	return ["pet", "candy", "coffee"].filter(func(w): return w != _last and w != a.react and not (w == "candy" and a.react == "full")).pick_random()

func go(what: String, a: Animal) -> bool:
	if busy:
		return false
	busy = true
	visible = true
	_given = false
	_t = 0.0
	_what = what
	_last = what
	_a = a
	_model.rotation.z = 0.0 if what == "pet" else PI       # 递东西时掌心朝上
	if ITEM.has(what):
		_item = Mats.prop(ITEM[what])
		_item.position = Vector3(0, 0.026, 0.0)
		if what == "candy":
			_item.position = Vector3(0, 0.030, -0.015)
			_item.rotation = Vector3(-0.75, PI, 0)             # 糖面朝老板
		add_child(_item)
	_place()
	return true

func _process(dt: float) -> void:
	if not busy:
		return
	_t += dt
	var stay: float = STAY[_what]
	if not is_instance_valid(_a) or _t > IN + stay + OUT:
		busy = false
		visible = false
		if _item:
			_item.queue_free()
			_item = null
		return
	if not _given and _t > (IN * 0.8 if _what == "pet" else IN + stay * 0.55):
		_given = true
		_a.treat(_what)
		if _item:
			_item.visible = false                  # 到 ta 手里了
	_place()

func _place() -> void:
	var stay: float = STAY[_what]
	var u := smoothstep(0.0, IN, _t) * (1.0 - smoothstep(IN + stay, IN + stay + OUT, _t))
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var flat := Basis(Vector3.UP.cross(ahead), Vector3.UP, ahead)          # x 朝左，z 朝前
	var goal: Transform3D
	if _what == "pet":
		var w := (_t - IN) * RUB
		# 手背朝着老板，从靠近老板的一侧搭上头顶，左右揉一揉
		var along := -0.62 + 0.13 * sin(w * 2.0)
		var side := 0.24 * sin(w)
		var round := flat * Basis(Vector3.BACK, side) * Basis(Vector3.RIGHT, along)
		goal = Transform3D(round * Basis(Vector3.UP, 0.28 + 0.2 * sin(w)), _a.head_top() + Vector3(0, -HEAD, 0) + round.y * (HEAD + 0.038))
		_fingers.rotation.x = 0.10 + 0.16 * sin(w * 2.0 - 1.1)
	else:
		goal = Transform3D(flat * Basis(Vector3.UP, 0.25) * Basis(Vector3.RIGHT, -0.12), _a.head_top() + Vector3(0, -0.44 if _what == "candy" else -0.38, 0) - ahead * 0.30)
		_fingers.rotation.x = 0.55 if _what == "candy" else 0.22
	var home := Transform3D(flat * Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -0.7), cam.global_transform * Vector3(0.24, -0.50, -0.42))
	global_transform = home.interpolate_with(goal, u)
	global_position.y += 0.09 * sin(u * PI)                                # 先抬起来再落到头上
