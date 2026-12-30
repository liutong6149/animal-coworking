class_name Lounge
extends Node3D
## 没活干的小动物怎么打发时间：先在工位上玩手机、去别人那里串门闲聊，过一阵去娱乐间（盖了健身房、餐厅、图书馆的话也会去），玩够了可能又回来。
## 有活了，或者老板对着 ta 的工位按 R 叫 ta，就放下手机、赶紧跑回来；老板只是看屏幕、翻成果不叫（用户 2026-12-28）。
## 能玩的位置写在每种房间的 spots 里；这里只管谁去哪、待多久，动作在 Animal 里，口头禅在 chatter.json 里。
var office: Node3D
var auto := true                   ## 测试时关掉，免得随机走开
var spots: Array = []
var _out: Dictionary = {}         ## 员工编号 -> {"st", "a", "spot", "state": hop/going/there/back, "left"}
var _desk: Dictionary = {}        ## 闲在工位上的：员工编号 -> {"stay": 再过几秒想出门, "act": phone/chat/空, "left": 这件事还做几秒}
var _chats: Dictionary = {}       ## 正在聊的：先开口的人 -> {"b": 另一位, "pets": 两只小动物, "end": 聊完做什么, "turns": 还剩几轮, "mine": 轮到谁, "t": 这一段还剩几秒, "gap": 是不是停顿}
var _tables: Dictionary = {}      ## 每间娱乐间的乒乓球：房间编号 -> {"ball", "u", "dir", "z"}
var _t := 0.0
const FUN := {"coffee": 2.0, "game": 2.0, "pong": 1.2, "nap": 1.0, "run": 1.4, "lift": 1.1, "punch": 1.2, "stretch": 0.9, "eat": 0.9, "book": 1.0, "browse": 0.6}
const HOLDS := {"coffee": ["mug"], "pong": ["paddle"], "game": ["gamepad"], "lift": ["dumbbell", "dumbbell_l"], "eat": ["bowl", "chopsticks"], "book": ["open_book"]}

func setup(layout: Dictionary) -> void:
	var old := spots
	spots = []
	for s: Dictionary in layout.get("spots", []):
		var had := old.filter(func(o): return o["who"] != "" and o["act"] == s["act"] and absf(o["x"] - s["x"]) + absf(o["z"] - s["z"]) < 0.01)
		spots.append(had[0] if had else s.merged({"who": ""}))
		if s["act"] == "pong" and not _tables.has(s["room"]):
			var ball := Mats.prop("pong_ball")
			ball.visible = false
			add_child(ball)
			_tables[s["room"]] = {"ball": ball, "u": 0.0, "dir": 1.0, "z": Vector2.ZERO}
	for id in _out.keys():                        # 正在里面玩、正往那里走的那间拆了：直接回工位坐好，不从拆掉的墙里走出来（用户 2026-12-28）
		var s: Dictionary = _out[id]["spot"]
		if s.has("room") and not spots.any(func(n): return is_same(n, s)):
			snap(id)

## 直接回到自己工位坐好，不走路（玩的那间屋子拆了）
func snap(id: String) -> void:
	if not _out.has(id) or _out[id]["spot"]["act"] == "home":
		return
	var o: Dictionary = _out[id]
	var a: Animal = o["a"]
	var st: Station = o["st"]
	_hang_up(id)
	a.relax()
	a._walk_path.clear()
	a.global_position = st.to_global(Station.SEAT)
	a.rotation.y = st.global_rotation.y + PI
	_seated(id)

func is_out(id: String) -> bool:
	return _out.has(id)

func where(id: String) -> String:
	return _out[id]["state"] if _out.has(id) else ""

func visiting(id: String) -> bool:
	return _out.has(id) and _out[id]["spot"].has("with")

## ta 在哪间屋子里玩
func place(id: String) -> String:
	for r in office.layout["rooms"]:
		if r["id"] == _out[id]["spot"].get("room", ""):
			return r["name"]
	return ""

func _pos(s: Dictionary) -> Vector3:
	return Vector3(s["x"], s.get("y", 0.0), s["z"])

