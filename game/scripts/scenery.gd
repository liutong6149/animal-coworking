class_name Scenery
extends Node3D
## 窗外：地形、溪水、植物、远山、小镇、雨雪。全部照 data/scenery 里的文件摆，换一份就换一种窗外。
## 省着画：同种东西一次画完（MultiMesh），按片区分开好让看不见的不画，远景只是几张剪影。
## 只搭一次；加房间、拆房间时调用 fit()，把压在房子底下的藏起来就行。
var data: Dictionary = {}
var id := ""
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _gate := Vector2.ZERO
var _level := -0.42                ## 水面高度
# 地面高度的网格，格子近处细、远处粗
var _ax := PackedFloat32Array()
var _az := PackedFloat32Array()
var _g := PackedFloat32Array()
var _to_water := PackedFloat32Array()        ## 每个格点离水边多远（负数在水里）
var _flow := PackedVector2Array()
var _batch: Dictionary = {}        ## 片区 -> {prop, xf: [], shadow}
var _done: Array = []              ## [MultiMesh, 本来的位置们, 每个占多大]
var _meshes: Dictionary = {}
var _horizon: ShaderMaterial
var _roof := ImageTexture.new()
var _rain := MultiMeshInstance3D.new()
var _snow := MultiMeshInstance3D.new()
var _bugs: Dictionary = {}         ## day / night
var _tips: Array = []              ## 会动的竹筒
var _ducks: Array = []
var _creek: Array = []             ## 溪流的中线，鸭子沿着它游
var _movers: Array = []            ## [节点, {prop, from: [x, z], to: [x, z], y, speed, wait}]：在两点间来回开，到头停一会儿
var _ends: Array = []              ## [节点, [名字, 离房子端头多远, z, 东头的朝向, 大小, 抬高], 1 东 / -1 西]：西头镜像（朝向取反）
var _t := 0.0
signal knock(at: Vector3)          ## 竹筒敲了一下
const SIZE := {"maple": 0.5, "pine": 0.5, "bamboo": 0.8, "cliff": 2.5, "hydrangea": 0.6, "rock_c": 0.9, "rock_a": 0.5, "rock_b": 0.6, "bush": 0.6, "tree_round": 0.8, "tree_blossom": 0.6, "house": 2.4, "house_jp": 3.0, "fern": 0.40, "hosta": 0.30, "reeds": 0.35, "iris": 0.2, "flowers": 0.35, "fence": 1.0, "bamboo_fence": 1.0, "lantern": 0.35, "torii": 1.6,
	"mushroom_tree": 1.2, "umbrella_leaf": 0.7, "lantern_pod": 0.4, "tube_plant": 0.35, "spiral_fern": 0.35, "crystal": 0.3, "ice_boulder": 0.9, "ice_spire": 0.5,      # 外星球的（outdoor_alien.py）
	"block_a": 7.0, "block_b": 5.5, "block_c": 8.5, "block_d": 5.5, "block_e": 7.0, "block_f": 7.0, "block_g": 5.5, "block_h": 8.5, "tower_c": 7.0, "tower_a": 8.0, "tower_b": 6.5, "shop_a": 5.5, "shop_b": 4.5, "shop_c": 6.5, "shop_d": 5.0,
	"retain_wall": 5.0, "road_seg": 5.0, "huang_tree": 5.5, "street_lamp": 0.6, "power_pole": 0.8, "wire_span": 0.3, "stools_set": 1.2, "scooter_a": 0.8, "scooter_b": 0.8,
	"stair_flight": 5.0, "rail_track": 0.3, "rail_pylon": 1.5, "arch_bridge": 0.3}      # 山城（outdoor_city.py、outdoor_city_props.py）

func build(what: String, gate: Vector2) -> void:
	id = what
	data = Mats.read_json("res://data/scenery/%s.json" % what)
	Mats.add_slots(data.get("slots", {}))
	_gate = gate
	_level = float(data.get("level", -0.42))
	_rng.seed = int(data.get("seed", 1))
	_noise.seed = int(data.get("seed", 1))
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	if data.has("space"):                            # 太空（星际战舰）：没有地面，远处一颗行星；天空由 room.gd 换成星空
		_space(data["space"])
		_falling()
		return
	_land()
	for p in data.get("place", []):
		_put(p[0], Vector2(p[1], p[2]), p[3], p[4] if p.size() > 4 else 1.0, true, p[5] if p.size() > 5 else 0.0)
	for r in data.get("rows", []):
		_row(r)
	for s in data.get("scatter", []):
		_scatter(s)
	_flush()
	_far(data.get("horizon", {}))
	for b in data.get("bodies", []):                 # 天上挂着的星球：外星球的卫星、泰坦天上的土星
		_body(b)
	_critters(data.get("critters", {}))
	_falling()
	for i in int(data.get("ducks", 0)):
		var n := Mats.prop("duckling", {}, "outdoor")
		add_child(n)
		_quiet(n)
		_ducks.append(n)
	for m in data.get("movers", []):                 # 来回开的车（山城的轻轨）
		var n := Mats.prop(m["prop"], {}, "outdoor")
		add_child(n)
		_quiet(n)
		_movers.append([n, m])
	for e in data.get("ends", []):                   # 贴着房子两头的街角：东西各一份，fit() 里跟着房子的两头挪
		for side in [1, -1]:
			var n := Mats.prop(e[0], {}, "outdoor")
			add_child(n)
			_quiet(n)
			_ends.append([n, e, side])

