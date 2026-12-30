class_name MoodPanel
extends PanelContainer
## 设置：按 O 打开。昼夜、天气、窗外、装潢，窗外声音和音乐的大小，挑歌、加自己的歌，画质；回到休息页、退出
signal left
signal rest
signal quit
signal chosen(what: String, id: String)       ## time / weather / scenery / theme / quality
signal paced                       ## 帧数上限或后台省电改了
signal want_saves                  ## 点了“存档…”
var juke: Jukebox
var chime: Chime                   ## 提醒音（举手、交付时）
var _rows: Dictionary = {}         ## what -> {id: 按钮}
var _lines: Dictionary = {}        ## what -> 那一行；极简模式里办公室才用得上的几行收起来
var _nap: Button
var _again: Button                 ## 重新载入（测试用）；等大家做完时变成“不等了”
var _ui_only := Hud.button(Lang.t("先只换界面"))
var _out := OptionButton.new()     ## 声音从哪出
var _phone_btn := {}               ## 手机遥控 关 / 开 两个按钮
var _phone_new := Hud.button(Lang.t("换钥匙"))
var _phone_say := Hud.label("", 15, "#4b566d")
var _phone_qr := TextureRect.new()      ## 手机扫这个就打开（刚换的钥匙也在里面）
var _songs := VBoxContainer.new()
var _play := Hud.button("")
var _say := Hud.label("", 16, "#6b7488")
var _files := FileDialog.new()
var _quit := Hud.button(Lang.t("退出游戏"), Lang.t("退出时会把新说的话接回原来的对话"))
var _busy := 0                     ## 几位还在忙：退出要按两下
var _advanced: VBoxContainer       ## 高级：几路声音分开调
var _parts := {}                    ## 高级里每一路那一行；名字跟着窗外换
var _sure := 0.0
var _left_scroll := ScrollContainer.new()   ## 左边一列的设置：太高放不下（比如展开了“高级”）就在框里滚
var _left_box: VBoxContainer
var _end_row: HBoxContainer             ## 最底下一排按钮：在滚动框外面
var _level_tag := Hud.label("", 15, "#6b7488")   ## 画质选“自动”时，旁边写着现在实际是哪档
var _top: HBoxContainer                 ## 上面一排：标题和分页标签
var _tabs := {}                         ## 页 id -> 标签按钮
var _pages := {}                        ## 页 id -> 那一页
var _tab_group := ButtonGroup.new()
var page_now := "scene"
var stats_page: VBoxContainer           ## 统计页：StatsView 放这里；空着时不显示标签
const ROWS := [["time", "昼夜 F2", "times"], ["weather", "天气 F5", "weather"], ["scenery", "窗外", "scenery"], ["theme", "装潢 F1", "themes"]]