func _door(s: Dictionary) -> Vector3:
	return Vector3(s["from"][0], 0, s["from"][1]) if s.has("from") else Vector3(s["x"], 0, s["z"])

## 能不能离开座位：要空闲。交付了（头上打勾）、出错了的，等老板看过、变回空闲再走（用户 2026-12-28 定的）
func _free_to_go(st: Station) -> bool:
	return st.presence == "here" and not st.out and not st.temp and not st.watched and st._queue.is_empty() and not st.data.get("status", "") in ["working", "waiting", "done", "error"]

## 能不能去找 ta 聊天：要完全闲着。刚交付、屏幕上还挂着成果等老板看的也不算
func _can_host(h: Station) -> bool:
	return h != null and _free_to_go(h) and h.data.get("status", "idle") == "idle"

## 站的地方要离 ta 的座位最近，免得看起来像在和隔壁在忙的人聊
func _beside_only(w: Vector3, h: Station) -> bool:
	var mine := w.distance_to(h.to_global(Station.SEAT))
	return not office.stations.values().any(func(o): return o != h and o.occupant != "" and o.to_global(Station.SEAT).distance_to(w) < mine + 0.15)

func _pick(act: String) -> Dictionary:
	var open := spots.filter(func(s): return s["who"] == "" and (act == "" or s["act"] == act))
	if open.is_empty():
		return {}
	var w := open.map(func(s): return 6.0 if s["act"] == "pong" and spots.any(func(o): return o["act"] == "pong" and o["room"] == s["room"] and o["who"] != "") else FUN.get(s["act"], 1.0))
	var x := randf() * float(w.reduce(func(a, b): return a + b))
	for i in open.size():
		x -= w[i]
		if x <= 0.0:
			return open[i]
	return open[-1]

## 让 ta 去玩；act 为空就随便挑
func send(id: String, act := "") -> bool:
	var st: Station = office._at(id)
	if st == null or not _free_to_go(st):
		return false
	var s := _pick(act)
	if s.is_empty():
		return false
	_leave(id, st, s)
	return true

func _leave(id: String, st: Station, s: Dictionary) -> void:
	Stall.mark(Lang.t("离开工位去 %s") % s["act"])
	_stop(id)
	_desk.erase(id)
	s["who"] = id
	st.out = true
	st.swivel()
	var a := st.animal
	_out[id] = {"st": st, "a": a, "spot": s, "state": "hop", "left": 0.0}
	a.kind = "idle"
	a.aside = false
	a.say("go_" + String(s["act"]))
	a.hop(st.side_point(), st.global_rotation.y + PI * 0.5, func(): _walk(id))

# ---- 在工位上打发时间
func _mood(id: String) -> Dictionary:
	return _desk.get_or_add(id, {"stay": randf_range(70, 240), "act": "", "left": randf_range(8, 25)})

func doing(id: String) -> String:
	return "chat" if _chats.values().any(func(c): return c["b"] == id) else String(_desk.get(id, {}).get("act", ""))

func _idle(id: String, st: Station, dt: float) -> void:
	if not _desk.has(id) and st.data["kind"] != "idle":
		_mood(id)["left"] = randf_range(45, 90)          # 刚交付的先坐一会儿，让老板看见
	var d := _mood(id)
	d["stay"] -= dt
	d["left"] -= dt
	if d["left"] > 0.0 or d["act"] == "chat":            # 聊天由来串门的那位收尾
		return
	if d["act"]:
		_stop(id)
		d["left"] = randf_range(5, 18)
		return
	var boss: bool = st.viewer and st.viewer.global_position.distance_to(st.global_position) < 2.8      # 老板就在旁边，不好意思走
	var stuck := boss or _booked(id)
	if d["stay"] <= 0.0 and not stuck:
		if send(id):
			return
		d["stay"] = 20.0                                 # 娱乐间满了，等会儿再说
	var r := randf()
	if r < 0.15:
		d["left"] = randf_range(8, 20)                   # 发呆
	elif r < 0.6 or stuck or not visit(id):
		phone(id, randf_range(15, 45))

