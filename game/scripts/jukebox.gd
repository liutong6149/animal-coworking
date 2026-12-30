class_name Jukebox
extends Node
## 放音乐：自带的几首写在 data/music.json，玩家加的放在 user://music 里（复制一份，原来的文件不动）。
signal changed
var list: Array[Dictionary] = []   ## {id, name, by, path, db, mine}
var now := ""                      ## 正在放（或停在）哪首
var playing := false
var _p := AudioStreamPlayer.new()
var _gap := -1.0
var _played: Array[String] = []    ## 随机放时放过的，放完一轮再重来
var bin := func(path: String): return OS.move_to_trash(path)       ## 测试时换掉，免得往回收站里扔东西
const KINDS := ["mp3", "ogg", "wav"]

func _ready() -> void:
	var i := Ambience.bus("Music")
	if AudioServer.get_bus_effect_count(i) == 0:
		AudioServer.add_bus_effect(i, AudioEffectHardLimiter.new())       # 玩家自己的歌可能录得很响
	_p.bus = "Music"
	add_child(_p)
	_p.finished.connect(func(): _gap = 1.2)
	scan()
	volume(Prefs.take("music", 0.5))
	var last: String = Prefs.take("track", "")
	now = last if _find(last) >= 0 else (list[0]["id"] if not list.is_empty() else "")
	if Prefs.take("music_on", false):
		play(now)

func folder() -> String:
	return "" if Prefs.home == "" else Prefs.home.path_join("music")

func scan() -> void:
	list = []
	for m in Mats.read_json("res://data/music.json").get("tracks", []):
		list.append({"id": m["file"], "name": m["name"], "by": m["by"], "path": "res://assets/music/" + m["file"], "db": float(m.get("db", 0.0)), "mine": false})
	if folder() != "":
		for f in DirAccess.get_files_at(folder()) if DirAccess.dir_exists_absolute(folder()) else PackedStringArray():
			if f.get_extension().to_lower() in KINDS:
				list.append({"id": "mine/" + f, "name": f.get_basename(), "by": "", "path": folder().path_join(f), "db": 0.0, "mine": true})
	changed.emit()

func _find(id: String) -> int:
	return list.find_custom(func(m): return m["id"] == id)

func track() -> Dictionary:
	var i := _find(now)
	return list[i] if i >= 0 else {}

static func open_file(path: String) -> AudioStream:
	if path.begins_with("res://"):
		return load(path)
	match path.get_extension().to_lower():
		"mp3": return AudioStreamMP3.load_from_file(path)
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"wav": return AudioStreamWAV.load_from_file(path)
	return null

func play(id: String) -> bool:
	var i := _find(id)
	if i < 0:
		return false
	var s := open_file(list[i]["path"])
	if s == null or s.get_length() <= 0.0:
		return false
	now = id
	playing = true
	_gap = -1.0
	_p.stream = s
	_p.volume_db = list[i]["db"]
	_p.stream_paused = false
	_p.play()
	if id not in _played:
		_played.append(id)
	_save()
	return true

func toggle() -> void:
	if playing:
		playing = false
		_p.stream_paused = true
	elif _p.stream and _p.stream_paused:
		playing = true
		_p.stream_paused = false
	else:
		play(now)
	_save()

## 下一首、上一首。随机时挑一首这一轮没放过的
func step(d: int) -> void:
	if list.is_empty():
		return
	var id: String
	if Prefs.take("shuffle", false) and d > 0:
		var left := list.map(func(m): return m["id"]).filter(func(x): return x not in _played)
		if left.is_empty():
			_played = [now]
			left = list.map(func(m): return m["id"]).filter(func(x): return x != now or list.size() == 1)
		id = left.pick_random()
	else:
		id = list[posmod(_find(now) + d, list.size())]["id"]
	if not play(id):                                   # 这首坏了，跳过去
		now = id
		if list.any(func(m): return not m["mine"]):
			play(list[0]["id"])

func volume(v: float) -> void:
	Prefs.keep("music", v)
	Ambience.loud("Music", v, 3.0)

func _save() -> void:
	Prefs.keep("track", now)
	Prefs.keep("music_on", playing)
	changed.emit()

## 玩家加歌：复制进来。返回一句话说明结果
func add(paths: Array) -> String:
	if folder() == "":
		return Lang.t("现在加不了")
	DirAccess.make_dir_recursive_absolute(folder())
	var ok: Array[String] = []
	var bad := 0
	for p: String in paths:
		if p.get_extension().to_lower() not in KINDS or not FileAccess.file_exists(p):
			bad += 1
			continue
		var s := open_file(p)
		if s == null or s.get_length() <= 0.0:
			bad += 1
			continue
		var to := folder().path_join(p.get_file())
		if p.simplify_path() != ProjectSettings.globalize_path(to).simplify_path() and DirAccess.copy_absolute(p, to) != OK:
			bad += 1
			continue
		ok.append("mine/" + p.get_file())
	scan()
	if not ok.is_empty() and not playing:
		play(ok[0])
	var say := Lang.t("加了 %d 首") % ok.size() if not ok.is_empty() else ""
	if bad > 0:
		say += (Lang.t("，") if say else "") + Lang.t("%d 个放不了（只认 mp3、ogg、wav）") % bad
	return say

## 从列表里拿掉玩家加的歌：复制来的那份进回收站，原来的文件不动
func remove(id: String) -> void:
	var i := _find(id)
	if i < 0 or not list[i]["mine"]:
		return
	var was := playing and now == id
	if now == id:
		_p.stop()
		_p.stream = null
	var path := ProjectSettings.globalize_path(list[i]["path"])
	if bin.call(path) != OK:
		push_warning("没能拿掉 %s" % path)
	scan()
	if now == id:
		now = list[0]["id"] if not list.is_empty() else ""
		if was:
			play(now)
		else:
			_save()

func _process(dt: float) -> void:
	if _gap >= 0.0:
		_gap -= dt
		if _gap < 0.0 and playing:
			if Prefs.take("one", false):
				play(now)
			else:
				step(1)

func seconds() -> Vector2:
	return Vector2(_p.get_playback_position(), _p.stream.get_length()) if _p.stream else Vector2.ZERO
