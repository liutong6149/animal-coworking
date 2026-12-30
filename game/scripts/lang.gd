class_name Lang
extends RefCounted
## 界面语言：中文（原文）或 English。
## 翻译表在 res://data/i18n/<语言>/*.json，每张都是 {"中文原文": "译文"}；带 _ 开头的键是备注。
## 代码里要显示的中文都写成 Lang.t("中文")，带占位的写 Lang.t("%s 在忙") % 名字。
## Godot 自带的“控件自动翻译”关掉了，只翻 Lang.t 点名的字和数据文件（Mats.read_json 读进来时整份换）。
## 换语言要重开界面才全换过来（设置里换了会自动重开）。
const LANGS := ["zh", "en"]
const NAMES := {"zh": "中文", "en": "English"}
static var _now := ""
static var _missing := {}            ## 英文版里缺了翻译的字（测试时查）

## 现在用的语言
static func now() -> String:
	if _now == "":
		use(_pick())
	return _now

static func english() -> bool:
	return now() == "en"

static func t(s: String) -> String:
	if now() == "zh" or s == "":
		return s
	var out := String(TranslationServer.translate(s))
	if out == s:
		_missing[s] = true
	return out

## 换语言（游戏里设置换了以后要重开界面）
static func use(code: String) -> void:
	_now = code if code in LANGS else "zh"
	if _now != "zh" and TranslationServer.get_translation_object(_now) == null:
		TranslationServer.add_translation(table(_now))
	TranslationServer.set_locale(_now)
	var tree := Engine.get_main_loop() as SceneTree
	if tree:                                         # 只翻代码里点名的字：聊天记录、名字这类别人写的字碰巧和表里一样也不会被换掉
		tree.root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

## 读一种语言的全部翻译表，合成一张
static func table(code: String) -> Translation:
	var book := Translation.new()
	book.locale = code
	var dir := "res://data/i18n".path_join(code)
	for f in ResourceLoader.list_directory(dir) if DirAccess.dir_exists_absolute(dir) else []:
		if not f.ends_with(".json") or f in ["backend.json", "web.json"]:
			continue                                     # 后台、手机网页各读各的表（同一句的译法可能不同，别盖掉游戏的）
		var d = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
		if not d is Dictionary:
			continue                                     # 名字表这类不是对照表的，各自去读
		for k in d:
			if not String(k).begins_with("_") and d[k] is String and d[k] != "":
				book.add_message(k, d[k])
	return book

## 换了语言要用的数据文件：res://data/i18n/en/names.json 这种，有就用它，没有就用原来的
static func data_file(path: String) -> String:
	if now() == "zh":
		return path
	var alt := "res://data/i18n".path_join(now()).path_join(path.get_file())
	return alt if FileAccess.file_exists(alt) else path

## 数据文件读进来时整份换：只换值不换键（键是编号），没有翻译的原样留着
static func deep(v: Variant) -> Variant:
	if v is String:
		return String(TranslationServer.translate(v)) if v != "" and not v.is_valid_identifier() else v
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = v[k] if String(k).begins_with("_") else deep(v[k])
		return out
	if v is Array:
		return v.map(func(x): return deep(x))
	return v

## 房间这类“名字 + 编号”（小工作舱 2）：整句没有翻译就翻前半截；玩家自己起的名字表里没有，原样留着
static func named(s: String) -> String:
	var out := t(s)
	if out != s or now() == "zh":
		return out
	var cut := s.rfind(" ")
	if cut > 0 and s.substr(cut + 1).is_valid_int():
		var head := String(TranslationServer.translate(s.left(cut)))
		if head != s.left(cut):
			_missing.erase(s)
			return head + s.substr(cut)
	return out

static func missing() -> Array:
	return _missing.keys()

## 第一次用之前：测试命令行可以指定 --lang=en；测试默认中文；
## 平常读玩家设置；从没选过就看电脑的语言
static func _pick() -> String:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--lang="):
			return a.trim_prefix("--lang=")
	for a in args:
		for k in ["--shot", "--selftest", "--bench", "--cost", "--life", "--navtime", "--hear", "--e2e", "--livecam", "--tour", "--soak", "--newco"]:
			if a == k or a.begins_with(k + "="):
				return "zh"
	if FileAccess.file_exists("user://settings.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		if d is Dictionary and d.get("lang", "") in LANGS:
			return d["lang"]
	var given := OS.get_executable_path().get_base_dir().path_join("app/default_lang.txt")      # 英文包里带着：没选过语言时先用英文
	if OS.has_feature("template") and FileAccess.file_exists(given):
		var v := FileAccess.get_file_as_string(given).strip_edges()
		if v in LANGS:
			return v
	return "zh" if OS.get_locale_language() == "zh" else "en"