func phone(id: String, sec: float) -> void:
	Stall.mark(Lang.t("玩手机"))
	var d := _mood(id)
	d["act"] = "phone"
	d["left"] = sec
	office._at(id).animal.start_play("phone", ["phone"], false)

## 放下手机，或者结束聊天，坐正
func _stop(id: String) -> void:
	var d: Dictionary = _desk.get(id, {})
	if d.get("act", "") == "":
		return
	d["act"] = ""
	d["left"] = randf_range(6, 15)
	for v in _chats.keys():
		if _chats[v]["b"] == id and _out.has(v):
			recall(v)
	var st: Station = office._at(id)
	if st and st.animal:
		st.animal.relax()
		st.swivel()

# ---- 串门
## 去开会了：放下手机、结束聊天，不再安排 ta
func drop(id: String) -> void:
	_stop(id)
	_desk.erase(id)

func _booked(id: String) -> bool:
	return _out.values().any(func(o): return o["spot"].get("with", "") == id and o["state"] != "back")

## 去同事的工位旁边聊天；to 为空就随便找一个闲着的
func visit(id: String, to := "") -> bool:
	var st: Station = office._at(id)
	if st == null or not _free_to_go(st) or _booked(id):
		return false
	var hosts: Array = office.stations.values().filter(func(h): return h != st and h.occupant in office.staff and (to == "" or h.occupant == to) and _can_host(h) and not _booked(h.occupant))
	hosts.shuffle()
	for h: Station in hosts:
		for p in [Vector3(-0.95, 0, 1.2), Vector3(0.95, 0, 1.2), Vector3(-0.6, 0, 1.6), Vector3(0.6, 0, 1.6)]:
			var w := h.to_global(p)
			if office.room.nav.is_free(w) and _beside_only(w, h) and office.room.nav.reachable(st.side_point(), w):
				var d := h.to_global(Station.SEAT) - w
				_leave(id, st, {"act": "chat", "x": w.x, "z": w.z, "face": rad_to_deg(atan2(d.x, d.z)), "with": h.occupant})
				return true
	return false

func _begin(id: String) -> void:
	Stall.mark(Lang.t("开始聊天"))
	var b: String = _out[id]["spot"]["with"]
	var h: Station = office._at(b)
	_stop(b)
	_mood(b)["act"] = "chat"
	h.animal.start_play("chat", [], false)
	h.swivel(_out[id]["a"].global_position)
	_out[id]["left"] = INF
	converse(id, _out[id]["a"], b, h.animal, func(): _next(id))

## 让两只小动物你一句我一句，聊完了叫 end
func converse(id: String, a: Animal, other: String, b: Animal, end: Callable) -> void:
	_chats[id] = {"b": other, "pets": [a, b], "end": end, "turns": randi_range(5, 12), "mine": false, "t": 0.7, "gap": true}

func hush(id: String) -> void:
	_chats.erase(id)

## 一人说一段，中间停一下；没有台词，只有叽咕叽呱的声音和手势
func _talk(dt: float) -> void:
	for id in _chats.keys():
		var c: Dictionary = _chats[id]
		c["t"] -= dt
		if c["t"] > 0.0:
			continue
		var a: Animal = c["pets"][0]
		var b: Animal = c["pets"][1]
		if c["gap"] and c["turns"] <= 0:
			c["end"].call()
			continue
		c["gap"] = not c["gap"]
		if c["gap"]:
			c["t"] = randf_range(0.25, 0.7)
		else:
			c["turns"] -= 1
			c["mine"] = not c["mine"]                    # 来串门的先开口
			c["t"] = randf_range(0.9, 2.6)
		a.talking = not c["gap"] and c["mine"]
		b.talking = not c["gap"] and not c["mine"]

func _hang_up(id: String) -> void:
	if not _chats.has(id):
		return
	var b: String = _chats[id]["b"]
	_chats.erase(id)
	if _desk.get(b, {}).get("act", "") == "chat":
		_stop(b)

