class_name Bubble
extends Sprite3D
## 员工头顶的小气泡，远远就能看出在做什么。
var _v := Icon.new()
var _port := SubViewport.new()

class Icon extends Control:
	var kind := "idle"
	var font := ScreenView.new_font()
	func _line(p: Array, w := 11.0) -> void:
		draw_polyline(PackedVector2Array(p), Color("#26324A"), w, true)
	func _draw() -> void:
		var c := Vector2(80, 72)
		var tint := Color(ScreenView.TINT.get(kind, "#6E7F9E"))
		draw_colored_polygon(PackedVector2Array([Vector2(62, 126), Vector2(98, 126), Vector2(80, 156)]), Color.WHITE)
		draw_circle(c, 66, Color.WHITE)
		draw_circle(c, 56, tint.lerp(Color.WHITE, 0.45))
		match kind:
			"code":
				_line([Vector2(60, 50), Vector2(38, 72), Vector2(60, 94)])
				_line([Vector2(100, 50), Vector2(122, 72), Vector2(100, 94)])
			"run":
				_line([Vector2(48, 50), Vector2(70, 72), Vector2(48, 94)])
				_line([Vector2(80, 96), Vector2(114, 96)])
			"write", "draw":
				_line([Vector2(54, 98), Vector2(104, 48)], 20)
				draw_circle(Vector2(50, 102), 7, Color("#F0733F"))
				if kind == "write":
					_line([Vector2(74, 104), Vector2(116, 104)], 8)
			"read":
				_line([Vector2(80, 100), Vector2(80, 58), Vector2(44, 48), Vector2(44, 90), Vector2(80, 100), Vector2(116, 90), Vector2(116, 48), Vector2(80, 58)], 9)
			"search":
				draw_arc(Vector2(72, 64), 24, 0, TAU, 40, Color("#26324A"), 11, true)
				_line([Vector2(90, 82), Vector2(112, 104)], 14)
			"plan", "done":
				_line([Vector2(48, 74), Vector2(72, 98), Vector2(114, 48)], 14)
			"delegate":
				for p in [Vector2(80, 50), Vector2(50, 96), Vector2(110, 96)]:
					_line([Vector2(80, 50), p], 7)
					draw_circle(p, 13, Color("#26324A"))
			"waiting":
				_line([Vector2(80, 40), Vector2(80, 80)], 16)
				draw_circle(Vector2(80, 102), 9, Color("#26324A"))
			"bg":                                       # 沙漏：在等测试、训练这些后台的事
				_line([Vector2(58, 44), Vector2(102, 44), Vector2(58, 104), Vector2(102, 104), Vector2(58, 44)], 9)
				draw_colored_polygon(PackedVector2Array([Vector2(68, 98), Vector2(92, 98), Vector2(80, 84)]), Color("#26324A"))
			"error":
				_line([Vector2(56, 48), Vector2(104, 96)], 14)
				_line([Vector2(104, 48), Vector2(56, 96)], 14)
			_:
				for i in 3:
					draw_circle(Vector2(50 + i * 30, 72), 10, Color("#26324A"))

func _ready() -> void:
	_port.size = Vector2i(160, 160)
	_port.transparent_bg = true
	_port.disable_3d = true
	_port.render_target_update_mode = SubViewport.UPDATE_ONCE
	_v.size = Vector2(160, 160)
	_port.add_child(_v)
	add_child(_port)
	texture = _port.get_texture()
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pixel_size = 0.0014
	shaded = false
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

func show_kind(k: String) -> void:
	visible = k != "idle" and k != ""
	if k == _v.kind:
		return
	_v.kind = k
	_v.queue_redraw()
	_port.render_target_update_mode = SubViewport.UPDATE_ONCE
	scale = Vector3.ONE * 0.6
	if is_inside_tree():
		create_tween().tween_property(self, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
