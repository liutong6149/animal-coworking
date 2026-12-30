class_name LookRows
extends VBoxContainer
## 挑动物、花色、头上戴的、别的配饰，一行一样，左右翻
signal changed(look: String, style: Dictionary)
var looks: Array[String] = []
var look := ""
var style: Dictionary = {}
var _says: Dictionary = {}
const ROWS := [["look", "动物"], ["coat", "花色"], ["head", "头上"], ["other", "配饰"]]

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	for r in ROWS:
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 8)
		var cap := Hud.label(Lang.t(r[1]), 16, "#6b7488")
		cap.custom_minimum_size.x = 44
		h.add_child(cap)
		for d in [-1, 0, 1]:
			if d == 0:
				var l := Hud.label("", 18, "#26324a")
				l.custom_minimum_size.x = 104
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				_says[r[0]] = l
				h.add_child(l)
			else:
				var b := Hud.button("‹" if d < 0 else "›")
				b.custom_minimum_size.x = 38
				b.pressed.connect(step.bind(r[0], d))
				h.add_child(b)
		add_child(h)

func put(id: String, s: Dictionary) -> void:
	look = id
	style = s
	if _says.is_empty():
		return
	_says["look"].text = Style.look(id)["species"]
	_says["coat"].text = Style.coat(id, s).get("name", Lang.t("原色"))
	for h in ["head", "other"]:
		var w := _wearing(h)
		_says[h].text = Style.item(w)["name"] if w else Lang.t("不戴")

func _wearing(row: String) -> String:
	for w in Style.worn(look, style):
		if w in Style.fits(look, row == "head"):
			return w
	return ""

func step(row: String, d: int) -> void:
	var s := style.duplicate(true)
	match row:
		"look":
			look = looks[posmod(looks.find(look) + d, looks.size())]
			s = Style.random(look)
		"coat":
			var ids := Style.coats(look).map(func(c): return c["id"])
			s["coat"] = ids[posmod(ids.find(s.get("coat", "base")) + d, ids.size())]
			s["seed"] = randi() % 10000                    # 花斑长在哪也重新来
		_:
			var list := [""] + Style.fits(look, row == "head")
			var now := _wearing(row)
			var next: String = list[posmod(list.find(now) + d, list.size())]
			var w := Style.worn(look, style).filter(func(x): return x != now)
			if next:
				w.append(next)
			s["wear"] = w
	put(look, s)
	changed.emit(look, style)

func dice() -> void:
	put(looks.pick_random(), {})
	put(look, Style.random(look))
	changed.emit(look, style)
