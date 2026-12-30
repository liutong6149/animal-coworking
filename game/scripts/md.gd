class_name Md
extends RefCounted
## 把模型写的 Markdown 显示在 RichTextLabel 里：标题、粗体、斜体、行内代码、代码块、列表、引用、表格、分隔线。
## 公式（$…$、$$…$$、\(…\)、\[…\]）请后台排成图；图回来之前、或者写错了排不出来，就显示原文。

static var _tex := {}              ## 公式 → {"t": 图, "w": 宽, "h": 高}；排不出来的是 {}
static var _asked := {}
static var _rx := {}
const LIGHT := Color("#dfe7f5")
const DIM := Color("#8c9bb8")
const CODE_BG := Color("#0f1828")
const CODE := Color("#bfe3ff")
const MATH_FB := Color("#c9b8f5")   ## 公式还没排好时，原文用的颜色
const LINK := Color("#8ec5ff")      ## 点得开的链接、文件名
## 认得出的文件（和后台 works.js 的 TYPES 一样）：行内代码或带路径的词以这些结尾，就做成能点的链接
const FILE_EXT := "png|jpe?g|webp|svg|gif|bmp|pdf|html?|mp4|webm|mov|mkv|docx|pptx|xlsx|md|txt|tex|csv|tsv|bib|py|js|mjs|ts|tsx|jsx|css|c|h|cpp|cs|rs|go|java|jl|m|r|sh|ps1|gd|gdshader|lua|sql|json|ya?ml|toml|ipynb"

## 这段字是不是一个文件名或路径（不带空格）
static func is_file(s: String) -> bool:
	return _re("file", r"""^(?:[A-Za-z]:)?[^\s`'"<>|*?]*[^\s`'"<>|*?/\\.]\.(?i:""" + FILE_EXT + ")$").search(s) != null

## 这段字是不是一个路径（文件夹，或者上面那几种以外的文件）：带 / 或 \，不带空格和引号。点了：文件夹在资源管理器里打开，显示不了的文件打开它所在的文件夹（2026-12-28 用户要的）
static func is_path(s: String) -> bool:
	return not "://" in s and _re("path", r"""^(?:[A-Za-z]:[\\/]|~[\\/]|\.{1,2}[\\/]|[\\/])?(?:[\w\p{L}\p{N}.~@+-]+[\\/])+[\w\p{L}\p{N}.~@+-]*$""").search(s) != null

## 能点的一段：颜色 + 下划线，点了发 meta_clicked(链接)
static func _link(rtl: RichTextLabel, text: String, to: String, mono := false) -> void:
	rtl.push_meta(to, RichTextLabel.META_UNDERLINE_ON_HOVER if mono else RichTextLabel.META_UNDERLINE_ALWAYS, to)
	if mono:
		rtl.push_mono()
		rtl.push_bgcolor(CODE_BG)
	rtl.push_color(LINK)
	rtl.add_text(text)
	rtl.pop()
	if mono:
		rtl.pop()
		rtl.pop()
	rtl.pop()

