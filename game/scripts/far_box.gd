class_name FarBox
extends ScrollContainer
## 在哪里找对话：这台电脑上默认的位置、另外加的文件夹和 WSL；远程电脑连了哪几台、各自怎样。
## 登录用玩家自己的 ssh 密钥，这里不收密码。
signal ask(what: String, m: Dictionary)      ## add 加或改 / remove 不看了 / find 找一找
signal say(text: String)
var _box := VBoxContainer.new()
var _here := VBoxContainer.new()             ## 这台电脑上的几处
var _found := HFlowContainer.new()           ## 找一找找到的
var _list := VBoxContainer.new()
var _tips := HFlowContainer.new()
var _tips_box := ScrollContainer.new()       ## 已有的名字多时，在两行高的一格里滚动
var _tips_cap := Hud.label(Lang.t("你的 ssh 设置里已有的，点一下就连："), 14, "#6b7488")
var _host := LineEdit.new()
var _name := LineEdit.new()
var _port := LineEdit.new()
var _key := LineEdit.new()
var _dir := LineEdit.new()
var _was := {}                               ## 正在改哪一处：{"was": 名字, "wsl": …}
var _more := VBoxContainer.new()
var _more_btn := Hud.button(Lang.t("更多 ▸"), Lang.t("显示的名字、端口、密钥文件、对话放在哪个文件夹"))
var _add := Hud.button(Lang.t("连接"))
var _file := FileDialog.new()
var _folder := FileDialog.new()
const TALL := 330.0

func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_box)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.resized.connect(func(): custom_minimum_size.y = minf(_box.size.y, TALL))
	_box.add_theme_constant_override("separation", 7)
	_box.add_child(Hud.label(Lang.t("这台电脑"), 16))
	_here.add_theme_constant_override("separation", 5)
	_box.add_child(_here)
	var pick_dir := _small(Lang.t("＋ 加一个文件夹"), Lang.t("换过位置的、旧电脑拷来的：选 .claude 或 .codex 那个文件夹"))
	pick_dir.pressed.connect(func(): _folder.popup_file_dialog())
	var find := _small(Lang.t("找一找"), Lang.t("看看这台电脑上还有没有别的 .claude / .codex 文件夹") if Host.mac() else Lang.t("看看这台电脑上还有没有别的 .claude / .codex 文件夹，有没有装 WSL"))      # Mac 没有 WSL
	find.pressed.connect(func(): ask.emit("find", {"say": true}))
	for s in ["h_separation", "v_separation"]:
		_found.add_theme_constant_override(s, 5)
	_box.add_child(_row([pick_dir, find]))
	_box.add_child(_found)
	_folder.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_folder.access = FileDialog.ACCESS_FILESYSTEM
	_folder.use_native_dialog = true
	_folder.title = Lang.t("选存对话的文件夹（.claude 或 .codex）")
	_folder.dir_selected.connect(func(p): ask.emit("add", {"folder": p}))
	add_child(_folder, false, Node.INTERNAL_MODE_BACK)
	_box.add_child(Hud.label(Lang.t("远程电脑"), 16))
	_list.add_theme_constant_override("separation", 5)
	_box.add_child(_list)
	var row := _row([_edit(_host, Lang.t("地址：my-server 或 me@192.168.1.5"), 200), _more_btn, _add])
	_box.add_child(row)
	_more_btn.toggle_mode = true
	_more_btn.toggled.connect(func(on: bool):
		_more.visible = on
		_more_btn.text = Lang.t("更多 ▾") if on else Lang.t("更多 ▸"))
	_add.pressed.connect(submit)
	_more.visible = false
	_more.add_theme_constant_override("separation", 7)
	_port.size_flags_stretch_ratio = 0.5
	_more.add_child(_row([_edit(_name, Lang.t("显示的名字（可不填）"), 24), _edit(_port, Lang.t("端口 22"), 5)]))
	var pick := Hud.button(Lang.t("选…"))
	pick.pressed.connect(func(): _file.popup_file_dialog())
	_more.add_child(_row([_edit(_key, Lang.t("密钥文件（可不填，用默认的）"), 300), pick]))
	_more.add_child(_row([_edit(_dir, Lang.t("那边的对话文件夹（可不填，自己找 ~/.claude）"), 300)]))
	_box.add_child(_more)
	for s in ["h_separation", "v_separation"]:
		_tips.add_theme_constant_override(s, 5)
	_box.add_child(_tips_cap)
	_tips_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tips.resized.connect(func(): _tips_box.custom_minimum_size.y = minf(_tips.size.y, 88.0))
	_tips_box.add_child(_tips)
	_box.add_child(_tips_box)
	var note := Hud.label(Lang.t("用你自己的 ssh 密钥登录，游戏不收密码"), 14, "#6b7488")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(note)
	_file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file.access = FileDialog.ACCESS_FILESYSTEM
	_file.use_native_dialog = true
	_file.title = Lang.t("选私钥文件（不是 .pub 结尾的那个）")
	_file.file_selected.connect(func(p): _key.text = p)
	add_child(_file, false, Node.INTERNAL_MODE_BACK)