func _ready() -> void:
	add_theme_stylebox_override("panel", Hud.box("#f7f4ea", 18, 22))
	visible = false
	var col := VBoxContainer.new()                   # 上面一排分页标签；中间是这一页（放在滚动框里）；最底下一排按钮（存档、退出……）在滚动框外面，永远看得见
	col.add_theme_constant_override("separation", 12)
	add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	_top = top
	var title := Hud.label(Lang.t("设置"), 22)
	title.custom_minimum_size.x = 72
	top.add_child(title)
	_left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_left_scroll)
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.custom_minimum_size.x = 640                # 换页时面板宽度不跳
	_left_scroll.add_child(holder)
	_left_box = holder
	get_viewport().size_changed.connect(_fit_left)
	# ---- 场景：办公楼还是飞船，昼夜、天气、窗外、装潢
	var v := _page("scene", Lang.t("场景"))
	_scenes(v)
	for r in ROWS:
		_picks(v, r)
	# ---- 声音：几路大小、高级、音乐、从哪出声
	var snd := _page("sound", Lang.t("声音"))
	_slider(snd, Lang.t("环境音"), "outside", 0.6, func(x): Prefs.keep("outside", x))
	_slider(snd, Lang.t("音乐"), "music", 0.5, func(x): juke.volume(x))
	_slider(snd, Lang.t("提醒音"), "chime", 0.6, func(x):      # 员工举手、交付时轻轻响一声；拉到 0 就关了。拖的时候试听一下
		if chime:
			chime.set_volume(x)
			chime.preview())
	(snd.get_child(-1) as Control).tooltip_text = Lang.t("员工举手等你点头、交付了的时候轻轻响一声（不说话）。拉到 0 就不响")
	var more := Hud.button(Lang.t("高级 ▸"), Lang.t("把环境音分开调：鸟叫虫鸣、雨雪雷声、水声、敲键盘、小动物说话"))
	more.toggle_mode = true
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	snd.add_child(more)
	var adv := VBoxContainer.new()
	adv.add_theme_constant_override("separation", 8)
	adv.visible = false
	snd.add_child(adv)
	more.toggled.connect(func(on):
		adv.visible = on
		more.text = Lang.t("高级 ▾") if on else Lang.t("高级 ▸")
		_fit_left.call_deferred())                     # 展开后变高：放不下就在框里滚，不把底下的按钮挤出屏幕
	for p in [["weather", Lang.t("　鸟叫虫鸣")], ["rain", Lang.t("　雨雪雷声")], ["water", Lang.t("　溪水竹筒")], ["keys", Lang.t("　敲键盘")], ["voices", Lang.t("　小动物说话")]]:
		var k: String = "vol_" + p[0]
		_slider(adv, p[1], k, Ambience.part(p[0]), func(x): Prefs.keep(k, x), 120)
		_parts[p[0]] = adv.get_child(-1)
		(adv.get_child(-1).get_child(1) as Control).custom_minimum_size.x = 182        # 和上面的滑块右边对齐
	_advanced = adv
	_output(snd)
	snd.add_child(HSeparator.new())
	var m := snd
	m.add_child(Hud.label(Lang.t("音乐"), 18, "#26324a"))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(430, 300)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_songs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_songs.add_theme_constant_override("separation", 4)
	sc.add_child(_songs)
	m.add_child(sc)
	m.add_child(_say)
	var ctl := HBoxContainer.new()
	ctl.add_theme_constant_override("separation", 8)
	m.add_child(ctl)
	for b in [[Lang.t("上一首"), func(): juke.step(-1)], [null, func(): juke.toggle()], [Lang.t("下一首"), func(): juke.step(1)]]:
		var x: Button = _play if b[0] == null else Hud.button(b[0])
		x.pressed.connect(b[1])
		ctl.add_child(x)
	_play.custom_minimum_size.x = 64
	for t in [[Lang.t("随机"), "shuffle"], [Lang.t("单曲循环"), "one"]]:
		var b := Hud.button(t[0])
		b.toggle_mode = true
		b.button_pressed = Prefs.take(t[1], false)
		b.toggled.connect(func(on): Prefs.keep(t[1], on))
		ctl.add_child(b)
	var add := Hud.button(Lang.t("＋ 加自己的音乐"), Lang.t("mp3、ogg、wav 都行。也可以把文件直接拖进窗口"))
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add.pressed.connect(func(): _files.popup_file_dialog())
	m.add_child(add)
	# ---- 画面：画质、帧数、极简模式、在后台时
	var gfx := _page("screen", Lang.t("画面"))
	_picks(gfx, ["quality", Lang.t("画质"), "quality"])
	var auto := Hud.button(Lang.t("自动"))                # 自动选画质（2026-12-30，新玩家默认）：放在三档后面，旁边写着现在实际是哪档
	auto.toggle_mode = true
	auto.pressed.connect(func(): chosen.emit("quality", "auto"))
	_rows["quality"]["auto"] = auto
	_lines["quality"].add_child(auto)
	_lines["quality"].add_child(_level_tag)
	_window_row(gfx)
	_either(gfx, Lang.t("帧数"), "fps", Power.default_fps(), [["30", "30"], ["60", "60"], [Lang.t("不限"), "0"]], Lang.t("每秒最多画几帧；越少越省显卡"))
	_either(gfx, Lang.t("极简模式"), "mini", false, [[Lang.t("关（看办公室）"), false], [Lang.t("开（只留名单和对话）"), true]], Lang.t("极简模式：不显示办公室，只留员工名单和对话，最省电脑。随时能换回来"))
	_either(gfx, Lang.t("在后台时"), "rest", true, [[Lang.t("省电"), true], [Lang.t("照常"), false]], Lang.t("切到别的窗口时每秒只画 %d 帧，员工照常干活") % Power.AWAY)
	# ---- 通用：语言、手机遥控
	var gen := _page("general", Lang.t("通用"))
	_either(gen, "语言 Language", "lang", Lang.now(), [["中文", "zh"], ["English", "en"]], Lang.t("换语言要把画面重开一次，正在干活的员工不受影响"))     # 两种语言都写上，看不懂现在这种的也找得到
	gen.add_child(HSeparator.new())
	_phone(gen)
	gen.add_child(HSeparator.new())
	var logs := Hud.button(Lang.t("导出日志"))     # 报问题用：打成 zip 放到桌面（2026-12-30）
	logs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	logs.pressed.connect(export_logs)
	gen.add_child(logs)
	Link.logs_exported.connect(_logs_done)
	gen.add_child(HSeparator.new())
	gen.add_child(Pad.help())                     # 手柄键位表（pad.gd）
	# ---- 统计：动物工友会3 的 StatsView 放进来；这一页空着时不显示标签
	stats_page = _page("stats", Lang.t("统计"))
	stats_page.add_child(StatsView.new())
	show_page(Prefs.pick("settings_page", _pages.keys(), "scene"))
	var ok := Hud.button(Lang.t("好了"))
	ok.pressed.connect(func(): left.emit())
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(gap)
	var end := HBoxContainer.new()
	end.add_theme_constant_override("separation", 8)
	col.add_child(end)
	_end_row = end
	end.add_child(ok)
	var nap := Hud.button(Lang.t("回到休息页"), Lang.t("镜头自己到处看看，按任意键回来"))
	_nap = nap
	nap.pressed.connect(func(): rest.emit())
	end.add_child(nap)
	var sv := Hud.button(Lang.t("存档…"), Lang.t("把整个公司存成一份、读回以前的、开新档"))
	sv.pressed.connect(func(): want_saves.emit())
	end.add_child(sv)
	_quit.pressed.connect(_ask_quit)
	end.add_child(_quit)
	var again := Hud.button(Lang.t("重新载入（测试用）"), Lang.t("改了游戏以后用：只改了画面就马上换，员工照常干活；后台也改了就等大家这一轮做完再一起换"))
	again.visible = Reload.can()
	again.pressed.connect(func():
		if Reload.waiting:
			Link.send({"type": "reload", "cancel": true})
		else:
			Link.send({"type": "reload"}))
	end.add_child(again)
	_again = again
	_ui_only.tooltip_text = Lang.t("不等了：画面的改动马上换上，后台照常跑，正在干活的不打断。后台的改动等下次重新载入或重开游戏再生效，这之间新功能里要靠后台的那部分先用不了")
	_ui_only.visible = false
	_ui_only.pressed.connect(Reload.ui_only)
	end.add_child(_ui_only)
	_files.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_files.access = FileDialog.ACCESS_FILESYSTEM
	_files.use_native_dialog = true
	_files.title = Lang.t("挑几首歌")
	_files.filters = PackedStringArray([Lang.t("*.mp3,*.ogg,*.wav;音乐")])
	_files.files_selected.connect(func(p): took(p))
	add_child(_files)
	juke.changed.connect(refresh)

