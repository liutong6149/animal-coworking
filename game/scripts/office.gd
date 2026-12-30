extends Node3D
## 主流程：搭场景，把后台消息分发到工位，安排谁走到哪里，处理玩家操作。
## 工位（stations）是家具，人（staff / helpers）是来坐的；_reconcile 不断让"人在哪"追上"人该在哪"。
var plan: Dictionary               ## 平面图文件：走廊、大门、开张时有哪些房间
var rooms: Array = []             ## 现在有哪些房间（玩家可以加减）
var layout: Dictionary             ## 展开成坐标的布局
var room := Room.new()
var player := Player.new()
var hud := Hud.new()
var placer := Placer.new()
var seating := Seating.new()
var lounge := Lounge.new()
var meeting := Meeting.new()
var caller := Caller.new()          ## 人事页里叫人过来说话
var pad := Pad.new()                ## 手柄
var budgets: Dictionary = {}        ## 各家额度；用完了的那家员工抱着箱子回家（lounge 的 home），看板写几点来上班
var ambience := Ambience.new()
var juke := Jukebox.new()
var chime := Chime.new()           ## 举手、交付时轻轻响一声（设置里调音量，0 是关）
var rest := Rest.new()             ## 休息页
var layout_id := ""               ## 用的是哪张平面图
var met := false                   ## 收到过后台的名册了
var _stood: Station                ## 正站在谁的屏幕前、站了多久：看过交付，就算看过了
var _stood_for := 0.0
var buddy: Animal                  ## 准星对着的小动物（能摸头、给糖）
var stations: Dictionary = {}     ## 工位编号 -> Station
var staff: Dictionary = {}        ## 员工编号 -> 数据
var helpers: Dictionary = {}      ## 临时帮手编号 -> 数据（desk、seen、gone 由这里填）
var works: Dictionary = {}        ## 员工或帮手编号 -> 做出来的东西
var deps: Dictionary = {}
var times: Array:                  ## 昼夜有哪几种：只列本场景的（文件里写 scene，不写算 office；战舰是向阳面、背阳面、深空）
	get:
		return _of_scene("times")
var themes: Array:                 ## 装潢同上：只列本场景的（战舰的装潢写 "scene": "ship"；办公楼的不写）。换到别的场景的装潢会缺槽、地板变粉
	get:
		return _of_scene("themes")
var looks := Mats.list("res://data/looks")
var time_id := "day"
var weathers: Array:               ## 天气同上（战舰是平静、流星雨、星云、跃迁）
	get:
		return _of_scene("weather")
var weather_id := "clear"
var levels := Mats.list("res://data/quality")
var quality_id := "medium"            ## 玩家选的：某一档，或者 "auto"（自动，新玩家默认）
var level_id := "medium"              ## 现在实际用的那一档（自动时由 auto_q 挑）
var auto_q = preload("res://scripts/auto_quality.gd").new(self)      ## 自动选画质（2026-12-30）
var power := Power.new()
var win := WindowMode.new()          ## 窗口 / 全屏（2026-12-30）
var minimal := false                  ## 极简模式（设置里切换）：不画办公室，只有员工名单和对话
var views: Array:                  ## 窗外有哪几套：只列本场景的（窗外文件里写 scene，不写算 office；太空只给星际战舰）
	get:
		return _of_scene("scenery")

## 默认的那个在不在清单里；不在就用清单里的第一个（比如落到外星球上，太空的“向阳面”就不能用了）
func _first(list: Array, fallback: String) -> String:
	return fallback if fallback in list or list.is_empty() else String(list[0])

## data 里某个文件夹中属于当前场景的那些（文件里的 scene，不写算 office），按 order 排。
## 昼夜、天气文件还可以写 scenery（只配哪几种窗外：太空的流星雨、外星球的白天黑夜……），不写就哪种窗外都行
func _of_scene(dir: String) -> Array:
	var view := String(plan.get("scenery", "")) if plan else ""
	var out := Mats.list("res://data/" + dir).filter(func(v):
		var d := Mats.read_json("res://data/%s/%s.json" % [dir, v])
		var only: Array = d.get("scenery", [])
		return String(d.get("scene", "office")) == Plan.scene and (only.is_empty() or view in only))
	out.sort_custom(func(a, b): return float(Mats.read_json("res://data/%s/%s.json" % [dir, a]).get("order", 5)) < float(Mats.read_json("res://data/%s/%s.json" % [dir, b]).get("order", 5)))
	return out
var target: Station
var dev := Dev.new()
var _free: Dictionary = {}        ## 不在工位上的人 -> {"a": 动物, "home": 是否正在回家}
var _placing: Dictionary = {}     ## {"hire": 资料} / {"person": 员工编号} / {"desk": 工位编号}
var _hire_desk := ""              ## 对着空工位招人时，直接坐这张
var _tidy_sure := 0.0             ## F4 要按两下
var _before: Array = []           ## 排整齐之前的摆法，可以换回来
var _remote_st := {}               ## 远程办公的人：一张看不见的工位（面板、屏幕、做过的东西靠它；不在楼里、不进找路）
var _sitting := {}                 ## 刚请后台坐下的人：几秒内不再重发
var _want_back := {}               ## 点了“回公司”的人：没空位要说一声
var _seat_soon := -1.0             ## 楼或桌子变了：过一会儿让坐不下的人回来坐
var _after: Array = []
var _boss: Station
var _boss_pc := Vector3.INF
var _tick := 0.0
const HELPER_STAY := 5.0          ## 帮手做完后再坐几秒，让人看清成果