## 太空里的东西：现在只有一颗行星（位置 at、半径 r，其余是 ship_planet.gdshader 的参数：数组当向量，字符串当颜色）
func _space(s: Dictionary) -> void:
	var p: Dictionary = s.get("planet", {})
	if p.is_empty():
		return
	var r := float(p.get("r", 900.0))
	var sp := SphereMesh.new()
	sp.radius = r
	sp.height = r * 2.0
	sp.radial_segments = 128
	sp.rings = 64
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ship_planet.gdshader")
	for k in p:
		if k in ["at", "r"]:
			continue
		var v = p[k]
		m.set_shader_parameter(k, Vector3(float(v[0]), float(v[1]), float(v[2])) if v is Array else (Color(v) if v is String else v))
	var n := _mesh(sp, m)
	var at: Array = p.get("at", [1400, -700, -1900])
	n.position = Vector3(float(at[0]), float(at[1]), float(at[2]))
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_planet = n
	_streaks = MultiMeshInstance3D.new()             # 窗外划过的东西：跃迁时是一根根细长的光线；流星雨时是带亮头、尾巴渐细渐淡的流星（ship_meteor.gdshader）
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var b := BoxMesh.new()
	b.size = Vector3(0.14, 0.14, 1.0)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.disable_fog = true
	_line_look = [b, sm]
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	var meteor := ShaderMaterial.new()
	meteor.shader = preload("res://shaders/ship_meteor.gdshader")
	_meteor_look = [pm, meteor]
	mm.mesh = b
	mm.instance_count = STREAKS
	mm.visible_instance_count = 0
	_streaks.multimesh = mm
	_streaks.material_override = sm
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_streaks.custom_aabb = AABB(Vector3(-400, -200, -400), Vector3(800, 400, 800))
	add_child(_streaks)
	_streak.resize(STREAKS)

## 天上的一颗星球：at 位置、r 半径，ring 是 [内半径, 外半径]（带环的，比如土星）、tilt 环斜多少度；其余是 ship_planet.gdshader 的参数
func _body(b: Dictionary) -> void:
	var r := float(b.get("r", 300.0))
	var sp := SphereMesh.new()
	sp.radius = r
	sp.height = r * 2.0
	sp.radial_segments = 96
	sp.rings = 48
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ship_planet.gdshader")
	for k in b:
		if k in ["at", "r", "ring", "tilt", "ring_color", "ring_color2"]:
			continue
		var v = b[k]
		m.set_shader_parameter(k, Vector3(float(v[0]), float(v[1]), float(v[2])) if v is Array else (Color(v) if v is String else v))
	var at: Array = b.get("at", [0, 600, -2000])
	var n := _mesh(sp, m)
	n.position = Vector3(float(at[0]), float(at[1]), float(at[2]))
	if b.has("ring"):
		var rr: Array = b["ring"]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var seg := 128
		for s in seg:
			var a0 := TAU * s / seg
			var a1 := TAU * (s + 1) / seg
			for v in [[0, a0], [1, a0], [1, a1], [0, a0], [1, a1], [0, a1]]:
				var rad: float = lerpf(float(rr[0]), float(rr[1]), float(v[0]))
				st.set_uv(Vector2(float(v[0]), 0))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(cos(v[1]) * rad, 0, sin(v[1]) * rad))
		var rm := ShaderMaterial.new()
		rm.shader = preload("res://shaders/ship_ring.gdshader")
		rm.set_shader_parameter("tint", Color(b.get("ring_color", "#E8D2A8")))
		rm.set_shader_parameter("tint2", Color(b.get("ring_color2", "#9C8160")))
		if b.has("veil"):
			rm.set_shader_parameter("veil", float(b["veil"]))
			rm.set_shader_parameter("veil_color", Color(b.get("veil_color", "#D8A060")))
		var ring := _mesh(st.commit(), rm)
		ring.position = n.position
		ring.rotation_degrees = Vector3(float(b.get("tilt", 14.0)), 0, float(b.get("tilt", 14.0)) * 0.6)

var _planet: MeshInstance3D
var _streaks: MultiMeshInstance3D
var _streak: Array = []            ## 每根光线 [位置, 速度, 长度]
var _warping := false
var _line_look: Array = []         ## 跃迁的光线：[网格, 材质]
var _meteor_look: Array = []       ## 流星：[网格, 材质]
const STREAKS := 180

