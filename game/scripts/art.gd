class_name Art
extends RefCounted
## 把图片文件，或者还没画完的 SVG 源码，变成贴图。
## 图片文件在后台线程里读，读好之前返回 null，稍后再要一次就有。
const BUDGET := 400e6              ## 贴图最多占这么多显存（字节），多了先扔最久没用的
const AT_ONCE := 3
static var _cache: Dictionary = {} ## 编号 -> 贴图（坏图是 null）；越靠后越新
static var _jobs: Dictionary = {}
static var _used := 0.0
static var _svg := Mutex.new()

static func _key(path: String, stamp, px: int) -> String:
	return "%s|%s|%d" % [path, stamp, px]

static func from_file(path: String, stamp, px := 1024) -> Texture2D:
	var key := _key(path, stamp, px)
	_collect()
	if _cache.has(key):
		var t = _cache[key]
		_cache.erase(key)
		_cache[key] = t
		return t
	if not _jobs.has(key) and _jobs.size() < AT_ONCE:
		var job := {"im": null}
		job["id"] = WorkerThreadPool.add_task(func(): job["im"] = _load(path, px))
		_jobs[key] = job
	return null

static func loading(path: String, stamp, px := 1024) -> bool:
	return not _cache.has(_key(path, stamp, px))

## 关游戏前等正在读的图读完；读到一半就退出会崩溃
static func finish() -> void:
	for job in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(job["id"])
	_jobs.clear()
	_cache.clear()
	_used = 0.0

static func _collect() -> void:
	for key in _jobs.keys():
		var job: Dictionary = _jobs[key]
		if not WorkerThreadPool.is_task_completed(job["id"]):
			continue
		WorkerThreadPool.wait_for_task_completion(job["id"])
		_jobs.erase(key)
		_cache[key] = ImageTexture.create_from_image(job["im"]) if job["im"] else null
		_used += _size(_cache[key])
		while _used > BUDGET and _cache.size() > 1:
			var old = _cache.keys()[0]
			_used -= _size(_cache[old])
			_cache.erase(old)

static func _size(t) -> float:
	return t.get_width() * t.get_height() * 5.4 if t else 0.0

static func _load(path: String, px: int) -> Image:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > 60_000_000:
		return null
	var b := f.get_buffer(f.get_length())
	if path.get_extension().to_lower() == "svg":
		return _svg_image(b.get_string_from_utf8(), px)
	var im := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	# 按文件头判断，不信扩展名
	if b.slice(0, 4) == PackedByteArray([0x89, 0x50, 0x4E, 0x47]):
		err = im.load_png_from_buffer(b)
	elif b.slice(0, 2) == PackedByteArray([0xFF, 0xD8]):
		err = im.load_jpg_from_buffer(b)
	elif b.slice(0, 4) == "RIFF".to_ascii_buffer():
		err = im.load_webp_from_buffer(b)
	return _shrink(im, px) if err == OK and not im.is_empty() else null

static func _shrink(im: Image, px: int) -> Image:
	var m := maxi(im.get_width(), im.get_height())
	if m > px:
		im.resize(maxi(1, im.get_width() * px / m), maxi(1, im.get_height() * px / m), Image.INTERPOLATE_TRILINEAR)
	im.generate_mipmaps()
	return im

static func _svg_image(src: String, px: int) -> Image:
	var s := close_tags(src)
	if s == "":
		return null
	var im := Image.new()
	var big := _declared(s)                         # 先看声明的尺寸：特别大的直接按比例缩小再画，别先画一张巨图
	var first := 1.0 if big <= 0.0 else clampf(px / big, 0.02, 24.0)
	_svg.lock()
	var ok := im.load_svg_from_string(s, first) == OK and not im.is_empty()
	if ok and big <= 0.0:
		var k := clampf(px / float(maxi(im.get_width(), im.get_height())), 0.02, 24.0)
		if absf(k - 1.0) > 0.05:
			ok = im.load_svg_from_string(s, k) == OK
	_svg.unlock()
	return _shrink(im, px) if ok else null

## SVG 自己写的宽高（或者 viewBox）里大的那个；看不出来就是 0
static func _declared(s: String) -> float:
	var head := s.left(s.find(">") + 1)
	var rx := RegEx.create_from_string("\\b(width|height)\\s*=\\s*[\"']\\s*([0-9.]+)")
	var best := 0.0
	for m in rx.search_all(head):
		best = maxf(best, m.get_string(2).to_float())
	if best <= 0.0:
		var vb := RegEx.create_from_string("viewBox\\s*=\\s*[\"']\\s*[-0-9.]+[\\s,]+[-0-9.]+[\\s,]+([0-9.]+)[\\s,]+([0-9.]+)").search(head)
		if vb:
			best = maxf(vb.get_string(1).to_float(), vb.get_string(2).to_float())
	return best

static func from_svg(src: String) -> Texture2D:
	Stall.at("画正在画的 SVG")
	var im := _svg_image(src, 960)
	return ImageTexture.create_from_image(im) if im else null


## 没写完的 SVG：截到最后一个完整标签，再把没闭合的标签补上
static func close_tags(src: String) -> String:
	var a := src.find("<svg")
	if a < 0:
		return ""
	var stack: Array[String] = []
	var i := a
	var end := a
	while true:
		var lt := src.find("<", i)
		if lt < 0:
			break
		if src.substr(lt, 4) == "<!--":
			var ce := src.find("-->", lt)
			if ce < 0:
				break
			i = ce + 3
			end = i
			continue
		var gt := lt + 1            # 找标签结尾，跳过引号里的 >
		var q := ""
		while gt < src.length() and (q != "" or src[gt] != ">"):
			if q != "":
				if src[gt] == q:
					q = ""
			elif src[gt] in ["\"", "'"]:
				q = src[gt]
			gt += 1
		if gt >= src.length():
			break
		var tag := src.substr(lt + 1, gt - lt - 1)
		if tag.begins_with("/"):
			if stack.is_empty():
				return ""
			stack.pop_back()
		elif not tag.ends_with("/") and not tag.begins_with("!") and not tag.begins_with("?"):
			stack.append(tag.replace("\n", " ").replace("\t", " ").get_slice(" ", 0))
		i = gt + 1
		end = i
		if stack.is_empty():
			break
	if end == a:
		return ""
	var out := src.substr(a, end - a)
	stack.reverse()
	for t in stack:
		out += "</%s>" % t
	return out if out.count("<") > 2 else ""      # 只有外壳、还没画任何东西
