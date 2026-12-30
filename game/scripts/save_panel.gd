class_name SavePanel
extends PanelContainer
## 存档：把整个公司（名册、房间、工位、许可、远程电脑、员工做的东西，加上这里的设置）存成一份；可以存好几份、读回来、开新档、导入别处拷来的。
## 读档和开新档要后台收好再重开，所以游戏会重开一次；换之前后台会自动把现在的公司存一份“自动备份”。
## 第一次开游戏（还没有名册）时也会打开，问从头开始还是读一份存档。
signal left
var _list := VBoxContainer.new()
var _name := LineEdit.new()
var _say := Hud.label("", 16, "#6b7488")
var _title := Hud.label(Lang.t("存档"), 26)
var _intro := Hud.label("", 17, "#4b566d")
var _new := Hud.button(Lang.t("开新档"), Lang.t("回到开局；员工做的文件不删，现在的公司先自动存一份"))
var _files := CheckBox.new()       ## 存的时候连员工做的东西一起存（大，平常不用：文件一直在公司文件夹里）
var _pick := FileDialog.new()
var _sure := ""                    ## 正在等第二下确认的是哪个按钮（读档、删、开新档都要点两下）
var _sure_t := 0.0
var _where := ""                   ## 存档放在电脑上哪个文件夹
var _items: Array = []
var first := false                 ## 第一次开游戏时打开的
var _save_row: HBoxContainer       ## 起名字、存一份那一行（第一次开游戏时没东西可存，收起来）
var dry := false                   ## 测试用：换档后不真的重开，只记下来
var switched := {}

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud.box("#f7f4ea", 18, 24))
	visible = false
	custom_minimum_size = Vector2(760, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	v.add_child(_title)
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_intro)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_name.placeholder_text = Lang.t("给这份存档起个名字")
	_name.max_length = 30
	_name.custom_minimum_size = Vector2(340, 40)
	_name.add_theme_font_size_override("font_size", 18)
	_name.text_submitted.connect(func(_t): _make())
	for st in ["normal", "focus"]:
		_name.add_theme_stylebox_override(st, Hud.box("#ffffff", 10, 11))
	_name.add_theme_color_override("font_color", Color("#26324a"))
	_name.add_theme_color_override("caret_color", Color("#26324a"))
	_name.add_theme_color_override("font_placeholder_color", Color("#9aa2b4"))
	row.add_child(_name)
	var mk := Hud.button(Lang.t("存一份"), Lang.t("同名的会被覆盖"))
	mk.pressed.connect(_make)
	row.add_child(mk)
	_files.text = Lang.t("带上员工的文件")
	_files.tooltip_text = Lang.t("拷到别的电脑时才需要，可能有几百 MB")
	_files.add_theme_font_size_override("font_size", 16)
	for st in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:      # 只设 font_color 的话，鼠标放上去用主题默认的白字，在浅色底上看不见（用户 2026-12-29）
		_files.add_theme_color_override(st, Color("#4b566d") if not st.contains("hover") else Color("#26324a"))
	row.add_child(_files)
	v.add_child(row)
	_save_row = row
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 300)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	sc.add_child(_list)
	v.add_child(sc)
	_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_say)
	var end := HBoxContainer.new()
	end.add_theme_constant_override("separation", 8)
	_new.pressed.connect(func(): _twice("new", _new, Lang.t("再点一次就开新档"), func(): _switch({"type": "save_new", "prefs": Prefs.all()})))
	end.add_child(_new)
	var imp := Hud.button(Lang.t("导入…"), Lang.t("加一份别处拷来的存档文件夹"))
	imp.pressed.connect(func(): _pick.popup_file_dialog())
	end.add_child(imp)
	var open := Hud.button(Lang.t("打开文件夹"))
	open.pressed.connect(func(): if _where != "": OS.shell_open(_where))
	end.add_child(open)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	end.add_child(gap)
	var x := Hud.button(Lang.t("关闭"))
	Pad.label(x, Lang.t("关闭"), "Esc")
	x.pressed.connect(func(): left.emit())
	end.add_child(x)
	v.add_child(end)
	_pick.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_pick.access = FileDialog.ACCESS_FILESYSTEM
	_pick.use_native_dialog = true
	_pick.title = Lang.t("选一个存档文件夹")
	_pick.dir_selected.connect(func(d: String):
		_say.text = Lang.t("在导入……")                  # 带员工文件的存档有几百 MB，要等一会儿
		Link.send({"type": "save_bring", "path": d}))
	add_child(_pick)
	Link.saves.connect(_got)
	Link.save_switch.connect(_switched)

