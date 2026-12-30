class_name Words
extends RefCounted
## 按场景换叫法：场景文件（data/scenes/*.json）里写 "words": {"老板": "舰长", "领导": "指挥官"}，界面上显示的字照着换。
## 星际战舰上老板叫舰长、领导叫指挥官（老板 2026-12-28）。办公楼的场景文件不写，原样显示。
## 用在名牌、按键提示、提示条、职位、小动物冒的话上（hud.gd、office.gd、animal.gd）。长的词先换（“老板电脑”先于“老板”）
static var _of := {}                ## 场景 -> [[原词, 新词], …]，长的在前

static func say(s: String) -> String:
	for p in _pairs(Plan.scene):
		s = s.replace(p[0], p[1])
	return s

static func _pairs(scene: String) -> Array:
	var key := "%s|%s" % [scene, Lang.now()]             # 换了语言重新算
	if not _of.has(key):
		var path := "res://data/scenes/%s.json" % scene
		var w: Dictionary = Mats.read_json(path).get("words", {}) if FileAccess.file_exists(path) else {}
		var out := []
		for k in w:
			out.append([Lang.t(String(k)), Lang.t(String(w[k]))])      # 英文版：要找的词、换成的词都用英文（Boss → Captain，翻译表 i18n/en/ship_data.json）
		out.sort_custom(func(a, b): return a[0].length() > b[0].length())
		_of[key] = out
	return _of[key]