func _ready() -> void:
	dev.office = self
	dev.parse()
	Prefs.start(dev.opt("prefs", "") if dev.testing() else "user://")
	if Lang.english():
		get_window().title = Lang.t("动物工友会")          # 窗口标题跟着语言（project.godot 里写的是中文名）
	if not dev.testing():
		MoodPanel.use_output()                          # 声音从上次选的设备出（耳机、音箱……）
	layout_id = dev.opt("layout", "studio" if dev.testing() else Prefs.pick("layout", Mats.list("res://data/layouts"), "starter"))
	plan = Mats.read_json("res://data/layouts/%s.json" % layout_id)
	Plan.use_scene(String(plan.get("scene", "office")))
	plan["scenery"] = dev.opt("scenery", Prefs.pick(_key("scenery"), views, plan["scenery"]))      # 窗外先定：昼夜、天气要按窗外挑
	time_id = dev.opt("time", Prefs.pick(_key("time"), times, _first(times, plan.get("time", "day"))))         # 昼夜、天气也按场景各记各的
	Mats.load_time(time_id)
	weather_id = dev.opt("weather", Prefs.pick(_key("weather"), weathers, _first(weathers, plan.get("weather", "clear"))))
	Mats.load_weather(weather_id)
	Mats.swap = plan.get("swap", {})                  # 按场景换家具（户型文件的 swap）
	Animal.desk_raise = float(plan.get("desk_raise", 0.0))      # 战舰的控制台：坐着打字的手抬高一点
	Mats.load_theme(dev.opt("theme", Prefs.pick(_key("theme"), themes, _first(themes, plan.get("theme", "clear_blue")))))      # 装潢、窗外按场景各记各的；记下的不是这个场景的就用户型自己的
	rooms = plan["rooms"]
	layout = Plan.expand(plan, rooms)
	add_child(room)
	room.build(layout)
	room.apply_weather(true)
	lounge.office = self
	lounge.auto = not dev.testing()
	add_child(lounge)
	lounge.setup(layout)
	_boss_desk()
	_place_boss()
	meeting.office = self
	caller.office = self
	add_child(caller)
	pad.office = self
	add_child(pad)
	add_child(meeting)
	meeting.setup(layout)
	add_child(player)
	ambience.room = room
	ambience.player = player
	add_child(ambience)
	add_child(juke)
	hud.mood.juke = juke
	add_child(chime)
	hud.mood.chime = chime
	var p: Dictionary = layout["player"]
	player.position = Vector3(p["x"], 0, p["z"])
	player.rotation_degrees.y = p["yaw"]
	add_child(hud)
	hud.meet.office = self
	hud.plan.office = self
	hud.plan.change.connect(func(list, drop): Link.send({"type": "rooms_set", "rooms": list, "drop": drop}))
	hud.plan.shift.connect(func(list, moved):
		Link.send({"type": "rooms_set", "rooms": list, "drop": []})
		if moved:
			Link.send({"type": "desks_arrange", "desks": moved}))
	hud.plan.arrange.connect(func(moved): Link.send({"type": "desks_arrange", "desks": moved}))      # 平面图里选了几位搬到别的房间
	hud.mood.chosen.connect(set_mood)
	hud.mood.paced.connect(power.apply)
	hud.mood.rest.connect(func():
		hud.close()
		start_rest())
	hud.mood.quit.connect(func():
		if not dev.testing():
			Link.close())
	Opener.dry = dev.testing()
	get_window().files_dropped.connect(func(paths):                                     # 拖进窗口：对话时是附件，开着设置时是歌
		if hud._panel.visible and hud._entry.visible:
			hud.attach(Array(paths))
		else:
			hud.toast(juke.add(paths), 4.0))
	hud.hire.looks = looks
	hud.wardrobe.rows.looks = looks
	hud.wardrobe.picked.connect(func(id, look, style): Link.send({"type": "look", "id": id, "look": look, "style": style}))
	hud.hire.office = self
	placer.nav = room.nav
	placer.player = player
	placer.office = self
	add_child(placer)
	hud.assign.connect(func(id, text, files):
		if not Link.send({"type": "assign", "id": id, "text": text, "files": files}):
			hud.unsend(id, text, files))                    # 没发出去：字和附件放回去，不丢
	hud.stop.connect(func(id): Link.send({"type": "stop", "id": id}))
	hud.fire.connect(func(id): Link.send({"type": "fire", "id": id}))
	hud.go_home.connect(func(id): Link.send({"type": "presence", "id": id, "value": "away"}))
	hud.set_auto.connect(func(id, on): Link.send({"type": "auto", "id": id, "on": on}))
	hud.answer.connect(func(id, how): Link.send({"type": "answer", "id": id, "how": how}))
	hud.revoke.connect(func(text): Link.send({"type": "revoke", "text": text}))
	hud.move_desk.connect(func(id):
		hud.close()
		start_move(_at(id)))
	hud.closed.connect(_resume)
	hud.board.pick.connect(_board_pick)
	hud.seen.connect(func(id): Link.send({"type": "seen", "id": id}))
	hud.hire.cancelled.connect(func():
		hud.hire.close()
		_resume())
	hud.hire.want_history.connect(func(again): Link.send({"type": "history", "again": again}))
	hud.hire.far.ask.connect(func(what, m): Link.send(m.merged({"type": "remote_" + what})))
	hud.hire.far.say.connect(func(t): hud.toast(t, 5.0))
	Link.remote_added.connect(func(_name): hud.hire.far.added())
	hud.hire.read.connect(hud.record.open)
	Link.remotes.connect(func(m):
		if m["hosts"].any(func(h): return h.get("far", false)):
			hud.alone = false                        # 加了远程电脑：有地方能用了
		hud.hire.far.set_hosts(m)
		hud.hire.set_far_tools(m.get("tools", {}))
		hud.hire.set_spots(m["hosts"].filter(func(h): return h.get("far", true)).map(func(h): return h["name"])))
	for w in [hud, hud.hire]:
		w.want_models.connect(func(d): Link.send({"type": "models", "department": d}))
	hud.model.connect(func(id, m): Link.send({"type": "model", "id": id, "model": m}))
	hud.effort.connect(func(id, l): Link.send({"type": "effort", "id": id, "effort": l}))
	hud.rename.connect(func(id, n): Link.send({"type": "rename", "id": id, "name": n}))
	hud.hire.dismiss.connect(func(id): Link.send({"type": "fire", "id": id}))
	hud.hire.recall.connect(_recall)
	hud.hire.tool_path.connect(func(id, p): Link.send({"type": "tool_path", "department": id, "path": p}))      # 没找到的那家：玩家自己指定程序在哪
	hud.hire.tools_rescan.connect(func(): Link.send({"type": "tools_rescan"}))
	hud.remote.connect(func(id, _on):                 # 回公司：和人事页“叫回来”一样（用户 2026-12-29）
		if staff.has(id):
			hud._from_board = false                    # 不回看板：要去摆工位、看 ta 走进来
			hud.close()
			_recall(id))
	hud.hire.talk.connect(func(id):
		hud.hire.close()
		_resume()
		if _hire_desk != "" and stations.has(_hire_desk) and stations[_hire_desk].occupant == "" and staff.has(id):      # 对着空工位打开的人事：在岗的这位挪过来坐（用户 2026-12-29）
			Link.send({"type": "sit", "id": id, "desk": {"id": _hire_desk}})
			_hire_desk = ""
			return
		if minimal or Hud.wfh(staff.get(id, {})):      # 极简模式、远程办公：直接打开对话
			_mini_pick(id)
			return
		var why: String = await caller.summon(id)
		if why:
			hud.toast(why))
	hud.hire.restyle.connect(func(id):
		hud.hire.close()
		if staff.has(id):
			start_wardrobe(staff[id]))
	hud.hire.confirmed.connect(_on_hire)
	seating.layout = layout
	seating.nav = room.nav
	placer.auto.connect(_auto_place)
	placer.placed.connect(_on_placed)
	placer.cancelled.connect(func():
		_placing = {}
		hud.sticky(""))
	Link.snapshot.connect(_on_snapshot)
	Link.desks.connect(func(l): on_desks(l, false))
	Link.rooms.connect(on_rooms)
	Link.employee.connect(func(e): on_employee(e, false))
	Link.helper.connect(func(h): on_helper(h, false))
	Link.fired.connect(_on_fired)
	Link.promoted.connect(_on_promoted)
	Link.ask.connect(hud.asks.add)
	Link.ask_done.connect(hud.asks.done)
	Link.grants.connect(hud.set_grants)
	Link.history.connect(hud.hire.set_history)
	Link.models.connect(hud.set_models)
	Link.budgets.connect(func(b):
		budgets = b
		hud.set_budgets(b)
		room.board.budgets = b
		room.board.refresh())
	Link.departments.connect(_take_deps)
	Link.detail.connect(hud.set_detail)
	Link.math.connect(hud.got_math)
	Link.works.connect(on_works)
	Link.preview.connect(Works.got)
	Link.problem.connect(hud.toast)
	if Prefs.too_new:                              # 设置文件是新版游戏写的：照着用、不往回写（prefs.gd）
		hud.toast(Lang.t("这是新版游戏存的，先升级游戏"))
	Link.news.connect(func(l): hud.toast("\n".join(l), 8.0))
	Link.sync.connect(hud.hire.set_sync)
	hud.hire.sync_picked.connect(func(on): Link.send({"type": "sync_set", "on": on}))
	Link.online_changed.connect(hud.set_online)
	rest.office = self
	add_child(rest)
	rest.left.connect(_wake)
	add_child(Stall.new())
	add_child(WorkClock.new(self))                 # 工作统计：员工面板开着的时间（设置里的统计页）
	add_child(dev)
	room.apply_time()
	get_viewport().size_changed.connect(_fit_quality)
	add_child(auto_q)
	auto_q.changed.connect(func(_l): hud.mood.mark(mood()))
	set_quality(dev.opt("quality", first_quality(dev.testing())))
	get_tree().create_timer(3.0).timeout.connect(_log_pixels)      # 窗口摆好（全屏）以后再记
	add_child(win)                                 # 窗口 / 全屏：设置、F11、Mac 的 ⌃⌘F、绿色按钮（window_mode.gd）
	win.start(not dev.testing())
	power.watch = not dev.testing()
	if power.watch:
		add_child(power)
	player.grab_mouse = not dev.testing()
	player.look(true)
	hud.mini_view.office = self
	hud.mini_view.pick.connect(_mini_pick)
	hud.mini_view.menu.connect(_mini_menu)
	set_mini(dev.opt("mini", "0") == "1" if dev.testing() else Prefs.take("mini", false) == true)
	if not dev.testing() and not minimal and not FileAccess.file_exists(Reload._file()):      # 刚重新载入的不进休息页
		start_rest(true)

func _exit_tree() -> void:
	Art.finish()

## 窗口很大时，3D 用较低分辨率渲染再放大（界面文字不受影响），保证流畅
func _fit_quality() -> void:
	var v := get_viewport()
	var k := minf(1.0, sqrt(float(room.quality["pixels"]) * 1e6 / maxf(1.0, _pixels())))
	v.scaling_3d_scale = k
	# TAA 和 FSR2 会把雨丝、雪花这种飞快的小东西抹掉，下雨下雪时换成 SMAA 和 FSR1
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if k >= 0.99 else Viewport.SCALING_3D_MODE_FSR2 if room.calm else Viewport.SCALING_3D_MODE_FSR
	v.msaa_3d = int(room.quality["msaa"]) as Viewport.MSAA
	v.use_taa = k >= 0.99 and room.calm
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if room.calm else Viewport.SCREEN_SPACE_AA_SMAA
	if _leaned:                                     # 极简模式：窗口改大小、换天气也别把抗锯齿开回来（见 _lean）
		v.msaa_3d = Viewport.MSAA_DISABLED
		v.use_taa = false
		v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

func _resume() -> void:
	hud.asks.fold(true)
	if minimal:                                    # 极简模式：没有可走的办公室，鼠标一直放开
		return
	player.frozen = false
	player.look(true)

## 休息页：界面收起来，镜头交给它
func start_rest(first := false) -> void:
	player.frozen = true
	player.look(false)
	if player.grab_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	hud.visible = false
	rest.start(first)
	_eyes()

## 第一次开游戏：打开存档面板问一声（关掉就是从头开始）
func _ask_first() -> void:
	if not _new_company:
		return
	_new_company = false
	player.frozen = true
	player.look(false)
	hud.saves.open(true)

func _wake() -> void:
	_ask_first.call_deferred()
	hud.visible = true
	player.cam.current = true
	_eyes()
	_resume()
	if staff.is_empty() and met and not hud._toast.visible:
		hud.toast(Lang.t("办公室还空着，按 %s 招第一位小动物") % Pad.key("N"), 8.0)

## 屏幕刷新快慢、小动物看向谁、窗外声大小，都跟着正在用的镜头
func _eye() -> Camera3D:
	return rest.cam if rest.on else player.cam

func _eyes() -> void:
	for st: Station in stations.values():
		st.viewer = _eye()
		if st.animal:
			st.animal.gaze_target = _eye()
	for id in _free:
		_free[id]["a"].gaze_target = _eye()
	ambience.player = rest.cam if rest.on else player

func _boss_desk() -> void:
	# 老板自己的桌子：电脑用来招人
	var st := Station.new()
	_boss = st
	add_child(st)
	st.build(true)
	var bc := String(plan.get("boss_chair", ""))     # 场景里老板坐的椅子另有一把（星际战舰的舰长椅）
	if bc != "" and ResourceLoader.exists("res://assets/models/props/%s.glb" % bc):
		var at := st._chair.transform
		st._chair.free()
		st._chair = Mats.prop(bc)
		st._chair.transform = at
		st.add_child(st._chair)
	st._unpack(true, true)
	st._plate.text = Words.say(Lang.t("老板"))              # 战舰上是“舰长”
	st.set_process(false)
	var v := st._screens[0]
	v.set_script(preload("res://scripts/boss_screen.gd"))
	v.visible = true
	_desk_solid(st)

func _place_boss() -> void:
	var b: Dictionary = layout["boss_desk"]
	_boss.position = Vector3(b["x"], 0, b["z"])
	_boss.rotation_degrees.y = b["rot"]
	_boss_pc = _boss.to_global(Vector3(0, 1.05, 0))
	room.nav.desks["__boss"] = Nav.footprint(b["x"], b["z"], b["rot"], true)
	room.nav.rebuild()

