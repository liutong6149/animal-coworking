class_name Animal
extends Node3D
## 小动物员工。动作全靠转动命名部件，所以换物种、换形象都不用重做动画。
signal arrived
signal left

enum Mode { SEATED, WALK, HOP }
var look: Dictionary
var kind := "idle"
var standing := false              ## 原地站着（招聘预览用）
var mode := Mode.SEATED
var aside := false                 ## 玩家站在正后方：侧身让开，别挡屏幕
var gaze_target: Node3D            ## 玩家；走近时会扭头看
var _parts: Dictionary = {}
var _rest: Dictionary = {}
var _model: Node3D
var _box: Node3D
var _t := randf() * 10.0
var _blink := 2.0
var _walk_path: Array[Vector3] = []
var _walk_done: Callable
var _gaze := Vector2.ZERO
var _notice := 0.0
const PARTS := ["body", "head", "arm_L", "arm_R", "leg_L", "leg_R", "tail", "ear_L", "ear_R", "eyes", "lids"]
const SPEED := 1.5
var bubble := Bubble.new()
# 休息和被逗时的样子
var play := ""                     ## 休息时在做什么：coffee / pong / game / nap / phone / chat
var talking := false               ## 闲聊时轮到自己说：发出叽咕叽呱的声音
var _voice := AudioStreamPlayer3D.new()
var _next_syl := 0.0
static var _syls: Array[AudioStream] = []
const VOICE_DB := -10.0            ## 小声一点；嫌大嫌小改这里
const VOICE_FAR := 7.0             ## 超过这个距离（米）就听不见
const KEY_DB := -15.0              ## 敲键盘的声音；嫌大嫌小改这里，或者在设置的“高级”里调
const KEY_FAR := 6.0
static var _key_sounds: Array[AudioStream] = []
var _keys := AudioStreamPlayer3D.new()
var _key_wait := 0.0               ## 离下一下还有几秒
var _key_burst := 0.0              ## 这一阵还要敲几秒
var typed := 0                     ## 敲了几下（测试用）
var react := ""                    ## 老板逗 ta 时的反应：pet / candy / coffee / full
var pace := 1.0                    ## 走路快慢
var swing := 0.0                   ## 挥拍，1 -> 0
var lean := 0.0                    ## 打球时往哪边靠
var boost := 0.0                   ## 喝过咖啡，动作更快（剩几秒）
var _react_left := 0.0
var _sweets := 0.0
var _cups := 0.0
var _held: Dictionary = {}        ## 手里的东西：名字 -> 模型
var _visor: Array[Node3D] = []    ## 吃喝时要摘下的配饰（wears.json 里写 off_to_eat 的：宇航头盔）
const EATS := ["mug", "lollipop", "bowl", "chopsticks"]      ## 手里拿着这些就是在吃喝
var _words := Label3D.new()
var _zz := 0.0
static var WORDS: Dictionary = {}
static var desk_raise := 0.0       ## 坐在工位前时，往前伸的手臂再抬高几度（户型的 desk_raise；战舰控制台的操作台比办公桌高、往前凸，手会陷进按键里）
const HOLD := {"mug": ["arm_R", Vector3(0, -0.262, 0.035)], "lollipop": ["arm_R", Vector3(0, -0.235, 0.03)], "paddle": ["arm_R", Vector3(0, -0.215, 0.012)], "gamepad": ["body", Vector3(0, 0.205, 0.235)], "phone": ["body", Vector3(0, 0.352, 0.245)], "laptop_shut": ["body", Vector3(0, 0.265, 0.235)],
	"dumbbell": ["arm_R", Vector3(0, -0.245, 0.012)], "dumbbell_l": ["arm_L", Vector3(0, -0.245, 0.012), "dumbbell"], "bowl": ["body", Vector3(0.045, 0.285, 0.225)], "chopsticks": ["arm_R", Vector3(0, -0.235, 0.02)], "open_book": ["body", Vector3(0, 0.345, 0.285)]}

var look_id := ""
var style: Dictionary = {}         ## 花色和配饰，见 style.gd
var look_key := ""                 ## 形象加打扮，变了就要重搭
var _skull_id := ""
var dress: Dictionary = {}         ## 衣服颜色，跟着是哪家的模型走；空着就穿形象自带的
var _gait := 0.0
var keen := false                  ## 在开会：老远就看着老板

