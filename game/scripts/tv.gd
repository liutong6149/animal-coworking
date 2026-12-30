class_name Tv
extends SubViewport
## 娱乐间的电视：没人玩时是标题画面，有人玩时是一个会自己跑的小游戏。
var players := 0
var _v := Game.new()
var _tick := 0.0

class Game extends ScreenView:
	var on := false
	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color("#7CC6F2"))
		var x := t * 150.0 if on else 0.0
		for i in 5:
			var cx := fposmod(i * 190.0 - x * 0.2, w + 200) - 100
			for k in 3:
				draw_circle(Vector2(cx + k * 26, 70 + (i % 3) * 26 - (k % 2) * 12), 24, Color(1, 1, 1, 0.8))
		for i in 6:
			draw_circle(Vector2(fposmod(i * 210.0 - x * 0.45, w + 300) - 150, h - 30), 120, Color("#7BC96B"))
		draw_rect(Rect2(0, h - 62, w, 62), Color("#C98B56"))
		draw_rect(Rect2(0, h - 62, w, 16), Color("#5DB955"))
		var y := 0.0
		for i in 4:                                    # 迎面来的箱子和星星
			var bx := fposmod(i * 260.0 + 400 - x, 1040.0) - 120
			_r(bx, h - 106, 44, 44, Color("#E8803F"), 6)
			_txt(Vector2(bx + 13, h - 74), "!", 30, Color.WHITE)
			draw_circle(Vector2(bx + 22, h - 190), 13, Color("#FFD84F"))
			var d := absf(bx + 22 - 160)
			if d < 95:
				y = maxf(y, 118 * (1.0 - (d / 95.0) * (d / 95.0)))
		var p := Vector2(160, h - 92 - y)              # 主角：一只圆圆的小动物
		var c := Color("#F4B26B")
		for s in [-1, 1]:
			draw_colored_polygon(PackedVector2Array([p + Vector2(s * 26, -14), p + Vector2(s * 21, -42), p + Vector2(s * 5, -25)]), c)
			_r(p.x + s * 12 - 7, p.y + 20 + (6 * sin(t * 18 + s) if y == 0.0 and on else 0.0), 14, 12, Color("#8A5B3C"), 5)
		draw_circle(p, 29, c)
		draw_circle(p + Vector2(10, -4), 4.5, Color("#26201c"))
		draw_circle(p + Vector2(24, -4), 4.5, Color("#26201c"))
		if on:
			_r(18, 16, 210, 46, Color(0, 0, 0, 0.35), 12)
			_txt(Vector2(34, 49), Lang.t("得分  %d") % (int(t * 7) * 10 % 9990), 28, Color.WHITE)
		else:
			_r(w / 2 - 190, 84, 380, 96, Color(0, 0, 0, 0.35), 18)
			_txt(Vector2(w / 2 - 126, 146), Lang.t("毛球快跑"), 60, Color.WHITE)

func _init() -> void:
	size = Vector2i(640, 360)
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_v.size = Vector2(640, 360)
	add_child(_v)

func attach(n: Node3D) -> void:
	(n.find_child("screen*", true, false) as MeshInstance3D).set_surface_override_material(0, Station.screen_material(self))

func _process(dt: float) -> void:
	_tick += dt
	if _tick < 0.05 or not (players > 0 or _v.on):
		return
	_v.on = players > 0
	_v.t += _tick
	_tick = 0.0
	_v.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE
