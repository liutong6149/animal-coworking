class_name Paint
extends RefCounted
## 挂画的画面：按位置算出一个种子，画一幅小画贴在画框里。六种画法、几套配色，所以每幅都不一样。
## 想换成真的图：在 res://assets/pictures/ 放 png，有图就从里面挑，不再自己画。
static var _cache := {}
const W := 336
const H := 240
const STYLES := ["blocks", "sunset", "hills", "night", "leaves", "waves"]
const PALETTES := [
	["#F4E9D8", "#E07A5F", "#3D405B", "#81B29A", "#F2CC8F"],
	["#FDF6EC", "#2A9D8F", "#E9C46A", "#F4A261", "#264653"],
	["#F7F3E9", "#7FA3C7", "#E8B4BC", "#5C6B8A", "#F2D7A7"],
	["#EEF2E6", "#6B8F71", "#AAD2BA", "#D9A441", "#2F4858"],
	["#FFF4E6", "#C8553D", "#588B8B", "#FFD5C2", "#28536B"],
	["#F1EDF7", "#8E7DBE", "#F2A9A9", "#9AD1D4", "#4A4E69"],
]

## 一幅画（同一个种子总是同一幅）
static func make(seed_: int) -> Texture2D:
	if _cache.has(seed_):
		return _cache[seed_]
	var own := _own(seed_)
	if own:
		_cache[seed_] = own
		return own
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var pal: Array = PALETTES[rng.randi() % PALETTES.size()].map(func(c): return Color(c))
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	img.fill(pal[0])
	match STYLES[rng.randi() % STYLES.size()]:
		"blocks": _blocks(img, rng, pal)
		"sunset": _sunset(img, rng, pal)
		"hills": _hills(img, rng, pal)
		"night": _night(img, rng, pal)
		"leaves": _leaves(img, rng, pal)
		"waves": _waves(img, rng, pal)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[seed_] = t
	return t

static func _own(seed_: int) -> Texture2D:
	var dir := "res://assets/pictures"
	if not DirAccess.dir_exists_absolute(dir):
		return null
	var list := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.get_extension().to_lower() in ["png", "jpg", "webp"])
	if list.is_empty():
		return null
	return load(dir.path_join(list[absi(seed_) % list.size()])) as Texture2D

## 几块色块，有大有小，像拼贴
static func _blocks(img: Image, rng: RandomNumberGenerator, pal: Array) -> void:
	var cols := [0, rng.randi_range(80, 150), rng.randi_range(170, 250), W]
	var rows := [0, rng.randi_range(60, 120), rng.randi_range(130, 190), H]
	for i in 3:
		for j in 3:
			if rng.randf() < 0.55:
				var r := Rect2i(cols[i] + 6, rows[j] + 6, cols[i + 1] - cols[i] - 12, rows[j + 1] - rows[j] - 12)
				img.fill_rect(r, pal[1 + rng.randi() % 4])
	_disc(img, Vector2(rng.randi_range(60, W - 60), rng.randi_range(50, H - 50)), rng.randi_range(22, 40), pal[1 + rng.randi() % 4])

## 夕阳下的海：渐变的天、太阳、几道波光
static func _sunset(img: Image, rng: RandomNumberGenerator, pal: Array) -> void:
	var horizon := rng.randi_range(130, 160)
	for y in horizon:
		img.fill_rect(Rect2i(0, y, W, 1), pal[2].lerp(pal[3], float(y) / horizon))
	_disc(img, Vector2(rng.randi_range(90, W - 90), horizon - 6), rng.randi_range(26, 40), pal[4].lerp(Color.WHITE, 0.3))
	img.fill_rect(Rect2i(0, horizon, W, H - horizon), pal[1].darkened(0.25))
	for i in 14:
		var y := rng.randi_range(horizon + 4, H - 6)
		var x := rng.randi_range(20, W - 80)
		img.fill_rect(Rect2i(x, y, rng.randi_range(20, 70), 2), pal[4].lerp(Color.WHITE, 0.4))