const PATTERN := {"patch": 1, "points": 2, "stripes": 3, "hood": 4}
const PART_KIND := {"body": 0.0, "head": 1.0, "arm_L": 2.0, "arm_R": 2.0, "leg_L": 2.0, "leg_R": 2.0, "ear_L": 3.0, "ear_R": 3.0, "tail": 4.0}
func setup(id: String, wear := {}, how := {}) -> void:
	look_id = id
	style = how if how else {}
	look_key = Style.key(id, style)
	if wear:
		dress = wear
	look = Style.full(id, style)
	if _model:
		for m: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):     # 先摘掉毛色、衣服的材质再删，同 station.gd 的 equip()（控制台 "Parameter material is null"）
			for i in m.get_surface_override_material_count():
				m.set_surface_override_material(i, null)
		_model.free()
	_parts.clear()
	_rest.clear()
	var fur := _fur(look["fur"], false)
	var special := {"fur": fur, "cloth": _fur(dress.get("cloth", look["cloth"]), true), "cloth_trim": _fur(dress.get("cloth_trim", look["cloth_trim"]), true), "accent": Mats.flat(Color(look["accent"]), 0.7), "beak": Mats.flat(Color(look.get("beak", "#F59A2E")), 0.5)}
	_model = Mats.prop(look["model"], special, "animals")
	add_child(_model)
	scale = Vector3.ONE * float(look.get("scale", 1.0))
	for p in PARTS:
		var n := _model.find_child(p, true, false) as Node3D
		if n == null:
			push_error("%s 缺少部件 %s" % [look["model"], p])
			continue
		_parts[p] = n
		_rest[p] = n.transform
		if n is MeshInstance3D and PART_KIND.has(p):
			n.set_instance_shader_parameter("part", PART_KIND[p])
	_skull_id = look["model"]
	_visor.clear()
	for a in look["accessories"]:
		_put_on(a, special)
	_box = Mats.prop("moving_box", special)
	_parts["body"].add_child(_box)
	_box.position = Vector3(0, 0.14, 0.27)
	_box.visible = false
	var had := _held.keys()
	_held.clear()
	for h in had:
		hold(h, true)
	if bubble.get_parent() == null:
		_voice_setup()
		_words.font = ScreenView.FONT
		_words.font_size = 60
		_words.pixel_size = 0.0011
		_words.outline_size = 22
		_words.modulate = Color("#26324a")
		_words.outline_modulate = Color.WHITE
		_words.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_words.position = Vector3(0, 1.0, 0)
		_words.visible = false
		_words.no_depth_test = true                    # 不让长耳朵挡住字
		_words.render_priority = 10
		_words.outline_render_priority = 9
		_words.visibility_range_end = 7.0
		add_child(_words)
		bubble.position = Vector3(0, 0.98, 0)
		add_child(bubble)

const SPOT := {"face": ["anchor_face", Vector3.ZERO, Vector3.ZERO], "neck": ["anchor_neck", Vector3.ZERO, Vector3.ZERO], "top": ["anchor_top", Vector3.ZERO, Vector3.ZERO], "side": ["anchor_top", Vector3(0.082, -0.030, 0.088), Vector3(24, 24, -24)]}
func _put_on(a: String, special: Dictionary) -> void:
	var it := Style.item(a)
	var at: Array = SPOT[it["at"]]
	var tone := special
	if it.has("tint"):
		tone = special.duplicate()
		tone["accent"] = Mats.flat(Color(it["tint"]), 0.6)
	var worn := Mats.prop(a, tone, "accessories")
	worn.position = at[1]
	worn.rotation_degrees = at[2]
	if it["at"] == "face" or it.get("fixed", false):               # 眼镜和耳机按脑袋宽窄缩放
		worn.scale = Vector3.ONE * float(look.get("fit", 1.0))
	if it["at"] in Style.HEAD and not it.get("fixed", false):      # 每种动物脑袋不同，帽子的位置在形象文件的 hat 里微调
		var h: Array = look.get("hat", [0, 0, 0])
		worn.position += Vector3(h[0], h[1] - float(it.get("down", 0.0)), h[2])
		worn.rotation_degrees += Vector3(it.get("tilt", [0, 0])[0], 0, it.get("tilt", [0, 0])[1])
	(_model.find_child(at[0], true, false) as Node3D).add_child(worn)
	if it.get("off_to_eat", false):                 # 宇航头盔：吃东西、喝东西时摘下来（不然筷子在球罩外面）
		_visor.append(worn)
	if it.get("bulky", false):                      # 占地方的配饰，手臂也要绕开
		_skull_id += "+" + a
		for m in worn.find_children("*", "MeshInstance3D", true, false):
			m.set_meta("bulky", true)

func _fur(c: String, knit: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/fur.gdshader")
	m.set_shader_parameter("main_color", Color(c))
	m.set_shader_parameter("knit", knit)
	if not knit:
		m.set_shader_parameter("second", Color(look["fur2"]))
		m.set_shader_parameter("pink", Color(look["pink"]))
		m.set_shader_parameter("dark", Color(look["dark"]))
		if look.has("pattern"):
			var r := RandomNumberGenerator.new()           # 每只的花斑长在不同的地方，但同一只永远一样
			r.seed = int(style.get("seed", 1)) + 11
			m.set_shader_parameter("pattern", PATTERN[look["pattern"]])
			m.set_shader_parameter("pat_a", Color(look.get("a", "#444444")))
			m.set_shader_parameter("pat_b", Color(look.get("b", look.get("a", "#444444"))))
			m.set_shader_parameter("pat_scale", float(look.get("grain", 8.0)))
			m.set_shader_parameter("cover", float(look.get("cover", 0.4)))
			m.set_shader_parameter("soft", float(look.get("soft", 0.018)))
			m.set_shader_parameter("pat_seed", Vector3(r.randf(), r.randf(), r.randf()) * 9.0)
	return m

func walk(path: Array[Vector3], carrying: bool, done: Callable) -> void:
	_walk_path = path.duplicate()
	_walk_done = done
	_box.visible = carrying
	standing = false
	mode = Mode.WALK

# ---- 休息、互动
func hold(item: String, on: bool) -> void:
	if not on:
		if _held.has(item):
			_held[item].queue_free()
			_held.erase(item)
		return
	if _held.has(item) or not _parts.has(HOLD[item][0]):
		return
	var n := Mats.prop(HOLD[item][2] if HOLD[item].size() > 2 else item)
	n.position = HOLD[item][1]
	if item == "paddle":
		n.rotation_degrees = Vector3(180, 0, 0)      # 顺着手臂往外伸
	elif item == "gamepad":
		n.rotation_degrees = Vector3(28, 0, 0)
	elif item == "chopsticks":
		n.rotation_degrees = Vector3(62, -24, 0)
	elif item == "open_book":
		n.rotation_degrees = Vector3(-32, 0, 0)      # 封面朝外，书页对着自己
	elif item == "phone":
		n.rotation_degrees = Vector3(-140, 0, 0)     # 屏幕对着自己的脸
		if keen:                                     # 桌上有笔记本挡着，举高一点
			n.position += Vector3(0, 0.12, 0.085)
	_parts[HOLD[item][0]].add_child(n)
	_held[item] = n

func start_play(act: String, items: Array, stand: bool) -> void:
	play = act
	mode = Mode.SEATED
	standing = stand
	for i in items:
		hold(i, true)

func relax() -> void:
	talking = false
	play = ""
	standing = false
	lean = 0.0
	for h in _held.keys():
		hold(h, false)

func head_top() -> Vector3:
	return (_model.find_child("anchor_top", true, false) as Node3D).global_position

static func words(what: String) -> Array:
	if WORDS.is_empty():
		WORDS = Mats.read_json("res://data/chatter.json")
	return WORDS.get(what, [])

func say(what: String) -> void:
	var list := words(what)
	if list.is_empty():
		return
	_words.text = Words.say(list.pick_random())      # 战舰上“谢谢老板”说成“谢谢舰长”
	_words.visible = true
	_words.scale = Vector3.ONE * 0.5
	_words.position.y = 1.0 if not bubble.visible else 1.22
	var tw := create_tween()
	tw.tween_property(_words, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.9)
	tw.tween_callback(func(): _words.visible = false)

## 从头上飘出几个小符号
func emote(sym: String, color: String, n: int) -> void:
	for i in n:
		var l := Label3D.new()
		l.text = sym
		l.font = ScreenView.FONT
		l.font_size = 72
		l.pixel_size = 0.0011 * randf_range(0.8, 1.2)
		l.outline_size = 18
		l.modulate = Color(color)
		l.outline_modulate = Color.WHITE
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.top_level = true
		add_child(l)
		var from := head_top() + Vector3(randf_range(-0.12, 0.12), 0.05, randf_range(-0.12, 0.12))
		l.global_position = from
		l.visible = false
		var tw := l.create_tween()
		tw.tween_interval(0.16 * i)
		tw.tween_callback(func(): l.visible = true)
		tw.tween_property(l, "global_position", from + Vector3(randf_range(-0.15, 0.15), randf_range(0.28, 0.42), 0), 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.7)
		tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.5).set_delay(0.7)
		tw.tween_callback(l.queue_free)

## 头顶冒小花
const PETALS := ["petal_a", "petal_b", "petal_c", "petal_d"]
func bloom(n: int) -> void:
	for i in n:
		var f := Mats.prop("blossom", {"petal_a": Mats.slot(PETALS[i % PETALS.size()])})
		for m in f.find_children("*", "MeshInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.top_level = true
		add_child(f)
		var a := TAU * (i * 0.382 + randf() * 0.1)                 # 黄金角：四面八方都有，不扎堆
		var out := Vector3(cos(a), 0, sin(a))
		var from := head_top() + out * 0.10
		var to := from + out * randf_range(0.10, 0.20) + Vector3(0, randf_range(0.16, 0.36), 0)
		var cam := get_viewport().get_camera_3d()
		var turn := randf_range(-0.5, 0.5)
		var spin := randf_range(1.2, 2.4) * (1 if i % 2 else -1)
		var big := randf_range(0.9, 1.35)
		f.visible = false
		var tw := f.create_tween()
		tw.tween_interval(0.13 * i)
		tw.tween_callback(f.show)
		tw.tween_method(func(u: float):
			var p := from.lerp(to, 1.0 - pow(1.0 - u, 2.2)) + Vector3(0.018 * sin(u * 9.0 + a), 0, 0)
			var s := big * smoothstep(0.0, 0.16, u) * (1.0 + 0.25 * sin(clampf(u / 0.22, 0, 1) * PI)) * (1.0 - smoothstep(0.72, 1.0, u))
			var face := cam.global_position - p if is_instance_valid(cam) else Vector3.BACK
			f.global_transform = Transform3D(Basis.looking_at(-face, Vector3.UP) * Basis(Vector3.UP, 0.35 * sin(u * 5.0 + a)) * Basis(Vector3.BACK, turn + spin * u) * Basis.from_scale(Vector3.ONE * maxf(s, 0.001)), p), 0.0, 1.0, 1.7)
		tw.tween_callback(f.queue_free)

## 老板摸头、给糖、请咖啡
func treat(what: String) -> void:
	react = what
	match what:
		"pet":
			_react_left = 1.9
			bloom(8)
		"candy":
			_sweets += 1.0
			if _sweets > 3.5:
				react = "full"
				_react_left = 1.8
				emote("…", "#8C9BB8", 2)                 # 吃不下了；不说话，只冒符号
			else:
				_react_left = 5.0
				hold("lollipop", true)
				emote("♪", "#F0733F", 3)
		"coffee":
			_cups += 1.0
			_react_left = 5.0
			boost = 60.0
			hold("mug", true)
			emote("⚡" if _cups > 2.5 else "★", "#F6BE4B", 3)

func _calm(dt: float) -> void:
	_sweets = maxf(0.0, _sweets - dt / 40.0)
	_cups = maxf(0.0, _cups - dt / 60.0)
	boost = maxf(0.0, boost - dt)
	swing = maxf(0.0, swing - dt * 4.5)
	if react:
		_react_left -= dt
		if _react_left <= 0.0:
			react = ""
			hold("lollipop", false)
			if play != "coffee":
				hold("mug", false)
	if play == "nap" and react == "":
		_zz -= dt
		if _zz < 0.0:
			_zz = 2.4
			emote("z", "#6E7F9E", 1)

## 跳上/跳下椅子
func hop(to: Vector3, yaw: float, done: Callable) -> void:
	mode = Mode.HOP
	var from := global_position
	var y0 := rotation.y
	var tw := create_tween()
	tw.tween_method(func(u: float):
		global_position = from.lerp(to, u) + Vector3.UP * sin(u * PI) * 0.32
		rotation.y = lerp_angle(y0, yaw, u), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(done)

## 路远就走快点，别让老板等太久
func hurry(path: Array[Vector3], sec := 13.0) -> void:
	var n := 0.0
	for i in path.size() - 1:
		n += path[i].distance_to(path[i + 1])
	pace = clampf(n / SPEED / sec, 1.0, 2.2)

func set_carry(v: bool) -> void:
	_box.visible = v

func _process(dt: float) -> void:
	if _parts.is_empty():
		return
	_t += dt * (1.45 if boost > 0.0 else 1.0)
	_calm(dt)
	_babble(dt)
	_typing(dt)
	if mode == Mode.WALK and react != "pet":       # 走着走着被摸头，停一下
		_step(dt)
	_pose(dt)
	for h in ["mug", "lollipop"]:                  # 手怎么抬，杯子都端平
		if _held.has(h):
			_held[h].global_basis = Basis(Vector3.UP, global_rotation.y) * Basis(Vector3.RIGHT, -0.55 * _sip if h == "mug" else 0.0) * Basis.from_scale(Vector3.ONE * scale.x)
	_blink -= dt
	var shut := react == "pet" or play == "nap" or _blink < 0.13 or (kind == "idle" and play == "" and not standing and mode == Mode.SEATED and fmod(_t, 23.0) > 17.0) or kind == "done" and play == "" and fmod(_t, 4.0) < 2.2
	_parts["eyes"].visible = not shut
	_parts["lids"].visible = shut
	if _blink < 0.0:
		_blink = randf_range(2.0, 5.5)

## 说话：一串随机的短音节，每只的音高不同，句尾偶尔上扬
func _babble(dt: float) -> void:
	_next_syl -= dt
	if not talking or _next_syl > 0.0 or _syls.is_empty():
		return
	var s: AudioStream = _syls.pick_random()
	_voice.stream = s
	_voice.pitch_scale = float(look.get("voice", 1.0)) * randf_range(0.92, 1.12) * (1.16 if randf() < 0.08 else 1.0)
	_voice.play()
	_next_syl = s.get_length() / _voice.pitch_scale + (randf_range(0.0, 0.035) if randf() < 0.85 else randf_range(0.10, 0.18))

## 写代码、写文档时敲键盘：一阵一阵的，中间停下来想想
func _typing(dt: float) -> void:
	var on := mode == Mode.SEATED and kind in ["code", "write", "draw"] and play == "" and react == "" and not standing and is_visible_in_tree()
	if not on or _key_sounds.is_empty():
		_key_burst = 0.0
		return
	_key_wait -= dt
	if _key_wait > 0.0:
		return
	if _key_burst <= 0.0:
		_key_burst = randf_range(1.2, 4.5)
		_key_wait = randf_range(0.5, 2.2)          # 停下来想一想
		return
	var r := randf()
	var s: AudioStream = _key_sounds[0] if r < 0.1 else _key_sounds[1] if r < 0.13 else _key_sounds.slice(2).pick_random()
	_keys.stream = s
	_keys.pitch_scale = randf_range(0.94, 1.06)
	_keys.volume_db = KEY_DB + randf_range(-3.0, 0.0)
	_keys.play()
	typed += 1
	_key_wait = randf_range(0.065, 0.17)
	_key_burst -= _key_wait

func _voice_setup() -> void:
	if _syls.is_empty():
		for f in ResourceLoader.list_directory("res://assets/sounds/babble"):
			if f.ends_with(".wav"):
				_syls.append(load("res://assets/sounds/babble/" + f))
	_voice.volume_db = VOICE_DB
	_voice.unit_size = 1.6
	_voice.max_db = VOICE_DB
	_voice.max_distance = VOICE_FAR
	_voice.position = Vector3(0, 0.55, 0.15)
	Ambience.bus("Voices")                          # 混音线先建好，设置里能单独调
	Ambience.bus("Keys")
	_voice.bus = "Voices"
	add_child(_voice)
	if _key_sounds.is_empty():                      # 第一个是空格，第二个是回车，其余是普通键
		for f in ["space", "enter", "k1", "k2", "k3", "k4", "k5", "k6"]:
			var s := load("res://assets/sounds/keys/%s.wav" % f) as AudioStream
			if s:
				_key_sounds.append(s)
	_keys.bus = "Keys"
	_keys.unit_size = 1.2
	_keys.max_db = KEY_DB
	_keys.max_distance = KEY_FAR
	_keys.position = Vector3(0, 0.35, 0.3)
	add_child(_keys)

func _step(dt: float) -> void:
	if _walk_path.is_empty():
		var d := _walk_done
		_walk_done = Callable()
		if d.is_valid():
			d.call()
		return
	var to := _walk_path[0] - global_position
	to.y = 0
	if to.length() < 0.06:
		_walk_path.pop_front()
		return
	global_position += to.normalized() * minf(SPEED * pace * dt, to.length())
	_gait += dt * 11.0 * lerpf(1.0, pace, 0.6)
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-9.0 * dt))

