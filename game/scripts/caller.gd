class_name Caller
extends Node
## 在人事页里点"叫 ta 过来说话"：对话面板马上打开（用户 2026-12-28：战舰上跑过来要好久，不用等）；离得远的同时抱着笔记本小跑到老板跟前，
## 打开笔记本给老板看（屏幕和工位主屏一样）。面板关上后合上笔记本走回工位，还在路上就直接掉头。离得近的直接打开面板。
## 走路、跳下椅子、抱笔记本都借用会议室那套动作；活照干，状态变了也不会被叫回工位。
var office: Node3D
var _on: Dictionary = {}            ## 员工编号 -> {"st", "a", "state": going/there/back, "lap", "lid", "wait"}
const NEAR := 3.2                   ## 这么近就不用跑过来
const FRONT := [1.9, 2.2, 1.65, 2.5, 1.4]
const BIG := 1.1
var auto_open := true               ## 截图用：到了先不打开面板

func has(id: String) -> bool:
	return _on.has(id)

func there(id: String) -> bool:
	return _on.has(id) and _on[id]["state"] == "there"

## 叫 ta 过来。返回空字符串表示好了（在路上或直接打开了），否则是原因
func summon(id: String) -> String:
	var st: Station = office._at(id)
	if st == null or not office.staff.has(id) or st.animal == null:
		return Lang.t("ta 不在公司")
	if office.lounge.is_home(id):                    # 额度用完回家了：不叫回来，直接打开面板
		office.open(st)
		return ""
	if office.meeting.has(id) or _on.has(id) and _on[id]["state"] != "back":
		office.open(st)                              # 在会议室、或者已经在跟前
		return ""
	if _on.has(id):
		return Lang.t("ta 正往回走，等 ta 坐下再叫")
	var p: Vector3 = office.player.global_position
	var a: Animal = st.animal
	if not st.out and not st.meet and a.global_position.distance_to(p) < NEAR:
		office.open(st)
		return ""
	var to := _front()
	if to == Vector3.INF:
		office.open(st)
		return ""
	_on[id] = {"st": st, "a": a, "state": "going", "to": to, "wait": 0.0, "seen": true}
	office.open(st)                                  # 先打开面板说话，ta 在路上
	if office.lounge.is_out(id):                     # 在娱乐间：从那里直接过来
		var t := 0.0
		while a.mode == Animal.Mode.HOP and t < 2.0:  # 正在起身或坐下，等动作做完
			await get_tree().process_frame
			t += get_process_delta_time()
		if not _on.has(id):
			return ""
		office.lounge.take(id)
		a.hold("laptop_shut", true)
		_go(id)
	else:
		office.lounge.drop(id)
		st.out = true
		st.meet = true
		st.swivel()
		a.aside = false
		a.hop(st.side_point(), st.global_rotation.y + PI * 0.5, func():
			a.hold("laptop_shut", true)
			_go(id))
	a.say("called")
	return ""

## 老板面前一块走得到的空地
func _front() -> Vector3:
	var pl: Node3D = office.player
	var f: Vector3 = -(pl.get("cam") as Node3D).global_basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var nav: Nav = office.room.nav
	for d in FRONT:
		for side in [0.0, 0.35, -0.35]:
			var p: Vector3 = pl.global_position * Vector3(1, 0, 1) + f * d + f.cross(Vector3.UP) * side
			if nav.is_free(p) and nav.reachable(pl.global_position * Vector3(1, 0, 1), p):
				return p
	return Vector3.INF

func _go(id: String) -> void:
	if not _on.has(id):
		return
	var o: Dictionary = _on[id]
	var a: Animal = o["a"]
	if o["state"] == "back":                         # 跳下椅子的时候已经不用来了
		_home(id)
		return
	var nav: Nav = office.room.nav
	var way: Array[Vector3] = nav.path(a.global_position, o["to"])
	a.hurry(way, 6.0)
	a.pace = maxf(a.pace, 1.8)                       # 小跑
	a.walk(way, false, func(): _arrive(id))

func _arrive(id: String) -> void:
	if not _on.has(id):
		return
	var o: Dictionary = _on[id]
	var a: Animal = o["a"]
	if o["state"] == "back":
		_home(id)
		return
	o["state"] = "there"
	o["wait"] = 0.0
	a.pace = 1.0
	var to: Vector3 = office.player.global_position - a.global_position
	a.rotation.y = atan2(to.x, to.z)
	a.mode = Animal.Mode.SEATED
	a.start_play("", [], true)                       # 站着
	a.hold("laptop_shut", false)
	a.keen = true
	_open_lap(id)
	await get_tree().create_timer(0.7).timeout
	if auto_open and _on.has(id) and _on[id]["state"] == "there" and not _on[id].get("seen", false) and not office.hud.is_open():
		office.open(o["st"])
		o["seen"] = true

