class_name Works
extends RefCounted
## 员工做出来的一样东西，怎么变成能看的画面：图片直接读；PDF、网页、视频请后台拍成图；文字和代码自己排版。
const NAMES := {"image": "图片", "pdf": "PDF", "web": "网页", "video": "视频", "office": "文档", "doc": "文档", "code": "代码", "other": "文件"}
const LOOKS := ["image", "pdf", "web", "video", "office"]
const READ := 20000                 ## 文字文件最多读这么多字节
static var _shots: Dictionary = {} ## 文件|时间 -> {"total": 页数（-1 还不知道）, "pages": {页: 图片}, "asked": {段: true}}
static var _tall: Dictionary = {}
static var single := false          ## 一页一页看（放大看时可以切换，记在设置里）
static var _text: Dictionary = {}

static func key(w: Dictionary) -> String:
	return "%s|%s" % [w["file"], w.get("at", 0)]

static func visual(w: Dictionary) -> bool:
	return w.get("kind") in LOOKS

static func when(w: Dictionary) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(w.get("at", 0) / 1000.0) + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return Lang.t("%d月%d日 %02d:%02d") % [d["month"], d["day"], d["hour"], d["minute"]]

# ---- 后台拍的图
static func _shot(w: Dictionary) -> Dictionary:
	var k := key(w)
	if not _shots.has(k):
		_shots[k] = {"total": -1, "pages": {}, "asked": {}}
	return _shots[k]

static func got(m: Dictionary) -> void:
	for k in _shots:
		if k.get_slice("|", 0) == m["file"]:
			_shots[k]["total"] = int(m["total"])
			for p in m["pages"]:
				_shots[k]["pages"][int(p)] = m["pages"][p]

## 断线重连后，没等到的重新要
static func forget_asked() -> void:
	for s in _shots.values():
		s["asked"] = {}

static func _failed(w: Dictionary) -> bool:
	return w.get("shot", false) and _shot(w)["total"] == 0

## 第 page 页对应的图片文件；还没拍好时是 ""
static func _path(w: Dictionary, page: int) -> String:
	if not w.get("shot", false) or _failed(w):
		return w["file"] if w["kind"] == "image" and page == 0 else ""
	var s := _shot(w)
	if s["pages"].has(page):
		return s["pages"][page]
	var part := page / 4
	if not s["asked"].has(part) and Link.online and (s["total"] < 0 or page < s["total"]):
		s["asked"][part] = true
		Link.send({"type": "preview", "file": w["file"], "page": page})
	return ""

# ---- 页
static func total(w: Dictionary) -> int:
	if readable(w):
		return maxi(1, ceili(lines(w).size() / float(per_page(w))))
	return maxi(1, _shot(w)["total"]) if w.get("shot", false) else 1

## 竖着的多页文件像书一样两页并排
static func spread(w: Dictionary) -> bool:
	return not single and _tall.get(key(w), false) and total(w) > 1

static func tex(w: Dictionary, page: int, px: int) -> Texture2D:
	var p := _path(w, page)
	if p == "":
		return null
	var t := Art.from_file(p, w.get("at", 0), px)
	if t and page == 0:
		_tall[key(w)] = t.get_height() > t.get_width() * 1.1
	return t

## 还在读或还在拍，等一下就有
static func waiting(w: Dictionary, page: int, px: int) -> bool:
	if readable(w):
		return false
	var p := _path(w, page)
	if p != "":
		return Art.loading(p, w.get("at", 0), px)
	return w.get("shot", false) and not _failed(w) and Link.online

## 准备好了没有；没有就顺便开始准备
static func ready(w: Dictionary, page: int, px: int) -> bool:
	return readable(w) or tex(w, page, px) != null or not waiting(w, page, px)

# ---- 文字排版。按 960×537 的画面排好行，画的时候整体缩放
static func readable(w: Dictionary) -> bool:
	return w.get("kind") in ["doc", "code"] or (w.get("kind") == "web" and (not w.get("shot", false) or _failed(w)))