## 太空的“天气”变了：行星露不露面、亮面还是夜面（昼夜文件的 planet），流星雨、跃迁的光线有几根（天气文件的 meteors / warp）
func _space_mood() -> void:
	var p: Dictionary = Mats.time.get("planet", {})
	if _planet:
		_planet.visible = bool(p.get("show", true))
		(_planet.material_override as ShaderMaterial).set_shader_parameter("day", float(p.get("day", 1.0)))
	if _streaks == null:
		return
	var warp := float(Mats.weather.get("warp", 0.0))
	var meteors := float(Mats.weather.get("meteors", 0.0))
	var was := _warping
	_warping = warp > 0.0
	var mm := _streaks.multimesh
	var look: Array = _line_look if _warping else _meteor_look
	if mm.mesh != look[0]:
		mm.mesh = look[0]
		_streaks.material_override = look[1]
	var n := clampi(int(STREAKS * warp) if _warping else int(80 * meteors), 0, STREAKS)
	for i in n:
		if i >= mm.visible_instance_count or was != _warping or _streak[i] == null:
			_spawn(i, true)
	mm.visible_instance_count = n

## 一根光线从头开始：流星从天上斜着划过去；跃迁时从船头前方迎面冲过来，沿船身往后飞
func _spawn(i: int, first := false) -> void:
	var mm := _streaks.multimesh
	if _warping:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(24.0, 95.0)
		var z := _rng.randf_range(-320.0, 260.0) if first else -320.0
		_streak[i] = [Vector3(cos(a) * r, sin(a) * r * 0.55, z), Vector3(0, 0, _rng.randf_range(170.0, 280.0)), _rng.randf_range(25.0, 70.0), 1.0]
		mm.set_instance_color(i, Color(0.55, 0.75, 1.0) * _rng.randf_range(0.6, 1.2))
	else:
		var v := Vector3(-0.62, -0.32, 0.72).normalized() * _rng.randf_range(30.0, 48.0)
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.05, 0.3), _rng.randf_range(-1, 1)).normalized()      # 从窗户平着看出去的那一圈高度
		var p := dir * _rng.randf_range(40.0, 110.0) - v.normalized() * _rng.randf_range(20.0, 90.0 if first else 60.0)
		_streak[i] = [p, v, _rng.randf_range(10.0, 22.0), _rng.randf_range(1.6, 2.6)]      # [位置, 速度, 多长, 多宽]：宽是整条带子（头的光晕）的宽，隔着窗户也看得见
		mm.set_instance_color(i, Color(1.0, 0.9, 0.75) * _rng.randf_range(1.1, 1.8))

func _space_tick(dt: float) -> void:
	if _streaks == null or _streaks.multimesh.visible_instance_count == 0:
		return
	var mm := _streaks.multimesh
	for i in mm.visible_instance_count:
		var s: Array = _streak[i]
		var p: Vector3 = s[0] + s[1] * dt
		s[0] = p
		if (_warping and p.z > 260.0) or (not _warping and (p.y < -60.0 or p.length() > 260.0)):
			_spawn(i)
			s = _streak[i]
			p = s[0]
		var d: Vector3 = (s[1] as Vector3).normalized()
		var bas := Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT) * Basis.from_scale(Vector3(float(s[3]), float(s[3]), float(s[2])))
		mm.set_instance_transform(i, Transform3D(bas, p))