func _row(items: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	for x in items:
		h.add_child(x)
	return h

func _edit(l: LineEdit, hint: String, most: int) -> LineEdit:
	l.placeholder_text = hint
	l.max_length = most
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in ["normal", "focus"]:
		l.add_theme_stylebox_override(s, Hud.box("#ffffff", 10, 9))
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("#26324a"))
	l.add_theme_color_override("font_placeholder_color", Color("#9aa3b5"))
	l.add_theme_color_override("caret_color", Color("#26324a"))
	l.text_submitted.connect(func(_t): submit())
	return l

func submit() -> void:
	if _host.text.strip_edges() == "":
		say.emit(Lang.t("先填地址：ssh 后面写的那个"))
		return
	ask.emit("add", ({} if _was.has("wsl") else {"host": _host.text}).merged({"name": _name.text, "port": _port.text, "key": _key.text, "dir": _dir.text}).merged(_was))

## 后台收下了：表清空，等着填下一台。填得不对的留着给玩家改
func added() -> void:
	_was = {}
	_host.editable = true
	_add.text = Lang.t("连接")
	for l in [_host, _name, _port, _key, _dir]:
		l.clear()

func _edit_one(h: Dictionary) -> void:
	_was = {"was": h["name"]}
	if h.get("wsl"):
		_was["wsl"] = h["wsl"]
	_host.editable = not h.get("wsl")
	_host.text = "WSL " + h["wsl"] if h.get("wsl") else h["host"]
	_name.text = h["name"] if h["name"] != _host.text else ""
	_port.text = str(int(h["port"])) if h.get("port") else ""
	_key.text = h.get("key", "")
	_dir.text = h.get("dir", "")
	_add.text = Lang.t("改好了")
	_more_btn.button_pressed = true
	(_dir if h.get("wsl") else _host).grab_focus()
	ensure_control_visible.call_deferred(_host)

func set_hosts(m: Dictionary) -> void:
	for box in [_here, _list, _tips, _found]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var spots: Dictionary = m["here"] if m.get("here") is Dictionary else {}
	for k in [["claude", "Claude Code"], ["codex", "Codex"]]:
		if spots.get(k[0]) is Dictionary:
			_here.add_child(_spot(k[1], spots[k[0]]))
	for h: Dictionary in m["hosts"]:
		(_list if h.get("host") else _here).add_child(_line(h))
	for f: Dictionary in m.get("found", []):
		var b := _small(Lang.t("＋ ") + String(f["label"]).right(46), Lang.t("点一下就加上"))
		b.pressed.connect(func(): ask.emit("add", f["m"]))
		_found.add_child(b)
	_found.visible = _found.get_child_count() > 0
	for k: String in m.get("known", []):
		var b := _small(k, Lang.t("点一下就连这台"))
		b.pressed.connect(func(): ask.emit("add", {"host": k}))
		_tips.add_child(b)
	_tips_cap.visible = _tips.get_child_count() > 0
	_tips_box.visible = _tips_cap.visible

## 默认的位置：看到几段，漏了几段是为什么
func _spot(what: String, s: Dictionary) -> Control:
	var t := Lang.t("%s　%s") % [what, Lang.t("没有安装") if s.get("missing") else Lang.t("%d 段对话") % int(s["count"])]
	if s.get("gone"):
		t += Lang.t("，另有 %d 段没列出来：工作的文件夹已经不在了") % int(s["gone"])
	var l := Hud.label(t, 15)
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.tooltip_text = String(s.get("dir", "")) if s.get("dir") else Lang.t("Codex 自己的默认位置")
	return l

func _small(t: String, tip: String) -> Button:
	var b := Hud.button(t, tip)
	b.add_theme_font_size_override("font_size", 14)
	return b

func _line(h: Dictionary) -> Control:
	var bad: bool = h["error"] != "" and not h["busy"]
	var how: String = Lang.t("正在看……") if h["busy"] else h["error"] if bad else Lang.t("%d 段对话") % h["count"] if h["count"] else Lang.t("没有找到对话") + (Lang.t("。放在别的文件夹里的话，点“改”填上") if h.get("far", true) else "") if h["at"] else Lang.t("还没看")
	var t := Hud.label(Lang.t("%s　%s") % [h["name"], how], 15, "#b3541e" if bad else "#26324a")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	t.tooltip_text = String(h.get("where", ""))
	var items: Array = [t]
	if bad and h.get("host"):
		var c := _small(Lang.t("在终端里连一次"), Lang.t("开一个终端窗口用 ssh 连这台：第一次连要核对对方身份，也能看到完整的报错"))
		c.pressed.connect(func(): say.emit(Opener.ssh(h)))
		items.append(c)
	if h.get("host") or h.get("wsl"):
		var e := _small(Lang.t("改"), Lang.t("改名字、地址、端口、密钥文件、对话文件夹"))
		e.pressed.connect(func(): _edit_one(h))
		items.append(e)
	var x := _small(Lang.t("不看了"), Lang.t("只是不再列出来，那边的东西不动"))
	x.pressed.connect(func(): ask.emit("remove", {"name": h["name"]}))
	return _row(items + [x])