## 截图用：直接出现在那里
func jump(id: String, act: String) -> void:
	var st: Station = office._at(id)
	if act == "phone":
		phone(id, INF)
		return
	var s := _pick(act)
	if act.begins_with("chat"):                      # chat1：去 e1 那里聊
		var h: Station = office._at("e" + act.substr(4))
		var w := h.to_global(Vector3(-0.95, 0, 1.2))
		var d := h.to_global(Station.SEAT) - w
		s = {"act": "chat", "x": w.x, "z": w.z, "face": rad_to_deg(atan2(d.x, d.z)), "with": h.occupant}
	s["who"] = id
	st.out = true
	_out[id] = {"st": st, "a": st.animal, "spot": s, "state": "going", "left": 0.0}
	st.animal.kind = "idle"
	st.animal.bubble.show_kind("idle")
	st.animal.global_position = _pos(s)
	_settle(id)

## 别处要用 ta（叫到老板跟前）：不再管 ta，人留在原地。正在起身或坐下时不要调用
func take(id: String) -> void:
	if not _out.has(id):
		return
	_hang_up(id)
	var o: Dictionary = _out[id]
	o["spot"]["who"] = ""
	o["a"].relax()
	if o["spot"]["act"] == "home":                    # 在回家路上或已经到家：人重新出现，放下箱子
		o["a"].visible = true
		o["a"].set_carry(false)
		o["st"]._unpack(true, false)
	_out.erase(id)

## 有活了，回来。已经在路上就不用再叫。额度用完回家的，额度没恢复就不叫回来（force：要换工位、下班，先回来收拾）
func recall(id: String, force := false) -> void:
	if _out.has(id) and _out[id]["spot"]["act"] == "home":
		if force or office.resting(id) < 0.0:
			_come_back(id)
		return
	if not _out.has(id):
		_stop(id)
	if not _out.has(id) or _out[id]["state"] == "back":
		return
	var o: Dictionary = _out[id]
	var was: String = o["state"]
	o["state"] = "back"
	var a: Animal = o["a"]
	a.say("called")
	a.pace = 2.0
	if was == "going":
		_walk(id)
	elif was == "there":
		_get_up(id, o["spot"])

## 从 s 起身，走向 _out 里写的下一处
func _get_up(id: String, s: Dictionary) -> void:
	_hang_up(id)
	var a: Animal = _out[id]["a"]
	a.relax()
	if s.has("y"):
		a.hop(_door(s), a.rotation.y, func(): _walk(id))
	else:
		_walk(id)

func _walk(id: String) -> void:
	if not _out.has(id):                            # 已经直接坐回去了（屋子拆了）：之前排的动作不用再做
		return
	var o: Dictionary = _out[id]
	var a: Animal = o["a"]
	if o["state"] == "back":
		var st: Station = o["st"]
		a.walk(office.room.nav.path(a.global_position, st.side_point()), false, func(): a.hop(st.to_global(Station.SEAT), st.global_rotation.y + PI, func(): _seated(id)))
		return
	o["state"] = "going"
	a.walk(office.room.nav.path(a.global_position, _door(o["spot"])), false, func(): _settle(id))

func _settle(id: String) -> void:
	if not _out.has(id):                            # 已经直接坐回去了（屋子拆了）：之前排的动作不用再做
		return
	var o: Dictionary = _out[id]
	var a: Animal = o["a"]
	var s: Dictionary = o["spot"]
	var yaw := deg_to_rad(s["face"])
	if s.has("with"):
		var h: Station = office._at(s["with"])
		if not _can_host(h):                             # 人家忙起来了
			recall(id)
			return
	o["state"] = "there"
	o["left"] = randf_range(40, 110)
	if s.has("y"):
		a.hop(_pos(s), yaw, func(): if o["state"] == "there": a.start_play(s["act"], HOLDS.get(s["act"], []), s.get("stand", false)))
	else:
		a.rotation.y = lerp_angle(a.rotation.y, yaw, 1.0)
		a.start_play(s["act"], HOLDS.get(s["act"], []), true)
		if s.has("with"):
			_begin(id)

