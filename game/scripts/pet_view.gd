class_name PetView
extends SubViewportContainer
## 小动物的立体预览，招聘和换装共用
var pet: Animal
var _view := SubViewport.new()

func _init(px := Vector2(320, 400)) -> void:
	custom_minimum_size = px
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#cfe3f3")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#dfe9f5")
	env.environment.ambient_light_energy = 0.75
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 32, 0)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	_view.add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.82, 2.45)
	cam.rotation_degrees.x = -5
	cam.fov = 33
	_view.add_child(cam)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.58
	cm.height = 0.06
	cm.radial_segments = 64
	disc.mesh = cm
	disc.position.y = -0.03
	disc.material_override = Mats.flat(Color("#f6c65b"))
	_view.add_child(disc)

func on(v: bool) -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if v else SubViewport.UPDATE_DISABLED

func wear(id: String, dress: Dictionary, style: Dictionary) -> void:
	if pet == null:
		pet = Animal.new()
		_view.add_child(pet)
		pet.standing = true
	if pet.look_key != Style.key(id, style) or pet.dress != dress:
		var other := pet.look_id != id
		pet.setup(id, dress, style)
		if other:
			pet._t = 0.0                               # 一出场先招招手

func _process(_dt: float) -> void:
	if pet and is_visible_in_tree():
		pet.rotation.y = 0.55 * sin(Time.get_ticks_msec() / 1400.0)