## 加了或拆了房间：整栋楼按新平面图重盖，人和桌子留在原处
## 房间清单没变、但楼要照新设置重盖一遍（比如舰桥的“飞船状态”去掉 / 挂回）
var _new_company := false          ## 第一次开游戏，等休息页过去再问从头开始还是读档

func rebuild() -> void:
	_stale = true
	on_rooms(rooms if rooms else [])

func on_rooms(list: Array) -> void:
	if list.is_empty():
		list = plan["rooms"]
	var stale := _stale                               # 刚换了平面图：房间清单一样（比如都是空的）也要整栋重盖
	_stale = false
	if list == rooms and not stale:
		return
	var fresh: bool = list.size() > rooms.size() and hud.plan.visible
	var bare := func(l): return l.map(func(r): return [r["id"], r["kind"], r["side"], r["x"], r.get("board")])      # 加了 / 去掉看板也要重盖
	var only_names: bool = not stale and bare.call(list) == bare.call(rooms)
	rooms = list
	layout = Plan.expand(plan, rooms.map(func(r): return r.merged({"name": Lang.named(String(r.get("name", "")))}, true)) if Lang.english() else rooms)      # 英文版：盖的时候存的是中文名（小工作舱 2）也显示成英文；存回后台的还是原名
	if only_names:
		room.rename(layout)
		seating.layout = layout
		hud.plan.refresh()
		return
	_before = []                                      # 盖了 / 拆了房间：F4 不能再“换回之前的摆法”（原来的位置可能在拆掉的房间里；用户 2026-12-29）
	_after = []
	_seat_soon = 0.6                                  # 多了地方：远程办公里坐不下的人回来坐
	room.build(layout)
	seating.layout = layout
	_place_boss()
	lounge.setup(layout)
	meeting.setup(layout)
	room.apply_time()
	if room.room_at(Vector2(player.position.x, player.position.z)).is_empty():       # 站着的那间拆了
		player.position = Vector3(layout["player"]["x"], 0, layout["player"]["z"])
	_reroute()
	hud.plan.refresh()
	if fresh:
		hud.toast(Lang.t("%s盖好了") % list[-1]["name"])
	if _seat_after:                                   # 为没座位的人自动盖的房间盖好了：接着排
		_seat_after = false
		_seat_all.call_deferred()

var _stale := false                ## 换了平面图，下一次 on_rooms 一定重盖
var _seat_after := false           ## 自动盖了一间放工位的房间，盖好后接着给没座位的人排
var _grew := false                 ## 下一次 _seat_all 是盖完房间后接着排的（排不进去就别再盖）

## 地形变了，正在进门的人改道
func _reroute() -> void:
	for st: Station in stations.values():
		if st.presence == "arriving":
			st.reroute(room.nav.path(st.animal.global_position, st.side_point()))

func _desk_solid(st: Station) -> void:
	room._solid(Vector3(2.0 if st.big else 1.8, 1.3, 0.96), Vector3(0, 0.65, -0.02), st)

# ---- 后台消息
func _on_snapshot(m: Dictionary) -> void:
	if m.get("first", false) and not dev.testing():       # 这台电脑上第一次开：问一声从头开始还是读档（休息页过后再问）
		_new_company = true
		if not rest.on:
			_ask_first.call_deferred()
	_take_deps(m["departments"])
	hud.hire.mock = m["mode"] == "mock"
	hud.alone = m.get("alone", false)             # 打包版不再自动进模拟模式（2026-12-29）：一家能用的都没有就说一声怎么办
	if hud.alone:
		hud.toast(Lang.t("没找到 Claude Code、Codex、Gemini 或 OpenCode：按 %s，装好后点“重新找一遍”，或者加一台远程电脑") % Pad.key("N"), 12.0)
	hud.set_mode(m["mode"])
	hud.set_grants(m["grants"])
	room.board.mode = Lang.t("模拟模式") if m["mode"] == "mock" else Lang.t("真实模式")
	works = m["works"]
	Works.forget_asked()
	var moved := _take_layout(m.get("layout", layout_id))
	on_rooms(m["rooms"] if m.get("rooms") else [])
	on_desks(m["desks"], true)
	var ids := []
	for e in m["employees"]:
		ids.append(e["id"])
		on_employee(e, true)
	for id in staff.keys():           # 断线期间离职的
		if not id in ids:
			_on_fired(id)
	var working := []
	for h in m["helpers"]:
		working.append(h["id"])
		on_helper(h, true)
	for id in helpers:
		if not id in working:
			helpers[id]["status"] = "done"
	hud.asks.clear()
	for a in m["asks"]:
		hud.asks.add(a)
	if m.get("plan", 0) < plan["version"]:            # 默认格局改过：工位跟着重排一次
		var to := seating.tidy(_desk_list(), _spawn())
		if to:
			Link.send({"type": "desks_arrange", "desks": to, "plan": plan["version"]})
			hud.toast(Lang.t("办公室换了新格局，工位都排回了默认位置"), 6.0)
	if moved:                                         # 换了场景：在这边没座位的人，系统给安排
		_seat_all()
		if met:
			hud.toast(Lang.t("到%s了") % _scene_name(Plan.scene), 4.0)
	met = true

func _take_deps(list: Array) -> void:
	for d in list:
		deps[d["id"]] = d
	if deps.values().any(func(d): return d.get("available", false) and not d.get("missing", false)):
		hud.alone = false                            # 重新找一遍、指定位置以后有一家能用了
	hud.hire.deps = deps
	hud.hire.refresh_deps()                          # 人事面板开着：哪家刚找到了，按钮马上能点

## 这家公司用的是另一张平面图（或者刚换了场景）：整栋楼换过来，下次开门直接用这张。换了返回 true
func _take_layout(id: String) -> bool:
	if id == layout_id or not id in Mats.list("res://data/layouts"):
		return false
	_clear_floor()                                    # 换楼：旧楼里的人和桌子先全部撤掉，等下按新楼的工位直接坐好
	layout_id = id
	var view: String = plan["scenery"]
	plan = Mats.read_json("res://data/layouts/%s.json" % id)
	var was := Plan.scene
	Plan.use_scene(String(plan.get("scene", "office")))
	if Plan.scene == was:                             # 同一种场景里换户型：窗外留着玩家选的
		plan["scenery"] = view
	else:                                             # 换了场景：装潢、窗外用玩家在那边选过的，没选过就用户型自己的
		plan["scenery"] = Prefs.pick(_key("scenery"), views, plan["scenery"])
		Mats.load_theme(Prefs.pick(_key("theme"), themes, _first(themes, plan.get("theme", "clear_blue"))))      # 以前在战舰上记成了办公楼的装潢（或反过来），就用户型自己的
		Mats.swap = plan.get("swap", {})              # 家具换成这个场景的（战舰：控制台、驾驶椅……）
		Animal.desk_raise = float(plan.get("desk_raise", 0.0))
		time_id = Prefs.pick(_key("time"), times, _first(times, plan.get("time", "day")))          # 昼夜、天气换成这个场景的
		Mats.load_time(time_id)
		weather_id = Prefs.pick(_key("weather"), weathers, _first(weathers, plan.get("weather", "clear")))
		Mats.load_weather(weather_id)
		_boss.queue_free()                            # 老板的桌子也换一套；位置等 on_rooms 里 _place_boss 摆
		_boss_desk()
	rooms = []
	_stale = true
	Prefs.keep("layout", id)
	var p: Dictionary = plan["player"]
	player.position = Vector3(p["x"], 0, p["z"])
	player.rotation_degrees.y = p["yaw"]
	hud.mood.mark(mood())                             # 设置里选中的按钮跟着换（场景、昼夜、天气、窗外、装潢；用户 2026-12-29：换到飞船后还亮着“办公楼”）
	auto_q.settle()                                   # 自动画质：换场景的那几秒不算
	return true

## 换场景前清场（2026-12-28）：在玩的、回家的、开会的、被叫到跟前的、正走在路上的，全都不管了；
## 旧楼的工位连同坐在上面的小动物一起撤掉（小动物不是工位的子节点，光撤桌子会把人留在原地，换到战舰就悬在太空里、叠成重影）。
## 两边的工位编号会重（都有 A1），不清掉的话旧工位会被直接挪过去，带着旧坐标上的人。
func _clear_floor() -> void:
	if player.seated:
		player.stand()
	lounge.reset()
	meeting.reset()
	caller.reset()
	for id in _free:
		if is_instance_valid(_free[id]["a"]):
			_free[id]["a"].queue_free()
	_free.clear()
	for id in stations.keys():
		var st: Station = stations[id]
		if is_instance_valid(st.animal):
			st.animal.queue_free()
		st.queue_free()
		room.nav.desks.erase(id)
	stations.clear()
	target = null
	_stood = null
	buddy = null
	helpers.clear()                                    # 帮手的桌子也跟着旧楼没了；还在干活的，等下快照里重新找桌子

func on_desks(list: Array, instant: bool) -> void:
	var keep := {}
	for d in list:
		keep[d["id"]] = true
		_put_desk(d, instant)
	for id in stations.keys():
		if not keep.has(id) and not stations[id].temp:
			_drop_desk(id)
	_seat_soon = 0.6
	room.nav.rebuild()
	player.position = room.nav.step_out(player.position)      # 桌子挪到了老板站的地方
	room.apply_time()
	lounge.replan()
	meeting.replan()
	_reroute()

func _put_desk(d: Dictionary, instant: bool) -> Station:
	var st: Station = stations.get(d["id"])
	var p := Vector3(d["x"], 0, d["z"])
	if st == null:
		st = Station.new()
		st.id = d["id"]
		add_child(st)
		st.build(d.get("big", false))
		st.viewer = _eye()
		_desk_solid(st)
		stations[st.id] = st
		if not instant:
			st.pop(true)
	if bool(d.get("big", false)) != st.big:           # 挪到 / 挪出领导的位置：桌子换大小
		st.resize(bool(d.get("big", false)))
		for c in st.get_children():
			if c is StaticBody3D:
				c.free()
		_desk_solid(st)
	st.position = p
	st.rotation_degrees.y = d["rot"]
	room.nav.desks[st.id] = Nav.footprint(d["x"], d["z"], d["rot"], st.big)
	if st.presence == "here":
		st.scale = Vector3.ONE
		if not st.out:
			st.seat_now(st.animal)
	return st

