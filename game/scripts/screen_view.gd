class_name ScreenView
extends Control
## 显示器画面。图片直接整屏显示；其他工作用图形表达，能用真实内容的地方就用真实内容，
## 没有真实内容、纯粹示意的画面右上角会标"示意"。
var e: Dictionary = {}
var color := Color("#F0733F")
var t := randf() * 20.0
static var FONT := new_font()
static var MONO := _new_mono()
var font := FONT
var mono := MONO
var detail := true                 ## 近看才显示真实文字；远看只画个大概
var live_art: Texture2D            ## 正在画的图（由 Station 更新）
var work: Dictionary = {}          ## 轮到显示的成果；空着就显示现在在做的事
var page := 0
var index := 0                     ## 这是第几样、一共几样
var count := 0
var pinned := false                ## 老板翻到这里的，照放
var side := false                  ## 副屏
var wants := false                 ## 画面还没准备好，过一会儿要重画
const PX := 1024
const BG := Color("#111A2C")
const SOFT := Color(1, 1, 1, 0.13)
const NAMES := {"idle": "空闲", "think": "思考中", "read": "阅读", "search": "检索", "code": "写代码", "write": "写文档", "draw": "画图", "run": "运行", "plan": "列计划", "delegate": "派活", "waiting": "需要你", "done": "已交付", "error": "出错了", "bg": "等结果"}
const TINT := {"idle": "#6E7F9E", "think": "#B79CF0", "read": "#6FC3E8", "search": "#5AD1B5", "code": "#7DB8FF", "write": "#F4C95D", "draw": "#F58FB0", "run": "#79D96B", "plan": "#F29CB7", "delegate": "#F29C6B", "waiting": "#FFB224", "done": "#5CCB7A", "error": "#F0665E", "bg": "#8FB3D9"}
const H := 356.0                   ## 图形区高度

static func new_font() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Hiragino Sans GB"])      # 后两个是 Mac 自带的中文字体
	f.font_weight = 600
	return f

static func _new_mono() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Microsoft YaHei UI", "Menlo", "PingFang SC"])      # Mac：Menlo 等宽，中文落到苹方
	f.font_weight = 500
	return f

func _init() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _r(x: float, y: float, w: float, h: float, c: Color, rad := 8.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(minf(rad, minf(w, h) / 2)))
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(x, y, w, h))

func _txt(p: Vector2, s: String, sz: int, c: Color, w := -1.0, f: Font = font) -> void:
	draw_string(f, p, _fit(s.replace("\n", " ").replace("\t", "  "), sz, w, f) if w > 0 else s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)

func _w(s: String, sz: int, f: Font = font) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x

func _fit(s: String, sz: int, w: float, f: Font = font) -> String:
	s = s.left(160)
	if _w(s, sz, f) <= w:
		return s
	while s.length() > 1 and _w(s + "…", sz, f) > w:
		s = s.left(-1)
	return s + "…"

## 按宽度折行（中文逐字、英文尽量整词）
func _wrap(s: String, sz: int, w: float, max_lines: int) -> Array[String]:
	var out: Array[String] = []
	for para in s.left(1200).split("\n"):
		var cur := ""
		for ch in para.strip_edges(false):
			if _w(cur + ch, sz) > w:
				var sp := cur.rfind(" ")
				if ch != " " and ch.unicode_at(0) < 128 and sp > cur.length() * 0.5:
					out.append(cur.left(sp))
					cur = cur.substr(sp + 1) + ch
				else:
					out.append(cur)
					cur = ch.strip_edges()
			else:
				cur += ch
			if out.size() >= max_lines:
				out[-1] = out[-1] + "…"
				return out
		if cur.strip_edges():
			out.append(cur)
		if out.size() >= max_lines:
			return out.slice(0, max_lines)
	return out

## 现在这件事有没有真实内容可看
func _live(kind: String) -> bool:
	match kind:
		"code", "write", "run", "think":
			return e.get("body", "") != ""
		"read":
			return e.get("output", "") != ""
		"delegate":
			return not (e.get("subs", []) as Array).is_empty()
		"draw":
			return live_art != null
	return kind in ["waiting", "error", "bg"]