## 普通文字：里面带路径的文件名（有 / 或 \，或 E: 开头）做成链接，网址也是；不带文件夹、名字里有中文这类字的文件名也是（2026-12-30）
static func _plain(rtl: RichTextLabel, s: String) -> void:
	# 网址；认得出的文件；盘符 / ~ / ./ 开头的路径（文件夹、别的文件）；以斜杠结尾的文件夹（output/）；光名字（要有认得的扩展名，前后是空格、行首行尾或标点）
	var rx := _re("plainlink", r"""https?://[^\s<>()\[\]"'`，。；、）]+|(?:[A-Za-z]:)?(?:[\w\p{L}\p{N}.~-]*[\\/])+[\w\p{L}\p{N}.-]*\.(?i:""" + FILE_EXT + r""")(?![\w\p{L}\p{N}])|(?:[A-Za-z]:|~|\.\.?)[\\/](?:[\w\p{L}\p{N}.~@+-]+[\\/])*[\w\p{L}\p{N}.~@+-]*|(?<![\w/\\])(?:[\w.~@+-]+[\\/])+(?=[\s，。；、,;:：)）]|$)|(?<![\w\p{L}\p{N}/\\.])[\w\p{L}\p{N}][\w\p{L}\p{N}.-]*\.(?i:""" + FILE_EXT + r""")(?=[\s，。、；;:：,!！?？)）」』”]|$)""")
	var at := 0
	for m in rx.search_all(s):
		if m.get_start() > at:
			rtl.add_text(s.substr(at, m.get_start() - at))
		var t := m.get_string().trim_suffix(".")
		if "/" in t or "\\" in t or _bare_ok(t):
			_link(rtl, t, t)
		else:
			rtl.add_text(t)                         # 光名字但全是英文（Node.js 这种）、或者太长（多半是一整句话）：不当文件名
		at = m.get_start() + t.length()
	rtl.add_text(s.substr(at))

## 不带文件夹的光名字算不算文件名：名字里要有中文这类字（英文的 Node.js、config.json 照旧不算），名字太长的多半是一整句话
static func _bare_ok(t: String) -> bool:
	if t.get_basename().length() > 24 or t.length() > 40:
		return false
	for i in t.length():
		if t.unicode_at(i) > 127:
			return true
	return false

static func _re(k: String, p: String) -> RegEx:
	if not _rx.has(k):
		_rx[k] = RegEx.create_from_string(p)
	return _rx[k]

## 给记录框配上粗体、斜体、等宽字
static func style(rtl: RichTextLabel, px := 16) -> void:
	var cjk := ["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Hiragino Sans GB"]      # 后两个是 Mac 的
	var f := func(names: Array, weight: int, italic := false) -> SystemFont:
		var s := SystemFont.new()
		s.font_names = PackedStringArray(names)
		s.font_weight = weight
		s.font_italic = italic
		return s
	rtl.add_theme_font_override("normal_font", f.call(cjk, 400))
	rtl.add_theme_font_override("bold_font", f.call(cjk, 700))
	rtl.add_theme_font_override("italics_font", f.call(["Segoe UI"] + cjk, 400, true))
	rtl.add_theme_font_override("bold_italics_font", f.call(["Segoe UI"] + cjk, 700, true))
	rtl.add_theme_font_override("mono_font", f.call(["Cascadia Mono", "Consolas", "Menlo"] + cjk, 400))
	for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size"]:
		rtl.add_theme_font_size_override(k, px)
	rtl.add_theme_font_size_override("mono_font_size", px - 1)
	rtl.add_theme_constant_override("table_h_separation", 14)
	rtl.add_theme_constant_override("table_v_separation", 4)

# ---- 公式
static func key(tex: String, display: bool) -> String:
	return ("D:" if display else "I:") + tex

## 后台排好的图回来了。返回 true 表示是新的，记录要重画
static func got(m: Dictionary) -> bool:
	var k: String = m.get("key", "")
	if k == "" or _tex.has(k):
		return false
	_tex[k] = {}
	if not m.get("ok", false):
		return true
	var sc := 2.0                                    # 画大一倍再缩小显示，边缘清楚
	var img := Image.new()
	if img.load_svg_from_string(m["svg"], sc) != OK or img.is_empty():
		return true
	img.convert(Image.FORMAT_RGBA8)
	var down := maxf(0.0, float(m.get("down", 0.0)) * sc)
	var up := img.get_height() - down
	var half := ceili(maxf(up, down))
	var out := Image.create_empty(img.get_width(), half * 2, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(0, int(half - up)))   # 上下补齐，基线正好在中间
	_tex[k] = {"t": ImageTexture.create_from_image(out), "w": img.get_width() / sc, "h": half * 2 / sc}
	return true

static func _want(tex: String, display: bool) -> void:
	var k := key(tex, display)
	if _asked.has(k):
		return
	_asked[k] = true
	Link.send({"type": "math", "key": k, "tex": tex, "display": display})

