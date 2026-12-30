class_name Reload
extends RefCounted
## 测试用：重新载入。只在 tools/start.ps1 开的游戏里有（它设了 OFFICE_RELOAD）。
## 只改了画面：马上关掉窗口，start.ps1 再开一个新的；后台和正在干活的员工照常。
## 后台也改了：后台等大家这一轮做完、自己收好，再和画面一起换。
## 没发出去的话（每位员工的草稿）先存起来，新窗口打开后放回去。
const UI := 42                     ## 退出码：start.ps1 看到它就只重开画面
const BOTH := 43                   ## 退出码：后台也在重开，等它走了再一起开
static var waiting := false        ## 正在等大家做完

static func can() -> bool:
	return OS.has_environment("OFFICE_RELOAD")

static func _hud() -> Node:
	var l: Array = (Engine.get_main_loop() as SceneTree).root.find_children("*", "Hud", true, false)
	return l[0] if l else null

static func _file() -> String:
	return "user://reload_drafts.json"

## 关窗口前：草稿存下来（只存字和电脑上的文件，粘贴的图片太大不存）
static func keep() -> void:
	var h := _hud()
	if h == null:
		return
	if h.is_open():
		h._park()
	var out := {}
	for id in h._drafts:
		var d: Dictionary = h._drafts[id]
		out[id] = {"text": d.get("text", ""), "files": d.get("files", []).filter(func(f): return f.has("path"))}
	var f := FileAccess.open(_file(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out))

## 新窗口连上后台以后：草稿放回去，只放一次
static func restore() -> void:
	if not FileAccess.file_exists(_file()):
		return
	var h := _hud()
	var d = JSON.parse_string(FileAccess.get_file_as_string(_file()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_file()))
	if h == null or not d is Dictionary:
		return
	for id in d:
		if not h._drafts.has(id):
			h._drafts[id] = d[id]

## 等大家做完时不想等：叫后台别等了（新旧后台都认 cancel），画面自己先换。后台的改动下次重新载入或重开游戏再生效
static func ui_only() -> void:
	Link.send({"type": "reload", "cancel": true, "quiet": true})
	waiting = false
	await (Engine.get_main_loop() as SceneTree).create_timer(0.4).timeout      # 让这句先发出去，不然后台还在等，做完会把新窗口也关掉重开
	now("ui")

## 后台说可以了：ui 只换画面，both 后台也在换
static func now(how: String) -> void:
	keep()
	(Engine.get_main_loop() as SceneTree).quit(UI if how == "ui" else BOTH)