static func is_code(w: Dictionary) -> bool:
	return w.get("kind") in ["code", "web"]

static func is_table(w: Dictionary) -> bool:
	return String(w["file"]).get_extension().to_lower() in ["csv", "tsv"]

static func per_page(w: Dictionary) -> int:
	return 17 if is_code(w) else 14

static func lines(w: Dictionary) -> Array:
	var k := key(w)
	if _text.has(k):
		return _text[k]
	if _text.size() > 80:
		_text.erase(_text.keys()[0])
	_text[k] = _layout(w)
	return _text[k]

static func _layout(w: Dictionary) -> Array:
	var f := FileAccess.open(w["file"], FileAccess.READ)
	if f == null:
		return [["", Lang.t("（文件打不开了）")]]
	var more := f.get_length() > READ
	var b := f.get_buffer(mini(f.get_length(), READ))
	var cut := b.size()
	while more and cut > 0 and b[cut - 1] != 10 and cut > READ - 2000:      # 截在行尾，免得切断一个字
		cut -= 1
	var s := b.slice(0, cut).get_string_from_utf8().replace("\r", "").replace("\t", "    ")
	if String(w["file"]).get_extension().to_lower() == "ipynb":
		s = _notebook(FileAccess.get_file_as_string(w["file"]))
		more = false
	var out := []
	if is_code(w):
		for l in s.split("\n"):
			out.append(["code", l])
	elif is_table(w):
		for l in s.split("\n"):
			if l.strip_edges():
				out.append(["row", l])
	else:
		_page_lines(s, String(w["file"]).get_extension().to_lower() == "md", out)
	while not out.is_empty() and String(out[-1][1]).strip_edges() == "":
		out.pop_back()
	if more:
		out.append(["more", Lang.t("……后面还有，完整内容在文件里")])
	return out

static func _notebook(src: String) -> String:
	var j = JSON.parse_string(src)
	if not j is Dictionary or not j.get("cells") is Array:
		return src.left(READ)
	var out: PackedStringArray = []
	for c in j["cells"]:
		var t = c.get("source", "")
		out.append("".join(t) if t is Array else str(t))
	return "\n\n".join(out).left(READ)

static func _page_lines(s: String, md: bool, out: Array) -> void:
	var fence := false
	for l in s.split("\n"):
		var t := l.strip_edges()
		if md and t.begins_with("```"):
			fence = not fence
			continue
		if md and (fence or t.begins_with("|")):
			if not t.trim_prefix("|").lstrip("|-: ").is_empty() or fence:
				out.append(["mono", l])
			continue
		if md and t.begins_with("#"):
			out.append(["head", _plain(t.lstrip("# "))])
			continue
		var kind := ""
		if md and (t.begins_with("- ") or t.begins_with("* ")):
			t = "•  " + t.substr(2)
			kind = "item"
		if md:
			t = _plain(t)
		var first := true
		for x in fold(t, 23, 570.0):
			out.append([kind if first else ("next" if kind else ""), x])
			first = false

static func _plain(s: String) -> String:
	return s.replace("**", "").replace("`", "")

static var _wide: Dictionary = {}
static func _char(c: int, sz: int) -> float:
	var k := c * 128 + sz
	if not _wide.has(k):
		_wide[k] = ScreenView.FONT.get_char_size(c, sz).x
	return _wide[k]

static func fold(s: String, sz: int, w: float) -> PackedStringArray:
	var out: PackedStringArray = []
	var from := 0
	var x := 0.0
	var space := -1
	for i in s.length():
		var c := s.unicode_at(i)
		var cw := _char(c, sz)
		if c == 32:
			space = i
		if x + cw > w and i > from:
			var cut := space + 1 if c < 128 and space > from + (i - from) / 2 else i      # 英文尽量不断在词中间
			out.append(s.substr(from, cut - from))
			from = cut
			x = 0.0
			for k in range(from, i):
				x += _char(s.unicode_at(k), sz)
		x += cw
	out.append(s.substr(from))
	return out
