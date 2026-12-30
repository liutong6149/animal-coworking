class_name Wardrobe
extends PanelContainer
## 换装：按 F3，给面前的员工换动物、花色和配饰，边挑边生效
signal left
signal picked(id: String, look: String, style: Dictionary)
var rows := LookRows.new()
var _pet := PetView.new(Vector2(300, 340))
var _who := ""
var _dress: Dictionary = {}
var _title := Hud.label("", 22, "#26324a")

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud.box("#f7f4ea", 18, 22))
	visible = false
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	h.add_child(_pet)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	v.add_child(rows)
	var b := HBoxContainer.new()
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_theme_constant_override("separation", 10)
	var any := Hud.button(Lang.t("随便来一套"))
	any.pressed.connect(rows.dice)
	var ok := Hud.button(Lang.t("好了"))
	ok.pressed.connect(func(): left.emit())
	b.add_child(any)
	b.add_child(ok)
	v.add_child(b)
	h.add_child(v)
	add_child(h)
	rows.changed.connect(func(l, s):
		_pet.wear(l, _dress, s)
		picked.emit(_who, l, s))

func open(e: Dictionary, dress: Dictionary) -> void:
	_who = e["id"]
	_dress = dress
	_title.text = Lang.t("给%s换个样子") % e["name"]
	rows.put(e["look"], e["style"] if e.get("style") else {})
	_pet.wear(rows.look, dress, rows.style)
	visible = true
	_pet.on(true)

func close() -> void:
	visible = false
	_pet.on(false)