func _seated(id: String) -> void:
	if not _out.has(id):                            # 已经直接坐回去了（屋子拆了）：之前排的动作不用再做
		return
	var o: Dictionary = _out[id]
	var a: Animal = o["a"]
	_out.erase(id)
	o["spot"]["who"] = ""
	a.pace = 1.0
	a.mode = Animal.Mode.SEATED
	_desk[id] = {"stay": randf_range(60, 240), "act": "", "left": randf_range(4, 20)}
	o["st"].back()

# ---- 额度用完：收拾东西、抱着箱子回家，工位还是 ta 的；额度恢复了（或者来了活）再抱着箱子来上班（用户 2026-12-28，原来是在工位上打盹）
func is_home(id: String) -> bool:
	return _out.has(id) and _out[id]["spot"]["act"] == "home"

func _go_home(id: String, st: Station) -> void:
	Stall.mark(Lang.t("额度用完回家"))
	_stop(id)
	_desk.erase(id)
	st.out = true
	st._unpack(false, false)
	var a := st.animal
	var o := {"st": st, "a": a, "spot": {"act": "home", "who": id}, "state": "packing", "left": 0.0}
	_out[id] = o
	a.kind = "idle"
	a.aside = false
	st._sync()
	get_tree().create_timer(2.2).timeout.connect(func():
		if not is_same(_out.get(id), o) or o["state"] != "packing":
			return
		o["state"] = "hopping"
		st.swivel()
		a.hop(st.side_point(), st.global_rotation.y + PI * 0.5, func():
			if not is_same(_out.get(id), o):
				return
			if o["state"] == "returning":                # 刚起身额度就回来了
				_return(id)
				return
			o["state"] = "leaving"
			a.set_carry(true)
			a.walk(office.room.nav.path(a.global_position, office._spawn()), true, func():
				if is_same(_out.get(id), o) and o["state"] == "leaving":
					o["state"] = "home"
					a.visible = false)))

func _come_back(id: String) -> void:
	var o: Dictionary = _out[id]
	var was: String = o["state"]
	if was == "returning":
		return
	o["state"] = "returning"
	if was == "packing":                                 # 还没起身：东西摆回去，接着坐
		_out.erase(id)
		o["st"]._unpack(true, false)
		_desk[id] = {"stay": randf_range(60, 240), "act": "", "left": randf_range(4, 20)}
		o["st"].back()
	elif was != "hopping":                               # 正在跳下椅子的，落地后再往回走
		_return(id)

func _return(id: String) -> void:
	var o: Dictionary = _out[id]
	var a: Animal = o["a"]
	var st: Station = o["st"]
	a.visible = true
	a.walk(office.room.nav.path(a.global_position, st.side_point()), true, func():
		if not is_same(_out.get(id), o):
			return
		a.set_carry(false)
		st._unpack(true, false)
		a.hop(st.to_global(Station.SEAT), st.global_rotation.y + PI, func():
			if is_same(_out.get(id), o):
				_seated(id)))

## 换场景清场：谁在哪玩、谁回家了、谁在聊，全都忘掉（小动物由 office 一起撤掉，到新楼直接坐好）
func reset() -> void:
	for s in spots:
		s["who"] = ""
	_out.clear()
	_desk.clear()
	_chats.clear()

## 工位挪了：聊天的散了，正往回走的改道
func replan() -> void:
	for id in _out.keys():
		if _out[id]["spot"].has("with"):
			recall(id)
	for id in _out:
		if _out[id]["state"] == "back" and _out[id]["a"].mode == Animal.Mode.WALK:
			_walk(id)