func _turn(p: String, rot_deg: Vector3, dt: float, speed := 10.0, off := Vector3.ZERO) -> void:
	if not _parts.has(p):
		return
	var n: Node3D = _parts[p]
	var r: Transform3D = _rest[p]
	var goal := r.basis * Basis.from_euler(rot_deg * PI / 180.0)
	var k := 1.0 - exp(-speed * dt)
	n.basis = n.basis.orthonormalized().slerp(goal.orthonormalized(), k)
	n.position = n.position.lerp(r.origin + off, k)

## 手臂碰到脑袋就绕着肩膀往外让。动作怎么写、换什么物种都不会穿进去
const ARM := [[Vector3(0, -0.225, 0.004), 0.047], [Vector3(0, -0.150, 0), 0.056], [Vector3(0, -0.090, 0), 0.054]]      ## 手、袖口、胳膊：位置和粗细
func _keep_out(p: String) -> void:
	if not _parts.has(p) or not _parts.has("head"):
		return
	var n: Node3D = _parts[p]
	var h: Node3D = _parts["head"]
	var to_head := h.transform.affine_inverse()
	var center := h.transform * Skull.CENTER
	var skull := Skull.of(_skull_id, h)
	for i in 5:
		var deep := 0.001
		var at := Vector3.ZERO
		for s in ARM:
			var w: Vector3 = n.transform * (s[0] as Vector3)
			var d: float = s[1] - skull.gap(to_head * w)
			if d > deep:
				deep = d
				at = w
		if at == Vector3.ZERO:
			return
		var arm := at - n.position
		var axis := (center - n.position).cross(arm)
		if axis.length() < 0.001:
			axis = Vector3(0, 0, -n.position.x)
		n.basis = Basis(axis.normalized(), minf(1.3 * deep / arm.length(), 0.5)) * n.basis