func _drop_desk(id: String) -> void:
	stations[id].pop(false)
	stations.erase(id)
	room.nav.desks.erase(id)

func on_employee(e: Dictionary, instant: bool) -> void:
	staff[e["id"]] = e
	room.board.staff = staff
	room.board.refresh()
	hud.hire.refresh_away()
	_show(e)
	_reconcile(e["id"], instant)
	_remote_sync(e["id"])
	if Hud.wfh(e) and not e.get("remote", false):     # 坐不下的：有空位就回来
		_seat_soon = 0.6
	hud.refresh(e)
	meeting.redraw()

func on_helper(h: Dictionary, instant: bool) -> void:
	var id: String = h["id"]
	h = h.duplicate()
	h.merge({"title": Lang.t("临时帮手"), "role": "helper", "job": h.get("title", ""), "presence": "here", "subs": []}, true)
	if helpers.has(id):
		h.merge({"desk": helpers[id]["desk"], "seen": helpers[id]["seen"]}, true)
	elif h["status"] == "done":
		return
	else:
		h.merge({"desk": _helper_desk(h), "seen": 0.0}, true)
	helpers[id] = h
	_show(h)
	_reconcile(id, instant)
	hud.refresh(h)

func on_works(id: String, list: Array) -> void:
	works[id] = list
	var st := _at(id)
	if st:
		st.set_works(list)
	if _remote_st.has(id):
		_remote_st[id].set_works(list)

func _show(e: Dictionary) -> void:
	var st := _at(e["id"])
	if st:
		st.update_data(e, _color(e))
	var a: Animal = st.animal if st else (_free[e["id"]]["a"] if _free.has(e["id"]) else null)
	if a and a.look_key != Style.key(e["look"], _style(e)):
		a.setup(e["look"], _dress(e), _style(e))

func _color(e: Dictionary) -> Color:
	return Color(deps.get(e["department"], {}).get("color", "#F0733F"))

## 花色和配饰；老名册里没有，就是这种动物原本的样子。
## 场景里有制服的（星际战舰），配饰换成那套的：只留 keep 写的位置上原来戴的（比如眼镜），再戴上这套自带的（头盔、徽章）
func _style(e: Dictionary) -> Dictionary:
	var s: Dictionary = e["style"] if e.get("style") else {}
	var o := _outfit(e)
	if o.is_empty():
		return s
	s = s.duplicate()
	var keep: Array = o.get("keep", [])
	var worn: Array = Style.worn(e["look"], s).filter(func(k): return Style.item(k).get("at", "") in keep)
	s["wear"] = worn + o.get("wear", []).filter(func(k): return not Style.item(k).is_empty())
	return s

## 哪家的员工穿哪家的颜色。场景里有制服的，衣服换成制服的颜色，边条用那家的衣服颜色，还认得出是哪家
func _dress(e: Dictionary) -> Dictionary:
	var d: Dictionary = deps.get(e["department"], {}).get("dress", {})
	var o := _outfit(e)
	if o.is_empty():
		return d
	return {"cloth": o.get("cloth", d.get("cloth", "#888888")), "cloth_trim": d.get("cloth", o.get("cloth_trim", "#FFFFFF"))}

## 这一位在这个场景里穿哪一套（户型文件的 outfits，比如战舰的舰队制服、宇航服）：按编号定下来，每次进来都穿同一套
func _outfit(e: Dictionary) -> Dictionary:
	var list: Array = plan.get("outfits", [])
	if list.is_empty() or not e.has("id"):
		return {}
	return list[absi(hash(String(e["id"]))) % list.size()]

func _on_fired(id: String) -> void:
	staff.erase(id)
	works.erase(id)
	_remote_sync(id)                                  # 远程办公的那张看不见的工位也收走
	room.board.refresh()
	hud.hire.refresh_away()
	_reconcile(id)

## 升为领导（用户 2026-12-28 定）：有空着的领导办公室才搬过去；没有就留在原位，提醒一声，告诉玩家能再盖一间。
## 不在大办公室里临时摆大桌（以前会这样，把玩家排好的座位改了）
func _on_promoted(m: Dictionary) -> void:
	var where := lead_room_for(String(m["id"]))
	var kind := Words.say(Lang.t("领导办公室"))               # 战舰上是“指挥官舱”
	if where.is_empty():
		if Plan.scene == "ship":                      # 飞船上领导坐舰桥，不另设领导室（用户 2026-12-29）
			hud.toast(Lang.t("%s 升为领导了！指挥官舱和舰桥上暂时都没有空位，ta 先留在原位") % m["name"], 6.0)
		else:
			hud.toast(Lang.t("%s 升为领导了！现在没有空着的%s，ta 先留在原位。按 %s 可以再盖一间，盖好后对着 ta 按 %s 挪过去") % [m["name"], kind, Pad.key("B"), Pad.key("M")], 7.0)
		return
	if where.has("spot"):
		Link.send({"type": "sit", "id": m["id"], "desk": where["spot"]})
		hud.toast(Lang.t("%s 升为领导了！正在搬去%s") % [m["name"], where["name"]], 5.0)
	else:
		hud.toast(Lang.t("%s 升为领导了！") % m["name"], 4.0)        # 本来就坐在领导办公室里

## 刚升领导的人该去哪：已经坐在领导办公室里返回 {name}；有一间没人坐的领导办公室返回 {name, spot}（现成的空大桌，或那间的默认位置）；都没有返回 {}
func lead_room_for(id: String) -> Dictionary:
	var lead: Array = seating.desk_rooms(true)                 # 有大桌位置的房间：舰桥（离舰长最近的两台）、领导办公室、指挥官舱
	lead.sort_custom(func(a, b): return not seating.first(a["id"]) and seating.first(b["id"]))      # 先看空着的领导室 / 指挥官舱，飞船上没有再看舰桥（用户 2026-12-29）
	var room_of := func(d: Dictionary) -> String: return String(seating.room_at(Vector2(d["x"], d["z"])).get("id", ""))
	var list := _desk_list()
	var mine: Array = list.filter(func(d): return d["who"] == id)
	for r in lead:
		if mine and room_of.call(mine[0]) == r["id"]:
			return {"name": r["name"]}
	for r in lead:
		if not seating.first(r["id"]) and list.any(func(d): return d["who"] != "" and room_of.call(d) == r["id"]):
			continue                                           # 领导室有人坐了；舰桥只要大桌位空着就行
		var free: Array = list.filter(func(d): return d["who"] == "" and d["big"] and room_of.call(d) == r["id"])
		var spot := seating.find(true, free, "", player.global_position, _spawn(), r["id"])
		if spot:
			if not spot.has("id"):
				spot["big"] = true
			return {"name": r["name"], "spot": spot}
	return {}

# ---- 谁该在哪
## 这位员工所在的那家额度用完了：返回几点恢复（毫秒，不知道是 0）；没用完返回 -1
func resting(id: String) -> float:
	var e := _person(id)
	var b: Dictionary = budgets.get(Hud.purse(e), {})
	if e.is_empty() or not Hud.out(b) or e.get("status") in ["working", "waiting"]:
		return -1.0
	return float(b["until"]) if b.get("until") else 0.0

func _person(id: String) -> Dictionary:
	return staff.get(id, helpers.get(id, {}))

func _want(id: String) -> String:
	var e := _person(id)
	if e.is_empty() or e.get("presence", "here") != "here" or e.get("gone", false):
		return ""
	var d = e.get("desk")
	return d if d is String else ""

func _at(id: String) -> Station:
	for st: Station in stations.values():
		if st.occupant == id:
			return st
	return null

func _spawn() -> Vector3:
	return Vector3(layout["spawn"][0], 0, layout["spawn"][1])

func _reconcile(id: String, instant := false) -> void:
	var st := _at(id)
	var want := _want(id)
	if st:
		if meeting.has(id):
			if want == "":                       # 下班、离职：先回工位收拾；换工位等散会再说
				meeting.release(id)
		elif caller.has(id):                     # 人事页叫到跟前的：下班、离职、换了工位，先合上笔记本走回工位，坐下以后下一轮再收拾（用户 2026-12-29：原来会一直站着不动）
			if st.id != want:
				caller.release(id)
		elif st.out and st.id != want:
			lounge.recall(id, true)          # 先从娱乐间（或家里）回来，再收拾东西
		elif st.presence == "here" and st.id != want:
			lounge.recall(id)
			st.depart(func(a: Animal):
				_free[id] = {"a": a, "home": false}
				a.standing = true
				_reconcile(id))
		return
	var to: Station = stations.get(want)
	if to and to.occupant == "":
		var e := _person(id)
		var from := _spawn()
		var a: Animal
		if _free.has(id):
			a = _free[id]["a"]
			from = a.global_position
			_free.erase(id)
		else:
			a = Animal.new()
			add_child(a)
			a.setup(e["look"], _dress(e), _style(e))
			a.gaze_target = _eye()
			a.global_position = from
		to.take(e, _color(e))
		to.set_works(works.get(id, []))
		if instant:
			to.seat_now(a)
		else:
			to.arrive(a, room.nav.path(from, to.side_point()))
	elif want == "" and _free.has(id) and not _free[id]["home"]:
		_free[id]["home"] = true
		var a: Animal = _free[id]["a"]
		a.bubble.show_kind("idle")
		var way := room.nav.path(a.global_position, _spawn())
		a.hurry(way)
		a.walk(way, true, func():
			_free.erase(id)
			helpers.erase(id)
			a.queue_free())
	elif want == "" and not _free.has(id):
		helpers.erase(id)