# ---- 地形
static func _axis(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([parts[0]])
	for p in parts.slice(1):                          # [到哪, 一格多大]
		var from := out[-1]
		var n := maxi(1, roundi((p[0] - from) / p[1]))
		for i in n:
			out.append(lerpf(from, p[0], (i + 1.0) / n))
	return out

func _land() -> void:
	_ax = _axis([-150.0, [-90, 10.0], [-40, 5.0], [-24, 1.6], [34, 0.8], [50, 1.6], [90, 5.0], [150, 10.0]])
	_az = _axis(data.get("grid_z", [-130.0, [-60, 8.0], [-20, 3.0], [-4, 0.9], [13, 1.4], [25, 0.5], [32, 1.0], [70, 3.0], [130, 8.0]]))      # 山城的台地要细一点的网格，写 grid_z 覆盖
	var steps: Dictionary = data.get("steps", {})    # 山城：两边按离房子多远一层层台地 {"north": [[多远, 高度], ...], "south": ...}；坎儿后面 step_ramp 米内升到新高度
	var ramp := float(data.get("step_ramp", 2.0))
	var nx := _ax.size()
	var nz := _az.size()
	_g.resize(nx * nz)
	_to_water.resize(nx * nz)
	_to_water.fill(99.0)
	_flow.resize(nx * nz)
	var hills: Dictionary = data.get("hills", {})
	var roll := float(data.get("roll", 0.4))
	var base := float(data.get("base", 0.0))         # 整片地面往下挪多少（飞船停在外星球上：船肚子在地板下面，地要低一截）
	var pad := float(data.get("pad", 0.0))           # 写了就是绕着原点压平一个圆（飞船），不写是房子那一长条
	for j in nz:
		var z := _az[j]
		var out := maxf(-4.5 - z, z - 13.5)              # 离房子那一长条多远；走廊可能往两头接长，所以整条都留平
		var hill: Array = hills.get("south" if z > 0 else "north", [30, 70, 0])
		var up := smoothstep(float(hill[0]), float(hill[1]), absf(z)) * float(hill[2])
		var soft := smoothstep(0.0, 8.0, out) * roll
		var terrace := 0.0
		for s in steps.get("south" if z > 0 else "north", []):
			terrace = lerpf(terrace, float(s[1]), smoothstep(float(s[0]), float(s[0]) + ramp, absf(z)))
		for i in nx:
			var x := _ax[i]
			if pad > 0.0:
				var r := Vector2(x, z).length()
				soft = smoothstep(pad, pad + 8.0, r) * roll
				up = smoothstep(float(hill[0]), float(hill[1]), r) * float(hill[2])
			var h := base - 0.06 + terrace + soft * _noise.get_noise_2d(x * 0.055, z * 0.055)
			if up > 0.0:
				h += up * (0.55 + 0.75 * _noise.get_noise_2d(x * 0.013 + 9.0, z * 0.017))
			_g[j * nx + i] = h
	for s in data.get("streams", []):
		_carve_stream(s)
	for p in data.get("ponds", []):
		_carve(Vector2(p[0], p[1]), p[2], Vector2.ZERO)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wet := false
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var w := _to_water[k]
			if w < 3.0:
				_g[k] = lerpf(_level - 0.62, _g[k], smoothstep(-1.1, 1.7, w))
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var hx := (_g[k + 1] - _g[k - 1]) / (_ax[i + 1] - _ax[i - 1]) if i > 0 and i < nx - 1 else 0.0
			var hz := (_g[k + nx] - _g[k - nx]) / (_az[j + 1] - _az[j - 1]) if j > 0 and j < nz - 1 else 0.0
			var p := Vector3(_ax[i], _g[k], _az[j])
			st.set_normal(Vector3(-hx, 1, -hz).normalized())
			st.set_color(Color(1.0 - smoothstep(0.1, 1.5, _to_water[k]), 0, 0))
			st.add_vertex(p)
			water.set_normal(Vector3.UP)
			water.set_uv(Vector2(_level - _g[k], 0))
			water.set_uv2(_flow[k])
			water.add_vertex(Vector3(p.x, _level, p.z))
	for j in nz - 1:
		for i in nx - 1:
			var k := j * nx + i
			for v in [k, k + 1, k + nx, k + 1, k + nx + 1, k + nx]:
				st.add_index(v)
			if minf(minf(_g[k], _g[k + 1]), minf(_g[k + nx], _g[k + nx + 1])) < _level:
				wet = true
				for v in [k, k + 1, k + nx, k + 1, k + nx + 1, k + nx]:
					water.add_index(v)
	var m := Mats.slot("ground")
	m.set_shader_parameter("path", Vector4(_gate.x, _gate.y - 0.3, data.get("path_to", _gate.y + 12.0), 0.75))
	_mesh(st.commit(), m)
	if wet:
		_mesh(water.commit(), Mats.slot("water"))

func _mesh(mesh: Mesh, m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED      # 否则整间屋子都会被草地映绿
	add_child(n)
	return n

func _carve_stream(s: Dictionary) -> void:
	var c := Curve2D.new()
	var pts: Array = s["points"]
	for i in pts.size():
		var a := Vector2(pts[maxi(i - 1, 0)][0], pts[maxi(i - 1, 0)][1])
		var b := Vector2(pts[mini(i + 1, pts.size() - 1)][0], pts[mini(i + 1, pts.size() - 1)][1])
		c.add_point(Vector2(pts[i][0], pts[i][1]), (a - b) / 6.0, (b - a) / 6.0)
	c.bake_interval = 0.7
	var line := c.get_baked_points()
	for i in line.size() - 1:
		_carve(line[i], float(s["width"]) / 2.0, (line[i + 1] - line[i]).normalized() * float(s.get("speed", 1.0)))
	_creek = Array(line)

func _carve(at: Vector2, r: float, flow: Vector2) -> void:
	var reach := r + 3.0
	var nx := _ax.size()
	for j in range(_az.bsearch(at.y - reach), mini(_az.bsearch(at.y + reach), _az.size())):
		for i in range(_ax.bsearch(at.x - reach), mini(_ax.bsearch(at.x + reach), nx)):
			var k := j * nx + i
			var d := Vector2(_ax[i], _az[j]).distance_to(at) - r
			if d < _to_water[k]:
				_to_water[k] = d
				_flow[k] = flow

func _sample(g: PackedFloat32Array, x: float, z: float) -> float:
	var nx := _ax.size()
	var i := clampi(_ax.bsearch(x) - 1, 0, nx - 2)
	var j := clampi(_az.bsearch(z) - 1, 0, _az.size() - 2)
	var u := clampf((x - _ax[i]) / (_ax[i + 1] - _ax[i]), 0, 1)
	var v := clampf((z - _az[j]) / (_az[j + 1] - _az[j]), 0, 1)
	var k := j * nx + i
	return lerpf(lerpf(g[k], g[k + 1], u), lerpf(g[k + nx], g[k + nx + 1], u), v)

func height(x: float, z: float) -> float:
	return _sample(_g, x, z)

# ---- 摆东西
func _put(prop: String, at: Vector2, yaw: float, s := 1.0, shadow := true, lift := 0.0) -> void:
	var y := height(at.x, at.y) + lift
	if prop in ["bridge"]:
		y = -0.06 + lift
	elif prop in data.get("fixed_y", []):              # 山城：轻轨、跨江大桥按绝对高度摆，不贴地
		y = lift
	if prop == "shishi":
		var n := Mats.prop(prop, {}, "outdoor")
		n.position = Vector3(at.x, y, at.y)
		n.rotation_degrees.y = yaw
		add_child(n)
		_quiet(n)
		_tips.append([n.find_child("tip", true, false), _rng.randf() * 3.0, n, false])
		return
	var b := Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * s)
	var near := absf(at.x - 4.0) < 40.0 and at.y > -22.0 and at.y < 30.0
	var cell := 22.0 if near else float(data.get("far_cell", 70.0))      # 山城远处楼多，块切大一点少画几次
	var key := "%s|%s|%d|%d" % [prop, shadow and near, floori(at.x / cell), floori(at.y / cell)]
	if not _batch.has(key):
		_batch[key] = {"prop": prop, "shadow": shadow and near, "xf": [] as Array[Transform3D]}
	_batch[key]["xf"].append(Transform3D(b, Vector3(at.x, y, at.y)))

func _quiet(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

## 一排东西：["fence", 从 x, z, 到 x, z, 间距, (抬高), (多转几度)]
func _row(r: Array) -> void:
	var a := Vector2(r[1], r[2])
	var b := Vector2(r[3], r[4])
	var n := maxi(1, roundi(a.distance_to(b) / float(r[5])))
	var yaw := -rad_to_deg((b - a).angle()) + (float(r[7]) if r.size() > 7 else 0.0)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		if not _on_path(p, 0.9):
			_put(r[0], p, yaw, 1.0, true, float(r[6]) if r.size() > 6 else 0.0)

func _on_path(p: Vector2, clear: float) -> bool:
	return absf(p.x - _gate.x) < clear + 0.5 and p.y > _gate.y - 1.5 and p.y < float(data.get("path_to", _gate.y + 12.0))

## 在一块地里随机撒：x、z 是范围，shore 是离水边多远（米），clump 让它们成片
func _scatter(s: Dictionary) -> void:
	var xs: Array = s["x"]
	var zs: Array = s["z"]
	var shore: Array = s.get("shore", [0.4, 999])
	var big: float = SIZE.get(s["prop"], 0.25)
	var solid: bool = big > 0.4 and s["prop"] not in ["fern"]
	var sc: Array = s.get("scale", [0.9, 1.2])
	var clump := float(s.get("clump", 0.0))
	var left := int(s["n"])
	var off := _rng.randf() * 100.0
	for tries in int(s["n"]) * 9:
		if left <= 0:
			break
		var p := Vector2(_rng.randf_range(xs[0], xs[1]), _rng.randf_range(zs[0], zs[1]))
		if clump > 0.0 and _noise.get_noise_2d(p.x * 0.09 + off, p.y * 0.09) < clump - 0.5:
			continue
		var w := _sample(_to_water, p.x, p.y)
		if w < shore[0] or w > shore[1] or _on_path(p, clampf(big, 0.25, 0.7)):
			continue
		if p.length() < float(data.get("pad", 0.0)) + big:   # 飞船停着的那块圆地上不长东西
			continue
		if solid and data.get("place", []).any(func(q): return Vector2(q[1], q[2]).distance_to(p) < big + SIZE.get(q[0], 0.2)):
			continue
		_put(s["prop"], p, _rng.randf() * 360.0, _rng.randf_range(sc[0], sc[1]), s.get("shadow", big > 0.25))
		left -= 1

func _parts(prop: String) -> Array:
	if not _meshes.has(prop):
		var out := []
		var src := (load("res://assets/models/outdoor/%s.glb" % prop) as PackedScene).instantiate()
		for n in src.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = n.mesh.duplicate()
			for i in mesh.get_surface_count():
				mesh.surface_set_material(i, Mats.slot(mesh.surface_get_material(i).resource_name))
			var t: Transform3D = n.transform
			var up := n.get_parent()
			while up is Node3D:
				t = up.transform * t
				up = up.get_parent()
			out.append([mesh, t])
		src.free()
		_meshes[prop] = out
	return _meshes[prop]

func _flush() -> void:
	for b in _batch.values():
		for part in _parts(b["prop"]):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = b["xf"].size()
			var xf: Array[Transform3D] = []
			for i in b["xf"].size():
				xf.append(b["xf"][i] * part[1])
				mm.set_instance_transform(i, xf[i])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if b["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(mi)
			_done.append([mm, xf, SIZE.get(b["prop"], 0.12), {}])
	_batch.clear()

## 房子变了：压在房子里的藏起来，其余的露出来；雨雪也不下在屋里
func fit(rooms: Array[Rect2]) -> void:
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -30, 0))
	for d in _done:
		var hid: Dictionary = d[3]
		for i in d[1].size():
			var p: Vector3 = d[1][i].origin
			var inside := false
			if p.z > -8.0 and p.z < 17.0:
				for r in rooms:
					if r.grow(d[2] + 0.12).has_point(Vector2(p.x, p.z)):
						inside = true
						break
			if inside != hid.has(i):
				(d[0] as MultiMesh).set_instance_transform(i, gone if inside else d[1][i])
				if inside:
					hid[i] = true
				else:
					hid.erase(i)
	var all := rooms[0]
	for r in rooms:
		all = all.merge(r)
	for en in _ends:                                  # 两头的街角跟着房子挪：加盖往外让，拆了往回靠
		var e: Array = en[1]
		var x: float = (all.end.x + float(e[1])) if en[2] > 0 else (all.position.x - float(e[1]))
		var n: Node3D = en[0]
		n.position = Vector3(x, height(x, e[2]) + (float(e[5]) if e.size() > 5 else 0.0), e[2])
		n.rotation_degrees.y = float(e[3]) * en[2]
		n.scale = Vector3.ONE * (float(e[4]) if e.size() > 4 else 1.0)
	all = all.grow(1.0)
	var im := Image.create_empty(256, 128, false, Image.FORMAT_R8)
	var k := Vector2(256, 128) / all.size
	for r in rooms:
		var q := r.grow(0.2)
		im.fill_rect(Rect2i(Vector2i((q.position - all.position) * k), Vector2i((q.size * k).ceil())), Color.WHITE)
	_roof.set_image(im)
	for f: MultiMeshInstance3D in [_rain, _snow]:
		f.material_override.set_shader_parameter("roof", _roof)
		f.material_override.set_shader_parameter("area", Vector4(all.position.x, all.position.y, all.size.x, all.size.y))

# ---- 远景：几圈剪影
func _far(h: Dictionary) -> void:
	if h.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var layers: Array = h.get("mountains", [])
	for li in range(layers.size() - 1, -1, -1):
		var l: Dictionary = layers[li]
		var n := 220
		for i in n + 1:
			var a := TAU * i / n
			var c := Vector2(cos(a), sin(a))
			var q := c * float(l["rough"])
			var y := float(l["h"]) * clampf(0.52 + 0.62 * _noise.get_noise_2d(q.x + li * 31.0, q.y) + 0.10 * _noise.get_noise_2d(q.x * 5.0, q.y * 5.0 + li * 17.0), 0.10, 1.4)
			_wall_point(st, a, l["r"], y, l["far"], 0.0, 0.0)
		_wall_faces(st, n)
	if h.has("peak"):                                 # 一座特别高的山
		var k: Dictionary = h["peak"]
		var n := 60
		for i in n + 1:
			var u := (i / float(n) - 0.5) * 2.0
			var y := float(k["h"]) * pow(1.0 - minf(absf(u), 1.0), 1.55)
			y = minf(y, float(k["h"]) * (0.86 + 0.02 * sin(u * 90.0)))
			_wall_point(st, deg_to_rad(k["at"]) + u * deg_to_rad(k["wide"]), k["r"], y, k["far"], 0.0, 1.0)
		_wall_faces(st, n)
	for t in h.get("towns", []):
		var a := deg_to_rad(t["at"])
		var r := float(t["r"])
		var u := -float(t["wide"]) / 2.0
		while u < float(t["wide"]) / 2.0:
			var w := _rng.randf_range(3.0, 7.0)
			var hh := _rng.randf_range(t["h"][0], t["h"][1]) * (1.0 - 0.55 * absf(u) / (float(t["wide"]) / 2.0))
			_block(st, a + (u + w / 2) / r, r + _rng.randf_range(-6, 6), w, hh, float(t.get("base", 0.0)), t["far"], _rng.randf() < float(t.get("roof", 0.6)))
			u += w * _rng.randf_range(0.75, 1.5)
	_horizon = Mats.slot("horizon")
	var m := _mesh(st.commit(), _horizon)
	m.extra_cull_margin = 100.0

func _wall_point(st: SurfaceTool, a: float, r: float, top: float, far: float, house: float, cap: float) -> void:
	var c := Vector3(cos(a), 0, sin(a)) * r
	for v in 5:
		var k := v / 4.0
		st.set_color(Color(k, far, house))
		st.set_uv(Vector2(a * r * 0.12, lerpf(-6.0, top, k) * 0.12))
		st.set_uv2(Vector2(cap, 0))
		st.add_vertex(c + Vector3(0, lerpf(-6.0, top, k), 0))

var _vn := 0                       ## 已经放进去多少个点
func _wall_faces(st: SurfaceTool, n: int) -> void:
	for i in n:
		for v in 4:
			var k := _vn + i * 5 + v
			for q in [k, k + 5, k + 1, k + 1, k + 5, k + 6]:
				st.add_index(q)
	_vn += (n + 1) * 5

func _block(st: SurfaceTool, a: float, r: float, w: float, h: float, base: float, far: float, roof: bool) -> void:
	var c := Vector3(cos(a), 0, sin(a)) * r
	var s := Vector3(-sin(a), 0, cos(a))
	var pts := [[-w / 2, base - 5.0, 0.0], [w / 2, base - 5.0, 0.0], [w / 2, base + h, 1.0], [-w / 2, base + h, 1.0]]
	if roof:
		pts += [[-w * 0.62, base + h, 1.0], [w * 0.62, base + h, 1.0], [w * 0.30, base + h + w * 0.30, 1.0], [-w * 0.30, base + h + w * 0.30, 1.0]]
	var kk := _rng.randf() * 50.0
	for i in pts.size():
		st.set_color(Color(pts[i][2], far, 1.0))
		st.set_uv(Vector2(pts[i][0] * 0.62 + kk, pts[i][1] * 0.42) if i < 4 else Vector2(0.05, 0.05))      # 屋顶上没有窗
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(c + s * pts[i][0] + Vector3(0, pts[i][1], 0))
	for o in range(0, pts.size(), 4):
		for q in [0, 1, 2, 0, 2, 3]:
			st.add_index(_vn + o + q)
	_vn += pts.size()

# ---- 会动的小东西
func _critters(c: Dictionary) -> void:
	for when in c:
		var spec: Dictionary = c[when]
		var glow: bool = when == "night"
		var m := StandardMaterial3D.new()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.vertex_color_use_as_albedo = true
		var mesh: Mesh
		if glow:
			mesh = SphereMesh.new()
			mesh.radius = float(spec["size"]) / 2.0
			mesh.height = float(spec["size"])
			mesh.radial_segments = 8
			mesh.rings = 4
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:                                           # 一片翅膀，从身体往外伸；两片对着扇
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var z := float(spec["size"])
			for p in [Vector2(0, -0.10), Vector2(0.75, -0.62), Vector2(0.95, -0.15), Vector2(0.45, 0.05), Vector2(0.70, 0.45), Vector2(0.30, 0.55), Vector2(0, 0.15)]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(p.x, 0, p.y) * z)
			for i in [0, 1, 2, 0, 2, 3, 0, 3, 6, 6, 3, 4, 6, 4, 5]:
				st.add_index(i)
			mesh = st.commit()
		var n := int(spec["n"])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = n if glow else n * 2
		var homes: Array[Vector3] = []
		for i in n:
			var p := Vector2(_rng.randf_range(spec["x"][0], spec["x"][1]), _rng.randf_range(spec["z"][0], spec["z"][1]))
			homes.append(Vector3(p.x, maxf(height(p.x, p.y), _level) + _rng.randf_range(0.6, 1.7), p.y))
			for k in ([i] if glow else [i * 2, i * 2 + 1]):
				mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, homes[i]))
				mm.set_instance_color(k, Color(spec["a"] if i % 2 else spec.get("b", spec["a"])).srgb_to_linear())
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.custom_aabb = AABB(Vector3(-40, -2, -30), Vector3(90, 12, 70))
		add_child(mi)
		_bugs[when] = [mi, homes, Color(spec["a"]).srgb_to_linear()]