var _sip := 0.0                    ## 抬杯子的程度
func _play_pose(p: Dictionary) -> void:
	match play:
		"coffee":
			p["ar"] = Vector3(lerpf(-78, -128, _sip), lerpf(-6, -30, _sip), 0)
			p["al"] = Vector3(-8, 0, 12)
			p["head"] = Vector3(-7 * _sip, 10 * sin(_t * 0.7) * (1.0 - _sip), 4 * sin(_t * 0.9))
		"pong":
			p["ar"] = Vector3(-62 - 38 * swing, -34 + 70 * swing, 0)
			p["al"] = Vector3(-26, 0, 26)
			p["body"] = Vector3(8, -14 * swing, lean)
			p["head"] = Vector3(4, lean * 0.6, 0)
			p["lift"] = 0.150 + 0.022 * absf(sin(_t * 6.0))
			p["ll"] = Vector3(0, 0, 10)
			p["lr"] = Vector3(0, 0, -10)
		"game":
			var turn := sin(_t * 1.9) * sin(_t * 0.7)
			p["al"] = Vector3(-62 + 3 * sin(_t * 17.0), 24, 0)
			p["ar"] = Vector3(-62 + 3 * sin(_t * 15.0 + 1.0), -24, 0)
			p["body"] = Vector3(4, 0, 13 * turn)
			p["head"] = Vector3(-2, 0, 9 * turn)
			if fmod(_t, 13.0) > 11.4:                 # 过关了，蹦一下
				p["lift"] = 0.05 * absf(sin(_t * 8.0))
				p["head"].x = -12
		"phone":
			p["al"] = Vector3(-94, 17, 0)
			p["ar"] = Vector3(-94 + 5 * maxf(0, sin(_t * 11.0)), -17, 0)
			p["body"] = Vector3(2, 0, 0)
			p["head"] = Vector3(15 + 2 * sin(_t * 0.6), 3 * sin(_t * 0.4), 4 * sin(_t * 0.5))
			p["lift"] = 0.003 * sin(_t * 2.0)
			p["ll"] = Vector3(-78 + 11 * sin(_t * 2.4), 6, 0)        # 腿晃来晃去
			p["lr"] = Vector3(-78 - 11 * sin(_t * 2.4), -6, 0)
			if keen:
				p["al"].x -= 34
				p["ar"].x -= 34
				p["body"].x = -5
				p["lift"] += 0.03
			if fmod(_t, 11.0) > 9.4:                  # 看到好笑的
				p["lift"] += 0.012 * absf(sin(_t * 13.0))
				p["ears"] = 10.0
				p["tail"] = 28.0 * sin(_t * 12.0)
		"chat":
			if talking:
				p["ar"] = Vector3(-58 + 16 * sin(_t * 6.0), -18, -14)
				p["al"] = Vector3(-40 + 10 * sin(_t * 4.3 + 1.0), 16, 12)
				p["head"] = Vector3(4 * sin(_t * 7.0), 6 * sin(_t * 1.7), 4 * sin(_t * 2.3))
				p["tail"] = 26.0 * sin(_t * 9.0)
			else:
				p["al"] = Vector3(-10, 0, 12) if standing else Vector3(-52, 16, 0)
				p["ar"] = Vector3(-10, 0, -12) if standing else Vector3(-52, -16, 0)
				p["head"] = Vector3(2 + 6 * maxf(0, sin(_t * 2.6)), 0, 8)      # 歪着头听，点点头
			p["body"] = Vector3(2, 0, 0)
			if not standing:
				p["lift"] = 0.003 * sin(_t * 2.0)
		"run":
			var w := sin(_t * 11.0)
			p["ll"] = Vector3(40 * w, 0, 0)
			p["lr"] = Vector3(-40 * w, 0, 0)
			p["al"] = Vector3(-34 - 42 * w, 0, 9)
			p["ar"] = Vector3(-34 + 42 * w, 0, -9)
			p["lift"] = 0.168 + 0.035 * absf(cos(_t * 11.0))
			p["body"] = Vector3(9, 5 * w, 0)
			p["head"] = Vector3(-5, -4 * w, 0)
			p["ears"] = 10.0 + 8.0 * absf(w)
			p["tail"] = 22.0 * w
		"lift":
			var k := 0.5 - 0.5 * cos(_t * 2.6)
			var tired := fmod(_t, 14.0) > 11.0             # 举累了歇口气
			p["al"] = Vector3(-14 - 118 * k, 6, 6) if not tired else Vector3(-8, 0, 12)
			p["ar"] = Vector3(-14 - 118 * (1.0 - k), -6, -6) if not tired else Vector3(-8, 0, -12)
			p["body"] = Vector3(-3, 0, 5 * (k - 0.5)) if not tired else Vector3(7, 0, 0)
			p["head"] = Vector3(-6, 0, 5 * (k - 0.5)) if not tired else Vector3(12 + 5 * sin(_t * 5.0), 0, 0)
			p["ears"] = 0.0 if not tired else 16.0
		"punch":
			var w := sin(_t * 7.5)
			var on := fmod(_t, 6.0) < 4.2                    # 打一阵，跳两步
			p["al"] = Vector3(-62 - 36 * maxf(0, w), 26 - 34 * maxf(0, w), 0) if on else Vector3(-74, 26, 0)
			p["ar"] = Vector3(-62 - 36 * maxf(0, -w), -26 + 34 * maxf(0, -w), 0) if on else Vector3(-74, -26, 0)
			p["body"] = Vector3(7, -17 * w if on else 0.0, 0)
			p["head"] = Vector3(4, 12 * w if on else 0.0, 0)
			p["lift"] = 0.168 + (0.010 if on else 0.045) * absf(sin(_t * 7.5))
			p["ll"] = Vector3(-14, 0, 8)
			p["lr"] = Vector3(14, 0, -8)
		"stretch":
			match int(fmod(_t, 16.0) / 4.0):
				0:
					p["al"] = Vector3(-172, 0, 14)
					p["ar"] = Vector3(-172, 0, -14)
					p["lift"] = 0.182
					p["head"] = Vector3(-14, 0, 0)
				1, 3:
					var d := 1.0 if int(fmod(_t, 16.0) / 4.0) == 1 else -1.0
					p["body"] = Vector3(0, 0, 21 * d)
					p["head"] = Vector3(0, 0, 9 * d)
					p["al"] = Vector3(-168, 0, 8) if d < 0 else Vector3(-6, 0, 26)
					p["ar"] = Vector3(-168, 0, -8) if d > 0 else Vector3(-6, 0, -26)
				2:                                           # 弯腰够脚尖
					p["body"] = Vector3(44, 0, 0)
					p["al"] = Vector3(-58 + 5 * sin(_t * 3.0), 8, 0)
					p["ar"] = Vector3(-58 + 5 * sin(_t * 3.0), -8, 0)
					p["head"] = Vector3(8, 0, 0)
					p["tail"] = 30.0 * sin(_t * 5.0)
		"eat":
			var k := smoothstep(0.35, 0.6, fmod(_t * 0.42, 1.0)) - smoothstep(0.82, 1.0, fmod(_t * 0.42, 1.0))     # 夹一口，送到嘴边
			p["al"] = Vector3(-74, 20, 0)
			p["ar"] = Vector3(lerpf(-66, -112, k), lerpf(-22, -34, k), 0)
			p["head"] = Vector3(lerpf(15, 3, k) + (2.0 * sin(_t * 12.0) if k < 0.3 else 0.0), 0, 3 * sin(_t * 0.9))
			p["body"] = Vector3(3, 0, 0)
			p["tail"] = 24.0 * sin(_t * 6.0)
			if not standing:
				p["ll"] = Vector3(-78 + 10 * sin(_t * 3.0), 6, 0)
				p["lr"] = Vector3(-78 - 10 * sin(_t * 3.0), -6, 0)
		"book":
			var flip := smoothstep(6.2, 6.5, fmod(_t, 7.0)) - smoothstep(6.7, 7.0, fmod(_t, 7.0))      # 翻页
			p["al"] = Vector3(-80, 21, 0)
			p["ar"] = Vector3(-80 - 14 * flip, -21 + 34 * flip, 0)
			p["body"] = Vector3(-3, 0, 0)
			p["head"] = Vector3(17, 9 * sin(_t * 1.5), 3 * sin(_t * 0.4))
			p["ll"] = Vector3(-78 + 5 * sin(_t * 1.3), 6, 0)
			p["lr"] = Vector3(-78 - 5 * sin(_t * 1.3), -6, 0)
		"browse":
			var at := sin(_t * 0.45)
			p["ar"] = Vector3(-118 + 16 * sin(_t * 0.8), -30 * at - 6, 0)
			p["al"] = Vector3(-10, 0, 14)
			p["body"] = Vector3(2, 0, -5 * at)
			p["head"] = Vector3(-10 + 8 * sin(_t * 0.8), -24 * at, 6 * at)
			p["lift"] = 0.168 + (0.022 if sin(_t * 0.8) > 0.3 else 0.0)       # 踮脚够高处的书
		"nap":
			p["body"] = Vector3(-34, 0, 0)
			p["head"] = Vector3(-6 + 2 * sin(_t * 1.1), 0, 10)
			p["al"] = Vector3(-34, 20, 0)
			p["ar"] = Vector3(-34, -20, 0)
			p["ll"] = Vector3(-52, 8, 0)
			p["lr"] = Vector3(-52, -8, 0)
			p["lift"] = 0.008 * sin(_t * 1.1)