## 一键导出日志（2026-12-30）：后台把日志打成 zip、脱敏，放到桌面；好了在资源管理器 / 访达里选中它
func export_logs() -> void:
	Link.send({"type": "export_logs", "desktop": OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP), "logs": ProjectSettings.globalize_path("user://logs"), "info": logs_info()})

## 给日志附上的这台电脑的情况：版本、系统、显卡、内存、画质设置。没有任何私人的东西
func logs_info() -> Dictionary:
	var mem: Dictionary = OS.get_memory_info()
	var screen: Vector2i = DisplayServer.screen_get_size()
	var win: Vector2i = get_window().size
	return {
		"version": String(ProjectSettings.get_setting("application/config/version", "dev")),
		"packaged": OS.has_feature("template"),
		"godot": String(Engine.get_version_info().get("string", "")),
		"os": OS.get_name(), "os_version": OS.get_version(),
		"cpu": OS.get_processor_name(), "cores": OS.get_processor_count(),
		"gpu": RenderingServer.get_video_adapter_name(), "gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"gpu_driver": " ".join(OS.get_video_adapter_driver_info()),
		"renderer": RenderingServer.get_current_rendering_method(),
		"ram_gb": snappedf(float(mem.get("physical", 0)) / 1073741824.0, 0.1),
		"screen": "%dx%d" % [screen.x, screen.y], "window": "%dx%d" % [win.x, win.y],
		"model": OS.get_model_name(), "fanless": Power.fanless(),      # 自动画质（2026-12-30）：哪台电脑、是不是没风扇的 MacBook Air
		"screen_scale": DisplayServer.screen_get_scale(), "render_scale": snappedf(get_viewport().scaling_3d_scale, 0.01),      # Retina 上 3D 有没有按两倍的点画
		"lang": Lang.now(),
		"settings": {"quality": Prefs.take("quality", ""), "quality_auto": Prefs.take("quality_auto", ""), "fps": Prefs.take("fps", Power.default_fps()), "mini": Prefs.take("mini", false), "rest": Prefs.take("rest", true)},
	}