## first：第一次开游戏，问从头开始还是读档
func open(is_first := false) -> void:
	first = is_first
	_title.text = Lang.t("欢迎来到动物工友会") if first else Lang.t("存档")
	_intro.text = Lang.t("从头开始就关掉这个窗口，或者读一份存档") if first else ""      # 存档页不再写长说明（用户 2026-12-29）
	_intro.visible = first
	_new.visible = not first
	_save_row.visible = not first
	_say.text = ""
	_sure = ""
	visible = true
	Link.send({"type": "saves"})

func close() -> void:
	visible = false

func _make() -> void:
	var n := _name.text.strip_edges()
	if n == "":
		_say.text = Lang.t("先给这份存档起个名字")
		return
	_say.text = Lang.t("在存……")
	Link.send({"type": "save_make", "name": n, "prefs": Prefs.all(), "files": _files.button_pressed})

func _got(m: Dictionary) -> void:
	_items = m.get("list", [])
	_where = String(m.get("home", ""))
	if m.get("done"):
		_say.text = String(m["done"])
		_name.text = ""
	for c in _list.get_children():
		c.queue_free()
	if _items.is_empty():
		_list.add_child(Hud.label(Lang.t("还没有存档"), 17, "#6b7488"))
	for it in _items:
		_list.add_child(_row(it))

func _row(it: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Hud.box("#ffffff" if not it.get("auto", false) else "#efeadb", 10, 10))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	var t := Hud.label(Lang.t("%s\n%s　%d 位员工%s　%s%s") % [it["name"], _when(float(it.get("at", 0))), int(it.get("people", 0)),
		Lang.t("　在星际战舰") if it.get("layout", "") == "starship" else "", _mb(int(it.get("bytes", 0))), Lang.t("　带文件") if it.get("files", false) else ""], 17, "#26324a")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	if it.get("foreign", false):                         # 别人给的：读进来只当看看他们的公司
		t.text += Lang.t("　别的电脑上存的")
		t.tooltip_text = Lang.t("不带许可、自动和远程电脑，员工都改成每次问你")
		t.mouse_filter = Control.MOUSE_FILTER_STOP
	h.add_child(t)
	var n: String = it["name"]
	var rd := Hud.button(Lang.t("读这份"), Lang.t("现在的公司先自动存一份"))
	rd.pressed.connect(func(): _twice("load:" + n, rd, Lang.t("再点一次就读档"), func(): _switch({"type": "save_load", "name": n, "prefs": Prefs.all()})))
	h.add_child(rd)
	var del := Hud.button(Lang.t("删掉"))
	del.visible = not first
	del.pressed.connect(func(): _twice("drop:" + n, del, Lang.t("再点一次就删"), func(): Link.send({"type": "save_drop", "name": n})))
	h.add_child(del)
	return p

## 读档、删、开新档要点两下：第一下按钮上写着“再点一次”，4 秒内再点才算
func _twice(key: String, b: Button, ask: String, then: Callable) -> void:
	if _sure == key and _sure_t > 0.0:
		_sure = ""
		then.call()
		return
	_sure = key
	_sure_t = 4.0
	b.set_meta("was", b.text)
	b.text = ask

func _process(dt: float) -> void:
	if _sure_t > 0.0:
		_sure_t -= dt
		if _sure_t <= 0.0:
			_sure = ""
			for b in find_children("*", "Button", true, false):
				if b.has_meta("was"):
					b.text = b.get_meta("was")
					b.remove_meta("was")

func _switch(m: Dictionary) -> void:
	_say.text = Lang.t("在换……游戏会重开一次")
	Link.send(m)

## 后台换好了存档、自己退出了：设置换成存档里的，游戏重开（开发版 start.ps1 接着开；封装版自己重开，再把后台带起来）
func _switched(m: Dictionary) -> void:
	switched = m
	if dry:
		return
	var prefs = m.get("prefs")
	if prefs is Dictionary and not (prefs as Dictionary).is_empty():
		Prefs.replace(prefs)
	if Reload.can():
		get_tree().quit(Reload.BOTH)
	elif OS.has_feature("template"):
		OS.set_restart_on_exit(true)
		get_tree().quit()
	else:
		_say.text = Lang.t("存档换好了：关掉游戏，再打开一次")

static func _when(t: float) -> String:
	if t <= 0.0:
		return ""
	var d := Time.get_datetime_dict_from_unix_time(int(t / 1000.0) + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return Lang.t("%d月%d日 %02d:%02d") % [d["month"], d["day"], d["hour"], d["minute"]]

static func _mb(b: int) -> String:
	return "%.1f MB" % (b / 1e6) if b >= 100000 else "%d KB" % maxi(1, b / 1000)