## 帮手先坐附近的空工位，没有就临时支一张
func _helper_desk(h: Dictionary) -> String:
	var boss := _at(h["lead"])
	var near := boss.global_position if boss else player.global_position
	var wanted := {}
	for id in staff.keys() + helpers.keys():
		wanted[_want(id)] = true
	var best := ""
	var bd := INF
	for st: Station in stations.values():
		if not st.big and st.occupant == "" and not wanted.has(st.id) and st.global_position.distance_to(near) < bd:
			bd = st.global_position.distance_to(near)
			best = st.id
	if best != "":
		return best
	var spot: Dictionary = room.nav.free_spot(Vector2(near.x, near.z), _spawn(), Vector2(player.global_position.x, player.global_position.z))
	if spot.is_empty():
		return ""                 # 实在没地方，只在派活的人屏幕上显示
	spot["id"] = "tmp:" + h["id"]
	_put_desk(spot, false).temp = true
	room.nav.rebuild()
	room.apply_time()
	return spot["id"]

func _sweep(dt: float) -> void:
	for id in helpers.keys():
		var h: Dictionary = helpers[id]
		var st := _at(id)
		if h["status"] == "done" and (st == null and h["desk"] == "" or st and st.presence == "here" and st._queue.is_empty() and st.shown.get("kind") in ["done", "error"]):
			h["seen"] += dt
			if h["seen"] > HELPER_STAY:
				h["gone"] = true
	var gone: Array = stations.values().map(func(s): return s.occupant).filter(func(o): return o != "" and not staff.has(o) and not helpers.has(o) and not _free.has(o))
	for id in staff.keys() + helpers.keys() + _free.keys() + gone:      # gone：离职了还坐在桌前的（离职那一刻正在会议室、被叫到跟前，没能马上收拾），等 ta 回到工位再收拾
		_reconcile(id)
	for id in stations.keys():
		if stations[id].temp and stations[id].occupant == "" and not helpers.values().any(func(h): return h["desk"] == id and not h.get("gone", false)):
			_drop_desk(id)
			room.nav.rebuild()

# ---- 招人、摆放
func start_hire(desk := "") -> void:
	if not Link.online and not dev.testing():
		hud.toast(Lang.t("后台没有连上，暂时不能招人"))
		return
	_hire_desk = desk
	player.frozen = true
	player.look(false)
	hud.hire.open(desk != "")

func _on_hire(who: Dictionary, auto := false) -> void:
	var stay: bool = hud.hire.visible                # 自动安排的：人事页还开着，接着招下一位（用户 2026-12-30）
	if not stay:
		_resume()
	auto = auto or minimal                         # 极简模式：没有办公室可摆，工位自动安排
	if deps.get(who["department"], {}).get("login"):
		hud.toast(deps[who["department"]]["login"], 10.0)
	if _hire_desk != "" and stations.has(_hire_desk) and stations[_hire_desk].occupant == "":
		_send_hire(who, {"id": _hire_desk})
		return
	_placing = {"hire": who}
	placer.start(false, true)
	if auto:
		_auto_place()
	if stay and placer.active:                       # 没能自动安排，要自己找地方：人事页收起来
		hud.hire.close()
		_resume()

## 懒得找：系统挑一个位置。招人和叫回来的先坐现成的空工位，挪工位则去默认位置
func _auto_place() -> void:
	var who: Dictionary = _placing.get("hire", staff.get(_placing.get("person", ""), {}))
	var free := []
	if placer.can_sit and placer.ignore == "":
		for d in _desk_list():
			if d["who"] == "" and d["big"] == placer.big and stations[d["id"]].occupant == "":
				free.append(d)
	var room: String = _placing.get("hire", {}).get("room", "")
	var spot := seating.find(placer.big, free, placer.ignore, player.global_position, _spawn(), room) if room else seating.find_any(placer.big, free, placer.ignore, player.global_position, _spawn(), _seated_by_room(placer.ignore))
	if spot.is_empty() and _placing.has("hire"):      # 招人时没有空位：最久没跟老板说话的那位先下班，位置给新人（用户 2026-12-29）
		var out := _least_talked(room)
		if not out.is_empty():
			var desk: String = out["desk"]
			Link.send({"type": "presence", "id": out["id"], "value": "away"})
			hud.toast(Lang.t("没有空位：%s 先下班") % out["name"], 5.0)
			placer.stop()
			_on_placed({"id": desk})
			return
	if spot.is_empty():
		placer.note = (Lang.t("选的那间放不下了，") if room else Lang.t("没有能自动安排的位置了，")) + Lang.t("得自己找一块空地 · 右键取消")
		if minimal:
			placer.stop()
			hud.toast(Lang.t("没有空工位了：在设置里换回办公室，自己摆一张"), 6.0)
		return
	var at: Vector3 = stations[spot["id"]].position if spot.has("id") else Vector3(spot["x"], 0, spot["z"])
	placer.stop()
	_on_placed(spot)
	hud.toast(Lang.t("%s工位安排在%s") % [who["name"] + Lang.t(" 的") if who.get("name") else "", seating.room_at(Vector2(at.x, at.z)).get("name", "")], 4.0)

## 每间房里已经坐了几位（自动安排时往有人的房间放；挪工位的那位自己不算）
func _seated_by_room(skip := "") -> Dictionary:
	var out := {}
	for d in _desk_list():
		if d["who"] != "" and d["id"] != skip:
			var rid: String = seating.room_at(Vector2(d["x"], d["z"])).get("id", "")
			out[rid] = int(out.get(rid, 0)) + 1
	return out

## 远程办公的人：要打开面板时才给一张看不见的工位（在地底下、不进找路），屏幕、做过的东西都靠它；回公司坐下就收走。
## 换场景时一下子好几位没座位，不先给每人造一张，免得卡一下
func _remote_desk(id: String) -> Station:
	var e := _person(id)
	if not Hud.offsite(e) or not staff.has(id):
		return null
	if not _remote_st.has(id):
		var st := Station.new()
		st.id = "remote:" + id
		st.visible = false
		add_child(st)
		st.build(false)
		st.position = Vector3(0, -500, 0)
		st.viewer = _eye()
		st.take(e, _color(e))
		st.presence = "here"
		st.set_works(works.get(id, []))
		_remote_st[id] = st
	return _remote_st[id]

func _remote_sync(id: String) -> void:
	var e := _person(id)
	var on := Hud.offsite(e) and staff.has(id)
	if on and not _remote_st.has(id) and hud.showing() == id:      # 面板开着时改成远程：马上换到那张看不见的工位
		hud.swap_station(id, _remote_desk(id))
	elif not on and _remote_st.has(id):
		var st: Station = _remote_st[id]
		_remote_st.erase(id)
		hud.swap_station(id, _at(id))
		st.queue_free()
	elif on and _remote_st.has(id):
		_remote_st[id].update_data(e, _color(e))

## 位置不够时先让谁下班：在楼里坐着、最久没跟老板说话的那位（没说过话的按招来的时间）；手上没活的先挑，都在忙也能挑——在干活的下班后在家接着干（用户 2026-12-29）。room：只在这一间里挑
func _least_talked(room := "") -> Dictionary:
	var list := staff.values().filter(func(e):
		var st := _at(e["id"])
		return st != null and not st.temp and not st.meet and e.get("presence", "here") == "here" \
			and (room == "" or seating.room_at(Vector2(st.position.x, st.position.z)).get("id", "") == room))
	if list.is_empty():
		return {}
	var busy := func(e): return 1 if e.get("status", "") in ["working", "waiting"] else 0
	list.sort_custom(func(a, b): return busy.call(a) < busy.call(b) or (busy.call(a) == busy.call(b) and float(a.get("talkedAt", a.get("hiredAt", 0))) < float(b.get("talkedAt", b.get("hiredAt", 0)))))
	return list[0]

## 现有的工位（不含临时帮手的）和坐在那里的人
func _desk_list() -> Array:
	var by := {}
	for id in staff:
		if _want(id) != "":
			by[_want(id)] = id
	var out := []
	for st: Station in stations.values():
		if not st.temp:
			var id: String = by.get(st.id, "")
			var lead: bool = id != "" and _person(id).get("role", "") == "lead"
			out.append({"id": st.id, "x": snappedf(st.position.x, 0.001), "z": snappedf(st.position.z, 0.001), "rot": snappedf(fposmod(st.rotation_degrees.y, 360.0), 0.1), "big": lead if id != "" else st.big, "size": st.big, "who": id})      # big：有人坐的按人（领导想坐领导的位置），空的按桌子；size 是桌子现在多大
	out.sort_custom(func(a, b): return a["who"] != "" and b["who"] == "")
	return out

## F4：所有工位排回默认位置；刚排过就换回原来的摆法。要按两下
func _tidy() -> void:
	var now := _desk_list()
	var same := func(a: Array, b: Array): return a.size() == b.size() and a.all(func(x): return b.any(func(y): return x["id"] == y["id"] and Seating._same(x, y)))
	var back: bool = not _before.is_empty() and same.call(now, _after)
	if _tidy_sure <= 0.0:
		_tidy_sure = 4.0
		hud.toast(Lang.t("再按一次 F4：") + (Lang.t("换回之前的摆法") if back else Lang.t("把所有工位排回默认位置")), 4.0)
		return
	_tidy_sure = 0.0
	var to: Array = _before if back else seating.tidy(now, _spawn())
	if to.is_empty():
		hud.toast(Lang.t("工位太多，默认位置排不下"))
		return
	if same.call(now, to):
		hud.toast(Lang.t("已经是默认位置了"))
		return
	_before = [] if back else now.map(func(d): return {"id": d["id"], "x": d["x"], "z": d["z"], "rot": d["rot"], "big": d["size"]})
	_after = [] if back else to
	Link.send({"type": "desks_arrange", "desks": to})
	hud.toast(Lang.t("换回来了") if back else Lang.t("工位排好了。想换回来，再按两下 %s") % Pad.key("F4"), 4.0)

func _send_hire(who: Dictionary, desk: Dictionary) -> void:
	var m := who.duplicate()
	m["type"] = "hire"
	m["desk"] = desk
	Link.send(m)