func _logs_done(file: String) -> void:
	var h: Node = Reload._hud()
	if h:
		h.toast(Lang.t("日志已导出到桌面"), 4.0)
	Opener.reveal(file)

## 设置分成几页（用户 2026-12-29：一页太长）：上面一排标签，点哪个显示哪页
func _page(id: String, words: String) -> VBoxContainer:
	var b := Hud.button(words)
	b.toggle_mode = true
	b.button_group = _tab_group
	b.pressed.connect(func(): show_page(id))
	_top.add_child(b)
	_tabs[id] = b
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.visible = false
	_left_box.add_child(v)
	_pages[id] = v
	return v

func show_page(id: String) -> void:
	if not _pages.has(id) or not _tabs[id].visible:
		id = "scene"
	for k in _pages:
		_pages[k].visible = k == id
		_tabs[k].set_pressed_no_signal(k == id)
	page_now = id
	Prefs.keep("settings_page", id)
	_fit_left.call_deferred()

## 一行选项，照 data 里那个文件夹有几个文件就有几个
func _picks(v: VBoxContainer, r: Array) -> void:
	var line := _line(v, Lang.t(r[1]))
	_rows[r[0]] = {}
	_lines[r[0]] = line
	for id in Mats.list("res://data/" + r[2]):
		var d := Mats.read_json("res://data/%s/%s.json" % [r[2], id])
		var b := Hud.button(d.get("name", id))
		b.toggle_mode = true
		b.set_meta("order", float(d.get("order", 5)))
		b.set_meta("scene", String(d.get("scene", "office")))      # 窗外按场景分（太空只给星际战舰），mark() 里藏起别的场景的
		b.set_meta("only", d.get("scenery", []))                   # 昼夜、天气还可以只配某几种窗外
		b.pressed.connect(func(): chosen.emit(r[0], id))
		_rows[r[0]][id] = b
	var bs: Array = _rows[r[0]].values()
	bs.sort_custom(func(a, b): return a.get_meta("order") < b.get_meta("order"))
	for b in bs:
		line.add_child(b)

## 场景（办公楼、星际战舰……）：做好了的（ready）才列出来，只有一种就不显示这一行。极简模式里也留着
func _scenes(v: VBoxContainer) -> void:
	var line := _line(v, Lang.t("场景"))
	_rows["scene"] = {}
	var bs := []
	for id in Mats.list("res://data/scenes"):
		var d := Mats.read_json("res://data/scenes/%s.json" % id)
		if not d.get("ready", false):
			continue
		var b := Hud.button(String(d.get("name", id)), Lang.t("员工跟着一起过去，各自的工位按那边的格局安排"))
		b.toggle_mode = true
		b.set_meta("order", float(d.get("order", 5)))
		b.pressed.connect(func(): chosen.emit("scene", id))
		_rows["scene"][id] = b
		bs.append(b)
	bs.sort_custom(func(a, b): return a.get_meta("order") < b.get_meta("order"))
	for b in bs:
		line.add_child(b)
	line.visible = bs.size() > 1

## 一行直接写进设置的选项
func _either(v: VBoxContainer, words: String, key: String, fallback: Variant, among: Array, tip: String) -> void:
	var line := _line(v, words)
	var bs := []
	for x in among:
		var b := Hud.button(x[0], tip)
		b.toggle_mode = true
		b.button_pressed = Prefs.take(key, fallback) == x[1]
		bs.append(b)
		line.add_child(b)
		b.pressed.connect(func():
			for y in bs:
				y.set_pressed_no_signal(y == b)
			Prefs.keep(key, x[1])
			if key == "mini":
				chosen.emit("mini", "1" if x[1] else "0")
			if key == "lang":
				chosen.emit("lang", x[1])
			paced.emit())

