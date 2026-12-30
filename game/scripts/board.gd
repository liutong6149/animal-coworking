class_name Board
extends SubViewport
## 墙上的公司看板：全部是真实数据，人员或状态一变就重画。
var staff: Dictionary = {}
var mode := ""
var budgets: Dictionary = {}       ## 额度用完的那家：员工卡上写回家了、几点来上班
var screens: Array = []            ## 挂着看板的屏幕（按 E 打开看板时用来判断是不是对着它）
var title := "公司看板"            ## 看板上的大标题；户型写 board_name 就换（星际战舰是“飞船状态”，room.gd 的 build 里设）
var _v := BoardView.new()

class BoardView extends ScreenView:
	var b: Board
	var tall := false              ## 按 E 打开的那份：卡片不挤，人多了往下排，靠滚动看
	var hot := ""                  ## 鼠标停在哪一位上
	const TOP := 140.0
	const GAP := 14.0

	## 每位的卡片放在哪：[[编号, Rect2], …]，和墙上那份排法一样
	func cards() -> Array:
		var n := maxi(1, b.staff.size())
		var cols := 1 if n <= 5 else (2 if n <= 12 else 3)
		var rows := ceili(n / float(cols))
		var h := 150.0 if tall else minf(150.0, 740.0 / rows - GAP)
		var cw := (size.x - 100) / cols
		var out := []
		var i := 0
		for id in b.staff:
			out.append([id, Rect2(50 + (i / rows) * cw, TOP + (i % rows) * (h + GAP), cw - 14, h)])
			i += 1
		return out

	## 打开的那份要多高才放得下
	func needed() -> float:
		var n := maxi(1, b.staff.size())
		var cols := 1 if n <= 5 else (2 if n <= 12 else 3)
		return TOP + ceili(n / float(cols)) * (150.0 + GAP) + 40.0

	func at(p: Vector2) -> String:
		for c in cards():
			if (c[1] as Rect2).has_point(p):
				return c[0]
		return ""

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#16213A"))
		_txt(Vector2(60, 100), Lang.t(b.title), 60, Color.WHITE)
		_txt(Vector2(size.x - 330, 96), b.mode, 38, Color("#9fb0cf"))
		var asking := b.staff.values().filter(func(s): return Board.asks(s)).size()
		if asking:                                     # 有人举手：标题旁边说一声
			_txt(Vector2(380, 96), Lang.t("✋ %d 位在等你点头") % asking, 40, Color("#FFB224"))
		for c in cards():
			var s: Dictionary = b.staff[c[0]]
			var r: Rect2 = c[1]
			var x := r.position.x
			var yy := r.position.y
			var h := r.size.y
			var cw := r.size.x + 14
			if tall and c[0] == hot:
				_r(x - 4, yy - 4, cw - 6, h + 8, Color(1, 1, 1, 0.35), 22)
			var here: bool = s.get("presence", "here") == "here"
			var kind: String = s.get("kind", "idle") if here else "idle"
			var tint := Color(ScreenView.TINT.get(kind, "#6E7F9E"))
			var k := h / 150.0
			var ask := Board.asks(s)
			_r(x, yy, cw - 14, h, Color(1.0, 0.7, 0.14, 0.22) if ask else Color(1, 1, 1, 0.07), 18)
			_r(x, yy, 12, h, tint, 6)
			var rest: bool = here and not s.get("status") in ["working", "waiting"] and Hud.out(b.budgets.get(Hud.purse(s), {}))
			if rest:
				tint = Color("#8C7FD9")
			var shown_off: bool = Hud.offsite(s) and not ask and not s.get("status", "") in ["done", "error"]      # 不在楼里的：交付了、出错了、举手照常标出来（看过才消），只有干活的细节换成“远程工作”（用户 2026-12-29）
			var tag: String = (Lang.t("远程工作") if Hud.busy_off(s) else Lang.t("下班了")) if shown_off else Lang.t("额度用完") if rest else Lang.t(ScreenView.NAMES.get(kind, kind))
			var ts := int(34 * maxf(k, 0.62))
			var w := _w(tag, ts) + 44
			_r(x + cw - w - 34, yy + h / 2 - ts * 0.95, w, ts * 1.9, tint, 30)
			_txt(Vector2(x + cw - w - 12, yy + h / 2 + ts * 0.36), tag, ts, Color("#16213A"))
			_txt(Vector2(x + 40, yy + 64 * k), "%s  %s" % [s["name"], Hud.post(s)], int(44 * maxf(k, 0.6)), Color.WHITE, cw - w - 90)
			if rest:
				var u = b.budgets[Hud.purse(s)].get("until")
				_txt(Vector2(x + 40, yy + 118 * k), Lang.t("🏠 额度用完回家了") + (Lang.t("，%s 来上班") % Hud.when(float(u)) if u else Lang.t("，额度恢复了再来")), int(32 * maxf(k, 0.6)), Color("#C9C0F5"), cw - w - 90)
			elif ask:                                  # 想做什么，写在第二行
				_txt(Vector2(x + 40, yy + 118 * k), "✋ " + String(s.get("label", Lang.t("想做一件事，等你答复"))), int(32 * maxf(k, 0.6)), Color("#FFD27A"), cw - w - 90)
			else:
				_txt(Vector2(x + 40, yy + 118 * k), s["task"] if s.get("task") else Lang.t("没有任务"), int(32 * maxf(k, 0.6)), Color("#9fb0cf"), cw - w - 90)
		if b.staff.is_empty():
			_txt(Vector2(60, 220), Lang.t("还没有员工"), 40, Color("#9fb0cf"))

## 在举手等老板答复
static func asks(s: Dictionary) -> bool:
	return s.get("presence", "here") == "here" and (s.get("status") == "waiting" or s.get("kind") == "waiting")

func _init() -> void:
	size = Vector2i(1600, 900)
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_v.b = self
	_v.size = Vector2(1600, 900)
	add_child(_v)

func attach(n: Node3D) -> void:
	var m := n.find_child("screen*", true, false) as MeshInstance3D
	m.set_surface_override_material(0, Station.screen_material(self))
	screens = screens.filter(func(x): return is_instance_valid(x)) + [m]

## 屏幕中心在哪；房子重盖后拆掉的不算
func spots() -> Array:
	screens = screens.filter(func(x): return is_instance_valid(x) and x.is_inside_tree())
	return screens.map(func(m: MeshInstance3D): return m.global_transform * m.get_aabb().get_center())

## 视线（从 eye 朝 dir）在 reach 米内碰到哪块屏幕（边上留一点余量）。走得很近时屏幕中心偏出视线中央也算（用户 2026-12-30）
func looked_at(eye: Vector3, dir: Vector3, reach: float) -> bool:
	spots()
	for m: MeshInstance3D in screens:
		var inv := m.global_transform.affine_inverse()
		var hit: Variant = m.get_aabb().grow(0.1).intersects_ray(inv * eye, inv.basis * dir)
		if hit != null and (m.global_transform * (hit as Vector3)).distance_to(eye) < reach:
			return true
	return false

func refresh() -> void:
	_v.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE
