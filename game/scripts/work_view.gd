class_name WorkView
extends ScreenView
## 界面里的一格画面：放一样成果的某一页；没有成果时放员工的显示器（now）。
var w: Dictionary = {}
var now: Texture2D
var px := 2048
var zoom := 1.0                    ## 放大看：倍数，和画面左上角挪到了哪里
var off := Vector2.ZERO
const MAX_ZOOM := 6.0

func put(work: Dictionary, at: int, live: Texture2D = null) -> void:
	if work.get("file", "") != w.get("file", ""):  # 换了一样东西：回到整页
		zoom = 1.0
		off = Vector2.ZERO
	w = work
	page = at
	now = live
	queue_redraw()

## 以 c 点为中心放大 k 倍（k < 1 是缩小），最小就是整页
func zoom_at(c: Vector2, k: float) -> void:
	var z := clampf(zoom * k, 1.0, MAX_ZOOM)
	var p := (c - off) / zoom
	off = c - p * z
	zoom = z
	_keep_in()

func drag(d: Vector2) -> void:
	off += d
	_keep_in()

func fit() -> void:
	zoom = 1.0
	off = Vector2.ZERO
	queue_redraw()

func _keep_in() -> void:
	off = off.clamp(size - size * zoom, Vector2.ZERO)
	queue_redraw()

func _draw() -> void:
	if zoom > 1.0:
		draw_set_transform(off, 0.0, Vector2(zoom, zoom))
	if not w.is_empty():
		_work(Rect2(Vector2.ZERO, size), w, page, px)
	elif now:
		var s := now.get_size() * minf(size.x / now.get_width(), size.y / now.get_height())
		draw_texture_rect(now, Rect2((size - s) / 2, s), false)

func _process(_dt: float) -> void:
	if wants and is_visible_in_tree():
		queue_redraw()