func _react_pose(p: Dictionary) -> void:
	match react:
		"pet":
			p["head"] = Vector3(9 + 3 * sin(_t * 8.5), 4 * sin(_t * 4.0), 7 * sin(_t * 4.2))
			p["ears"] = 22.0
			p["tail"] = 30.0 * sin(_t * 13.0)
			p["lift"] += 0.008 * sin(_t * 8.5)
		"candy":
			p["ar"] = Vector3(-104 + 5 * sin(_t * 5.0), -33, 0)
			p["head"] = Vector3(8 + 5 * sin(_t * 5.0), 0, 6 * sin(_t * 2.5))
			p["tail"] = 28.0 * sin(_t * 9.0)
		"coffee":
			p["ar"] = Vector3(lerpf(-84, -128, _sip), lerpf(-10, -30, _sip), 0)
			p["head"] = Vector3(-7 * _sip, 0, 3 * sin(_t * 2.0))
			p["tail"] = 24.0 * sin(_t * 8.0)
		"full":
			p["head"] = Vector3(5, 24 * sin(_t * 9.0), 0)
			p["al"] = Vector3(-95, 12, 0)
			p["ar"] = Vector3(-95, -12, 0)
			p["ears"] = 12.0

func _pose(dt: float) -> void:
	if not _visor.is_empty():                       # 端着碗、拿着杯子、含着糖：头盔先摘下，放下再戴上
		var eating := _held.keys().any(func(k): return k in EATS)
		for v in _visor:
			if is_instance_valid(v):
				v.visible = not eating
	var s := sin(_t * 2.0)
	var fast := _t * 15.0
	var al := Vector3(-72, 0, 0)
	var ar := Vector3(-72, 0, 0)
	var head := Vector3(4, 0, 0)
	var body := Vector3(3, 0, 0)
	var lift := 0.004 * s
	var ears := 0.0
	var tail_y := 14.0 * s
	var ll := Vector3(-78, 6, 0)
	var lr := Vector3(-78, -6, 0)
	if standing:
		ll = Vector3.ZERO
		lr = Vector3.ZERO
		lift = 0.168 + 0.006 * s
		al = Vector3(-6, 0, 14 + 3 * s)
		ar = Vector3(-160, 0, -56 + 13 * sin(_t * 9.0)) if fmod(_t, 5.0) < 1.8 else Vector3(-6, 0, -14 - 3 * s)
		head = Vector3(0, 6 * sin(_t * 0.8), 5 * sin(_t * 1.1))
	elif mode != Mode.SEATED:
		var w := sin(_gait) if mode == Mode.WALK else 0.6
		ll = Vector3(32 * w, 0, 0)
		lr = Vector3(-32 * w, 0, 0)
		lift = 0.165 + absf(w) * 0.022
		body = Vector3(4, 0, 4 * w)
		var full := _box.visible or _held.has("laptop_shut")
		al = Vector3(-74, 14, 0) if full else Vector3(-30 * w, 0, 8)
		ar = Vector3(-74, -14, 0) if full else Vector3(30 * w, 0, -8)
		head = Vector3(0, 0, -3 * w)
	else:
		match kind:
			"code", "write", "draw":
				al += Vector3(7 * maxf(0, sin(fast)) * -1.0, 10 + 5 * sin(_t * 2.3), 0)
				ar += Vector3(7 * maxf(0, sin(fast + 2.1)) * -1.0, -10 + 5 * sin(_t * 1.9), 0)
				head = Vector3(5 + 1.5 * sin(_t * 7.5), 5 * sin(_t * 0.7), 0)
				body.x = 5
			"read":
				al = Vector3(-62, 12, 0)
				ar += Vector3(0, 14, 0)
				head = Vector3(3 + 3 * sin(_t * 0.4), 9 * sin(_t * 1.1), 2)
			"search":
				ar += Vector3(0, 16 + 7 * sin(_t * 3.1), 0)
				al = Vector3(-62, 8, 0)
				head = Vector3(8, 12 * sin(_t * 1.7), 3 * s)
				body.x = 8
			"bg":                                 # 这一轮说完了，在等测试、训练这些后台的事：往后一靠，两手抱着头
				ar = Vector3(-150, -38, 24)
				al = Vector3(-150, 38, -24)
				head = Vector3(-14, 8 * sin(_t * 0.35), 0)
				body.x = -7
			"think", "plan", "delegate":
				ar = Vector3(-128, -30, 0)
				al = Vector3(-50, 25, 0)
				head = Vector3(-4, 10 * sin(_t * 0.6), 9)
			"run":
				al = Vector3(-55, 14, 0)
				ar = Vector3(-55, -14, 0)
				head = Vector3(2, 0, 7 * sin(_t * 1.3))
				tail_y = 26 * sin(_t * 6.0)
			"waiting":
				ar = Vector3(-168, 0, -52 + 8 * sin(_t * 7.0))
				al = Vector3(-55, 10, 0)
				head = Vector3(-10, 20, 0)
				ears = -6
			"done":
				var b := absf(sin(_t * 6.0))
				al = Vector3(-160, 0, 54 + 6 * b)
				ar = Vector3(-160, 0, -54 - 6 * b)
				lift = 0.03 * b
				head = Vector3(-6, 0, 6 * sin(_t * 6.0))
				tail_y = 32 * sin(_t * 9.0)
			"error":
				al = Vector3(-60, 20, 0)
				ar = Vector3(-60, -20, 0)
				head = Vector3(22, 0, 4)
				body.x = 9
				ears = 28
			_:
				al = Vector3(-52, 16, 0)
				ar = Vector3(-52, -16, 0)
				head = Vector3(6 + 5 * sin(_t * 0.5), 14 * sin(_t * 0.31), 4 * sin(_t * 0.43))
	if desk_raise != 0.0 and mode == Mode.SEATED and not standing and play == "" and react == "":      # 在工位上往前伸到台面上的手臂（-90 到 -40 度）再抬一点
		for arm in [0, 1]:
			var v: Vector3 = al if arm == 0 else ar
			if v.x < -40.0 and v.x > -90.0:
				v.x -= desk_raise
				if arm == 0:
					al = v
				else:
					ar = v
	if aside and mode == Mode.SEATED and kind != "done":
		body += Vector3(4, 0, -17)
		head += Vector3(0, 0, -7)
	var sipping := react == "coffee" and _react_left < 4.3 and _react_left > 0.6 or react == "" and play == "coffee" and fmod(_t, 7.0) > 5.0
	_sip = move_toward(_sip, 1.0 if sipping else 0.0, dt * 3.0)
	if mode == Mode.SEATED and play or react:
		var p := {"al": al, "ar": ar, "head": head, "body": body, "lift": lift, "ll": ll, "lr": lr, "ears": ears, "tail": tail_y}
		if mode == Mode.SEATED:
			if play and standing:
				p["lift"] = 0.168 + 0.004 * s
				p["body"] = Vector3.ZERO
			_play_pose(p)
		_react_pose(p)
		al = p["al"]
		ar = p["ar"]
		head = p["head"]
		body = p["body"]
		lift = p["lift"]
		ll = p["ll"]
		lr = p["lr"]
		ears = p["ears"]
		tail_y = p["tail"]
	# 玩家走近：每隔一阵扭头看一眼
	if gaze_target and mode != Mode.HOP and react == "" and play not in ["pong", "game", "nap", "chat", "run", "punch", "book", "browse"] and not (keen and play):
		var g := _parts["head"].global_transform.affine_inverse() as Transform3D
		var to := gaze_target.global_position - (_parts["head"] as Node3D).global_position
		_notice = _notice + dt if to.length() < (6.0 if keen else 2.2) else 0.0
		var want := Vector2.ZERO
		if _notice > 0.5 and fmod(_notice, 9.0) < (6.5 if keen and kind in ["idle", "done"] else 3.2) or (kind == "waiting" and to.length() < 5.0):
			var local := global_basis.inverse() * to
			want = Vector2(clampf(rad_to_deg(atan2(local.x, local.z)), -78, 78), clampf(-rad_to_deg(atan2(local.y - 0.1, Vector2(local.x, local.z).length())), -28, 10))
		_gaze = _gaze.lerp(want, 1.0 - exp(-5.0 * dt))
		var k := clampf(_gaze.length() / 20.0, 0, 1)
		head = head * (1.0 - k) + Vector3(_gaze.y, _gaze.x, 0)
	_turn("body", body, dt, 10, Vector3(0, lift, 0))
	_turn("head", head, dt, 8)
	_turn("arm_L", al, dt, 22)
	_turn("arm_R", ar, dt, 22)
	_keep_out("arm_L")
	_keep_out("arm_R")
	_turn("leg_L", ll, dt, 20)
	_turn("leg_R", lr, dt, 20)
	var side := 82.0 if mode == Mode.SEATED and not standing else 0.0     # 坐下时尾巴甩到椅子旁边
	_turn("tail", Vector3(0, side + tail_y, 0), dt, 8)
	var tw := 14.0 * maxf(0, sin(_t * 9.0)) if fmod(_t, 6.7) < 0.35 else 0.0
	_turn("ear_L", Vector3(ears, 0, -ears - tw), dt, 14)
	_turn("ear_R", Vector3(ears, 0, ears), dt, 14)