func _process(dt: float) -> void:
	_t += dt
	for id in _out.keys():
		var o: Dictionary = _out[id]
		var st: Station = o["st"]
		if o["spot"]["act"] == "home":                       # 回家的：额度恢复了或者来了活才回来，老板看 ta 的屏幕不用叫回来
			if office.resting(id) < 0.0:
				_come_back(id)
		elif st.data.get("status", "") in ["working", "waiting"]:      # 来了活才回来；老板只是看屏幕不叫（要叫按 R）
			recall(id)
		elif o["spot"].has("with") and o["state"] in ["going", "there"] and not _can_host(office._at(o["spot"]["with"])):
			recall(id)                                       # 要找的人忙起来了
		elif o["state"] == "there" and auto:
			o["left"] -= dt
			if o["left"] <= 0.0:
				_next(id)
	_talk(dt)
	for st: Station in office.stations.values():
		var id := st.occupant
		if not id in office.staff or st.out:
			continue
		if not _free_to_go(st):                              # 有活了，或者老板点开了 ta 的屏幕
			_stop(id)
			_desk.erase(id)
		elif office.resting(id) >= 0.0:                      # 额度用完了：坐一小会儿，收拾东西回家
			var d := _mood(id)
			d["home"] = d.get("home", randf_range(2.0, 6.0)) - dt
			if d["home"] <= 0.0:
				_go_home(id, st)
		elif _desk.get(id, {}).get("act", "") == "nap":      # 额度恢复了：醒过来
			_stop(id)
		elif auto:
			_idle(id, st, dt)
	var here := func(act): return spots.filter(func(s): return s["act"] == act and s["who"] != "" and where(s["who"]) == "there")
	office.room.tv.players = here.call("game").size()
	var pong: Array = here.call("pong")
	for r in _tables:
		_pong(_tables[r], pong.filter(func(s): return s["room"] == r), dt)

## 玩够了：一半机会换个地方，一半回工位歇着
func _next(id: String) -> void:
	var o: Dictionary = _out[id]
	var old: Dictionary = o["spot"]
	var s := _pick("") if randf() < 0.5 else {}
	if s.is_empty():
		o["state"] = "back"
	else:
		old["who"] = ""
		s["who"] = id
		o["spot"] = s
		o["state"] = "going"
	_get_up(id, old)

func _pong(tb: Dictionary, on: Array, dt: float) -> void:
	var ball: Node3D = tb["ball"]
	ball.visible = not on.is_empty()
	if on.is_empty():
		return
	if on.size() == 1:                           # 一个人：颠球
		var a: Animal = _out[on[0]["who"]]["a"]
		ball.global_position = a.global_position + a.global_basis.z * 0.33 + Vector3(0, 0.60 + 0.24 * absf(sin(_t * 4.2)), 0) - a.global_basis.x * 0.06
		a.swing = 0.35 * maxf(0, cos(_t * 8.4))
		return
	on.sort_custom(func(a, b): return a["x"] < b["x"])
	var before: float = tb["u"]
	tb["u"] += dt / 0.74
	var to: Animal = _out[on[1 if tb["dir"] > 0 else 0]["who"]]["a"]
	if before < 0.86 and tb["u"] >= 0.86:
		to.swing = 1.0
	if tb["u"] >= 1.0:
		tb["u"] -= 1.0
		tb["dir"] = -tb["dir"]
		tb["z"] = Vector2(tb["z"].y, randf_range(-0.27, 0.27))
	var x0: float = on[0]["x"] + 0.36
	var x1: float = on[1]["x"] - 0.36
	var u: float = tb["u"]
	var k := u if tb["dir"] > 0 else 1.0 - u
	var y := 0.50 + (0.12 * (1.0 - u / 0.7) + 0.17 * sin(PI * u / 0.7) if u < 0.7 else 0.16 * sin(PI * 0.62 * (u - 0.7) / 0.3))
	ball.global_position = Vector3(lerpf(x0, x1, k), y, lerpf(on[0]["z"], on[1]["z"], k) + lerpf(tb["z"].x, tb["z"].y, tb["u"]))
	for i in 2:
		_out[on[i]["who"]]["a"].lean = lerpf(_out[on[i]["who"]]["a"].lean, (tb["z"].y if (tb["dir"] > 0) == (i == 1) else tb["z"].x) * (60.0 if i == 0 else -60.0), 1.0 - exp(-6.0 * dt))