## 现在该放成果，还是放正在做的事
func showing_work() -> bool:
	return not work.is_empty() and (pinned or side or not _live(e.get("kind", "idle")))

func _draw() -> void:
	var kind: String = e.get("kind", "idle")
	wants = false
	if showing_work():
		_work(Rect2(Vector2.ZERO, size), work, page, PX)
		_captions(kind)
		return
	if kind == "draw" and live_art:
		_picture(live_art, Lang.t("正在画 · ") + String(e.get("file", "")).get_file(), kind)
		return
	var view := kind
	# 写完一段后又在想：继续留着刚写的内容
	if kind == "think" and e.get("body", "") != "":
		if live_art and String(e.get("file", "")).get_extension().to_lower() == "svg":
			_picture(live_art, Lang.t("思考中 · ") + String(e["file"]).get_file(), kind)
			return
		view = "write" if String(e.get("file", "")).get_extension().to_lower() in ["md", "tex", "txt", "html"] else "code"
	var says: bool = view == "think" and e.get("say", "") != ""
	var solid: bool = says or view in ["done", "idle", "error", "waiting", "bg"] or (view in ["code", "write", "run"] and e.get("body", "") != "") or (view == "read" and e.get("output", "") != "") or view == "delegate" and not (e.get("subs", []) as Array).is_empty()
	var real := solid and (detail or says or view in ["done", "idle", "error", "waiting", "delegate", "bg"])
	var tint := Color(TINT.get(kind, "#6E7F9E"))
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	draw_set_transform(Vector2(0, 58))
	if not real:
		call("_d_" + view) if has_method("_d_" + view) else _d_think()
	elif view == "code" and e.get("body", "") != "":
		_real_code()
	elif view == "write" and e.get("body", "") != "":
		_real_page(e["body"], true)
	elif view == "run" and e.get("body", "") != "":
		_real_run()
	elif view == "read" and e.get("output", "") != "":
		_real_page(e["output"], false)
	else:
		call("_d_" + view) if has_method("_d_" + view) else _d_think()
	draw_set_transform(Vector2.ZERO)
	_r(0, 0, size.x, 58, tint.darkened(0.15), 0)
	_txt(Vector2(26, 42), Lang.t(NAMES.get(kind, kind)), 34, Color.WHITE)
	var f: String = String(e.get("file", "")).get_file()
	if real and f and view in ["code", "write", "read"]:
		_txt(Vector2(200, 41), f, 28, Color(1, 1, 1, 0.9), size.x - 240)
	elif not real and detail:
		_txt(Vector2(size.x - 100, 40), Lang.t("示意"), 24, Color(1, 1, 1, 0.65))
	_strip()

func _strip() -> void:
	var y := size.y - 122
	_r(0, y, size.x, 122, Color("#F3EFE2"), 0)
	_r(0, y, 12, 122, color, 0)
	var task: String = e.get("task", "")
	if task and e.get("by", ""):
		task = Lang.t("%s派的：%s") % [e["by"], task]
	var label: String = e.get("label", "")
	_txt(Vector2(36, y + 50), task if task else Lang.t("等待任务"), 36, Color("#26324A"), size.x - 70)
	_txt(Vector2(36, y + 98), label if label else " · ".join([e.get("name", ""), Hud.post(e)].filter(func(x): return x != "")), 28, Color("#6B7488"), size.x - 70)

func _pill(right: bool, cap: String, dot := Color.TRANSPARENT) -> void:
	cap = _fit(cap, 26, 520 if not right else 360)
	var pad := 58 if dot.a > 0 else 22
	var w := _w(cap, 26) + pad + 22
	var x := size.x - w - 16 if right else 16.0
	_r(x, size.y - 60, w, 44, Color(0.07, 0.10, 0.17, 0.82), 22)
	if dot.a > 0:
		draw_circle(Vector2(x + 26, size.y - 38), 8, dot)
	_txt(Vector2(x + pad - (16 if dot.a > 0 else 0), size.y - 28), cap, 26, Color.WHITE)

func _picture(tex: Texture2D, cap: String, kind: String) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#FBFAF6"))
	_contain(tex, Rect2(Vector2.ZERO, size))
	_pill(false, cap, Color(TINT.get(kind, "#6E7F9E")))