static func _formula(rtl: RichTextLabel, tex: String, display: bool, color: Color) -> void:
	tex = tex.strip_edges()
	var k := key(tex, display)
	var got: Dictionary = _tex.get(k, {})
	if got.is_empty():
		if not _tex.has(k):
			_want(tex, display)
		rtl.push_color(MATH_FB)
		rtl.add_text(("$$%s$$" if display else "$%s$") % tex)
		rtl.pop()
		return
	var w: float = got["w"]
	var h: float = got["h"]
	var room := maxf(120.0, rtl.size.x - 60.0)
	if w > room:                                   # 太宽：缩小放下
		h *= room / w
		w = room
	rtl.add_image(got["t"], int(w), int(h), color, (INLINE_ALIGNMENT_CENTER_TO | INLINE_ALIGNMENT_TO_BASELINE) as InlineAlignment, Rect2(), null, false, tex)

# ---- 整段
static func render(rtl: RichTextLabel, text: String, color := LIGHT) -> void:
	var lines := text.replace("\r\n", "\n").split("\n")
	var para: Array[String] = []
	var i := 0
	rtl.push_color(color)
	while i < lines.size():
		var l: String = lines[i]
		var t := l.strip_edges()
		if t.begins_with("```") or t.begins_with("~~~"):
			_para(rtl, para, color)
			var fence := t.left(3)
			var code: Array[String] = []
			i += 1
			while i < lines.size() and not lines[i].strip_edges().begins_with(fence):
				code.append(lines[i])
				i += 1
			rtl.push_mono()
			rtl.push_bgcolor(CODE_BG)
			rtl.push_color(CODE)
			rtl.add_text("\n".join(code).rstrip("\n") + "\n")
			rtl.pop()
			rtl.pop()
			rtl.pop()
		elif t.begins_with("$$") or t.begins_with("\\["):
			_para(rtl, para, color)
			var close := "$$" if t.begins_with("$$") else "\\]"
			var body := t.substr(2)
			while not body.contains(close) and i + 1 < lines.size():
				i += 1
				body += "\n" + lines[i]
			var at := body.find(close)
			var rest := body.substr(at + 2).strip_edges() if at >= 0 else ""
			rtl.push_paragraph(HORIZONTAL_ALIGNMENT_CENTER)
			_formula(rtl, body.left(at) if at >= 0 else body, true, color)
			rtl.add_text("\n")
			rtl.pop()
			if rest:
				para.append(rest)
		elif t == "":
			_para(rtl, para, color)
		elif _re("h", "^(#{1,6})\\s+(.*)$").search(t):
			_para(rtl, para, color)
			var m := _re("h", "").search(t)
			rtl.push_font_size([0, 22, 20, 18, 17, 16, 16][m.get_string(1).length()])
			rtl.push_bold()
			_inline(rtl, m.get_string(2).rstrip("#").strip_edges(), color)
			rtl.pop()
			rtl.pop()
			rtl.add_text("\n")
		elif t.begins_with("|") and i + 1 < lines.size() and _re("sep", "^\\s*\\|?\\s*:?-{2,}:?\\s*(\\|\\s*:?-{2,}:?\\s*)*\\|?\\s*$").search(lines[i + 1]):
			_para(rtl, para, color)
			var rows: Array = [_cells(t)]
			i += 2
			while i < lines.size() and lines[i].strip_edges().begins_with("|"):
				rows.append(_cells(lines[i].strip_edges()))
				i += 1
			i -= 1
			_table(rtl, rows, color)
		elif _re("li", "^(\\s*)([-*+]|\\d+[.)])\\s+(.*)$").search(l):
			_para(rtl, para, color)
			var m := _re("li", "").search(l)
			var deep := mini(m.get_string(1).replace("\t", "    ").length() / 2, 4)
			var mark := m.get_string(2)
			rtl.add_text("    ".repeat(deep) + ("•" if mark in ["-", "*", "+"] else mark) + " ")
			_inline(rtl, m.get_string(3), color)
			rtl.add_text("\n")
		elif t.begins_with(">"):
			_para(rtl, para, color)
			rtl.push_color(DIM)
			rtl.add_text("┃ ")
			_inline(rtl, t.trim_prefix(">").strip_edges(), DIM)
			rtl.pop()
			rtl.add_text("\n")
		elif _re("hr", "^(-{3,}|\\*{3,}|_{3,})$").search(t):
			_para(rtl, para, color)
			rtl.push_color(DIM)
			rtl.add_text("────────────\n")
			rtl.pop()
		else:
			para.append(t)
		i += 1
	_para(rtl, para, color)
	rtl.pop()

