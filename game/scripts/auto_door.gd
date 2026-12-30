class_name AutoDoor
extends Node3D
## 星际战舰的自动门：两扇推拉门，上半截是玻璃（隔着门能看到对面）；有人走近就往两边滑进墙里，走开了再合上。
## 只是看的：没有碰撞，找路一直把门洞当开着（room.gd 照旧把门洞记进 nav.doors）。
## 户型写了 "doors": "auto" 才用（room.gd 的 _opening 和 _slant）；办公楼的门还是敞开的门洞。
## 原点在门洞底边正中，x 沿墙，z 是墙的法线。
const NEAR := 2.1          ## 离门多近算“要过门”（沿法线方向）
const SPEED := 2.6         ## 每秒开合多少（0 关 .. 1 开）
const LEAF_T := 0.05

var width := 1.6
var height := 2.2
var staff_only := false    ## 大门（outside）：玩家出不去，只给员工开
var _leaves: Array[Node3D] = []
var _open := 0.0
var _want := false
var _wait := 0.0

static var _frame := -1
static var _who: Array[Vector3] = []          ## 这一帧在走动的人（员工）
static var _boss := Vector3.INF               ## 玩家

static func make(w: float, h: float, staff := false) -> AutoDoor:
	var d := AutoDoor.new()
	d.width = w
	d.height = h
	d.staff_only = staff
	d.name = "AutoDoor"
	return d

func _ready() -> void:
	var lw := width / 2.0 + 0.02                    # 两扇在中间叠一点，关上不透光
	for s in [-1.0, 1.0]:
		var leaf := Node3D.new()
		add_child(leaf)
		_leaf(leaf, lw, s)
		_leaves.append(leaf)
	_place()

## 一扇门：下面一块实心板，上面镶玻璃，中缝那边一条发光的灯带
func _leaf(leaf: Node3D, lw: float, s: float) -> void:
	var body := Mats.slot("wall")
	var rim := Mats.slot("trim")
	var top := height - 0.02
	var low := 0.95                                 # 玻璃下沿
	var high := top - 0.22                          # 玻璃上沿
	var edge := 0.09                                # 玻璃两边的框
	_slab(leaf, Vector3(lw, low, LEAF_T), Vector3(0, low / 2.0, 0), body)
	_slab(leaf, Vector3(lw, top - high, LEAF_T), Vector3(0, (high + top) / 2.0, 0), body)
	for e in [-1.0, 1.0]:
		_slab(leaf, Vector3(edge, high - low, LEAF_T), Vector3(e * (lw - edge) / 2.0, (low + high) / 2.0, 0), body)
	var glass := _slab(leaf, Vector3(lw - edge * 2.0, high - low, 0.012), Vector3(0, (low + high) / 2.0, 0), Mats.glass)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for y in [low, high]:                           # 玻璃上下压条
		_slab(leaf, Vector3(lw - edge * 2.0, 0.025, LEAF_T + 0.012), Vector3(0, y, 0), rim)
	# 中缝一侧的竖灯带，两面都有
	var seam := -s * (lw / 2.0 - 0.035)
	for f in [-1.0, 1.0]:
		var g := _slab(leaf, Vector3(0.018, 1.1, 0.006), Vector3(seam, 1.0, f * (LEAF_T / 2.0 + 0.003)), Mats.slot("glow"))
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 齐腰一道浅色横条
	for f in [-1.0, 1.0]:
		_slab(leaf, Vector3(lw - 0.06, 0.05, 0.006), Vector3(0, 0.62, f * (LEAF_T / 2.0 + 0.003)), rim)

func _slab(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	m.material_override = mat
	m.layers = 2                                    # 和墙一样：面光源不给它投影
	parent.add_child(m)
	return m

## 两扇门按开了多少摆：关着在门洞正中合拢，开足了整扇缩进墙里
func _place() -> void:
	var t := _open * _open * (3.0 - 2.0 * _open)     # 开头、结尾慢一点
	for i in _leaves.size():
		var s := -1.0 if i == 0 else 1.0
		var shut := s * width / 4.0
		var slid := s * (width * 0.75 + 0.04)
		_leaves[i].position.x = lerpf(shut, slid, t)
		_leaves[i].visible = t < 0.999                # 整扇在墙里，不用画

func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.15
		_want = _someone_near()
	var goal := 1.0 if _want else 0.0
	if not is_equal_approx(_open, goal):
		_open = move_toward(_open, goal, delta * SPEED)
		_place()

func _someone_near() -> bool:
	_gather(self)
	var half := width / 2.0 + 0.5
	for p in _who:
		if _close(p, half):
			return true
	return not staff_only and _boss != Vector3.INF and _close(_boss, half)

func _close(p: Vector3, half: float) -> bool:
	var q := to_local(p)
	return absf(q.x) < half and absf(q.z) < NEAR and q.y > -1.0 and q.y < 2.5

## 一帧只找一次谁在走：办公室底下的小动物（坐着的不算）和玩家
static func _gather(from: Node) -> void:
	var f := Engine.get_process_frames()
	if f == _frame:
		return
	_frame = f
	_who.clear()
	_boss = Vector3.INF
	var n := from
	while n and not (n is Room):
		n = n.get_parent()
	if n == null or n.get_parent() == null:
		return
	for c in n.get_parent().get_children():
		if c is Animal:
			if (c as Animal).mode != Animal.Mode.SEATED and (c as Animal).visible:
				_who.append((c as Animal).global_position)
		elif c is Player:
			_boss = (c as Node3D).global_position