func _fly() -> void:
	for when in _bugs:
		var mi: MultiMeshInstance3D = _bugs[when][0]
		if not mi.visible:
			continue
		var homes: Array[Vector3] = _bugs[when][1]
		for i in homes.size():
			var who := i * 1.618
			var t := _t * (0.35 if when == "night" else 0.8) + who * 9.0
			var p := homes[i] + Vector3(sin(t * 0.9) + 0.5 * sin(t * 2.3), 0.35 * sin(t * 1.3 + 1.0) + 0.12 * sin(t * 4.1), cos(t * 0.7) + 0.5 * cos(t * 1.9)) * 0.8
			if when == "night":
				var k := smoothstep(0.0, 0.8, sin(t * 3.0 + who * 9.0))
				mi.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * (0.25 + 0.75 * k)), p))
				mi.multimesh.set_instance_color(i, _bugs[when][2] * (0.05 + 9.0 * k))
			else:
				var way := Basis(Vector3.UP, atan2(cos(t * 0.9), -sin(t * 0.7)) + PI)
				var f := 0.15 + 1.15 * absf(sin(_t * 8.0 + who * 20.0))
				mi.multimesh.set_instance_transform(i * 2, Transform3D(way * Basis(Vector3.BACK, f), p))
				mi.multimesh.set_instance_transform(i * 2 + 1, Transform3D(way * Basis(Vector3.BACK, -f) * Basis.from_scale(Vector3(-1, 1, 1)), p))