## 人事“下班的员工”那页：不在楼里的都在这页；被派了活、正在干的标“远程工作”（用户 2026-12-29）
func away_staff() -> Array:
	return staff.values().filter(func(e): return Hud.offsite(e))

func _recall(id: String) -> void:
	_resume()
	var e: Dictionary = staff[id]
	if _hire_desk != "" and stations.has(_hire_desk) and stations[_hire_desk].occupant == "":
		Link.send({"type": "sit", "id": id, "desk": {"id": _hire_desk}})
		return
	var lead: bool = e["role"] == "lead"
	var taken := staff.keys().map(func(k): return _want(k))
	var free := stations.values().any(func(st): return not st.temp and not st.id in taken and (st.id == e["desk"] or not st.big or lead))
	if Hud.wfh(e) and free:                           # 远程工作的叫回楼里：不再远程，马上找空位坐下
		_want_back[id] = String(e.get("name", ""))
		Link.send({"type": "remote", "id": id, "on": false})
		_seat_soon = 0.3
	elif free:
		Link.send({"type": "presence", "id": id, "value": "here"})
	else:
		_placing = {"person": id}
		placer.start(lead, true)
		if minimal:
			_auto_place()

func start_move(st: Station) -> void:
	if st == null or st.temp:
		return
	if st.meet:
		hud.toast(Lang.t("%s 在开会，散会后再挪") % st.data["name"])
		return
	if st.presence in ["arriving", "leaving"]:
		hud.toast(Lang.t("等 ta 走完再挪"))
		return
	if st.occupant == "":
		_placing = {"desk": st.id}
		placer.start(st.big, false, st.id, st.rotation_degrees.y)
	else:
		_placing = {"person": st.occupant}
		placer.start(st.big or staff[st.occupant]["role"] == "lead", true, st.id, st.rotation_degrees.y)

func _on_placed(spot: Dictionary) -> void:
	hud.sticky("")
	var what := _placing
	_placing = {}
	if what.has("hire"):
		_send_hire(what["hire"], spot)
	elif what.has("desk"):
		Link.send({"type": "desk_move", "desk": what["desk"], "to": spot.merged({"big": spot.get("big", seating.big_at(spot))})})      # 挪到领导的位置变大桌，挪走变普通桌
	elif what.has("person") and staff.has(what["person"]):
		var st := _at(what["person"])
		if not spot.has("id"):
			spot["big"] = spot.get("big", seating.big_at(spot))
		if st and not spot.has("id"):
			Link.send({"type": "desk_move", "desk": st.id, "to": spot})      # 连人带桌一起挪（桌子大小跟着新位置）
		else:
			Link.send({"type": "sit", "id": what["person"], "desk": spot})   # 走过去坐

## 设置面板里点了一样
func set_mood(what: String, id: String) -> void:
	match what:
		"time": set_time(id)
		"weather": set_weather(id)
		"scenery": set_view(id)
		"theme": set_theme(id)
		"quality": set_quality(id)
		"mini": set_mini(id == "1")
		"scene": set_scene(id)
		"lang": set_lang(id)
	hud.mood.mark(mood())

func mood() -> Dictionary:
	return {"time": time_id, "weather": weather_id, "scenery": plan["scenery"], "theme": Mats.theme_name, "quality": quality_id, "level": level_id, "scene": Plan.scene}

## 换语言：画面要整个重开一次才全换过来（后台跟着设置换，正在干活的不打断）
func set_lang(id: String) -> void:
	if id == Lang.now():
		return
	Link.send({"type": "prefs", "prefs": Prefs.all()})
	if Reload.can():
		Reload.ui_only()
	else:
		hud.toast("Restart the game to switch to English（重开游戏后换成英文）" if id == "en" else "重开游戏后换成中文（Restart the game to switch to Chinese）", 5.0)

## 换场景（办公楼、星际战舰……）：后台把房间、工位按场景收好、换上那边的，再发一份新的全貌回来（_on_snapshot 里换楼、排座）
func set_scene(id: String) -> void:
	if id == Plan.scene:
		return
	if not Link.send({"type": "scene", "scene": id}):
		hud.toast(Lang.t("后台没有连上，暂时不能换场景"))
		return
	hud.toast(Lang.t("正在换到%s…") % _scene_name(id), 3.0)

func _scene_name(id: String) -> String:
	return String(Mats.read_json("res://data/scenes/%s.json" % id).get("name", id)) if FileAccess.file_exists("res://data/scenes/%s.json" % id) else id

## 刚换了场景：在这边没座位的在岗员工，先坐现成的空工位，再按房间的默认工位，再找空地（和招人时的“自动安排”一样）
func _seat_all(grow := true) -> void:
	var grew := _grew                            # 这一轮是不是刚为没座位的人盖了房间
	_grew = false
	var now := Time.get_ticks_msec()
	var used := {}
	var seated := _seated_by_room()                # 坐到有人的房间去（用户 2026-12-29）
	var held: Array[String] = []                 # 这一轮新摆的桌子：先在找路网格上占住，免得两个人排到同一处
	var left: Array[String] = []
	var placed := 0
	var ids := staff.keys()
	ids.shuffle()                                 # 坐不下时随机挑谁在楼里、谁远程办公（用户 2026-12-29）
	for id in ids:
		var e: Dictionary = staff[id]
		var d = e.get("desk")
		if e.get("presence", "here") != "here" or e.get("gone", false) or e.get("remote", false) or (d is String and stations.has(d)) or now - int(_sitting.get(id, -99999)) < 4000:
			continue
		var big: bool = e.get("role", "") == "lead"
		var home := String(e.get("lastDesk", "") if e.get("lastDesk") is String else "")
		var free := _desk_list().filter(func(x): return x["who"] == "" and x["big"] == big and not used.has(x["id"]))
		var back := _desk_list().filter(func(x): return x["id"] == home and x["who"] == "" and not used.has(home))
		var spot: Dictionary = {"id": home} if back else seating.find_any(big, free, "", player.global_position, _spawn(), seated)      # 原来的座位还在、空着：先坐回去（用户 2026-12-29）
		if spot.is_empty():
			left.append(String(e.get("name", "")))
			continue
		var in_room: String = seating.room_at(Vector2(stations[spot["id"]].position.x, stations[spot["id"]].position.z) if spot.has("id") else Vector2(float(spot["x"]), float(spot["z"]))).get("id", "")
		seated[in_room] = int(seated.get(in_room, 0)) + 1          # 后面的人跟着坐到有人的房间
		if spot.has("id"):
			used[spot["id"]] = true
		else:
			spot["big"] = spot.get("big", big)
			var key := "__seat_%d" % held.size()
			room.nav.desks[key] = Nav.footprint(float(spot["x"]), float(spot["z"]), float(spot["rot"]), spot["big"])
			held.append(key)
			room.nav.rebuild()
		Link.send({"type": "sit", "id": id, "desk": spot})
		_sitting[id] = now
		_want_back.erase(id)
		placed += 1
	for k in held:
		room.nav.desks.erase(k)
	if held:
		room.nav.rebuild()
	if grow and left and not (grew and placed == 0) and _grow():      # 刚盖的房间一个人都没排进去，就别再盖了
		return
	if not grow:                                  # 平时（楼或桌子变了）：只对点了“回公司”的人说
		left = left.filter(func(n): return _want_back.values().has(n))
		_want_back.clear()
	if left:
		hud.toast((Lang.t("%s 这边坐不下，先下班") if grow else Lang.t("%s：没有空位，按 B 盖一间")) % Lang.t("、").join(left), 6.0)

## 座位不够：户型里写了 grow（比如星际战舰的小工作舱），就在第一处放得下的空位自动盖一间，盖好再接着排
func _grow() -> bool:
	if _seat_after:
		return false
	var g = plan.get("grow", "")                      # 一种，或者几种按先后试（星际战舰：先大工作舱，放不下再小工作舱；用户 2026-12-29）
	var kind := ""
	var spots := []
	for k in (g if g is Array else [g]):
		if Plan.kinds().has(String(k)):
			spots = Plan.sites(plan, rooms).filter(func(s): return Plan.why_not(rooms, String(k), s) == "")
			if spots:
				kind = String(k)
				break
	if kind == "":
		return false
	var s: Dictionary = spots[0]
	var called: String = Plan.kinds()[kind]["name"]
	var n := 1
	while rooms.any(func(r): return r["name"] == (called if n == 1 else "%s %d" % [called, n])):
		n += 1
	var r := {"id": "r%x%02x" % [int(Time.get_unix_time_from_system()), randi() % 256], "kind": kind, "name": called if n == 1 else "%s %d" % [called, n], "side": s["side"], "x": Plan.start(s, kind)}
	_seat_after = true
	_grew = true
	Link.send({"type": "rooms_set", "rooms": rooms.map(func(x): return {"id": x["id"], "kind": x["kind"], "name": x["name"], "side": x["side"], "x": x["x"]}.merged({"board": x["board"]} if x.has("board") else {})) + [r], "drop": []})      # 看板跟着留着
	hud.toast(Lang.t("座位不够了，自动盖了一间%s") % r["name"], 5.0)
	return true

## 玩家选画质：某一档就照这档，不再自动调；"auto" 是自动（先用上次自动选到的那档，开门后量几秒再挑）
func set_quality(id: String) -> void:
	if id == "auto":
		var again := quality_id == "auto"
		quality_id = id
		Prefs.keep("quality", id)
		auto_q.start(Prefs.pick("quality_auto", levels, _guess_level()), again)
		return
	quality_id = id
	Prefs.keep("quality", id)
	auto_q.stop()
	use_level(id)

## 真正换上这一档（自动时也走这里；不记进设置）
func use_level(id: String) -> void:
	level_id = id
	room.apply_quality(Mats.read_json("res://data/quality/%s.json" % id))
	_fit_quality()

## 开门时用哪档：设置里记着的（选过的照旧，"auto" 也算）；没选过的新玩家用“自动”。测试照旧先猜一档（要测自动写 --quality=auto）
func first_quality(testing: bool) -> String:
	return Prefs.pick("quality", levels + ["auto"], _guess_level() if testing else "auto")

## 还没量过时先猜一档：集成显卡、没风扇的笔记本用省电，别的用标准
func _guess_level() -> String:
	return "low" if Power.fanless() or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else "medium"

## 画面一共多少个点（物理像素）：窗口大小和画面视口大小取大的——Mac 的 Retina 屏上万一哪个报的是“逻辑像素”，也按真正要画的点数算，不会多画一倍。
## （别用 get_texture().get_size()：它不是屏幕上的大小，2560×1600 的窗口读出来是 4096×2304）
func _pixels() -> float:
	var s := DisplayServer.window_get_size()
	var t: Vector2i = get_viewport().size if is_inside_tree() else s
	return maxf(float(s.x) * s.y, float(t.x) * t.y)

## 开门时写进游戏日志：窗口多大、屏幕缩放几倍、3D 实际画多少点（在 Mac 上核对 Retina 有没有算对）
func _log_pixels() -> void:
	var s := DisplayServer.window_get_size()
	var k := get_viewport().scaling_3d_scale
	print("画面：窗口 %d×%d，屏幕缩放 %.1f，按 %.1f 百万个点算，3D 画 %.0f%%（%.1f 百万个点），%s" % [s.x, s.y, DisplayServer.screen_get_scale(), _pixels() / 1e6, k * 100.0, _pixels() * k * k / 1e6, OS.get_model_name()])
	print("画面细节：window %s，viewport %s，屏幕 %s" % [get_window().size, get_viewport().size, DisplayServer.screen_get_size()])

func set_theme(id: String) -> void:
	Mats.load_theme(id)
	Prefs.keep(_key("theme"), id)

## 设置里按场景分开记的几样（装潢、窗外）：办公楼还用原来的名字，别的场景加后缀，比如 theme_ship
func _key(k: String) -> String:
	return k if Plan.scene == "office" else "%s_%s" % [k, Plan.scene]

## 换一套窗外的景
func set_view(id: String) -> void:
	plan["scenery"] = id
	layout["scenery"] = id
	room.view(id)
	Prefs.keep(_key("scenery"), id)
	if not time_id in times:                          # 换了窗外，原来的昼夜、天气不配了（太空 ↔ 外星球）：换成这边的
		set_time(_first(times, time_id))
	if not weather_id in weathers:
		set_weather(_first(weathers, weather_id), true)

func set_time(id: String) -> void:
	time_id = id
	Prefs.keep(_key("time"), id)
	Mats.load_time(id)
	room.apply_time()

func set_weather(id: String, instant := false) -> void:
	weather_id = id
	Prefs.keep(_key("weather"), id)
	Mats.load_weather(id)
	room.apply_weather(instant)
	_fit_quality()

## 面前有没有能坐的地方：老板椅、空工位的椅子、沙发长椅凳子。返回 {"at", "face", "h", "name"}
func seat_ahead() -> Dictionary:
	var cam := player.cam
	var f := -cam.global_basis.z
	var best := {}
	var near := 1.9
	var list: Array = room.seats.duplicate()
	if _boss:
		list.append(_chair(_boss, Lang.t("老板椅")))
	for st: Station in stations.values():
		if st.occupant == "" and not st.temp:
			list.append(_chair(st, Lang.t("空椅子")))
	var flat := (f * Vector3(1, 0, 1)).normalized()
	for s in list:
		var to: Vector3 = (s["at"] - cam.global_position) * Vector3(1, 0, 1)    # 只比水平方向：站着看椅面要低头，别因此认不出
		if to.length() < near and flat.angle_to(to) < 0.6 and f.y > -0.95:
			near = to.length()
			best = s
	return best

func _chair(st: Station, name_: String) -> Dictionary:
	var at := st.to_global(Station.SEAT * Vector3(1, 0, 1))
	var face := (st.global_position - at) * Vector3(1, 0, 1)
	return {"at": at, "face": face.normalized(), "h": Station.SEAT.y - 0.03, "name": name_}

func _at_boss_pc() -> bool:
	var to := _boss_pc - player.cam.global_position
	return to.length() < 1.9 and (-player.cam.global_basis.z).angle_to(to) < 0.5

## 对着墙上的公司看板（离得不太远、大致看着它）
func _board_ahead() -> bool:
	var eye := player.cam.global_position
	var ahead := -player.cam.global_basis.z
	if room.board.looked_at(eye, ahead, 5.0):          # 视线碰到屏幕就算：离得很近时屏幕中心会偏出下面那个角度
		return true
	for c: Vector3 in room.board.spots():
		var to := c - eye
		if to.length() < 5.0 and ahead.angle_to(to) < 0.32:
			return true
	return false

## 打开公司看板：内容和墙上一样，点一位直接打开 ta 的面板
func start_board() -> void:
	player.frozen = true
	player.look(false)
	hud.board.open(room.board)

## 在看板上点了一位：和在 ta 工位前按 E 一样，ta 不用走过来；看完关掉回到看板
func _board_pick(id: String) -> void:
	var st := _at(id)
	var e: Dictionary = staff.get(id, {})
	if Hud.offsite(e) and (st == null or st.presence == "leaving"):      # 远程办公、下班了：直接打开 ta 的面板，说句话就远程唤醒
		hud.board.close()
		hud._from_board = true
		open(_remote_desk(id))
		return
	if st == null or st.animal == null or st.presence == "leaving":
		hud.toast(Lang.t("%s正在收拾东西，等一下") % e.get("name", "ta"), 3.0)
		return
	hud.board.close()
	hud._from_board = true
	open(st)

func _process(dt: float) -> void:
	_tick += dt
	_tidy_sure -= dt
	if _tick > 0.3:
		_sweep(_tick)
		_tick = 0.0
	if _seat_soon > 0.0:
		_seat_soon -= dt
		if _seat_soon <= 0.0 and Link.online and not _seat_after:
			_seat_all(false)
	hud.looking = player.looking
	target = null
	if rest.on:
		buddy = null
		return
	if minimal:                                       # 极简模式：办公室不显示，对着看板、工位、东西的按键提示也都不要（用户 2026-12-29）
		buddy = null
		hud.prompt("", [])
		hud.prompt_buddy("", [])
		return
	if placer.active:
		hud.prompt("", [])
		hud.sticky(placer.message())
		return
	_find_buddy()
	var best := 2.3
	var o := player.cam.global_position
	var f := -player.cam.global_basis.z
	for st: Station in stations.values():
		var to := st.to_global(Vector3(0, 1.05, 0)) - o
		if to.length() < best and f.angle_to(to) < 0.5:
			best = to.length()
			target = st
	if target == null:
		target = meeting.looked_at(o, f)
	_glanced(dt)
	if hud.is_open():
		hud.prompt("", [])
	elif target and target.meet and caller.has(target.occupant):
		hud.prompt(target.data["name"] + Lang.t("（到你跟前去了）"), [["E", Lang.t("细看")]])
	elif target and target.meet:
		hud.prompt(target.data["name"] + Lang.t("（在开会）"), [["E", Lang.t("细看")]] + _pages(target) + [["C", Lang.t("对大家说")], ["G", Lang.t("下班")]])
	elif target and target.out:
		if lounge.is_home(target.occupant):
			hud.prompt(target.data["name"] + Lang.t("（额度用完，回家了）"), [["E", Lang.t("细看")]] + _pages(target) + [["M", Lang.t("挪工位")], ["G", Lang.t("下班")]])
		else:
			hud.prompt(target.data["name"] + (Lang.t("（串门去了）") if lounge.visiting(target.occupant) else Lang.t("（在%s）") % lounge.place(target.occupant)), [["E", Lang.t("细看")], ["R", Lang.t("叫 ta 回来")]] + _pages(target) + [["M", Lang.t("挪工位")], ["G", Lang.t("下班")]])
	elif player.seated:
		hud.prompt(Lang.t("坐着"), [[Lang.t("空格"), Lang.t("站起来")]] + ([["E", Lang.t("打开控制台") if Plan.scene == "ship" else Lang.t("打开招聘")]] if _at_boss_pc() else [["E", Lang.t("打开看板")]] if target == null and _board_ahead() else []))
	elif target == null and _board_ahead():
		hud.prompt(room.board.title, [["E", Lang.t("打开看板")]])      # 星际战舰上叫“飞船状态”
	elif target and target.occupant == "":
		hud.prompt(Lang.t("空工位"), [] if target.temp else [["E", Lang.t("找人来坐")], [Lang.t("空格"), Lang.t("坐下")], ["M", Lang.t("挪走")], ["X", Lang.t("撤掉")]])
	elif target and target.presence == "leaving":
		hud.prompt(Lang.t("%s 在收拾东西") % target.data["name"], [])
	elif target and staff.has(target.occupant):
		hud.prompt(target.data["name"], [["E", Lang.t("细看")]] + _pages(target) + [["M", Lang.t("挪工位")], ["G", Lang.t("下班")], ["F3", Lang.t("换形象")]])
	elif target:
		hud.prompt(target.data["name"] + Lang.t("（临时帮手）"), [["E", Lang.t("细看")]] + _pages(target))
	elif _at_boss_pc():
		hud.prompt(Lang.t("总控制台") if Plan.scene == "ship" else Lang.t("老板电脑"), [["E", Lang.t("打开控制台") if Plan.scene == "ship" else Lang.t("打开招聘")], [Lang.t("空格"), Lang.t("坐下")]])      # 飞船上：总控制台（用户 2026-12-29）
	elif not seat_ahead().is_empty():
		hud.prompt(seat_ahead()["name"], [[Lang.t("空格"), Lang.t("坐下")]])
	elif room.site_near(o, f):
		hud.prompt(Lang.t("空地"), [["E", Lang.t("盖一间新房间")]])
	elif meeting.exists() and room.room_at(Vector2(player.position.x, player.position.z)).get("kind") == "meeting":
		hud.prompt(Lang.t("会议室"), [["C", Lang.t("对大家说") if meeting.list() else Lang.t("叫人来开会")]])
	else:
		hud.prompt("", [])

