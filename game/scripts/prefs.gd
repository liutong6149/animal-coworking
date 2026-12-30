class_name Prefs
extends RefCounted
## 玩家自己的设置：昼夜、天气、窗外、装潢、音量、放哪首歌。改了就存，下次开门还是这样。
## 测试时不读也不写，免得弄乱玩家的设置。
static var home := ""              ## 存在哪个文件夹；空着就只记在内存里
static var _d: Dictionary = {}
const FORMAT := 1                   ## settings.json 的格式第几版，跟后台 format.js 的 FORMAT 是同一个数，一起涨（PLAN.md“存档兼容规则”）
static var too_new := false         ## settings.json 是新版游戏写的：照着用，但不往回写（免得改坏），开门时提示先升级游戏

static func start(folder: String) -> void:
	home = folder
	_d = {}
	too_new = false
	if home == "user://":
		_move_from_old_name()
	if home != "" and FileAccess.file_exists(home.path_join("settings.json")):
		_d = Mats.read_json(home.path_join("settings.json"))
	if format_of(_d) > FORMAT:
		too_new = true
	else:
		_d = upgrade(_d)

static func take(key: String, fallback: Variant) -> Variant:
	var v = _d.get(key, fallback)
	return v if typeof(v) == typeof(fallback) else fallback

## 从几个里面选一个的那种：记着的那个已经没有了，就用默认的
static func pick(key: String, among: Array, fallback: String) -> String:
	var v: String = take(key, fallback)
	return v if v in among else fallback

## 全部设置（存档时带上）
static func all() -> Dictionary:
	var d := _d.duplicate(true)
	if not d.has("lang"):
		d["lang"] = Lang.now()           # 没选过语言时按电脑的语言定的，也要告诉后台
	return d

## 读档：整个换成存档里的设置；新版游戏存的不换（后台那边也不让读这种档）
static func replace(d: Dictionary) -> bool:
	if format_of(d) > FORMAT:
		return false
	_d = upgrade(d.duplicate(true))
	too_new = false
	_save()
	return true

static func keep(key: String, value: Variant) -> void:
	if _d.get(key) == value:
		return
	_d[key] = value
	_save()

static func _save() -> void:
	if home == "" or too_new:
		return
	_d["_format"] = FORMAT
	var f := FileAccess.open(home.path_join("settings.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_d, " "))

## 设置文件是第几版：没写或写得不对的算第 1 版
static func format_of(d: Dictionary) -> int:
	var v = d.get("_format", 1)
	return int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] and int(v) >= 1 else 1

## 一步步升到现在的版本。以后加第 2 版：FORMAT 改成 2，写一个 static func _up1(d) -> Dictionary（把第 1 版的设置改成第 2 版），
## 在下面 match 里加一行  1: d = _up1(d)；再在 dev.gd 的 _prefs_format_test 里加一个第 1 版升上来的例子
static func upgrade(d: Dictionary) -> Dictionary:
	var v := format_of(d)
	while v < FORMAT:
		match v:
			_:
				push_error("设置文件缺第 %d 版升到第 %d 版的步骤" % [v, v + 1])
		v += 1
	d["_format"] = FORMAT
	return d

## 改名（小动物办公室 → 动物工友会，2026-12-28）以后存设置的文件夹换了：第一次启动时把旧文件夹里的设置和自己加的歌搬过来
static func _move_from_old_name() -> void:
	var now := OS.get_user_data_dir()
	var old := now.get_base_dir().path_join("小动物办公室")
	if now.get_file() == "小动物办公室" or FileAccess.file_exists(now.path_join("settings.json")) or not DirAccess.dir_exists_absolute(old):
		return
	DirAccess.make_dir_recursive_absolute(now)
	if FileAccess.file_exists(old.path_join("settings.json")):
		DirAccess.copy_absolute(old.path_join("settings.json"), now.path_join("settings.json"))
	if DirAccess.dir_exists_absolute(old.path_join("music")):
		DirAccess.make_dir_recursive_absolute(now.path_join("music"))
		for f in DirAccess.get_files_at(old.path_join("music")):
			DirAccess.copy_absolute(old.path_join("music").path_join(f), now.path_join("music").path_join(f))
