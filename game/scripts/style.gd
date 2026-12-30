class_name Style
extends RefCounted
## 每只小动物的打扮：{coat: 花色, wear: [戴的东西], seed: 花纹和颜色的随机数}。空的就是这种动物原本的样子。
## 花色写在 data/looks/*.json 的 coats，能戴什么写在 data/wears.json。
static var _looks: Dictionary = {}
static var _wears: Dictionary = {}
const HEAD := ["top", "side"]              ## 戴头上的和其他的可以各来一件

static func look(id: String) -> Dictionary:
	if not _looks.has(id):
		_looks[id] = Mats.read_json("res://data/looks/%s.json" % id)
	return _looks[id]

static func wears() -> Dictionary:
	if _wears.is_empty():
		_wears = Mats.read_json("res://data/wears.json")
	return _wears

static func item(id: String) -> Dictionary:
	return wears()["items"].get(id, {})

static func coats(id: String) -> Array:
	return look(id).get("coats", [])

static func coat(id: String, style: Dictionary) -> Dictionary:
	for c in coats(id):
		if c["id"] == style.get("coat", "base"):
			return c
	return {}

## 这种动物能戴的，按戴在头上还是别处分
static func fits(id: String, on_head: bool) -> Array:
	var no: Array = look(id).get("no", [])
	return wears()["items"].keys().filter(func(k): return (item(k)["at"] in HEAD) == on_head and k not in no and not item(k).get("outfit", false))      # outfit：只跟着场景的制服戴（头盔、徽章），不随机、不在换装里列

static func worn(id: String, style: Dictionary) -> Array:
	return (style["wear"] if style.has("wear") else look(id).get("accessories", [])).filter(func(k): return not item(k).is_empty())

## 花色盖在原本的样子上，得到最后的形象
static func full(id: String, style: Dictionary) -> Dictionary:
	var d := look(id).duplicate()
	var c := coat(id, style).duplicate()
	c.erase("name")
	d.merge(c, true)
	d["accessories"] = worn(id, style)
	if style.has("seed"):
		var t: Array = wears()["tints"]
		d["accent"] = t[int(style["seed"]) % t.size()]
	return d

static func random(id: String) -> Dictionary:
	var w := []
	for h in [true, false]:
		if randf() < 0.5:
			w.append(fits(id, h).pick_random())
	return {"coat": coats(id).pick_random()["id"], "wear": w, "seed": randi() % 10000}

static func key(id: String, style: Dictionary) -> String:
	return "%s/%s/%s/%d" % [id, style.get("coat", "base"), ",".join(worn(id, style)), int(style.get("seed", -1))]
