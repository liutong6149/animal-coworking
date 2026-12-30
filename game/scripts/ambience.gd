class_name Ambience
extends Node
## 窗外的声音：晴天有鸟叫，下雨有雨声，晴朗的夜里有虫鸣，下雪只剩一点风。
## 放哪几样、多大声，写在窗外景物文件（data/scenery）的 sounds 里，换一套窗外就换一套声音。
## 隔着墙听是闷的，走到窗边会变清楚。
var room: Room
var player: Node3D
var when := ""                     ## 现在是 day / night / rain / snow
var near := 0.0                    ## 离窗多近，0 到 1
var _layers: Dictionary = {}       ## 声音名 -> {p: 播放器, db, want, cur}
var _knock := AudioStreamPlayer3D.new()
var _low := AudioEffectLowPassFilter.new()
var _look := 0.0
const FOLDER := "res://assets/sounds/outside/%s.ogg"
const FADE := 3.0                  ## 几秒换过来
const WALL := -9.0                 ## 不在窗边时小这么多分贝
const WATER := ["stream"]          ## 算“水声”的；竹筒敲石头也算
const WET := ["rain", "wind"]      ## 算“雨雪”的；雷声也算。其余（鸟、虫）算“天气”
## 设置里的几路声音：环境音是总的，下面几路在“高级”里单独调。[名字, 混音线, 默认大小]
const PARTS := [["weather", "Weather", 1.0], ["rain", "Rain", 1.0], ["water", "Water", 0.5], ["keys", "Keys", 0.7], ["voices", "Voices", 1.0]]
## 设置“高级”里每一路叫什么：按这套窗外实际有的声音说（用户 2026-12-28：原来写死的是溪谷庭院那套，换了窗外对不上）
const NAMES := {"birds": "鸟叫", "crickets": "蟋蟀", "cicadas": "蝉鸣", "stream": "溪水", "knock": "竹筒", "rain": "雨声", "wind": "风声", "thunder": "雷声",
	"alien_day": "异星虫鸣", "alien_night": "异星夜声", "ship_hum": "引擎", "ship_air": "通风", "titan_wind": "大风", "city_day": "街上的车", "city_night": "夜里的车", "city_rail": "轻轨"}

## 这套窗外（scenery 文件的 sounds）每一路有哪些声音：{"weather": "鸟叫、蟋蟀", "rain": "雨声、雷声", "water": ""}，空的就是这一路没有声音
static func labels(sounds: Dictionary) -> Dictionary:
	var got := {"weather": [], "rain": [], "water": []}
	for when_ in ["day", "night", "rain", "snow"]:
		for x in sounds.get(when_, []):
			var n: String = x[0]
			var to := "water" if n in WATER else "rain" if n in WET else "weather"
			var w: String = Lang.t(NAMES.get(n, n))
			if not w in got[to]:
				got[to].append(w)
	if sounds.get("knock", -80.0) > -60.0:
		got["water"].append(Lang.t(NAMES["knock"]))
	if sounds.get("rain", []).any(func(x): return x[0] == "rain"):
		got["rain"].append(Lang.t(NAMES["thunder"]))            # 下雷雨才有雷声，走雨雪那一路
	var out := {}
	for k in got:
		out[k] = Lang.t("、").join(got[k])
	return out

var _thunder := AudioStreamPlayer.new()
var thunders := 0                  ## 响过几次雷（测试用）

## 一条混音线；已经有了就直接用
static func bus(name_: String) -> int:
	var i := AudioServer.get_bus_index(name_)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, name_)
	return i

static func loud(name_: String, v: float, extra := 0.0) -> void:
	var i := bus(name_)
	AudioServer.set_bus_mute(i, v < 0.005)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)) * 1.6 + extra)      # 推子推到一半，听着大约就是一半

func _ready() -> void:
	var i := bus("Outside")
	while AudioServer.get_bus_effect_count(i) > 0:
		AudioServer.remove_bus_effect(i, 0)
	AudioServer.add_bus_effect(i, _low)
	_low.cutoff_hz = 2500
	for x in ["Weather", "Rain", "Water"]:         # 天气、雨雪和水声都从窗外那条线出去（隔墙变闷）
		AudioServer.set_bus_send(bus(x), "Outside")
	_thunder.bus = "Rain"
	add_child(_thunder)
	room.thunder.connect(_on_thunder)
	_knock.stream = load(FOLDER % "knock")
	_knock.bus = "Water"
	_knock.unit_size = 7.0
	_knock.max_distance = 45.0
	add_child(_knock)
	room.changed.connect(tune)
	tune()