## 双手捧着打开的笔记本，屏幕朝着老板
func _open_lap(id: String) -> void:
	var o: Dictionary = _on[id]
	var st: Station = o["st"]
	var a: Animal = o["a"]
	var lap := Node3D.new()
	lap.position = Vector3(0, 0.56, 0.3)
	lap.rotation = Vector3(deg_to_rad(-18), PI, 0)       # 往老板那边斜一点，站着往下看也看得清
	lap.scale = Vector3.ONE * BIG
	a.add_child(lap)
	lap.add_child(Mats.prop("laptop_base"))
	var lid := Mats.prop("laptop_lid", {"accent": Mats.flat(st._dep)})
	lid.position = Vector3(0, 0.020, -0.138)
	lid.rotation_degrees.x = Meeting.SHUT
	for m in lid.find_children("screen*", "MeshInstance3D", true, false):
		m.set_surface_override_material(0, Station.screen_material(st._ports[0]))
	lap.add_child(lid)
	lid.create_tween().tween_property(lid, "rotation_degrees:x", Meeting.OPEN, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	o["lap"] = lap
	o["lid"] = lid
	st.eye = lap.global_position + Vector3(0, 0.15, 0)

## 换场景清场：叫到跟前的不管了（小动物由 office 一起撤掉）
func reset() -> void:
	for id in _on:
		if is_instance_valid(_on[id].get("lap")):
			_on[id]["lap"].queue_free()
	_on.clear()

## 说完了：合上笔记本，回工位
func release(id: String) -> void:
	if not _on.has(id):
		return
	var o: Dictionary = _on[id]
	var was: String = o["state"]
	if was == "back":
		return
	o["state"] = "back"
	var a: Animal = o["a"]
	a.keen = false
	a.relax()
	(o["st"] as Station).eye = Vector3.INF
	if was == "going":
		if a.mode == Animal.Mode.WALK:
			_home(id)
		return                                       # 还在跳下椅子：跳完 _go 会看到 back
	var lap: Node3D = o.get("lap")
	var lid: Node3D = o.get("lid")
	if not is_instance_valid(lid):
		_home(id)
		return
	var tw := lid.create_tween()
	tw.tween_property(lid, "rotation_degrees:x", Meeting.SHUT, 0.3)
	tw.tween_callback(func():
		if is_instance_valid(lap):
			lap.queue_free()
		_home(id))

func _home(id: String) -> void:
	var o: Dictionary = _on[id]
	var a: Animal = o["a"]
	var st: Station = o["st"]
	if not is_instance_valid(st) or not is_instance_valid(a) or office._at(id) != st:
		_on.erase(id)
		return
	a.hold("laptop_shut", true)
	var way: Array[Vector3] = office.room.nav.path(a.global_position, st.side_point())
	a.hurry(way, 9.0)
	a.walk(way, false, func():
		a.hold("laptop_shut", false)
		a.hop(st.to_global(Station.SEAT), st.global_rotation.y + PI, func():
			a.pace = 1.0
			a.mode = Animal.Mode.SEATED
			st.meet = false
			st.back()
			_on.erase(id)))

func _process(dt: float) -> void:
	for id in _on.keys():
		var o: Dictionary = _on[id]
		var st: Station = o["st"]
		if not is_instance_valid(st) or office._at(id) != st:      # 离职了也先别丢下：office 会叫 release，走回工位再收拾（用户 2026-12-29）
			if is_instance_valid(o.get("lap")):
				o["lap"].queue_free()
			_on.erase(id)
			continue
		if o["state"] == "going":
			var talking: bool = office.hud._panel.visible and office.hud._who.get("id") == id
			o["wait"] = 0.0 if talking or not o.get("seen", false) else o["wait"] + dt
			if o["wait"] > 0.4:                      # 还在路上老板就关了面板：不用过来了
				release(id)
		elif o["state"] == "there":
			var mine: bool = office.hud._panel.visible and office.hud._who.get("id") == id
			if mine:
				o["seen"] = true
			o["wait"] = 0.0 if mine or not o.get("seen", false) else o["wait"] + dt
			if o["wait"] > 0.4:                      # 面板关了
				release(id)