func _falling() -> void:
	for f: MultiMeshInstance3D in [_rain, _snow]:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/fallout.gdshader")
		m.set_shader_parameter("flake", f == _snow)
		f.material_override = m
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = q
		var wide: bool = data.get("landed", false)         # 飞船停在星球上：整个圆碟底下不下雨，雨的范围放大，从窗户看出去才看得到（数量跟着加，疏密不变）
		mm.instance_count = (5200 if f == _rain else 6500) * (3 if wide else 1)
		if wide:
			m.set_shader_parameter("box", Vector3(42.0, 10.0, 42.0))
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D.IDENTITY)
			mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
		f.multimesh = mm
		f.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 60, 400))
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		f.visible = false
		add_child(f)

## 时间和天气变了。mood 是 room.gd 算好的那一份
func apply(mood: Dictionary) -> void:
	if data.has("space"):
		_space_mood()
	var dark: float = clampf(1.0 - mood["sun_raw"] / 1.5, 0.0, 1.0)
	if _horizon:
		_horizon.set_shader_parameter("haze", mood["haze"])
		_horizon.set_shader_parameter("light", lerpf(1.0, 0.16, dark) * mood["dim"])
		_horizon.set_shader_parameter("town", 1.4 * dark)
	for when in _bugs:
		_bugs[when][0].visible = mood["clear"] and (when == "night") == (dark > 0.5)
	for f: MultiMeshInstance3D in [_rain, _snow]:
		var on: float = 0.0 if data.has("space") else mood["rain" if f == _rain else "flakes"]      # 太空里不下雨不下雪
		f.visible = on > 0.01
		f.multimesh.visible_instance_count = int(f.multimesh.instance_count * clampf(on, 0, 1))
		var drop := Color(String(Mats.weather.get("rain_color", "#dfeaf6")))      # 天气文件可以给雨换颜色、快慢、粗细（泰坦的甲烷雨：琥珀色、慢、大颗）
		var tint := (drop if f == _rain else Color("#ffffff")).lerp(mood["haze"], 0.35)
		f.material_override.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b) * lerpf(1.0, 0.45, dark))
		f.material_override.set_shader_parameter("alpha", float(Mats.weather.get("rain_alpha", 0.55)) if f == _rain else 0.95)
		if f == _rain:
			f.material_override.set_shader_parameter("speed", float(Mats.weather.get("rain_speed", 1.0)))
			f.material_override.set_shader_parameter("size", float(Mats.weather.get("rain_size", 1.0)))

func _process(dt: float) -> void:
	_t += dt
	if data.has("space"):
		_space_tick(dt)
		return
	_fly()
	for mv in _movers:                                # 开到一头停一会儿，再开回去（列车两头一样，不用掉头）
		var m: Dictionary = mv[1]
		var a := Vector2(m["from"][0], m["from"][1])
		var b := Vector2(m["to"][0], m["to"][1])
		var go := a.distance_to(b) / float(m.get("speed", 10.0))
		var wait := float(m.get("wait", 8.0))
		var t := fmod(_t + float(m.get("phase", 0.0)), (go + wait) * 2.0)
		var u := smoothstep(0.0, go, t - wait) if t < go + wait else 1.0 - smoothstep(0.0, go, t - go - wait * 2.0)
		var p := a.lerp(b, u)
		var n: Node3D = mv[0]
		n.position = Vector3(p.x, float(m["y"]), p.y)
		n.rotation_degrees.y = -rad_to_deg((b - a).angle())
	for s in _tips:                                  # 竹筒：慢慢接满，翻下去倒掉，弹回来敲一下
		var u := fmod(_t + s[1], 6.5) / 6.5
		var a := -13.0 + 5.0 * u
		if u > 0.80:
			a = lerpf(-8.0, 27.0, smoothstep(0.80, 0.87, u))
		if u > 0.92:
			a = lerpf(27.0, -13.0, smoothstep(0.92, 0.965, u)) + 2.5 * sin((u - 0.965) * 260.0) * float(u > 0.965) * (1.0 - u) / 0.035
		(s[0] as Node3D).rotation_degrees.x = a
		if u > 0.965 and not s[3]:
			knock.emit((s[2] as Node3D).global_position)
		s[3] = u > 0.965
	for i in _ducks.size():                           # 小鸭子排着队来回游
		if _creek.is_empty():
			break
		var lane := float(data["duck_way"][1]) - float(data["duck_way"][0])
		var s := fposmod(_t * 0.22 - i * 0.55, lane * 2.0)
		var back := s > lane
		var x := float(data["duck_way"][0]) + (lane * 2.0 - s if back else s)
		var p := _on_creek(x)
		var q := _on_creek(x + (-0.6 if back else 0.6))
		var n: Node3D = _ducks[i]
		var side := Vector2(0, 0.25 * sin(_t * 0.4 + i * 1.7))
		n.position = Vector3(p.x + side.x, _level + 0.012 * sin(_t * 2.0 + i), p.y + side.y)
		n.rotation.y = lerp_angle(n.rotation.y, atan2(q.x - p.x, q.y - p.y), 1.0 - exp(-2.0 * dt))

func _on_creek(x: float) -> Vector2:
	for i in _creek.size() - 1:
		if _creek[i].x <= x and _creek[i + 1].x > x:
			return _creek[i].lerp(_creek[i + 1], (x - _creek[i].x) / (_creek[i + 1].x - _creek[i].x))
	return _creek[_creek.size() / 2]