static func _para(rtl: RichTextLabel, para: Array[String], color: Color) -> void:
	if para.is_empty():
		return
	_inline(rtl, "\n".join(para), color)
	rtl.add_text("\n")
	para.clear()

static func _cells(row: String) -> Array:
	var s := row.strip_edges().trim_prefix("|").trim_suffix("|")
	return Array(s.split("|")).map(func(c): return String(c).strip_edges())

static func _table(rtl: RichTextLabel, rows: Array, color: Color) -> void:
	var n := 0
	for r in rows:
		n = maxi(n, r.size())
	rtl.push_table(n)
	for y in rows.size():
		for x in n:
			rtl.push_cell()
			rtl.set_cell_padding(Rect2(6, 3, 6, 3))
			rtl.set_cell_border_color(Color("#3a4b6e"))
			rtl.set_cell_row_background_color(Color("#24324f") if y == 0 else Color("#1f2b45"), Color("#24324f") if y == 0 else Color("#1b2740"))
			if y == 0:
				rtl.push_bold()
			_inline(rtl, rows[y][x] if x < rows[y].size() else "", color)
			if y == 0:
				rtl.pop()
			rtl.pop()
	rtl.pop()
	rtl.add_text("\n")

## 一行里的：`代码`、**粗**、*斜*、$公式$、\(公式\)、[文字](链接)
static func _inline(rtl: RichTextLabel, s: String, color: Color) -> void:
	var rx := _re("in", "`([^`\\n]+)`|\\*\\*(.+?)\\*\\*|__(.+?)__|(?<![\\w*])\\*(?![\\s*])(.+?)(?<![\\s*])\\*(?![\\w*])|\\$(?![\\s$])([^$\\n]+?)(?<!\\s)\\$(?!\\d)|\\\\\\((.+?)\\\\\\)|\\[([^\\]\\n]+)\\]\\(([^)\\s]+)\\)")
	var at := 0
	while at < s.length():
		var m := rx.search(s, at)
		if m == null:
			_plain(rtl, s.substr(at))
			return
		if m.get_start() > at:
			_plain(rtl, s.substr(at, m.get_start() - at))
		if m.get_string(1) != "" and (is_file(m.get_string(1).strip_edges()) or is_path(m.get_string(1).strip_edges())):
			_link(rtl, m.get_string(1), m.get_string(1).strip_edges(), true)
		elif m.get_string(1) != "":
			rtl.push_mono()
			rtl.push_bgcolor(CODE_BG)
			rtl.push_color(CODE)
			rtl.add_text(m.get_string(1))
			rtl.pop()
			rtl.pop()
			rtl.pop()
		elif m.get_string(2) != "" or m.get_string(3) != "":
			rtl.push_bold()
			_inline(rtl, m.get_string(2) + m.get_string(3), color)
			rtl.pop()
		elif m.get_string(4) != "":
			rtl.push_italics()
			_inline(rtl, m.get_string(4), color)
			rtl.pop()
		elif m.get_string(5) != "" or m.get_string(6) != "":
			_formula(rtl, m.get_string(5) + m.get_string(6), false, color)
		elif m.get_string(7) != "":
			_link(rtl, m.get_string(7), m.get_string(8))
		at = m.get_end()