## 显示方式：窗口 / 全屏（2026-12-30，Mac 上 F11 被系统占了）。记进设置；F11、Mac 的 ⌃⌘F 和绿色按钮换了也跟着亮（window_mode.gd）
var _win_btns := []
func _window_row(v: VBoxContainer) -> void:
	var line := _line(v, Lang.t("显示方式"))
	var tip := Lang.t("快捷键：%s") % ("⌃⌘F" if Keys.mac() else "F11 / Alt+Enter")
	for x in [[Lang.t("窗口"), false], [Lang.t("全屏"), true]]:
		var b := Hud.button(x[0], tip)
		b.toggle_mode = true
		b.pressed.connect(func():
			WindowMode.set_full(x[1])
			_sync_window())
		line.add_child(b)
		_win_btns.append([b, x[1]])
	_sync_window()

func _sync_window() -> void:
	if WindowMode.me and not WindowMode.me.changed.is_connected(_on_window):
		WindowMode.me.changed.connect(_on_window)
	var f := WindowMode.wanted()
	for p in _win_btns:
		p[0].set_pressed_no_signal(p[1] == f)

func _on_window(_full: bool) -> void:
	_sync_window()

func _line(v: VBoxContainer, words: String, wide := 72) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var cap := Hud.label(words, 16, "#6b7488")
	cap.custom_minimum_size.x = wide
	h.add_child(cap)
	v.add_child(h)
	return h