## 站在屏幕前看了一会儿再走开，也算看过交付；看的时候不变，免得读到一半换画面
func _glanced(dt: float) -> void:
	if target == _stood:
		_stood_for += dt
		return
	if is_instance_valid(_stood) and _stood_for > 2.5 and not hud.is_open() and staff.get(_stood.occupant, {}).get("status") in ["done", "error"] and _stood.shown.get("kind") in ["done", "error"]:
		Link.send({"type": "seen", "id": _stood.occupant})
	_stood = target
	_stood_for = 0.0

func _find_buddy() -> void:
	buddy = null
	var cam := player.cam
	var best := 0.24
	if not hud.is_open():
		for id in staff.keys() + helpers.keys():
			var st := _at(id)
			var a: Animal = st.animal if st else (_free[id]["a"] if _free.has(id) else null)
			if a == null or a.mode == Animal.Mode.HOP or not a.visible:      # 回家了的不在
				continue
			var to := a.head_top() - Vector3(0, 0.12, 0) - cam.global_position
			var off := (-cam.global_basis.z).angle_to(to)
			if to.length() < 1.75 and off < best:
				best = off
				buddy = a
	if buddy == null:
		hud.prompt_buddy("", [])
		return
	var name_ := ""
	for id in staff.keys() + helpers.keys():
		var st := _at(id)
		if st and st.animal == buddy or _free.has(id) and _free[id]["a"] == buddy:
			name_ = _person(id)["name"]
	hud.prompt_buddy(name_, [["F", Lang.t("逗一逗")]])

func _pages(st: Station) -> Array:
	var out := [["← →", Lang.t("翻看成果（%d）") % st.works.size()]] if not st.works.is_empty() else []
	if st.showing() >= 0 and Opener.way(st.works[st.showing()]["file"]) != "":
		out.append([Lang.t("双击"), Lang.t("打开文件")])
	return out

## 对着屏幕双击：用电脑上的程序打开正显示的那样东西
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.double_click and ev.button_index == MOUSE_BUTTON_LEFT and target and not hud.is_open() and not placer.active and target.showing() >= 0:
		hud.toast(Opener.open(target.works[target.showing()]["file"]))
		get_viewport().set_input_as_handled()

func _unhandled_key_input(ev: InputEvent) -> void:
	if not ev.pressed or ev.echo or placer.active:
		return
	var code := Keys.code(ev)                      # Mac：⌘1–⌘5 当成 F1–F5（Mac 上 F 那一排要按 fn，2026-12-30）
	if (ev.ctrl_pressed or ev.meta_pressed or ev.alt_pressed) and code == ev.physical_keycode:
		return                                     # Ctrl / ⌘ / Alt 组合键是系统和输入框的（Mac 上 ⌘M 最小化、⌘H 隐藏、⌘C 复制……），不当成游戏键
	if code in [KEY_1, KEY_2, KEY_3, KEY_4] and hud.asks.key(code - KEY_1):
		get_viewport().set_input_as_handled()
		return
	if hud.is_open():
		return
	if minimal and not code in [KEY_N, KEY_O, KEY_P, KEY_H, KEY_ESCAPE]:
		return
	Stall.mark(Lang.t("按键 %s") % OS.get_keycode_string(code))
	var used := true
	var who: Dictionary = staff.get(target.occupant, {}) if target and target.occupant != "" else {}
	var empty := target != null and target.occupant == "" and not target.temp
	match code:
		KEY_E:
			if empty:
				start_hire(target.id)
			elif target and target.occupant != "" and target.presence != "leaving":
				open(target)
			elif _at_boss_pc():
				start_hire()
			elif target == null and _board_ahead():
				start_board()
			elif room.site_near(player.cam.global_position, -player.cam.global_basis.z):
				start_plan(room.site_near(player.cam.global_position, -player.cam.global_basis.z))
		KEY_LEFT, KEY_RIGHT when target:
			target.turn(1 if ev.physical_keycode == KEY_RIGHT else -1)
		KEY_UP, KEY_DOWN when target:
			target.flip(1 if ev.physical_keycode == KEY_DOWN else -1)
		KEY_R when target and target.out and not target.meet and staff.has(target.occupant):      # 叫 ta 回工位：单独一个键，看屏幕、翻成果都不叫（用户 2026-12-28）
			if lounge.is_home(target.occupant):
				hud.toast(Lang.t("%s额度用完回家了，额度恢复了自己会来") % target.data["name"], 3.0)
			else:
				lounge.recall(target.occupant)
		KEY_F when buddy:
			player.hand.any(buddy)
		KEY_SPACE:
			if player.seated:
				player.stand()
			elif not seat_ahead().is_empty():
				var s := seat_ahead()
				player.sit(s["at"], s["face"], s["h"])
			else:
				used = false
		KEY_N:
			start_hire()
		KEY_C:
			start_meeting()
		KEY_B:
			start_plan()
		KEY_O:
			start_mood()
		KEY_P:
			player.frozen = true
			player.look(false)
			hud.open_grants()
		KEY_M:
			start_move(target)
		KEY_X:
			if empty:
				Link.send({"type": "desk_remove", "desk": target.id})
		KEY_G:
			if not who.is_empty() and target.presence == "here":
				Link.send({"type": "presence", "id": who["id"], "value": "away"})
				hud.toast(Lang.t("想叫 ta 回来：按 %s，点“下班的员工”") % Pad.key("N"), 4.0)
		KEY_F1:
			set_theme(_next(themes, Mats.theme_name))
			hud.toast(Lang.t("装潢换好了"))
		KEY_F2:
			set_time(_next(times, time_id))
			hud.toast(Mats.time["name"])
		KEY_F3:
			if not who.is_empty():
				start_wardrobe(who)
		KEY_F4:
			_tidy()
		KEY_F5:
			set_weather(_next(weathers, weather_id))
			hud.toast(Mats.weather["name"])
		KEY_H:
			hud.asks.fold(hud.asks.visible)
		KEY_ESCAPE:
			if hud.asks.visible:                       # 先把提问收起来，再按一次才打开设置
				hud.asks.fold(true)
			else:
				start_mood()                           # Esc 也打开设置（用户 2026-12-29；左下角不另外写），顺带放开鼠标；设置开着时再按 Esc 关掉
		_:
			used = false
	if used:
		get_viewport().set_input_as_handled()

func start_wardrobe(who: Dictionary) -> void:
	player.frozen = true
	player.look(false)
	hud.wardrobe.open(who, _dress(who))

func start_plan(site := {}) -> void:
	player.frozen = true
	player.look(false)
	hud.plan.open(site)

func start_mood() -> void:
	player.frozen = true
	player.look(false)
	hud.mood.open(mood(), staff.values().filter(func(e): return e.get("status") in ["working", "waiting"]).size())

func start_meeting() -> void:
	if not meeting.exists():
		hud.toast(Lang.t("还没有会议室，按 %s 盖一间") % Pad.key("B"))
		return
	player.frozen = true
	player.look(false)
	hud.meet.open()

## 站到会议桌中间，面对大家
func go_to_meeting() -> void:
	var s := meeting.stand()
	player.global_position = s[0]
	player.velocity = Vector3.ZERO
	player.rotation.y = s[1]
	player.cam.rotation.x = -0.12

func open(st: Station) -> void:
	player.frozen = true
	player.look(false)
	hud.open(st, _person(st.occupant))
	hud.asks.about(st.occupant)                    # 在外面玩的不叫回来：派了活才回来，要叫回来按 R
	Link.send({"type": "detail", "id": st.occupant})

## 极简模式开关：办公室不画、最多 30 帧（power.gd），名单和对话面板换个摆法；鼠标一直放开
func set_mini(on: bool) -> void:
	minimal = on
	Power.minimal = on
	power.apply()
	get_viewport().disable_3d = on or power.hidden          # 测试时省电那一块不在场景里，这里直接设
	_lean(on)
	hud.set_mini(on)
	if on:
		hud.plan.close()
		hud.wardrobe.close()
		hud.meet.close()
		player.frozen = true
		player.look(false)
	elif not hud.is_open():
		player.frozen = false
		player.look(true)

## 极简模式常常一开就是一整天：3D 不画了，占显存的画面效果（反弹光、角落阴影、泛光、抗锯齿、阴影贴图）也先放掉，
## 2560×1440 精细档显存约 1650 MB → 670 MB；回到办公室按画质全部重新打开（2026-12-29）
var _leaned := false
var _ceil_atlas := 0                ## 顶灯阴影贴图原来多大
func _lean(on: bool) -> void:
	if on == _leaned:
		return
	_leaned = on
	var env: Environment = room.env
	var v := get_viewport()
	if on:
		env.sdfgi_enabled = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.glow_enabled = false
		v.msaa_3d = Viewport.MSAA_DISABLED
		v.use_taa = false
		v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		RenderingServer.directional_shadow_atlas_set_size(256, true)
		_ceil_atlas = v.positional_shadow_atlas_size
		v.positional_shadow_atlas_size = 256
	else:
		env.glow_enabled = true
		if _ceil_atlas > 0:
			v.positional_shadow_atlas_size = _ceil_atlas
		set_quality(quality_id)                     # 反弹光、角落阴影、抗锯齿、太阳阴影贴图照画质再开

## 极简模式左上角的几个菜单
func _mini_menu(what: String) -> void:
	match what:
		"hire": start_hire()
		"grants": hud.open_grants()
		"mood": start_mood()

## 极简模式里点了名单上的一位：在公司的打开对话，下班的叫回来
func _mini_pick(id: String) -> void:
	var st := _at(id)
	if st and st.presence != "leaving":
		open(st)
	elif Hud.offsite(staff.get(id, {})):              # 远程办公、下班了：对话照常打开（下班的说句话就远程唤醒）
		open(_remote_desk(id))
	else:
		hud.toast(Lang.t("ta 正在路上，等一下"))

func _next(a: Array[String], cur: String) -> String:
	return a[(a.find(cur) + 1) % a.size()]
