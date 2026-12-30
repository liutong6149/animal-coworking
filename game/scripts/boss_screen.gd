extends ScreenView
## 老板电脑：招聘入口。飞船上是舰长的总控制台：画一张星图（用户 2026-12-29：飞船上别写“招聘中心”），按 E 打开的还是招聘
func _ready() -> void:
	Pad.watch(_again)                              # 换成手柄：屏幕上的“按 E”换成“按 A”

func _again() -> void:
	queue_redraw()
	if get_viewport() is SubViewport:
		(get_viewport() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE

func _draw() -> void:
	if Plan.scene == "ship":
		_star_map()
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("#F3EFE2"))
	_r(0, 0, size.x, 90, Color("#E8703C"), 0)
	_txt(Vector2(40, 62), Lang.t("招聘中心"), 46, Color.WHITE)
	for i in 3:
		var x := 60.0 + i * 290
		_r(x, 130, 260, 270, Color.WHITE, 18)
		var c := Color(["#F0B777", "#E8803F", "#F2A0A8"][i])
		var at := Vector2(x + 130, 236)
		for s in [-1, 1]:
			draw_circle(at + Vector2(s * 44, -52), 22, c)
		draw_circle(at, 64, c)
		for s in [-1, 1]:
			draw_circle(at + Vector2(s * 24, -6), 8, Color("#26201c"))
		_r(x + 60, 330, 140, 16, Color("#D8D2C2"), 8)
		_r(x + 85, 360, 90, 12, Color("#E6E1D3"), 6)
	_txt(Vector2(60, 478), Lang.t("走近按 %s，或在任何地方按 %s") % [Pad.key("E"), Pad.key("N")], 36, Color("#26324A"))

## 星图：深色底、雷达圈、星星、几条星座连线、一颗带环的行星、虚线航线和飞船的位置
func _star_map() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color("#070B1A"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229                               # 每次画出来都一样
	for i in 260:
		var p := Vector2(rng.randf() * w, rng.randf() * h)
		var r := rng.randf_range(0.6, 2.2)
		draw_circle(p, r, Color(0.75, 0.85, 1.0, rng.randf_range(0.35, 1.0)))
	var c := Vector2(w * 0.56, h * 0.55)
	for k in [70.0, 140.0, 210.0, 280.0]:            # 雷达圈和十字
		draw_arc(c, k, 0.0, TAU, 96, Color("#1F6F8B66"), 1.5, true)
	draw_line(Vector2(c.x - 300, c.y), Vector2(c.x + 300, c.y), Color("#1F6F8B44"), 1.0)
	draw_line(Vector2(c.x, c.y - 300), Vector2(c.x, c.y + 300), Color("#1F6F8B44"), 1.0)
	var stars := [Vector2(0.12, 0.30), Vector2(0.20, 0.22), Vector2(0.27, 0.34), Vector2(0.24, 0.48), Vector2(0.80, 0.20), Vector2(0.88, 0.30), Vector2(0.84, 0.42)]
	for pair in [[0, 1], [1, 2], [2, 3], [4, 5], [5, 6]]:      # 星座连线
		draw_line(stars[pair[0]] * size, stars[pair[1]] * size, Color("#7FD8FF55"), 1.5, true)
	for s in stars:
		draw_circle(s * size, 3.2, Color("#CFF3FF"))
	var planet := Vector2(w * 0.78, h * 0.70)        # 带环的行星
	draw_circle(planet, 46, Color("#E0915A"))
	draw_circle(planet + Vector2(-12, -10), 30, Color("#F1B27E"))
	draw_arc(planet, 74, deg_to_rad(200), deg_to_rad(340), 48, Color("#F5D7A1CC"), 4.0, true)
	var path := [Vector2(w * 0.18, h * 0.80), Vector2(w * 0.36, h * 0.66), c, Vector2(w * 0.66, h * 0.58), planet + Vector2(-58, -24)]
	for i in path.size() - 1:                         # 虚线航线
		var a: Vector2 = path[i]
		var b: Vector2 = path[i + 1]
		var n := int(a.distance_to(b) / 14.0)
		for j in n:
			if j % 2 == 0:
				draw_line(a.lerp(b, float(j) / n), a.lerp(b, float(j + 1) / n), Color("#5EE0C2"), 2.5, true)
	for p in path.slice(0, path.size() - 1):
		draw_circle(p, 5, Color("#5EE0C2"))
	var ship: Vector2 = path[2]                       # 飞船在这里：一个小三角加一圈光
	draw_circle(ship, 14, Color("#5EE0C233"))
	draw_colored_polygon(PackedVector2Array([ship + Vector2(0, -11), ship + Vector2(8, 8), ship + Vector2(-8, 8)]), Color("#E8FFF8"))
	_r(0, 0, w, 64, Color("#0E1A33"), 0)
	_txt(Vector2(28, 44), Lang.t("星图 · 航线"), 32, Color("#7FD8FF"))
	_txt(Vector2(w - 330, 44), "SECTOR 7-G  ·  0.42 c", 24, Color("#5EE0C2"))
