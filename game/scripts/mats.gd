extends Node
## 材质槽 -> 材质。换主题时原地改参数，所有用到的物体立刻一起变。
var theme_name := ""
var time: Dictionary = {}
var weather: Dictionary = {}       ## 晴、雨、雪；见 data/weather
var _extra: Dictionary = {}        ## 窗外那套景物自带的颜色槽
var _slots: Dictionary = {}
var _cache: Dictionary = {}
var _surface := preload("res://shaders/surface.gdshader")
const KINDS := {"plain": 0, "wood": 1, "fabric": 2, "carpet": 3, "wall": 4, "leaf": 5, "glow": 6, "lawn": 7, "siding": 8}
var _foliage := preload("res://shaders/foliage.gdshader")
## 这几种有专门的着色器，其余都用 surface
var _special := {"foliage": _foliage, "ground": preload("res://shaders/ground.gdshader"), "rock": preload("res://shaders/ground.gdshader"), "water": preload("res://shaders/water.gdshader"), "fall": preload("res://shaders/fall.gdshader"), "horizon": preload("res://shaders/horizon.gdshader")}
var glass := StandardMaterial3D.new()
var pane := ShaderMaterial.new()   ## 朝外的窗玻璃，下雨会挂水珠

static func read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("读不到 %s" % path)
		return {}
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		return Lang.deep(d) if path.begins_with("res://data/") and not path.begins_with("res://data/i18n") and Lang.english() else d     # 英文版：数据里显示的字（房间名、说明、闲聊……）读进来就换成英文
	push_error("%s 不是合法的 JSON" % path)
	return {}

static func list(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(f.get_basename())
	out.sort()
	return out

func load_theme(id: String) -> void:
	var t := read_json("res://data/themes/%s.json" % id)
	var slots: Dictionary = {}
	if t.has("base"):
		slots = (read_json("res://data/themes/%s.json" % t["base"])["slots"] as Dictionary).duplicate()
	slots.merge(t.get("slots", {}), true)
	slots.merge(_extra, true)
	_slots = slots
	pane.shader = preload("res://shaders/pane.gdshader")
	theme_name = id
	var g := Color(slots.get("glass", {"color": "#D8EEF8"})["color"])
	g.a = 0.13
	glass.albedo_color = g
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 0.7
	for s in _cache:
		_apply(s, _cache[s])

func add_slots(s: Dictionary) -> void:
	_extra = s
	_slots.merge(s, true)
	for k in _cache:
		_apply(k, _cache[k])

func load_weather(id: String) -> void:
	var w := read_json("res://data/weather/%s.json" % id)
	if not w.is_empty():
		weather = w

func load_time(id: String) -> void:
	var t := read_json("res://data/times/%s.json" % id)
	if t.is_empty():                                   # 没有这个时间：保持原样
		return
	time = t
	for s in _cache:
		_apply(s, _cache[s])

func slot(slot_name: String) -> ShaderMaterial:
	if not _cache.has(slot_name):
		if not _slots.has(slot_name):
			push_warning("主题里没有材质槽 %s" % slot_name)
		var m := ShaderMaterial.new()
		_apply(slot_name, m)
		_cache[slot_name] = m
	return _cache[slot_name]

func _apply(slot_name: String, m: ShaderMaterial) -> void:
	var d: Dictionary = _slots.get(slot_name, {"color": "#FF00FF"})
	var c := Color(d["color"])
	var kind: String = d.get("kind", "plain")
	m.shader = _special.get(kind, _surface)
	if not _special.has(kind):
		m.set_shader_parameter("kind", KINDS[kind])
		m.set_shader_parameter("energy", _energy(d))
		m.set_shader_parameter("outside", d.get("out", 0.0))
	elif kind == "rock":
		m.set_shader_parameter("mode", 1)
	if d.has("color3"):
		m.set_shader_parameter("color3", Color(d["color3"]))
	for k in ["vary", "mixup", "clumps", "gain"]:
		if d.has(k):
			m.set_shader_parameter(k, d[k])
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("color2", Color(d.get("color2", d["color"])))
	m.set_shader_parameter("rough", d.get("rough", 0.6))
	m.set_shader_parameter("metal", d.get("metal", 0.0))

func _energy(d: Dictionary) -> float:
	if d.has("energy_from"):                         # energy_scale：这个槽亮多少倍（山城夜里的窗户、招牌调暗用；不写是 1）
		return time.get(d["energy_from"], {}).get("energy", 0.0) * float(d.get("energy_scale", 1.0))
	return d.get("energy", 0.0)

func flat(color: Color, rough := 0.6) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _surface
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("color2", color)
	m.set_shader_parameter("rough", rough)
	return m

## 把模型上每个材质槽换成主题材质；special 可以单独覆盖某几个槽
func dress(root: Node, special: Dictionary = {}) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var s := src.resource_name if src else ""
			if s == "screen":
				continue
			mi.set_surface_override_material(i, special[s] if special.has(s) else (glass if s == "glass" else slot(s)))

var _scenes: Dictionary = {}
## 按场景换家具（户型文件里的 swap，比如星际战舰把 desk 换成 console）：{原名: 新名}；新名是空字符串就不摆。
## 新模型还没做出来时照旧用原来的
var swap: Dictionary = {}

func prop(prop_name: String, special: Dictionary = {}, folder := "props") -> Node3D:
	if folder == "props" and swap.has(prop_name):
		var to := String(swap[prop_name])
		if to == "":
			return Node3D.new()
		if ResourceLoader.exists("res://assets/models/props/%s.glb" % to):
			prop_name = to
	var file := "res://assets/models/%s/%s.glb" % [folder, prop_name]
	var scene: PackedScene = _scenes.get(file)
	if scene == null:
		scene = load(file) as PackedScene
		_scenes[file] = scene                          # 留着，重搭房子时不用再读硬盘
	if scene == null:
		push_error("没有这个模型：%s" % prop_name)
		return Node3D.new()
	var n := scene.instantiate() as Node3D
	dress(n, special)
	return n