## 几层远近的山
static func _hills(img: Image, rng: RandomNumberGenerator, pal: Array) -> void:
	for y in H:
		img.fill_rect(Rect2i(0, y, W, 1), pal[0].lerp(pal[3].lightened(0.4), float(y) / H * 0.6))
	if rng.randf() < 0.7:
		_disc(img, Vector2(rng.randi_range(40, W - 40), rng.randi_range(40, 80)), 20, pal[4])
	for k in 3:
		var base := 120 + k * 38
		var amp := rng.randf_range(14, 34)
		var f := rng.randf_range(0.012, 0.03)
		var ph := rng.randf() * TAU
		var c: Color = pal[1 + (k + rng.randi()) % 4].darkened(0.08 * k)
		for x in W:
			var top := int(base - amp * (0.6 * sin(x * f + ph) + 0.4 * sin(x * f * 2.3 + ph * 1.7)))
			img.fill_rect(Rect2i(x, top, 1, H - top), c)

## 夜空：深色底、星星、一弯月亮
static func _night(img: Image, rng: RandomNumberGenerator, pal: Array) -> void:
	var deep: Color = pal[4].darkened(0.45)
	for y in H:
		img.fill_rect(Rect2i(0, y, W, 1), deep.lerp(pal[2].darkened(0.2), float(y) / H))
	for i in 70:
		var s := 1 if rng.randf() < 0.8 else 2
		img.fill_rect(Rect2i(rng.randi_range(0, W - 2), rng.randi_range(0, H - 60), s, s), Color(1, 1, 0.9, rng.randf_range(0.5, 1.0)))
	var m := Vector2(rng.randi_range(60, W - 60), rng.randi_range(40, 90))
	_disc(img, m, 24, Color("#FFF3C4"))
	_disc(img, m + Vector2(10, -6), 22, deep.lerp(pal[2].darkened(0.2), m.y / H))
	var ground: Color = pal[1].darkened(0.6)
	for x in W:
		var top := int(H - 30 - 10 * sin(x * 0.02 + rng.randf() * 0.05))
		img.fill_rect(Rect2i(x, top, 1, H - top), ground)

## 几片大叶子的剪影
static func _leaves(img: Image, rng: RandomNumberGenerator, pal: Array) -> void:
	img.fill(pal[0].lerp(pal[4], 0.25))
	for i in rng.randi_range(4, 7):
		var c := Vector2(rng.randi_range(30, W - 30), rng.randi_range(30, H - 30))
		var a := rng.randf() * TAU
		var L := rng.randf_range(60, 110)
		var col: Color = pal[1 + rng.randi() % 4].darkened(rng.randf_range(0.0, 0.3))
		for t in range(int(L)):
			var p := c + Vector2(cos(a), sin(a)) * (t - L / 2)
			var w := sin(PI * t / L) * L * 0.22
			_disc(img, p, w, col)
		for t in range(int(L)):
			var q := c + Vector2(cos(a), sin(a)) * (t - L / 2)
			img.fill_rect(Rect2i(int(q.x), int(q.y), 2, 2), col.lightened(0.35))

## 一道道彩色的波浪线
static func _waves(img: Image, rng: RandomNumberGenerator, pal: Array) -> void:
	var n := rng.randi_range(5, 9)
	var amp := rng.randf_range(8, 22)
	var f := rng.randf_range(0.02, 0.05)
	for k in n:
		var y0 := 20 + k * (H - 40) / n
		var c: Color = pal[1 + k % 4]
		var ph := k * 0.6 + rng.randf()
		for x in W:
			var y := int(y0 + amp * sin(x * f + ph))
			img.fill_rect(Rect2i(x, y, 1, 9), c)

static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	var x0 := maxi(0, int(c.x - r))
	var x1 := mini(W - 1, int(c.x + r))
	for x in range(x0, x1 + 1):
		var h := sqrt(maxf(0.0, r * r - (x - c.x) * (x - c.x)))
		var y0 := maxi(0, int(c.y - h))
		var y1 := mini(H - 1, int(c.y + h))
		if y1 >= y0:
			img.fill_rect(Rect2i(x, y0, 1, y1 - y0 + 1), col)