func _slider(v: VBoxContainer, words: String, key: String, fallback: float, then: Callable, wide := 72) -> void:
	var h := _line(v, words, wide)
	var s := HSlider.new()
	s.custom_minimum_size = Vector2(230, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.max_value = 1.0
	s.step = 0.05
	s.value = Prefs.take(key, fallback)
	s.focus_mode = Control.FOCUS_NONE
	var bar := Hud.box("#d9d1bb", 4, 0)
	bar.content_margin_top = 4
	bar.content_margin_bottom = 4
	var full := Hud.box("#4a6fa8", 4, 0)
	s.add_theme_stylebox_override("slider", bar)
	s.add_theme_stylebox_override("grabber_area", full)
	s.add_theme_stylebox_override("grabber_area_highlight", full)
	var n := Hud.label("", 16, "#6b7488")
	var tell := func(x): n.text = "%d" % roundi(x * 100) if x > 0.0 else Lang.t("关")
	tell.call(s.value)
	s.value_changed.connect(func(x):
		then.call(x)
		tell.call(x))
	h.add_child(s)
	h.add_child(n)

func took(paths: Array) -> void:
	_say.text = juke.add(paths)

func open(cur: Dictionary, busy := 0) -> void:
	_sync_window()
	_tabs["stats"].visible = stats_page.get_child_count() > 0
	if not _tabs[page_now].visible:
		show_page("scene")
	mark(cur)
	_list_outputs()
	_busy = busy
	_sure = 0.0
	_quit.text = Lang.t("退出游戏")
	_say.text = ""
	refresh()
	visible = true
	_fit_left.call_deferred()

## 左边一列有多高：放得下就全显示（不出滚动条），放不下就限高、在框里滚；最底下一排按钮在框外，一直看得见
func _fit_left() -> void:
	if not is_inside_tree() or _left_box == null:
		return
	var want := _left_box.get_combined_minimum_size()
	for k in _pages:                                  # 按最高的那页定高度，换页时面板不跳（放不下才在框里滚）
		want.y = maxf(want.y, (_pages[k] as Control).get_combined_minimum_size().y)
	var room := get_viewport_rect().size.y - 44.0 - 24.0 - _end_row.get_combined_minimum_size().y - _top.get_combined_minimum_size().y - 24.0      # 面板上下边距、离屏幕边一点、上面的标签、底下那排按钮
	_left_scroll.custom_minimum_size = Vector2(want.x + 14.0, clampf(want.y, minf(want.y, 160.0), maxf(room, 160.0)))

func mark(cur: Dictionary) -> void:
	_name_parts(String(cur.get("scenery", "")))
	for what in _rows:
		for id in _rows[what]:
			_rows[what][id].set_pressed_no_signal(cur.get(what, "") == id)
	var lv: Button = _rows.get("quality", {}).get(cur.get("level", ""), null)
	_level_tag.visible = cur.get("quality", "") == "auto" and lv != null
	_level_tag.text = Lang.t("（%s）") % lv.text if lv else ""
	for what in ["scenery", "time", "weather", "theme"]:   # 窗外、昼夜、天气、装潢按场景分（战舰有自己的几种），藏起别的场景的
		for id in _rows.get(what, {}):
			var b: Button = _rows[what][id]
			var only: Array = b.get_meta("only", [])
			b.visible = b.get_meta("scene", "office") == cur.get("scene", "office") and (only.is_empty() or cur.get("scenery", "") in only)

## “高级”里窗外那几路按这套窗外实际有的声音起名字；这套窗外没有的那一路收起来
func _name_parts(scenery: String) -> void:
	var f := "res://data/scenery/%s.json" % scenery
	if scenery == "" or not FileAccess.file_exists(f):
		return
	var names := Ambience.labels(Mats.read_json(f).get("sounds", {}))
	for k in names:
		if not _parts.has(k):
			continue
		var row: HBoxContainer = _parts[k]
		var cap: Label = row.get_child(0)
		var full: String = names[k]
		cap.text = Lang.t("　") + (full if full.length() <= 8 else full.left(7) + "…")
		cap.tooltip_text = full
		cap.mouse_filter = Control.MOUSE_FILTER_STOP
		row.visible = full != ""

func close() -> void:
	if visible:
		Link.send({"type": "prefs", "prefs": Prefs.all()})      # 设置改完了：告诉后台，自动存档带上
	visible = false

## 有人在忙就先问一声
## 极简模式：昼夜、天气、窗外、装潢、画质和休息页都看不见，收起来
func set_mini(on: bool) -> void:
	for k in _lines:
		_lines[k].visible = not on
	_nap.visible = not on
	_fit_left.call_deferred()

func _ask_quit() -> void:
	if _busy > 0 and _sure <= 0.0:
		_sure = 4.0
		_quit.text = Lang.t("有 %d 位还在忙，再按一次退出") % _busy
		return
	quit.emit()

## 声音从哪出：耳机、音箱、显示器……（用户 2026-12-28）。存在设置里，下次开游戏照这个；那个设备拔了就回到系统默认
func _output(v: VBoxContainer) -> void:
	var row := _line(v, Lang.t("声音从哪出"), 120)
	_out.custom_minimum_size.x = 300
	_out.fit_to_longest_item = false
	_out.clip_text = true
	_out.focus_mode = Control.FOCUS_NONE
	_out.add_theme_font_size_override("font_size", 16)
	for st in ["normal", "hover", "pressed", "focus"]:
		_out.add_theme_stylebox_override(st, Hud.box("#e9e3d2" if st != "hover" else "#e1d9c3", 10, 9))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_out.add_theme_color_override(c, Color("#26324a"))
	_out.tooltip_text = Lang.t("游戏的音乐和声音从哪个设备出来。插上耳机以后打开这里，列表会更新")
	_out.item_selected.connect(func(i: int):
		var d: String = _out.get_item_metadata(i)
		Prefs.keep("audio_device", d)
		AudioServer.output_device = d)
	row.add_child(_out)
	_list_outputs()

## 重新列一遍声音设备（打开设置时也列一次：刚插上的耳机也能选）
func _list_outputs() -> void:
	_out.clear()
	var now := AudioServer.output_device
	for d in AudioServer.get_output_device_list():
		_out.add_item(Lang.t("跟着系统（默认）") if d == "Default" else d)
		_out.set_item_metadata(_out.item_count - 1, d)
		if d == now:
			_out.select(_out.item_count - 1)

## 开游戏时：用上次选的那个；不在了就用系统默认
static func use_output() -> void:
	var want: String = Prefs.take("audio_device", "Default")
	AudioServer.output_device = want if want in AudioServer.get_output_device_list() else "Default"

## 手机遥控：手机连着 Tailscale，打开这里写的地址、输一次钥匙，就能在手机上看员工、说话、批请示。开关存在后台
func _phone(v: VBoxContainer) -> void:
	var row := _line(v, Lang.t("手机遥控"))
	var title: Label = row.get_child(0)
	title.tooltip_text = Lang.t("手机装了 Tailscale、和这台电脑在同一个 Tailscale 里，就能用手机打开一个网页来遥控：看员工、说话、批请示、看做好的东西")
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	for p in [[Lang.t("关"), false], [Lang.t("开"), true]]:
		var b := Hud.button(p[0])
		b.toggle_mode = true
		b.pressed.connect(func():
			b.set_pressed_no_signal(not b.button_pressed)    # 等后台答复再标
			Link.send({"type": "phone_set", "on": p[1]}))
		_phone_btn[p[1]] = b
		row.add_child(b)
	_phone_new.tooltip_text = Lang.t("换一把新钥匙：以前记住钥匙的手机要重新输")
	_phone_new.pressed.connect(func(): Link.send({"type": "phone_set", "on": true, "again": true}))
	row.add_child(_phone_new)
	_phone_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_phone_say.custom_minimum_size.x = 240
	_phone_say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_phone_qr.custom_minimum_size = Vector2(168, 168)
	_phone_qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_phone_qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_phone_qr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_phone_qr.tooltip_text = Lang.t("用手机相机扫一下就打开")
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.add_child(_phone_qr)
	box.add_child(_phone_say)
	v.add_child(box)
	Link.phone.connect(phone_state)
	phone_state({"on": false})

## 后台说手机遥控现在怎样
func phone_state(m: Dictionary) -> void:
	var on: bool = m.get("on", false)
	for k in _phone_btn:
		_phone_btn[k].set_pressed_no_signal(k == on)
	_phone_new.visible = on
	var err := String(m.get("error", ""))
	if err != "":
		_phone_say.text = err
	elif on and String(m.get("url", "")) != "" and String(m.get("key", "")) != "":
		_phone_say.text = Lang.t("手机浏览器打开 %s　钥匙 %s") % [m["url"], m["key"]]
	elif on and String(m.get("url", "")) != "":
		_phone_say.text = Lang.t("手机浏览器打开 %s") % m["url"]
	else:
		_phone_say.text = ""
	_phone_say.visible = _phone_say.text != ""
	var rows: Array = m.get("qr", []) if on and err == "" and m.get("qr") is Array else []
	_phone_qr.texture = qr_texture(rows) if rows else null
	_phone_qr.visible = _phone_qr.texture != null

## 后台给的二维码（一行一个字符串，1 是黑格）画成图，四周留 4 格白边
static func qr_texture(rows: Array) -> Texture2D:
	var n := rows.size()
	var img := Image.create(n + 8, n + 8, false, Image.FORMAT_L8)
	img.fill(Color.WHITE)
	for y in n:
		var r := String(rows[y])
		for x in mini(n, r.length()):
			if r[x] == "1":
				img.set_pixel(x + 4, y + 4, Color.BLACK)
	return ImageTexture.create_from_image(img)

func _process(dt: float) -> void:
	if _again and _ui_only.visible != Reload.waiting:          # 正在等大家做完：多一个“先只换界面”
		_ui_only.visible = Reload.waiting
		_again.text = Lang.t("不等了，先不载入") if Reload.waiting else Lang.t("重新载入（测试用）")
	if _sure > 0.0:
		_sure -= dt
		if _sure <= 0.0:
			_quit.text = Lang.t("退出游戏")

func refresh() -> void:
	_play.text = Lang.t("暂停") if juke.playing else Lang.t("播放")
	for c in _songs.get_children():
		c.queue_free()
	for t in juke.list:
		var h := HBoxContainer.new()
		var on: bool = t["id"] == juke.now
		var b := Hud.button(("♪ " if on and juke.playing else "") + t["name"] + (Lang.t("　") + t["by"] if t["by"] else ""))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.set_pressed_no_signal(on)
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			if on:
				juke.toggle()
			elif not juke.play(t["id"]):
				_say.text = Lang.t("这首放不出来"))
		h.add_child(b)
		if t["mine"]:
			var x := Hud.button("×", Lang.t("从列表里拿掉（原来的文件不动）"))
			x.pressed.connect(func(): juke.remove(t["id"]))
			h.add_child(x)
		_songs.add_child(h)