## 昼夜、天气或者窗外换了：该有的声音慢慢进来，不该有的慢慢出去
func tune() -> void:
	if room.scenery == null or Mats.time.is_empty():
		return
	var sc := room.scenery
	if not sc.knock.is_connected(_on_knock):
		sc.knock.connect(_on_knock)
	var m := room._mood()
	when = "rain" if m["rain"] > 0.0 else "snow" if m["flakes"] > 0.0 else "night" if m["sun_raw"] < 0.75 else "day"
	var set_: Dictionary = sc.data.get("sounds", {})
	for l in _layers.values():
		l["want"] = 0.0
	for x in set_.get(when, []):
		if not _layers.has(x[0]):
			var s := load(FOLDER % x[0]) as AudioStreamOggVorbis
			if s == null:
				push_warning("没有这个声音：%s" % x[0])
				continue
			s.loop = true
			var p := AudioStreamPlayer.new()
			p.stream = s
			p.bus = "Water" if x[0] in WATER else "Rain" if x[0] in WET else "Weather"
			add_child(p)
			_layers[x[0]] = {"p": p, "db": 0.0, "want": 0.0, "cur": 0.0}
		_layers[x[0]]["want"] = 1.0
		_layers[x[0]]["db"] = float(x[1]) + float(Mats.weather.get("hush", 0.0))      # 天气文件的 hush：整体压低几分贝（山城起雾，车声闷一点）
	_knock.volume_db = float(set_.get("knock", -80.0))

func _on_knock(at: Vector3) -> void:
	if _knock.volume_db > -60.0 and Prefs.take("outside", 0.6) * part("water") > 0.0 and when != "snow":      # 下雪天水冻住了
		_knock.global_position = at
		_knock.play()

## 打雷：近的脆、响，远的闷、轻；几种雷声换着用
func _on_thunder(near: bool) -> void:
	if Prefs.take("outside", 0.6) * part("rain") <= 0.0:
		return
	var pick: String = (["thunder_near", "thunder_near2"] if near else ["thunder_far", "thunder_far2"]).pick_random()
	var s := load(FOLDER % pick) as AudioStream
	if s == null:
		return
	thunders += 1
	_thunder.stream = s
	_thunder.volume_db = (-4.0 if near else -9.0) + randf_range(-2.0, 1.0)
	_thunder.pitch_scale = randf_range(0.9, 1.08)
	_thunder.play()

## 高级设置里某一路的大小，0 到 1
static func part(name_: String) -> float:
	for p in PARTS:
		if p[0] == name_:
			return float(Prefs.take("vol_" + name_, p[2]))
	return 1.0

## 正在响的，测试和面板用
func on() -> Array:
	return _layers.keys().filter(func(k): return _layers[k]["want"] > 0.0)

func _process(dt: float) -> void:
	var v: float = Prefs.take("outside", 0.6)
	_look -= dt
	if _look <= 0.0:
		_look = 0.15
		near = move_toward(near, _nearness(), 0.12)
		_low.cutoff_hz = lerpf(2500.0, 13000.0, near * near)
		loud("Outside", v, 7.0 + WALL * (1.0 - near))
		loud("Weather", part("weather"))
		loud("Rain", part("rain"))
		loud("Water", part("water"))
		loud("Keys", v * part("keys"), 3.5)              # 环境音在默认的 0.6 时，键盘声和说话声保持原来的大小
		loud("Voices", v * part("voices"), 3.5)
	for l in _layers.values():
		var p: AudioStreamPlayer = l["p"]
		l["cur"] = move_toward(l["cur"], l["want"] if v > 0.0 else 0.0, dt / FADE)
		if l["cur"] > 0.001:
			p.volume_db = linear_to_db(l["cur"]) + l["db"]
			if not p.playing:
				p.play(randf() * p.stream.get_length() * 0.9)
		elif p.playing:
			p.stop()

## 只算自己这间屋的窗：隔壁的窗隔着墙，听不清
func _nearness() -> float:
	var at := Vector2(player.global_position.x, player.global_position.z)
	var r := room.room_at(at)
	if r.is_empty():
		return 1.0
	var rc := Rect2(r["x"], r["z"], r["w"], r["d"]).grow(0.2)
	var best := 99.0
	for o in room.layout["openings"]:
		if (o["type"] == "window" or o.get("outside", false)) and rc.has_point(Vector2(o["x"], o["z"])):
			var half: float = o["w"] / 2.0
			var along: bool = absf(o["z"] - rc.position.y) < 0.5 or absf(o["z"] - rc.end.y) < 0.5      # 窗开在南北墙上，还是东西墙上
			var d := at - Vector2(o["x"], o["z"])
			var q := Vector2(maxf(absf(d.x) - half, 0.0), d.y) if along else Vector2(d.x, maxf(absf(d.y) - half, 0.0))
			best = minf(best, q.length())
	return 1.0 - smoothstep(0.8, 5.5, best)