# ---- 成果：图片、文件的样子。960×537 是一整页，别的大小按比例缩放
func _contain(tex: Texture2D, r: Rect2) -> void:
	var s := tex.get_size() * minf(r.size.x / tex.get_width(), r.size.y / tex.get_height())
	draw_texture_rect(tex, Rect2(r.position + (r.size - s) / 2, s), false)

func _captions(kind: String) -> void:
	var tint := Color(TINT.get(kind, "#6E7F9E"))
	if not side:
		var now: String = {"idle": Lang.t("以前做的"), "done": Lang.t("已交付") if work.get("task", "") == e.get("task", "") else Lang.t("以前做的")}.get(kind, "")
		if now == "":
			now = String(e.get("label", ""))
			now = now if now else Lang.t(NAMES.get(kind, kind))
		_pill(false, now, tint)
	var more := "  %d / %d" % [index + 1, count] if count > 1 else ""
	_pill(true, _fit(String(work["name"]), 26, 330 - _w(more, 26)) + more)

func _work(r: Rect2, w: Dictionary, at: int, px: int) -> void:
	wants = false
	draw_rect(r, BG)
	var k := minf(r.size.x / 960.0, r.size.y / 537.0)
	var o := r.position + (r.size - Vector2(960, 537) * k) / 2
	if Works.readable(w):
		if k < 0.2:
			_tiny(r)
		elif Works.is_table(w):
			_table(o, k, w, at)
		elif Works.is_code(w):
			_code(o, k, w, at)
		else:
			_paper(o, k, w, at)
		return
	var a := Works.tex(w, at, px)
	if a and Works.spread(w):
		var b := Works.tex(w, at + 1, px) if at + 1 < Works.total(w) else null
		wants = b == null and at + 1 < Works.total(w) and Works.waiting(w, at + 1, px)
		var gap := 8.0 * k
		var s := a.get_size() * minf((r.size.x - gap) / 2 / a.get_width(), r.size.y / a.get_height())
		var x := r.position.x + (r.size.x - s.x * 2 - gap) / 2
		var y := r.position.y + (r.size.y - s.y) / 2
		draw_texture_rect(a, Rect2(Vector2(x, y), s), false)
		if b:
			draw_texture_rect(b, Rect2(Vector2(x + s.x + gap, y), s), false)
		return
	if a:
		_contain(a, r)
		return
	wants = Works.waiting(w, at, px)
	_r(o.x + 380 * k, o.y + 110 * k, 200 * k, 250 * k, Color("#FAF8F1"), 10 * k)
	var ext := String(w["file"]).get_extension().to_upper()
	if k > 0.2:
		_txt(o + Vector2(480, 250) * k - Vector2(_w(ext, int(44 * k)) / 2, 0), ext, int(44 * k), Color("#7A859C"))
		var note := Lang.t("正在打开…") if wants else Lang.t("这种文件要在文件夹里打开看")
		_txt(o + Vector2(480, 420) * k - Vector2(_w(note, int(26 * k)) / 2, 0), note, int(26 * k), Color(1, 1, 1, 0.65))

func _tiny(r: Rect2) -> void:
	var p := Rect2(r.position + r.size * Vector2(0.28, 0.08), r.size * Vector2(0.44, 0.84))
	_r(p.position.x, p.position.y, p.size.x, p.size.y, Color("#FAF8F1"), 3)
	for i in 6:
		_r(p.position.x + 5, p.position.y + 7 + i * (p.size.y - 10) / 6, (p.size.x - 10) * (0.6 if i in [0, 5] else 1.0), 3, Color("#AEB6C6"), 1)

func _part(w: Dictionary, at: int) -> Array:
	var n := Works.per_page(w)
	return Works.lines(w).slice(at * n, (at + 1) * n)

func _paper(o: Vector2, k: float, w: Dictionary, at: int) -> void:
	_r(o.x + 150 * k, o.y + 14 * k, 660 * k, 509 * k, Color("#FAF8F1"), 8 * k)
	var ls := _part(w, at)
	for i in ls.size():
		var y := (60 + i * 31) * k
		var s: String = ls[i][1]
		match ls[i][0]:
			"head": _txt(o + Vector2(194 * k, y), s, int(27 * k), Color("#26324A"), 575 * k)
			"mono":
				_r(o.x + 186 * k, o.y + y - 23 * k, 590 * k, 31 * k, Color("#ECE8DB"), 0)
				_txt(o + Vector2(194 * k, y), s, int(19 * k), Color("#3C4A68"), 575 * k, mono)
			"next": _txt(o + Vector2(216 * k, y), s, int(23 * k), Color("#4B566D"))
			"more": _txt(o + Vector2(194 * k, y), s, int(21 * k), Color("#9AA3B5"))
			_: _txt(o + Vector2(194 * k, y), s, int(23 * k), Color("#4B566D"))

func _code(o: Vector2, k: float, w: Dictionary, at: int) -> void:
	var ls := _part(w, at)
	for i in ls.size():
		var y := (38 + i * 28) * k
		_txt(o + Vector2(20 * k, y), str(at * Works.per_page(w) + i + 1), int(20 * k), Color(1, 1, 1, 0.28), -1, mono)
		_txt(o + Vector2(84 * k, y), ls[i][1], int(21 * k), _code_color(ls[i][1]), 850 * k, mono)

func _table(o: Vector2, k: float, w: Dictionary, at: int) -> void:
	var cut := "\t" if String(w["file"]).get_extension().to_lower() == "tsv" else ","
	var ls := _part(w, at)
	var n := 1
	for l in ls:
		n = clampi(String(l[1]).count(cut) + 1, n, 7)
	var cw := 900.0 / n
	for i in ls.size():
		var y := 20.0 + i * 35
		var head := i == 0 and at == 0
		_r(o.x + 30 * k, o.y + y * k, 900 * k, 33 * k, Color("#3C4A68") if head else Color("#FAF8F1" if i % 2 else "#EFEBDF"), 0)
		var cells := String(ls[i][1]).split(cut)
		for j in mini(n, cells.size()):
			_txt(o + Vector2(44 + j * cw, y + 25) * k, cells[j].strip_edges().trim_prefix("\"").trim_suffix("\""), int(21 * k), Color.WHITE if head else Color("#26324A"), (cw - 20) * k)

# ---- 真实内容
func _lines(s: String, n: int) -> PackedStringArray:
	var a := s.replace("\r", "").split("\n")
	while a.size() > 1 and a[-1].strip_edges() == "":
		a.remove_at(a.size() - 1)
	return a.slice(maxi(0, a.size() - n))

func _code_color(s: String) -> Color:
	var st := s.strip_edges()
	if st.begins_with("#") or st.begins_with("//") or st.begins_with("%"):
		return Color("#7F92B5")
	if st.get_slice(" ", 0) in ["def", "class", "import", "from", "function", "const", "let", "export", "func", "var", "return", "if", "for", "while", "else:", "with"]:
		return Color("#7DB8FF")
	return Color("#F4C95D") if st.contains("\"") or st.contains("'") else Color("#DCE6F8")

func _real_code() -> void:
	var all := String(e["body"]).count("\n") + 1
	var ls := _lines(e["body"], 11)
	var first := maxi(1, all - ls.size() + 1)
	for i in ls.size():
		var y := 34.0 + i * 30
		_txt(Vector2(22, y), str(first + i), 22, Color(1, 1, 1, 0.28), -1, mono)
		_txt(Vector2(80, y), ls[i], 24, _code_color(ls[i]), size.x - 110, mono)
	if fmod(t, 0.8) < 0.45 and e.get("kind") == "code":
		var last := _fit(ls[-1].replace("\t", "  "), 24, size.x - 110, mono)
		_r(84 + _w(last, 24, mono), 12 + (ls.size() - 1) * 30, 12, 27, Color(1, 1, 1, 0.9), 1)

func _real_page(s: String, tail: bool) -> void:
	_r(150, 16, size.x - 300, H + 20, Color("#FAF8F1"), 8)
	var ls := _wrap(s if not tail else "\n".join(_lines(s, 12)), 25, size.x - 380, 40)
	ls = ls.slice(maxi(0, ls.size() - 9)) if tail else ls.slice(0, 9)
	for i in ls.size():
		var head := ls[i].begins_with("#")
		_txt(Vector2(190, 58 + i * 35), ls[i].lstrip("# ") if head else ls[i], 28 if head else 25, Color("#26324A") if head else Color("#4B566D"), size.x - 370)
	if tail and not ls.is_empty() and e.get("kind") == "write":
		var p := Vector2(194 + minf(_w(ls[-1], 25), size.x - 380), 52 + (ls.size() - 1) * 35)
		draw_line(p, p + Vector2(26, -36), Color("#F0733F"), 9, true)

func _real_run() -> void:
	_txt(Vector2(28, 44), "> " + String(e["body"]), 26, Color("#79D96B"), size.x - 60, mono)
	var out: String = e.get("output", "")
	if out == "":
		var w := size.x - 120
		_r(60, 190, w, 22, SOFT, 11)
		_r(60 + (w - 220) * (0.5 + 0.5 * sin(t * 2.2)), 190, 220, 22, Color("#79D96B"), 11)
		return
	var ls := _lines(out, 9)
	for i in ls.size():
		_txt(Vector2(28, 84 + i * 31), ls[i], 24, Color("#C7D4EC"), size.x - 60, mono)

# ---- 状态与示意图形
func _d_idle() -> void:
	if e.get("result", "") != "":              # 闲着时留着上次的汇报
		_report(Lang.t("上次的汇报"))
		return
	var c := Vector2(size.x / 2 + 200 * sin(t * 0.23), 170 + 60 * sin(t * 0.31))
	var paw := Color("#8FA6CF")
	draw_circle(c + Vector2(0, 20), 40, paw)
	for i in 4:
		draw_circle(c + Vector2(-54 + i * 36, -34 if i in [1, 2] else -12), 17, paw)

func _d_done() -> void:
	seed(5)
	for i in 26:
		var x := float(randi() % 960)
		var y := fmod(float(randi() % 340) + t * (60 + randi() % 60), 340)
		_r(x, y, 14, 9, Color([Color("#F4C95D"), Color("#F0733F"), Color("#7DB8FF"), Color("#F29CB7")][i % 4], 0.55), 2)
	_report(Lang.t("汇报"))

func _report(cap: String) -> void:
	_r(40, 30, size.x - 80, H - 30, Color("#FAF8F1"), 16)
	draw_circle(Vector2(104, 92), 36, Color("#5CCB7A"))
	draw_polyline(PackedVector2Array([Vector2(88, 93), Vector2(100, 105), Vector2(122, 80)]), Color.WHITE, 9, true)
	_txt(Vector2(160, 105), cap, 36, Color("#26324A"), size.x - 230)
	var ls := _wrap(String(e.get("result", "")).replace("**", "").replace("`", ""), 27, size.x - 160, 5)
	for i in ls.size():
		_txt(Vector2(76, 176 + i * 38), ls[i], 27, Color("#4B566D"))

func _d_error() -> void:
	draw_circle(Vector2(130, 130), 70, Color("#F0665E"))
	draw_line(Vector2(102, 102), Vector2(158, 158), Color.WHITE, 16, true)
	draw_line(Vector2(158, 102), Vector2(102, 158), Color.WHITE, 16, true)
	var ls := _wrap(String(e.get("result", "")), 27, size.x - 300, 7)
	for i in ls.size():
		_txt(Vector2(240, 90 + i * 38), ls[i], 27, Color("#F6C9C5"))

func _d_waiting() -> void:
	var k := 0.5 + 0.5 * sin(t * 4)
	draw_circle(Vector2(480, 175), 120 + 12 * k, Color(1, 0.7, 0.14, 0.25))
	draw_circle(Vector2(480, 175), 96, Color("#FFB224"))
	_r(466, 110, 28, 84, Color.WHITE, 14)
	draw_circle(Vector2(480, 226), 17, Color.WHITE)

## 在等结果（后台在跑测试、训练）：一个慢慢翻转的沙漏，旁边写着在等哪几件
func _d_bg() -> void:
	var c := Vector2(230, 175)
	var turn := fmod(t, 6.0)
	var a := 0.0 if turn < 5.2 else (turn - 5.2) / 0.8 * PI      # 五秒多翻一次
	var sand := clampf(fmod(t, 6.0) / 5.2, 0.0, 1.0)
	draw_set_transform(Vector2(0, 58) + c, a)
	var ink := Color("#8FB3D9")
	draw_colored_polygon(PackedVector2Array([Vector2(-56, -86), Vector2(56, -86), Vector2(6, -4), Vector2(-6, -4)]), Color(ink, 0.25))
	draw_colored_polygon(PackedVector2Array([Vector2(-6, 4), Vector2(6, 4), Vector2(56, 86), Vector2(-56, 86)]), Color(ink, 0.25))
	var top := 76.0 * (1.0 - sand)                              # 上面的沙越来越少，下面越来越多
	draw_colored_polygon(PackedVector2Array([Vector2(-top * 0.62, -4 - top), Vector2(top * 0.62, -4 - top), Vector2(5, -6), Vector2(-5, -6)]), Color("#F4C95D"))
	var low := 76.0 * sand
	draw_colored_polygon(PackedVector2Array([Vector2(-52, 84), Vector2(52, 84), Vector2(52 - low * 0.55, 84 - low), Vector2(-52 + low * 0.55, 84 - low)]), Color("#F4C95D"))
	_r(-70, -98, 140, 12, Color("#C9D6EA"), 6)
	_r(-70, 86, 140, 12, Color("#C9D6EA"), 6)
	draw_set_transform(Vector2(0, 58))
	var lines := String(e.get("body", "")).split("\n", false)
	if lines.is_empty():
		lines = [String(e.get("label", "")).trim_prefix(Lang.t("在等结果："))]
	_txt(Vector2(380, 110), Lang.t("这一轮说完了，在等："), 30, Color("#C9D6EA"), size.x - 420)
	for i in mini(lines.size(), 4):
		_txt(Vector2(380, 160 + i * 44), "· " + lines[i], 28, Color.WHITE, size.x - 420)

func _d_draw() -> void:
	_r(250, 24, 460, H - 20, Color("#FBFAF6"), 8)
	seed(9)
	var n := int(t * 1.5) % 7
	for i in n:
		draw_circle(Vector2(320 + randi() % 320, 80 + randi() % 230), 22 + randi() % 38, Color([Color("#F58FB0"), Color("#F4C95D"), Color("#7DB8FF"), Color("#79D96B")][i % 4], 0.85))
	var p := Vector2(480 + 150 * sin(t * 2.1), 200 + 80 * sin(t * 3.3))
	draw_line(p, p + Vector2(70, -90), Color("#8A6447"), 14, true)
	draw_circle(p, 13, Color("#F0733F"))

func _d_code() -> void:
	seed(7)
	_r(24, 20, 170, 305, SOFT)
	for i in 8:
		_r(44 + (20 if i % 3 else 0), 44 + i * 33, 80 + randi() % 40, 12, Color(1, 1, 1, 0.25))
	var pal := [Color("#7DB8FF"), Color("#F4C95D"), Color("#B79CF0"), Color("#79D96B"), Color("#E4E9F5")]
	var n := int(t * 1.6) % 11 + 1
	for i in mini(n, 10):
		var x := 250.0 + 34 * ((i * 5) % 3)
		for k in 2 + randi() % 3:
			var w := 50.0 + randi() % 130
			_r(x, 30 + i * 29, w if i < n - 1 else w * fmod(t * 1.6, 1.0), 15, pal[randi() % 5])
			x += w + 14

func _page(x: float, y: float, w: float, h: float, lines: int, hl := -1) -> void:
	_r(x, y, w, h, Color("#FAF8F1"), 6)
	_r(x + 24, y + 22, w * 0.55, 16, Color("#3C4A68"), 4)
	for i in lines:
		var ly := y + 58 + i * 22
		if i == hl:
			_r(x + 16, ly - 6, w - 32, 22, Color("#FFE08A"), 4)
		_r(x + 24, ly, (w - 48) * (0.62 if i % 5 == 4 else 1.0), 9, Color("#AEB6C6"), 4)

func _d_read() -> void:
	_page(130, 18, 320, 330, 12, int(t * 1.2) % 12)
	_page(500, 18, 320, 330, 12)

func _d_write() -> void:
	var n := int(t * 1.4) % 12
	_page(300, 18, 360, 330, n)
	var p := Vector2(330 + 280 * fmod(t * 1.4, 1.0), 76 + 22 * n + 4)
	draw_line(p, p + Vector2(34, -48), Color("#F0733F"), 10, true)

func _d_search() -> void:
	seed(3)
	var pts: Array[Vector2] = []
	for i in 15:
		pts.append(Vector2(90 + (i % 5) * 195 + randi() % 60 - 30, 60 + (i / 5) * 110 + randi() % 50 - 25))
	for i in 15:
		for j in range(i + 1, 15):
			if pts[i].distance_to(pts[j]) < 190:
				draw_line(pts[i], pts[j], SOFT, 3, true)
	var at := int(t * 0.9)
	for i in 15:
		var hot := (i * 7 + 3) % 15 <= at % 15
		draw_circle(pts[i], 17 if hot else 12, Color("#5AD1B5") if hot else Color("#51648A"))
	var a := pts[(at * 4) % 15]
	var c := a.lerp(pts[((at + 1) * 4) % 15], smoothstep(0.5, 1.0, fmod(t * 0.9, 1.0)))
	draw_arc(c, 46, 0, TAU, 48, Color.WHITE, 9, true)
	draw_line(c + Vector2(33, 33), c + Vector2(72, 72), Color.WHITE, 14, true)

func _d_run() -> void:
	_r(60, 170, size.x - 120, 26, SOFT, 13)
	_r(60, 170, (size.x - 120) * fmod(t * 0.25, 1.0), 26, Color("#79D96B"), 13)

func _d_plan() -> void:
	for i in 5:
		var on := i < int(t * 0.8) % 6
		_r(180, 28 + i * 62, 40, 40, Color("#F29CB7") if on else SOFT)
		if on:
			draw_polyline(PackedVector2Array([Vector2(189, 48 + i * 62), Vector2(198, 58 + i * 62), Vector2(212, 38 + i * 62)]), Color.WHITE, 6, true)
		_r(250, 40 + i * 62, 460 - (i * 83) % 190, 16, Color(1, 1, 1, 0.75 if on else 0.3))

func _d_delegate() -> void:
	var subs: Array = e.get("subs", [])
	var top := Vector2(480, 64)
	var n := maxi(1, subs.size())
	for i in n:
		var p := Vector2(480 + (i - (n - 1) / 2.0) * minf(260.0, 820.0 / n), 230)
		var done: bool = i < subs.size() and subs[i].get("status") == "done"
		draw_line(top, p, SOFT, 6, true)
		if not done:
			draw_circle(top.lerp(p, fmod(t * 0.7 + i * 0.3, 1.0)), 9, Color.WHITE)
		draw_circle(p, 38, Color("#5CCB7A") if done else Color("#F29C6B"))
		if i < subs.size():
			var s := _fit(subs[i].get("title", ""), 23, minf(240.0, 800.0 / n))
			_txt(Vector2(p.x - _w(s, 23) / 2, 306), s, 23, Color(1, 1, 1, 0.8))
	draw_circle(top, 46, Color("#FFD0B0"))

## 想事情时：说过打算怎么做就放那句话，没说过就只有三个点
func _d_think() -> void:
	var say: String = e.get("say", "")
	if say:
		var rows := _wrap(say.replace("**", "").replace("`", ""), 40, size.x - 150, 4)
		_r(48, 26, 8, rows.size() * 58 - 8, Color("#B79CF0"), 4)
		for i in rows.size():
			_txt(Vector2(80, 66 + i * 58), rows[i], 40, Color("#EDE8FA"))
		for i in 3:
			draw_circle(Vector2(92 + i * 40, 304 - 12 * maxf(0, sin(t * 3.2 - i * 0.7))), 11, Color("#B79CF0"))
		return
	for i in 3:
		draw_circle(Vector2(390 + i * 90, 185 - 34 * maxf(0, sin(t * 3.2 - i * 0.7))), 26, Color("#B79CF0"))
