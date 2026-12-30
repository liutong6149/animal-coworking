class_name Dev
extends Node
## 测试入口（godot --path . -- 参数）：
##   --shot=文件 [--frames=N] [--cam=x,y,z,yaw,pitch] [--fov=] [--theme=] [--time=] [--weather=] [--scenery=] [--quality=] [--looks=a,b,c,d] [--kinds=a,b,c,d]（第 4 个是领导）
##       [--works=文件夹（kinds 里写 many 的人用这里的图）]
##       [--ui=open:编号|zoom:编号|hire|past|away|grants|ask|place:x,z[,rot]] [--nolook] [--noroof] [--leave] [--helper]
##       [--rooms=gym,library 往走廊东头加盖] [--lounge=编号:玩法,编号:玩法] [--treat=编号:pet|candy|coffee]   直接放进娱乐间 / 拍摄前 1 秒（--lead=帧数）逗一下
##   --selftest[=desk|fun|meet|team|hire|look|plan|mood|rest]   离线走一遍（可以只跑一段，几段能同时跑）：上下班/升职/帮手/举手/招聘/摆放/离职/屏幕/换装潢
##   --e2e [--task=] [--after=图]   连后台派一次活     --livecam=前缀 [--task=] [--who=] [--n=] [--gap=]   连后台连续拍照
##   --newco  新公司第一次开门（OFFICE_LAYOUT=starter tools/with_backend.sh mock --newco）：换平面图、招人、派活、看过就空闲、盖房间
##   --tour=前缀 --who= [--skip=N]   连后台（不派活），拍 ta 的屏幕、面板、放大图
##   --life=分钟  全员闲着快进，看休息安排（配合 logic）
##   --soak=分钟  连后台，按平常速度到处走走看看、点来点去，记下每一次停顿（声音静音但真的送去声卡：GODOT_SOUND=1）
##   --navtime    量寻路、摆工位、给帮手找位置各要多久（配合 logic）
##   --bench      量帧时间
##   --hear=文件夹  把混好的声音录成 wav（不出声），检查大小和有没有破音
##   --cost       一项项关掉画面效果，看各占多少显卡时间
var office: Node3D
var _o: Dictionary = {}
var _n := 0
const CAT := "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 400 300\"><rect width=\"400\" height=\"300\" fill=\"#cfe9ff\"/><circle cx=\"330\" cy=\"60\" r=\"32\" fill=\"#ffd76a\"/><ellipse cx=\"200\" cy=\"300\" rx=\"260\" ry=\"70\" fill=\"#9ed67f\"/><ellipse cx=\"200\" cy=\"215\" rx=\"78\" ry=\"62\" fill=\"#f4b26b\"/><circle cx=\"200\" cy=\"140\" r=\"62\" fill=\"#f4b26b\"/><path d=\"M148 110 L150 58 L188 84 Z\" fill=\"#f4b26b\"/><path d=\"M252 110 L250 58 L212 84 Z\" fill=\"#f4b26b\"/><g><ellipse cx=\"200\" cy=\"162\" rx=\"30\" ry=\"20\" fill=\"#fff6e6\"/><circle cx=\"176\" cy=\"136\" r=\"8\" fill=\"#2b1c14\"/><circle cx=\"224\" cy=\"136\" r=\"8\" fill=\"#2b1c14\"/></g></svg>"
const CODE := "import numpy as np\n\ndef scan(kmax):\n    # 每个 k 算一次\n    out = []\n    for k in range(kmax):\n        out.append((k, k ** 2))\n    return out\n\nfor row in scan(8):\n    print(*row)"

const POEM := "# 岁末灯火\n\n窗外的雪，把十二月写得很慢，\n键盘声却一直在赶路——\n像一群不肯落队的候鸟，\n飞过日历最后几页。\n\n我们在同一盏灯下，\n把各自的星光拼成地图。"

func parse() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_o[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _offline():
		Link.enabled = false

func _offline() -> bool:
	return _o.has("shot") or _o.has("selftest") or _o.has("bench") or _o.has("cost") or _o.has("life") or _o.has("navtime") or _o.has("hear")

func testing() -> bool:
	return _offline() or _o.has("e2e") or _o.has("livecam") or _o.has("tour") or _o.has("soak") or _o.has("newco")

func opt(k: String, d: String) -> String:
	return _o.get(k, d)

const TASKS := {"code": ["写一个参数扫描脚本", "在写 scan.py"], "read": ["读三篇关于咖啡历史的论文", "在读 literature_2.pdf"], "write": ["整理本周的工作小结", "在写 report.md"], "run": ["跑一遍大样本计算", "跑参数扫描"], "draw": ["画一只小猫", "在画 小猫.svg"], "waiting": ["清理旧的输出文件", "想运行一条命令，等你点头"], "done": ["画一只小猫", "交付了"], "search": ["找相关的文献", "在搜 tensor spectrum"], "delegate": ["分头调研三个方向", "派了 3 个 subagent"], "plan": ["准备组会", "在列计划"], "think": ["画一只喝可乐的小熊", "在忙"], "bg": ["跑完整套测试", "在等结果：跑测试（一共 2 件）"]}

func _file(n: String, text: String) -> String:
	var p := OS.get_temp_dir().path_join("agent_office_test_" + n)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	return p

func work(n: String, text: String, kind: String, task := "", more := {}) -> Dictionary:
	return {"file": _file(n, text), "name": n, "kind": kind, "task": task, "at": 1798300000000.0, "shot": false}.merged(more, true)

func cat(task := "") -> Dictionary:
	return work("小猫.svg", CAT, "image", task)

func many() -> Array:
	if _o.has("works"):
		var d := opt("works", "")
		return Array(DirAccess.get_files_at(d)).filter(func(n): return n.get_extension() in ["png", "jpg"]).map(func(n): return {"file": d.path_join(n), "name": n, "kind": "image", "task": "", "at": 1798300000000.0, "shot": false})
	var out := [cat()]
	for c in ["#d97b4f", "#3fa98b"]:
		out.append(work("图%s.svg" % c.right(3), "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 400 300\"><rect width=\"400\" height=\"300\" fill=\"%s\"/></svg>" % c, "image"))
	out.append(work("小结.md", "# 本周小结\n把扫描脚本改成了**并行**，速度快了三倍。新的数据和上周的趋势一致，只有最小的那个尺寸偏离；下周先查清楚这一点，再决定要不要补算更大的尺寸。\n- 第一件事\n- 第二件事\n\n| 尺寸 | 数值 |\n|---|---|\n| 8 | 0.31 |\n" + "再写一行。\n".repeat(20), "doc"))
	out.append(work("数据.csv", "k,数值,误差\n0,0.31,0.02\n1,0.44,0.01\n2,0.58,0.03\n", "doc"))
	out.append(work("scan.py", CODE, "code"))
	return out

const DESKS := ["A1", "A2", "A3", "L1"]
const PROMO := preload("res://scripts/promo.gd")      ## 宣传截图用的 --crowd、--online、--pdf、英文假员工（2026-12-29，你和另外两个）
const MD_DEMO := "## 结论\n能量本征值满足 $E_n = \\hbar\\omega\\left(n + \\tfrac{1}{2}\\right)$，**基态**不为零。\n\n$$\\frac{\\partial^2 \\psi}{\\partial x^2} + \\frac{2m}{\\hbar^2}\\left(E - V\\right)\\psi = 0$$\n\n| 尺寸 | 数值 | 误差 |\n|---|---|---|\n| 8 | 0.31 | 0.02 |\n| 16 | 0.44 | $\\pm 0.01$ |\n\n- 第一步：用 `scan.py` 扫一遍\n- 第二步：*再*核对边界\n\n```python\nfor k in range(8):\n    print(k ** 2)\n```"
func md_log() -> Dictionary:
	if Lang.english():
		return PROMO.md_log_en()
	return {"id": "e0", "task": "解释谐振子", "result": "", "log": [
		{"t": 1798300000000.0, "kind": "task", "label": "帮我解释一下谐振子的能级，列个表", "detail": ""},
		{"t": 1798300001000.0, "kind": "think", "label": "在想", "detail": ""},
		{"t": 1798300002000.0, "kind": "read", "label": "在读 notes.md", "detail": ""},
		{"t": 1798300003000.0, "kind": "result", "label": "import numpy as np\nprint(1)", "detail": ""},
		{"t": 1798300004000.0, "kind": "run", "label": "跑参数扫描", "detail": "python scan.py --n 8"},
		{"t": 1798300005000.0, "kind": "text", "label": MD_DEMO, "detail": ""},
		{"t": 1798300006000.0, "kind": "done", "label": MD_DEMO, "detail": ""}]}
func desks() -> Array:
	return office.layout["stations"].map(func(d): return {"id": d["id"], "x": d["x"], "z": d["z"], "rot": d["rot"], "big": d.get("big", false)})

func fake(i: int, look: String, kind: String, more := {}) -> Dictionary:
	var who: Array = [["麻薯", "研究员"], ["豆包", "工程师"], ["奶糖", "编辑"], ["枫糖", "策划"]][i % 4]
	var t: Array = TASKS.get(kind, ["", ""])
	var e := {"id": "e%d" % i, "name": who[0], "title": who[1], "role": "lead" if i == 3 else "staff", "look": look, "department": "claude", "model": ["haiku", "sonnet", "haiku", "opus"][i % 4],
		"desk": DESKS[i % 4], "status": "working" if kind not in ["idle", "done"] else kind, "kind": kind, "task": t[0], "label": t[1], "file": "", "body": "", "output": "", "result": "", "presence": "here", "by": "", "from": "", "folder": "", "subs": []}
	match kind:
		"code": e.merge({"file": "scan.py", "body": CODE}, true)
		"write": e.merge({"file": "report.md", "body": "# 本周小结\n把扫描脚本改成了并行，速度快了三倍。\n新的数据和上周的趋势一致，只有最小的那个尺寸偏离。\n下周先查清楚这一点，再决定要不要补算更大的尺寸。"}, true)
		"run": e.merge({"body": "python scan.py", "output": "0 0\n1 1\n2 4\n3 9\n4 16\n5 25"}, true)
		"draw": e.merge({"file": "小猫.svg", "body": CAT.left(int(CAT.length() * 0.80))}, true)
		"done": e.merge({"result": "画好了。"}, true)
		"think": e.merge({"say": "我会画成一张约 40 行的 SVG，用明快的配色表现小熊坐在电脑前，用吸管喝可乐。"}, true)
		"bg": e.merge({"body": "跑测试：pytest tests/ -x\n等训练：train.py --epochs 40"}, true)
		"many": e.merge({"kind": "idle", "status": "idle"}, true)
		"poem": e.merge({"kind": "done", "status": "done", "task": "写一首诗", "label": "交付了", "result": "写好了。"}, true)
		"delegate": e["subs"] = [{"title": "查文献", "status": "done"}, {"title": "跑小例子", "status": "working"}, {"title": "写摘要", "status": "working"}]
	e.merge(more, true)
	return PROMO.dress(e)

func helper(id: String, kind: String) -> Dictionary:
	var h := {"id": id, "lead": "e3", "name": "栗子", "look": "bunny", "title": "写一首诗", "department": "claude", "model": "opus", "status": "done" if kind == "done" else "working", "kind": kind, "label": "", "task": "写一首诗", "file": "", "body": "", "output": "", "result": "", "by": "枫糖"}
	if kind == "write":
		h.merge({"file": "poem.md", "body": POEM}, true)
	if kind == "done":
		h.merge({"result": "诗写好了。"}, true)
	return h

const ASK := {"id": "q1", "who": "e0", "name": "麻薯", "title": "想看文件夹 my-notes", "detail": "D:\\work\\my-notes\n要找的是：**/小说*", "always": "以后都允许：看 D:\\work\\my-notes"}
const MODELS := {"type": "models", "department": "opencode", "items": [{"id": "opencode/deepseek-v4.1-flash-free", "name": "DeepSeek V4.1 Flash 1214 Free", "free": true}, {"id": "opencode/big-pickle", "name": "Big Pickle", "free": true}, {"id": "google/gemini-x-pro", "name": "Gemini X Pro", "free": false}]}
const PAST := [{"id": "p1", "title": "读咖啡历史的论文", "cwd": "D:\\work\\papers", "folder": "papers", "at": 1798300000000.0, "tokens": 42000, "model": "opus"}, {"id": "p2", "title": "整理实验数据并画图", "cwd": "D:\\work\\data", "folder": "data", "at": 1798100000000.0, "tokens": 350000, "model": "sonnet"}, {"id": "p3", "title": "改网页的配色", "cwd": "D:\\work\\site", "folder": "site", "at": 1798000000000.0, "tokens": 0, "model": "sol", "department": "chatgpt"}]

func _ready() -> void:
	if _offline():
		for d in JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../backend/departments.json")))["departments"]:
			office.deps[d["id"]] = d
		office.hud.hire.deps = office.deps
		if _o.has("roomfile"):                         # --roomfile=x.json  直接用这份房间清单（比如玩家存档里的 _rooms）
			office.on_rooms(JSON.parse_string(FileAccess.get_file_as_string(opt("roomfile", ""))))
		if _o.has("rooms"):                            # 往走廊东头接着盖这几种房间
			var list: Array = office.rooms.duplicate(true)
			for k in opt("rooms", "").split(","):
				var s: Dictionary = Plan.sites(office.plan, list).filter(func(x): return x["last"] and x["side"] == "north")[0]
				list.append({"id": "t" + k, "kind": k, "name": Plan.kinds()[k]["name"], "side": "north", "x": s["x"]})
			office.on_rooms(list)
		office.on_desks(PROMO.desks(self, desks()) if _o.has("shot") else desks(), true)
		office.hud.hire.set_history(PAST)
		if _o.has("drawlog"):                          # --drawlog=记录.json  量对话记录画一次要多久（面板重画会不会卡）
			var lg: Array = JSON.parse_string(FileAccess.get_file_as_string(opt("drawlog", "")))
			var rtl := RichTextLabel.new()
			rtl.size = Vector2(700, 600)
			office.hud.add_child(rtl)
			Md.style(rtl)
			for k in 3:
				var t0 := Time.get_ticks_usec()
				ChatLog.draw(rtl, lg, false)
				print("DRAWLOG %d 条 第 %d 次 %.1f 毫秒" % [lg.size(), k + 1, (Time.get_ticks_usec() - t0) / 1000.0])
		if _o.has("dump"):                             # --dump  列出挂在墙上的东西原来在哪、最后挂在哪（查穿墙）
			for p in office.layout["props"]:
				if Room.ON_WALL.has(p["prop"]):
					print("WALL ", JSON.stringify(p), " -> ", JSON.stringify(office.room._wall_spot(p)), " in ", office.room.room_at(Vector2(p["x"], p["z"])).get("kind", "?"))
			for o in office.layout["openings"]:
				print("OPEN ", JSON.stringify(o))
	if _o.has("shot") or _o.has("bench") or _o.has("cost"):
		var ks := opt("kinds", "code,draw,done,delegate").split(",")
		var ls := opt("looks", "cat,shiba,bunny,fox").split(",", false)
		for i in ls.size():
			office.on_employee(fake(i, ls[i], ks[i]), true)
			match ks[i]:
				"done": office.on_works("e%d" % i, [cat(TASKS["done"][0])])
				"poem": office.on_works("e%d" % i, [work("poem.md", POEM, "doc", "写一首诗")])
				"many": office.on_works("e%d" % i, many())
		if _o.has("helper"):
			office.on_helper(helper("h1", "write"), true)
		if _o.has("shot"):
			PROMO.setup(self)
	if _o.has("cam"):
		var c := opt("cam", "").split_floats(",")
		office.player.position = Vector3(c[0], c[1] - 1.5, c[2])
		office.player.rotation_degrees.y = c[3]
		office.player.cam.rotation_degrees.x = c[4]
		office.player.set_physics_process(false)
	if _o.has("noroof"):                           # 掀掉屋顶往下看
		for r in office.room.roof:
			r.visible = false
	if _o.has("fov"):
		office.player.cam.fov = float(opt("fov", "62"))
	if _o.has("zoo"):
		_zoo()
	if _o.has("selftest"):
		_selftest()
	elif _o.has("e2e"):
		_e2e()
	elif _o.has("livecam"):
		_livecam()
	elif _o.has("newco"):
		_newco()
	elif _o.has("tour"):
		_tour()
	elif _o.has("soak"):
		_soak()
	elif _o.has("hear"):
		_hear()
	elif _o.has("navtime"):
		_navtime()
	elif _o.has("bench"):
		_bench()
	elif _o.has("cost"):
		_cost()
	elif _o.has("life"):
		_life()

## 样板照：--zoo=species | coats:cat | wears:bunny | luck（随便抽一批）；加 --turn=160 转身，--sit=code 坐着
func _zoo() -> void:
	var what := opt("zoo", "species")
	var id := what.get_slice(":", 1)
	var list := []
	match what.get_slice(":", 0):
		"species":
			for l in office.looks:
				list.append([l, {}])
		"coats":
			for l in id.split(","):
				for c in Style.coats(l):
					list.append([l, {"coat": c["id"], "wear": [], "seed": 5}])
		"wears":
			for w in Style.wears()["items"]:
				list.append([id, {"coat": "base", "wear": [w], "seed": list.size()}])
		"hat":
			for l in office.looks:
				list.append([l, {"coat": "base", "wear": [id], "seed": 1}])
		"luck":
			for i in 18:
				var l: String = office.looks.pick_random()
				list.append([l, Style.random(l)])
	var n := int(opt("cols", "6"))
	var rows := ceili(list.size() / float(n))
	var pv := PetView.new(Vector2.ZERO)
	pv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.add_child(pv)
	add_child(layer)
	pv.on(true)
	pv.set_process(false)
	var cam: Camera3D = pv._view.find_children("*", "Camera3D", true, false)[0]
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(rows * 1.12, n * 0.72 * 9.0 / 16.0)
	cam.position = Vector3(0, 0.55 - (rows - 1) * 0.56, 6)
	cam.rotation_degrees = Vector3(-6, 0, 0)
	cam.position.y += 0.63
	for i in list.size():
		var a := Animal.new()
		pv._view.add_child(a)
		a.setup(list[i][0], office.deps[["claude", "chatgpt", "opencode"][i % 3]]["dress"], list[i][1])
		a.standing = true
		a._t = 2.2 + i * 0.1 if not _o.has("wave") else 0.3
		a.position = Vector3((i % n - (n - 1) / 2.0) * 0.72, -(i / n) * 1.12, 0)
		a.rotation.y = deg_to_rad(float(opt("turn", "0")))
		if _o.has("sit"):
			a.standing = false
			a.kind = opt("sit", "code")
			a.position.y += 0.2
	(pv._view.find_children("*", "MeshInstance3D", false, false)[0] as Node3D).visible = false

func _ui(what: String) -> void:
	var k := what.get_slice(":", 0)
	var v := what.get_slice(":", 1)
	match k:
		"open":
			office.open(office._at("e" + v))
		"wide":                                    # wide:编号  面板里对话放大
			office.open(office._at("e" + v))
			office.hud.set_wide(true)
		"mdlog":                                   # mdlog  对话记录里的 Markdown、表格、公式；--math=文件 是排好的公式
			office.open(office._at("e0"))
			if _o.has("math"):
				for m in JSON.parse_string(FileAccess.get_file_as_string(opt("math", ""))):
					office.hud.got_math(m)
			office.hud.set_detail(md_log())
		"here":                                    # here  人事页的在岗员工
			office.start_hire()
			office.hud.hire.show_tab("here")
		"came":                                    # came  叫过来的员工捧着笔记本站在跟前（面板还没打开）
			office.caller.auto_open = false
			var st: Station = office._at("e0")
			office.lounge.drop("e0")
			st.out = true
			st.meet = true
			var to: Vector3 = office.caller._front()
			office.caller._on["e0"] = {"st": st, "a": st.animal, "state": "going", "to": to, "wait": 0.0}
			st.animal.global_position = to
			office.caller._arrive("e0")
		"logbench":                                # logbench  200 条记录整段重画要多久
			office.open(office._at("e0"))
			var d := md_log()
			var one: Array = d["log"]
			d["log"] = []
			for n in 30:
				d["log"] += one
			var t0 := Time.get_ticks_usec()
			for n in 5:
				office.hud.set_detail(d)
			print("LOGBENCH 每次 %.1f 毫秒（%d 条）" % [(Time.get_ticks_usec() - t0) / 5000.0, d["log"].size()])
		"type":                                    # type:0  面板里写了几行字
			office.open(office._at("e" + v))
			office.hud._entry.text = "帮我把上周的扫描结果整理一下：
1. 先画一张总图，横轴是尺寸，纵轴是数值；
2. 再把偏离趋势的那几个点单独列一张表，写清楚可能的原因。
做完放在 results 文件夹里。"
		"readz":                                   # readz:0:3  放大看第 3 样，再放大 2.2 倍
			office.open(office._at("e" + v))
			office._at("e" + v).turn(int(what.get_slice(":", 2)))
			office.hud._zoom.visible = true
			office.hud._seen_at = ""
			for n in 3:
				await get_tree().process_frame
			office.hud._big.zoom_at(office.hud._big.size * Vector2(0.35, 0.3), 2.2)
			office.hud._big_info_text()
		"board":                                   # board  只截墙上看板的画面（--kinds=waiting,code,... 里有举手的）
			office.room.board.refresh()
			for n in 3:
				await get_tree().process_frame
			office.room.board.get_texture().get_image().save_png(opt("shot", "").get_basename() + "_board.png")
		"resync":                                  # resync  请回来的对话：面板上有“同步原对话”
			office.on_employee(fake(0, "cat", "idle", {"from": "整理实验数据", "folder": "data", "dir": OS.get_temp_dir()}), true)
			office.open(office._at("e0"))
		"sitboss":                                 # sitboss  坐在老板椅上
			var b: Station = office._boss
			var c: Dictionary = office._chair(b, "老板椅")
			office.player.sit(c["at"], c["face"], c["h"])
		"flash":                                   # flash  打一次闪电（配 --frames=24 正好拍到亮的时候）
			office.room.flash()
		"flashview":                               # flashview  站在窗边看外面，打一次闪电；flashview:0 不打，拿来比较
			office.start_rest()
			office.rest._look_out(office.rest.views()[0])
			office.rest.shot["left"] = 999.0
			office.rest._cut = -1.0                # 不要开头那一下淡入
			office.rest._veil.color.a = 0.0
			if v != "0":
				office.room.flash()
		"far":                                     # far  人事页的远程电脑；far:log 看记录
			office.start_hire()
			office.hud.hire.show_tab("past")
			office.hud.hire._far_open.button_pressed = v not in ["log", "hire"]
			Link.remotes.emit(HOSTS)
			office.hud.hire.set_history(FAR + PAST)
			office.hud.hire._items.select(0)
			office.hud.hire._pick(FAR[0])
			if v == "new":
				office.hud.hire.show_tab("new")
				office.hud.hire._groups["place"]["机房那台"].pressed.emit()
			if v == "log":
				office.hud.hire._peek.pressed.emit()
				Link.remote_log.emit({"host": "机房那台", "id": "r1", "size": 5000, "log": md_log()["log"].slice(0, 6)})
		"attach":                                  # attach  面板里带了两个文件
			office.open(office._at("e0"))
			office.hud.attach([_file("实验数据.csv", "a,b"), _file("草图.png", "x")])
			office.hud._attached.append({"name": "粘贴的图片 231502.png", "data": ""})
			office.hud._show_chips()
			office.hud._entry.text = "帮我看看这几个文件"
		"effort":                                  # effort  员工面板上的模型和 effort 菜单
			office.on_employee(fake(0, "cat", "idle", {"effort": "high"}), true)
			office.open(office._at("e0"))
			await get_tree().process_frame
			await get_tree().process_frame
			office.hud._ask_model()
		"opendir":                                 # opendir  有文件夹的 Claude 员工：面板上有“在 VS Code 里看”
			office.on_employee(fake(0, "cat", "idle", {"dir": OS.get_temp_dir()}), true)
			office.open(office._at("e0"))
		"zoom":
			office.open(office._at("e" + v))
			office._at("e" + v).turn(int(what.get_slice(":", 2)))
			office.hud._zoom.visible = true
		"hire":                                    # hire  招人面板；hire:lack 假装 Codex、Gemini 没找到（看“指定位置…”那一行）
			office.start_hire()
			if v == "lack":
				office.hud.hire.mock = false
				Link.departments.emit(office.deps.values().map(func(d): return d.merged({"available": false, "missing": true, "how": "没找到"}, true) if d["id"] in ["chatgpt", "gemini"] else d))
		"blank":
			office.start_hire()
			office.hud.hire._blank.button_pressed = true
		"titled":                                  # 没取名的：名牌、墙板和面板只有名字
			office.on_employee(fake(0, "cat", "idle", {"name": "露营清单", "title": "", "plain": true, "result": "整理好了 8 条，放在 list.md 里。前三条最值得先写。"}), true)
			if v == "open":
				office.open(office._at("e0"))
		"hiremore":
			office.start_hire()
			office.hud.hire.who["department"] = "opencode"
			office.hud.hire._refresh()
			office.hud.hire._set_model("more")
			office.hud.hire.set_models("opencode", MODELS["items"])
		"stats":                                   # stats  工作统计页（假数据：这个月和上个月有些天说过话）
			var layer := CanvasLayer.new()
			layer.layer = 40
			add_child(layer)
			var mid := CenterContainer.new()
			mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			layer.add_child(mid)
			var p := PanelContainer.new()
			p.add_theme_stylebox_override("panel", Hud.box("#f7f4ea", 18, 22))
			p.custom_minimum_size.x = 640
			var sv := StatsView.new()
			p.add_child(sv)
			mid.add_child(p)
			await get_tree().process_frame
			Link._handle(JSON.stringify({"type": "stats", "on": true, "today": StatsView.local_today(), "days": fake_stats()}))
		"saves":                                   # saves  存档面板（saves:first 第一次开游戏的样子）
			office.start_mood()
			office.hud.mood.close()
			office.hud.saves.open(v == "first")
			await get_tree().process_frame
			Link._handle(JSON.stringify({"type": "saves", "home": "C:/x", "list": [{"name": "我的公司", "at": 1798300000000.0, "people": 14, "layout": "starship", "bytes": 205000000}, {"name": "给朋友看的开局", "at": 1798250000000.0, "people": 2, "bytes": 300000}, {"name": "自动备份 2026-12-28 21.50.03", "at": 1798200000000.0, "people": 3, "auto": true, "bytes": 5000}]}))
		"mood":
			office.start_mood()
			if v in ["scene", "sound", "screen", "general", "stats"]:      # mood:sound  直接打开那一页
				office.hud.mood.show_page(v)
			if v == "adv":                         # mood:adv  打开“高级”
				office.hud.mood.show_page("sound")
				for b in office.hud.mood.find_children("*", "Button", true, false):
					if b.text.begins_with("高级"):
						b.button_pressed = true
			if v == "phone":                       # mood:phone --qrfile=后台 phone.state() 存的 JSON  手机遥控开着、带二维码
				office.hud.mood.show_page("general")
				var st = JSON.parse_string(FileAccess.get_file_as_string(opt("qrfile", "")))
				if st is Dictionary:
					Link._handle(JSON.stringify(st))
		"rest":                                    # rest  休息页，跟着小动物；rest:view 看窗外
			office.start_rest()
			if v == "view":
				office.rest._look_out(office.rest.views().pick_random())
		"wardrobe":
			office.on_employee(fake(1, "penguin", "idle", {"style": {"coat": "emperor", "wear": ["beanie", "scarf"], "seed": 3}}), false)
			office.start_wardrobe(office.staff["e1"])
		"model":
			office.on_employee(fake(1, "shiba", "idle", {"department": "opencode", "model": "opencode/big-pickle"}), false)
			office.open(office._at("e1"))
			office.hud.set_models(MODELS)
			await get_tree().process_frame
			await get_tree().process_frame
			office.hud._ask_model()
		"meet":                                    # meet:0,1,2  这几位已经坐在会议室；加 |panel 打开面板，加 |play 第一位玩手机、后两位聊天
			var ids: Array = Array(v.get_slice("|", 0).split(",", false)).map(func(i): return "e" + i)
			for id in ids:
				office.meeting.place(id)
			if "play" in v:
				office.meeting.phone(ids[0], INF)
				office.meeting.chat(ids[0] if ids.size() < 3 else ids[1], ids[-1])
			if "panel" in v:
				office.start_meeting()
		"plan":                                    # plan  只看图；plan:site 选中第一块空地；plan:pick 选上第一间有人的房间里的人（换房间）；plan:编号 选中那间
			office.start_plan(Plan.sites(office.plan, office.rooms)[-1] if v == "site" else {})
			if v == "pick":
				var pp: PlanPanel = office.hud.plan
				var have := pp.seated()
				if have:
					var st: Station = office.stations[have.keys()[0]]
					pp.pick_room(office.seating.room_at(Vector2(st.position.x, st.position.z)).get("id", ""))
			elif v not in ["plan", "site"]:
				office.hud.plan.choose({"room": v})
		"past":
			office.start_hire()
			office.hud.hire.show_tab("past")
			office.hud.hire._items.select(1)
			office.hud.hire._pick(PAST[1])
		"link":                                    # 员工面板里那句“接回原对话”
			office.on_employee(fake(1, "shiba", "idle", {"from": "整理实验数据", "folder": "data", "link": v}), false)
			office.open(office._at("e1"))
		"away":
			office.on_employee(fake(1, "shiba", "idle", {"presence": "away", "tasksDone": 4}), false)
			office.start_hire()
			office.hud.hire.show_tab("away")
		"grants":
			office.hud.set_grants(["看 D:\\work\\my-notes", "上网查资料"])
			office.hud.open_grants()
		"asktag":
			office.on_employee(fake(0, "cat", "waiting"), false)
			office.hud.asks.add(ASK)
			office.hud.asks.fold(true)
		"askopen":
			office.on_employee(fake(0, "cat", "waiting", {"status": "waiting", "next": "再加个标题"}), false)
			office.hud.asks.add(ASK.merged({"title": "想运行一条命令", "detail": "渲染一张小图看看\n\nblender -b room.blend -P render.py -- --size 640\n\n所在文件夹：D:\\work\\bedroom", "always": "以后都允许：运行 blender 开头的命令"}, true))
			office.open(office._at("e0"))
		"ask":
			office.on_employee(fake(0, "cat", "waiting"), false)
			office.hud.asks.add(ASK)
		"place":
			var c := v.split_floats(",")
			office.placer.start(false, true, "", c[2] if c.size() > 2 else 0.0)
			_aim(Vector3(c[0], 0, c[1]))

func _process(_dt: float) -> void:
	if not _o.has("shot"):
		return
	_n += 1
	if _n == 20:
		if _o.has("ui"):
			_ui(opt("ui", ""))
		if _o.has("nolook"):
			office.player.look(false)
		_lounge(false)
	if _n == 5 and _o.has("noroof"):
		office.room.env.tonemap_exposure *= 0.55
	if _n == 5 and _o.has("soft"):                 # 比画质：--soft=顶灯影子柔和度，--halfceil 只有一半顶灯投影子
		RenderingServer.positional_soft_shadow_filter_set_quality(int(opt("soft", "4")))
	if _n == 5 and _o.has("halfceil"):
		for i in office.room._ceil.size():
			office.room._ceil[i].shadow_enabled = i % 2 == 0
	if _n == 40:
		_lounge(true)
	if _n == int(opt("frames", "140")) - int(opt("lead", "30")) and _o.has("treat"):
		office.player.hand.go(opt("treat", "").get_slice(":", 1), office._at("e" + opt("treat", "").get_slice(":", 0)).animal)
	if _n == 30 and _o.has("leave"):
		var e: Dictionary = office.staff["e0"].duplicate()
		e["presence"] = "away"
		office.on_employee(e, false)
	if _n == int(opt("frames", "140")):
		await _save(opt("shot", ""))
		print("SHOT ", opt("shot", ""))
		get_tree().quit()

## 玩手机、串门要等工位安静下来才能开始
func _lounge(late: bool) -> void:
	for x in opt("lounge", "").split(",", false):
		var act := x.get_slice(":", 1)
		if late == (act == "phone" or act.begins_with("chat")):
			office.lounge.jump("e" + x.get_slice(":", 0), act)

func _save(p: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)

## 全员闲着，快进若干分钟，统计各种活动占多少时间，看有没有卡住的
func _life() -> void:
	var lo: Lounge = office.lounge
	for i in 4:
		office.on_employee(fake(i, ["cat", "shiba", "bunny", "fox"][i], "idle"), true)
	await _rest(1.0)
	lo.auto = true
	var share := {}
	var trips := 0
	var was := {}
	var stuck := {}
	var frames := int(float(opt("life", "10")) * 1800)
	for f in frames:
		await get_tree().process_frame
		for i in 4:
			var id := "e%d" % i
			var st: Station = office._at(id)
			var now := lo.doing(id)
			if lo.is_out(id):
				now = String(lo._out[id]["spot"]["act"]) if lo.where(id) == "there" else "走路"
			if now == "":
				now = "坐着"
			if st.out != was.get(id, false):
				was[id] = st.out
				trips += 1
			share[now] = share.get(now, 0) + 1
			var key := [now, st.animal.global_position.round()]
			stuck[id] = [key, stuck[id][1] + 1] if stuck.has(id) and stuck[id][0] == key else [key, 0]
			if now == "走路" and stuck[id][1] == 600:
				check(false, "%s 走不动了，在 %s" % [id, st.animal.global_position])
	for k in share:
		print("    %s：%.0f%%" % [k, 100.0 * share[k] / (frames * 4)])
	print("    出门和回来一共 %d 次" % trips)
	_finish("闲着的一天")

## 像真人那样用几分钟：走动、看屏幕、翻页、逗一逗、开关面板。每一帧超过 0.12 秒都记下来
func _soak() -> void:
	AudioServer.set_bus_mute(0, true)
	await _wait(func(): return Link.online and not office.staff.is_empty(), 10.0)
	office.lounge.auto = true
	for id in office.lounge._desk:
		office.lounge._desk[id]["left"] = 2.0
	print("  声卡 ", AudioServer.get_driver_name(), "，显卡 ", RenderingServer.get_video_adapter_name(), "，在岗 ", office.staff.values().filter(func(e): return e["presence"] == "here").size())
	var end := Time.get_ticks_msec() + int(float(opt("soak", "1")) * 60000)
	var last := Time.get_ticks_usec()
	var bad := []
	var next := 0.0
	var step := 0
	var chats := 0
	var doing := ""
	var mem := OS.get_static_memory_usage()
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if now - last > 120000:
			bad.append("  停 %.2f 秒：%s" % [(now - last) / 1e6, doing])
			print(bad[-1])
		last = now
		next -= get_process_delta_time()
		if next > 0.0:
			office.player.rotate_y(get_process_delta_time() * 0.6)
			continue
		next = 1.6
		step += 1
		var all: Array = office.stations.values().filter(func(s): return s.occupant != "")
		var st: Station = all.pick_random() if not all.is_empty() else null
		if step % 5 == 0 and st and office.lounge._chats.is_empty():
			chats += int(office.lounge.visit(st.occupant))
		match step % 12:
			0, 4:
				var r: Rect2 = office.room.nav.rooms.pick_random()
				doing = "走到 (%.1f, %.1f)" % [r.get_center().x, r.get_center().y]
				office.player.global_position = Vector3(r.get_center().x, 0, r.get_center().y)
			1, 5, 9:
				if st:
					doing = "站到 %s 旁边" % st.data["name"]
					office.player.global_position = st.to_global(Vector3(0.62, 0, 1.45))
					_aim(st.to_global(Vector3(0, 0.98, -0.15)))
			2:
				doing = "翻页"
				_key(KEY_RIGHT)
			3:
				doing = "逗一逗"
				_key(KEY_F)
			6:
				doing = "打开面板"
				if st:
					office.open(st)
			7:
				doing = "关面板"
				office.hud.close()
				office._resume()
			8:
				if step % 24 == 8:
					doing = "打开招聘"
					_key(KEY_N)
					await _rest(0.6)
					office.hud.hire.show_tab("past")
					last = Time.get_ticks_usec()
				else:
					doing = "换昼夜"
					_key(KEY_F2)
			10:
				doing = "切换全屏"
				_key(KEY_F11)
			11:
				doing = "换装潢"
				_key(KEY_F1)
				_key(KEY_F3)
		if step % 24 == 9:
			office.hud.hire.close()
			office._resume()
	print("  内存 %.0f -> %.0f MB，显存 %.0f MB，节点 %d 个，对象 %d 个" % [mem / 1e6, OS.get_static_memory_usage() / 1e6, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1e6, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)])
	print("  停顿 %d 次，走了 %d 步，聊了 %d 次，最后窗口 %s" % [bad.size(), step, chats, DisplayServer.window_get_size()])
	get_tree().quit()

func _took(what: String, n: int, f: Callable) -> float:
	var a := Time.get_ticks_usec()
	for i in n:
		f.call()
	var ms := (Time.get_ticks_usec() - a) / 1000.0 / n
	print("  %s：%.1f 毫秒" % [what, ms])
	return ms

func _navtime() -> void:
	for i in 3:
		office.on_employee(fake(i, office.looks[i], "idle"), true)
	await _rest(0.5)
	var nav: Nav = office.room.nav
	var from: Vector3 = office._spawn()
	var more: Array = office.rooms.duplicate(true) + [{"id": "tg", "kind": "gym", "name": "健身房", "side": "north", "x": 14.0}]
	_took("展开平面图", 3, func(): Plan.expand(office.plan, more))
	_took("加一间房（全部）", 1, func(): office.on_rooms(more))
	_took("只重搭房子", 1, func(): office.room.build(office.layout))
	_took("只重摆窗外", 1, func():
		var sc := Scenery.new()
		add_child(sc)
		sc.build(office.layout["scenery"], Vector2(from.x, 6.1)))
	_took("房子变了，窗外跟着藏", 1, func(): office.room.scenery.fit(nav.rooms))
	print("  网格 ", nav._g.region.size, "，墙 %d，家具 %d，房间 %d" % [nav.walls.size(), nav.props.size(), nav.rooms.size()])
	_took("重算网格", 3, nav.rebuild)
	_took("摆一张工位时的检查", 2, func(): nav.would_block(-3.0, 1.0, 0, false, "", from))
	_took("给帮手找位置", 1, func(): nav.free_spot(Vector2(5.9, -1.95), from, Vector2(1, 1)))
	_took("走一趟的路线", 20, func(): nav.path(from, Vector3(-6, 0, -1)))
	get_tree().quit()

func _pick_other(a: Array[String], cur: String) -> String:
	return a[(a.find(cur) + 1) % a.size()]

func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	if _o.has("nogarden"):                          # 不画窗外，看看它占多少
		office.room.scenery.visible = false
	await _wait(func(): return false, 4.0)
	if opt("bench", "") == "here":                 # --bench=here：就量 --cam 给的这一处（比如战舰上看星云）
		var a0 := Time.get_ticks_usec()
		var f0 := Engine.get_frames_drawn()
		await _wait(func(): return false, 3.0)
		print("  这里：%.0f 帧/秒，显卡 %.2f 毫秒" % [(Engine.get_frames_drawn() - f0) * 1e6 / (Time.get_ticks_usec() - a0), RenderingServer.viewport_get_measured_render_time_gpu(vp)])
		get_tree().quit()
		return
	for spot in [["大办公室看窗外", Vector3(1.6, 0, 1.0), Vector3(-5, 1.5, 0)], ["工位", Vector3(-1, 0, 0.6), Vector3(-1, 1, -3)], ["老板办公室", Vector3(-9.3, 0, 6.8), Vector3(-7, 0.8, 9.8)], ["会议室", Vector3(-1.1, 0, 7.0), Vector3(-1.1, 1.0, 11)], ["娱乐间", Vector3(7.7, 0, 6.9), Vector3(4.0, 0.9, 9.6)], ["走廊", Vector3(-12.1, 0, 4.9), Vector3(10, 1.2, 4.8)], ["二号办公室", Vector3(11.4, 0, 2.6), Vector3(6, 1, -1.5)]]:
		if _o.has("spots") and spot[0] not in opt("spots", "").split(","):
			continue
		office.player.position = spot[1]
		_aim(spot[2])
		await _wait(func(): return false, 1.0)
		var a := Time.get_ticks_usec()
		var f := Engine.get_frames_drawn()
		await _wait(func(): return false, 3.0)
		print("  %s：%.0f 帧/秒，显卡 %.1f 毫秒，处理器 %.1f 毫秒，绘制 %d 次" % [spot[0], (Engine.get_frames_drawn() - f) * 1e6 / (Time.get_ticks_usec() - a), RenderingServer.viewport_get_measured_render_time_gpu(vp), RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("  窗口 ", DisplayServer.window_get_size(), " 渲染比例 %.2f" % get_viewport().scaling_3d_scale)
	if opt("bench", "1") != "1":
		await _save(opt("bench", ""))
	get_tree().quit()

## 量一段时间：[帧/秒, 每帧显卡毫秒（中位数，偶尔一帧卡顿不算）]
func _gpu(sec := 1.5) -> Array:
	var rid := get_viewport().get_viewport_rid()
	await _rest(1.0)
	var f := Engine.get_frames_drawn()
	var a := Time.get_ticks_usec()
	var gs: Array[float] = []
	while Time.get_ticks_usec() - a < sec * 1e6:
		await get_tree().process_frame
		gs.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	gs.sort()
	return [(Engine.get_frames_drawn() - f) * 1e6 / (Time.get_ticks_usec() - a), gs[gs.size() / 2] if gs else 0.0]

## --cost=ship：星际战舰上几处的显卡时间。先三个画质，再在精细档里一样样单独关掉，看各省多少（量完换回来）。
## 配 --layout=starship，窗外、天气用 --scenery / --weather 换；--spots=舰桥,天窗 只量这几处
func _ship_cost() -> void:
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	var room: Room = office.room
	var env: Environment = room.env
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var hull: Node = room._shell.get_node_or_null("Hull")
	var casts := {}
	var shade := func(on: bool):
		if hull == null:
			return
		for m in hull.find_children("*", "GeometryInstance3D", true, false):
			if not on:
				casts[m] = m.cast_shadow
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif casts.has(m):
				m.cast_shadow = casts[m]
	var doors := func(on: bool): room.find_children("AutoDoor*", "", true, false).map(func(d): d.visible = on)
	var plain := ["skirting", "facade", "floor", "floor_deck", "floor_bridge"].map(func(s): return Mats.slot(s))
	var bits := func(mode: int):                       # 第二批优化：踢脚线、外墙贴面、地板不投影子
		for m in room._shell.find_children("*", "MeshInstance3D", true, false):
			if (m as MeshInstance3D).material_override in plain:
				m.cast_shadow = mode
	var beacons := func(mode: int):
		if hull:
			for b in hull.get_children().filter(func(x): return x.has_meta("beacon")):
				for m in b.find_children("*", "GeometryInstance3D", true, false):
					m.cast_shadow = mode
	var toggles := [
		["外壳不投影子", func(): shade.call(false), func(): shade.call(true)],
		["外壳整个不画", func(): hull.visible = false, func(): hull.visible = true],
		["窗外不画", func(): room.scenery.visible = false, func(): room.scenery.visible = true],
		["天空换纯黑", func(): env.background_mode = Environment.BG_COLOR, func(): env.background_mode = Environment.BG_SKY],
		["太阳不投影子", func(): room._sun.shadow_enabled = false, func(): room._sun.shadow_enabled = true],
		["顶灯不投影子", func(): room._ceil.map(func(a): a.shadow_enabled = false), func(): room._ceil.map(func(a): a.shadow_enabled = not a.has_meta("no_shadow"))],
		["顶灯全关", func(): room._ceil.map(func(a): a.visible = false), func(): room._ceil.map(func(a): a.visible = true)],
		["没有反弹光", func(): env.sdfgi_enabled = false, func(): env.sdfgi_enabled = true],
		["没有 ssao、ssil", func():
			env.ssao_enabled = false
			env.ssil_enabled = false, func():
			env.ssao_enabled = true
			env.ssil_enabled = true],
		["没有多重采样", func(): vp.msaa_3d = Viewport.MSAA_DISABLED, func(): office._fit_quality()],
		["没有辉光", func(): env.glow_enabled = false, func(): env.glow_enabled = true],
		["自动门不画", func(): doors.call(false), func(): doors.call(true)],
		["踢脚线贴面地板换回投影子", func(): bits.call(GeometryInstance3D.SHADOW_CASTING_SETTING_ON), func(): bits.call(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)],
		["走廊灯和外壳小灯换回投影子", func():               # 2026-12-28 的优化换回去量（星云半分辨率那项量完了，临时文件已删）
			room._ceil.map(func(a): a.shadow_enabled = true)
			beacons.call(GeometryInstance3D.SHADOW_CASTING_SETTING_ON), func():
			room._ceil.map(func(a): a.shadow_enabled = not a.has_meta("no_shadow"))
			beacons.call(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)],
		["太阳影子两段", func(): room._sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, func(): room._sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS],
		["太阳影子只算 25 米", func(): room._sun.directional_shadow_max_distance = 25.0, func(): room._sun.directional_shadow_max_distance = 40.0],
		["顶灯影子只算 5 米", func(): room._ceil.map(func(a): a.distance_fade_shadow = 5.0), func(): room._ceil.map(func(a): a.distance_fade_shadow = 9.0)]]
	var spots := [["舰桥", Vector3(0, 0, 2.6), Vector3(0, 1.6, -5)], ["天窗", Vector3(0, 0, 2.2), Vector3(0, 9, -1)],
		["走廊窗边", Vector3(-2.4, 0, -7.3), Vector3(-2.4, 1.4, -25)], ["观景角", Vector3(5.4, 0, 5.4), Vector3(12, 1.4, 12)],
		["走廊", Vector3(-5.0, 0, 7.3), Vector3(5.0, 1.4, 7.3)]]
	print("  窗外 %s，天气 %s，窗口 %s" % [office.plan["scenery"], office.weather_id, DisplayServer.window_get_size()])
	var count := func(list: Array) -> int:
		var n := 0
		for x in list:
			if x:
				n += (x as Node).find_children("*", "GeometryInstance3D", true, false).size()
		return n
	var shadowed := room._ceil.filter(func(a): return a.shadow_enabled).size()
	print("  物体：房子 %d（外壳 %d），窗外 %d，工位 %d，小动物 %d；顶灯 %d 盏（投影子的 %d）" % [count.call([room._shell]), count.call([hull]), count.call([room.scenery]),
		count.call(office.stations.values()), count.call(office.get_children().filter(func(c): return c is Animal)), room._ceil.size(), shadowed])
	office.player.set_physics_process(false)
	for q in ["low", "medium", "high"]:                # 先每处、每档都看一眼：着色器编好、反弹光稳定了再量
		office.set_quality(q)
		for sp in spots:
			office.player.position = sp[1]
			_aim(sp[2])
			await _rest(1.5)
	await _rest(3.0)
	for sp in spots:
		if _o.has("spots") and not opt("spots", "").split(",").has(sp[0]):
			continue
		office.player.position = sp[1]
		_aim(sp[2])
		await _rest(4.0)                               # 换了地方，反弹光要重算几秒
		var line := []
		for q in ["high", "medium", "low", "high", "medium", "low"]:      # 各量两遍取小的（显卡频率会漂）
			office.set_quality(q)
			var r: Array = await _gpu(1.5)
			var name: String = {"high": "精细", "medium": "标准", "low": "省电"}[q]
			var at := line.find_custom(func(x): return x[0] == name)
			if at < 0:
				line.append([name, r[1]])
			else:
				line[at][1] = minf(line[at][1], r[1])
		office.set_quality("high")
		await _rest(0.5)
		print("  【%s】%s 毫秒；物体 %d，绘制 %d 次，三角形 %d 万" % [sp[0], "，".join(line.map(func(x): return "%s %.2f" % x)), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 10000])
		if _o.has("quick"):
			continue
		var saved := []
		for t in toggles:
			if _o.has("only") and not Array(opt("only", "").split(",")).any(func(w): return w in t[0]):
				continue
			var d := 0.0                               # 开、关、开、关交替量两轮，差值取平均，抵掉显卡频率的漂移
			for k in 2:
				var a: float = (await _gpu(1.2))[1]
				t[1].call()
				var b: float = (await _gpu(1.2))[1]
				t[2].call()
				d += (b - a) / 2.0
			saved.append("%s %+.2f" % [t[0], d])
		print("    精细档单独关掉：%s" % "；".join(saved))
	get_tree().quit()

## 极简模式省了多少：正常 → 极简 → 正常，不限帧数，各量 2 秒（--cost=mini）
func _mini_cost() -> void:
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _rest(4.0)
	for step in ["正常", "极简", "正常"]:
		var on: bool = step == "极简"
		office.set_mood("mini", "1" if on else "0")
		print("  %s：帧数上限 %d，反弹光 %s，抗锯齿 %d，泛光 %s" % [step, Engine.max_fps, office.room.env.sdfgi_enabled, get_viewport().msaa_3d, office.room.env.glow_enabled])
		Engine.max_fps = 0
		await _rest(2.0)
		var f := Engine.get_frames_drawn()
		var a := Time.get_ticks_usec()
		var g := 0.0
		var c := 0.0
		var pr := 0.0
		var dc := 0.0
		var n := 0
		while Time.get_ticks_usec() - a < 2.0e6:
			await get_tree().process_frame
			g += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			c += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			pr += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			n += 1
		var fps := (Engine.get_frames_drawn() - f) * 1e6 / (Time.get_ticks_usec() - a)
		print("  %s：不限帧 %.0f 帧/秒（每帧 %.2f 毫秒）；游戏逻辑 %.2f 毫秒，画面 CPU %.2f，显卡 %.2f，绘制 %.0f 次；内存 %.0f MB，显存 %.0f MB，节点 %d" % [step, fps, 1000.0 / fps, pr / n, c / n, g / n, dc / n, Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	get_tree().quit()

## --cost=power（配 live，不加 --fixed-fps）：30 帧和 60 帧、几档画质各费多少显卡。限着帧量（老板的游戏开着也不会把显卡占满），每样轮流量两遍（第二遍倒着来，抵掉先后的影响）；
## 打出每帧显卡毫秒、实际帧数、显卡忙的比例，和每段的起止时间（POWER 那几行），外面同时用 nvidia-smi 记功耗的话按时间对上（自动画质，2026-12-30）
func _power_cost() -> void:
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	if not _o.has("cam"):
		office.player.position = Vector3(1.6, 0, 1.0)
		_aim(Vector3(-5, 1.5, 0))
	var combos := [["high", 60], ["medium", 60], ["medium", 30], ["low", 60], ["low", 30]]
	for r in 2:
		var order: Array = combos.duplicate()
		if r == 1:
			order.reverse()
		for c in order:
			office.set_quality(c[0])
			Engine.max_fps = c[1]
			await _rest(3.0)
			var t0 := Time.get_ticks_usec()
			var f0 := Engine.get_frames_drawn()
			var at := Time.get_unix_time_from_system()
			var gs: Array[float] = []
			while Time.get_ticks_usec() - t0 < 8000000:
				await get_tree().process_frame
				gs.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			var fps := (Engine.get_frames_drawn() - f0) * 1e6 / (Time.get_ticks_usec() - t0)
			gs.sort()
			var g: float = gs[int(gs.size() / 2.0)]
			print("POWER %s %d %.2f %.2f  实际 %.1f 帧/秒，显卡每帧 %.2f 毫秒，显卡忙 %.0f%%" % [c[0], c[1], at, Time.get_unix_time_from_system(), fps, g, g * fps / 10.0])
	get_tree().quit()

func _cost() -> void:
	if opt("cost", "") == "ship":
		await _ship_cost()
		return
	if opt("cost", "") == "mini":
		await _mini_cost()
		return
	if opt("cost", "") == "power":
		await _power_cost()
		return
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	var env: Environment = office.room.env
	RenderingServer.viewport_set_measure_render_time(rid, true)
	office.set_quality("high")
	if not _o.has("cam"):                           # 写了 --cam 就在那个机位量（看窗外、站在室外）
		office.player.position = Vector3(1.6, 0, 1.0)
		_aim(Vector3(-5, 1.5, 0))
	await _rest(4.0)
	var lamps := get_tree().get_nodes_in_group("desk_lamp")
	print("  台灯 %d 盏，亮着 %d 盏（%s）" % [lamps.size(), lamps.filter(func(n): return n.is_visible_in_tree()).size(), office.time_id])
	var steps := [["全开", func(): pass], ["关掉实时反弹光", func(): env.sdfgi_enabled = false],
		["顶灯不投影子", func(): office.room._ceil.map(func(a): a.shadow_enabled = false)],
		["关掉角落阴影", func():
			env.ssao_enabled = false
			env.ssil_enabled = false],
		["太阳影子 8192 改 2048", func(): RenderingServer.directional_shadow_atlas_set_size(2048, true)],
		["关掉多重采样", func(): vp.msaa_3d = Viewport.MSAA_DISABLED]]
	if opt("cost", "") == "try":                    # 单独换一样，量完换回来
		var ceil := func(f): office.room._ceil.map(f)
		var one := [["全开（精细）", func(): pass, func(): pass],
			["标准档", func(): office.set_quality("medium"), func(): pass], ["省电档", func(): office.set_quality("low"), func(): office.set_quality("high")],
			["顶灯影子柔和度改 4（2026-12-28 以前的精细档）", func(): RenderingServer.positional_soft_shadow_filter_set_quality(4), func(): RenderingServer.positional_soft_shadow_filter_set_quality(int(office.room.quality["soft"]))],
			["顶灯影子柔和度改 1", func(): RenderingServer.positional_soft_shadow_filter_set_quality(1), func(): RenderingServer.positional_soft_shadow_filter_set_quality(int(office.room.quality["soft"]))],
			["只有一半顶灯投影子", func():
				for i in office.room._ceil.size():
					office.room._ceil[i].shadow_enabled = i % 2 == 0, func(): ceil.call(func(x): x.shadow_enabled = true)],
			["顶灯影子只算 5 米内", func(): ceil.call(func(x): x.distance_fade_shadow = 5.0), func(): ceil.call(func(x): x.distance_fade_shadow = 9.0)],
			["顶灯没有影子", func(): ceil.call(func(x): x.shadow_enabled = false), func(): ceil.call(func(x): x.shadow_enabled = true)],
			["太阳影子柔和度改 1", func(): RenderingServer.directional_soft_shadow_filter_set_quality(1), func(): RenderingServer.directional_soft_shadow_filter_set_quality(int(office.room.quality["soft"]))],
			["太阳影子 4096", func(): RenderingServer.directional_shadow_atlas_set_size(4096, true), func(): RenderingServer.directional_shadow_atlas_set_size(8192, true)],
			["多重采样 2 倍", func(): vp.msaa_3d = Viewport.MSAA_2X, func(): vp.msaa_3d = Viewport.MSAA_4X],
			["没有多重采样", func(): vp.msaa_3d = Viewport.MSAA_DISABLED, func(): vp.msaa_3d = Viewport.MSAA_4X],
			["没有反弹光", func(): env.sdfgi_enabled = false, func(): env.sdfgi_enabled = true],
			["没有 ssil", func(): env.ssil_enabled = false, func(): env.ssil_enabled = true],
			["没有 ssao", func(): env.ssao_enabled = false, func(): env.ssao_enabled = true],
			["渲染像素 ×0.6", func(): vp.scaling_3d_scale *= 0.775, func(): office._fit_quality()],
			["窗外不投影子", func(): office.room.scenery.find_children("*", "MultiMeshInstance3D", true, false).map(func(x): x.visible = false), func(): office.room.scenery.find_children("*", "MultiMeshInstance3D", true, false).map(func(x): x.visible = true)]]
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		for s in one:
			s[1].call()
			await _rest(1.0)
			var f := Engine.get_frames_drawn()
			var a := Time.get_ticks_usec()
			var g := 0.0
			var n := 0
			while Time.get_ticks_usec() - a < 1.6e6:
				await get_tree().process_frame
				g += RenderingServer.viewport_get_measured_render_time_gpu(rid)
				n += 1
			print("  %s：%.0f 帧/秒，每帧显卡 %.1f 毫秒" % [s[0], (Engine.get_frames_drawn() - f) * 1e6 / (Time.get_ticks_usec() - a), g / n])
			s[2].call()
		print("  窗口 ", DisplayServer.window_get_size(), " 比例 %.2f" % vp.scaling_3d_scale)
		get_tree().quit()
		return
	for cap in [0, 60]:                             # 先不限帧，每步都量；再锁 60 帧比较全开和全关
		for s in steps if cap == 0 else [["锁 60 帧、全关", func(): pass], ["锁 60 帧、全开", func():
				env.sdfgi_enabled = true
				env.ssao_enabled = true
				env.ssil_enabled = true
				office.room._ceil.map(func(a): a.shadow_enabled = true)
				RenderingServer.directional_shadow_atlas_set_size(8192, true)
				vp.msaa_3d = Viewport.MSAA_4X], ["锁 15 帧、全开（窗口在后台时可以这样）", func(): Engine.max_fps = 15]]:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = cap
			s[1].call()
			await _rest(1.5)
			print("[%s] 开始 %s" % [Time.get_time_string_from_system(), s[0]])
			var f := Engine.get_frames_drawn()
			var a := Time.get_ticks_usec()
			var g := 0.0
			var n := 0
			while Time.get_ticks_usec() - a < (2.0e6 if cap == 0 else 6.0e6):
				await get_tree().process_frame
				g += RenderingServer.viewport_get_measured_render_time_gpu(rid)
				n += 1
			print("  %s：%.0f 帧/秒，每帧显卡 %.1f 毫秒" % [s[0], (Engine.get_frames_drawn() - f) * 1e6 / (Time.get_ticks_usec() - a), g / n])
	print("  窗口 ", DisplayServer.window_get_size(), " 显存 %.1f GB" % (RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1e9))
	get_tree().quit()

var _bad := 0
func check(ok: bool, what: String) -> void:
	print("  通过  " if ok else "  失败  ", what)
	_bad += 0 if ok else 1

func _wait(cond: Callable, sec: float) -> bool:
	var t := 0.0
	while not cond.call() and t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
	return cond.call()

func _rest(sec: float) -> void:
	await _wait(func(): return false, sec)

func _finish(n: String) -> void:
	print("%s %s" % [n, "全部通过" if _bad == 0 else "有 %d 项失败" % _bad])
	if Host.mine:                                  # 封装版：照真的那样关门
		Link.close()
		return
	get_tree().quit(0 if _bad == 0 else 1)

func _selftest() -> void:
	if office.layout_id == "starter":
		await _starter_test()
		_finish("新公司")
		return
	for i in 3:
		office.on_employee(fake(i, office.looks[i], "code"), true)
	var st: Station = office.stations["A1"]
	check(office.stations.size() == 4 and st.presence == "here" and st.animal != null, "开局时员工已经坐好")
	check(office.stations["L1"].big and office.stations["L1"].occupant == "" and office.stations["L1"]._plate.text == "", "领导工位空着，名牌也空着")
	var parts: Array = {"1": ["desk", "fun", "meet", "team", "hire", "plan", "look", "mood", "rest", "call", "pad"]}.get(opt("selftest", "1"), Array(opt("selftest", "1").split(",")))
	var clear_last: bool = parts.size() > 1 and String(parts.back()) != "desk"      # 一次跑好几段：换场景那项（工位全部重建）留到最后，不然后面几段拿到的工位、员工状态都不对
	for part in parts:
		if not is_instance_valid(st) and office.stations.has("A1"):      # 前一段换过场景（_scene_clear_test），开局的工位重建过：拿新的
			st = office.stations["A1"]
		match part:                              # 几段互不相干，可以分开同时跑：--selftest=fun
			"desk":
				_path_test()
				await _presence_test(st)
				await _screen_test(st)
				await _works_test(st)
				await _mouse_test(st)
				await _reader_test(st)
				_svg_guard_test()
				await _pad_test(st)
				await _draft_test()
				await _sit_test()
				await _rest_pay_test()
				await _board_panel_test()
				await _wide_log_test()
				if not clear_last:
					await _scene_clear_test()
			"fun":
				_arms_test()
				await _fun_test(st)
			"meet":
				await _meeting_test()
			"plan":
				await _plan_test()
				await _wall_props_test()
				_ship_board_test()
				await _desk_assign_test()
			"team":
				await _promote_test()
				await _helper_test()
				await _walk_test()
				await _ask_test()
			"hire":
				if office._at("e0"):              # 单独跑：先把 A1 空出来
					await _promote_test()
					office.on_desks(desks(), false)
				await _hire_test()
				await _tool_pick_test()
			"look":
				await _look_test()
			"call":
				await _call_test()
				await _wfh_test()
				await _mini_test()
				await _rename_test()
				await _link_folder_test()
			"mood":
				await _mood_test()
				await _mood_fit_test()
				await _chime_test()
				await _stats_test()
				await _logs_test()
				_prefs_format_test()
				_auto_quality_test()
			"rest":
				await _rest_page_test()
				await _open_test()
			"pad":
				await _pad_ui_test()
				await _mac_keys_test()
	if clear_last and "desk" in parts:
		await _scene_clear_test()
	_finish("自检")

func _hear() -> void:
	var rec := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, rec)
	var win: Dictionary = office.layout["openings"].filter(func(o): return o["type"] == "window" and o["z"] > 8.0)[0]
	var spots := {"window": Vector3(win["x"], 0, win["z"] - 0.8), "hall": Vector3(4.0, 0, 7.5)}
	for s in [["day", "clear", "window", ""], ["day", "clear", "hall", ""], ["day", "rain", "window", ""], ["day", "rain", "hall", ""], ["evening", "clear", "window", ""], ["day", "snow", "window", ""], ["day", "clear", "hall", "music"]]:
		office.set_time(s[0])
		office.set_weather(s[1], true)
		office.player.position = spots[s[2]]
		if s[3]:
			office.juke.toggle()
		await _rest(3.4)
		rec.set_recording_active(true)
		await _rest(4.5)
		rec.set_recording_active(false)
		var w := rec.get_recording()
		if w:
			w.save_to_wav(opt("hear", "").path_join("-".join(s).trim_suffix("-") + ".wav"))
		print("录好 ", s, " ", office.ambience.on())
	get_tree().quit()

func _twice(p: Vector2) -> void:
	for i in 2:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.position = p
			e.global_position = p
			e.pressed = down
			e.double_click = down and i == 1
			get_viewport().push_input(e, true)

## 休息页：镜头自己到处看，按任意键回来；设置里的退出
func _rest_page_test() -> void:
	var r: Rest = office.rest
	var hud: Hud = office.hud
	var p: Player = office.player
	for i in 3:
		office.on_employee(fake(i, office.looks[i], "code"), true)
	_key(KEY_O)
	var mp: MoodPanel = hud.mood
	check(mp.visible and "O 设置" in hud._keys.text, "按 O 打开设置")
	var quits := [0]
	var q := func(): quits[0] += 1
	mp.quit.connect(q)
	await _rest(0.1)
	_click(mp._quit.get_global_rect().get_center())
	check(quits[0] == 0 and "3 位还在忙" in mp._quit.text, "有人在忙，退出先问一声：" + mp._quit.text)
	await _rest(0.1)
	_click(mp._quit.get_global_rect().get_center())
	check(quits[0] == 1, "再按一次才退出")
	hud.close()
	for i in 3:
		office.on_employee(fake(i, office.looks[i], "idle"), true)
	_key(KEY_O)
	await _rest(0.1)
	_click(mp._quit.get_global_rect().get_center())
	check(quits[0] == 2, "没人在忙就直接退出")
	mp.quit.disconnect(q)
	_click(mp.find_children("*", "Button", true, false).filter(func(b): return b.text == "回到休息页")[0].get_global_rect().get_center())
	check(r.on and r.visible and not hud.visible and not mp.visible and p.frozen and not p.looking and get_viewport().get_camera_3d() == r.cam, "回到休息页：界面收起，换成休息页的镜头")
	check(office.stations["A1"].viewer == r.cam and office._at("e0").animal.gaze_target == r.cam and office.ambience.player == r.cam, "屏幕、小动物和窗外声都跟着这个镜头")
	hud.toast("后来的话", 2.0)
	await _rest(1.2)
	check(r._veil.color.a < 0.01 and not r.shot.is_empty(), "淡入以后没有遮挡")
	hud.asks.add(ASK)
	office.on_employee(fake(1, office.looks[1], "waiting", {"status": "waiting"}), true)
	await get_tree().process_frame
	check("豆包 举手" in r._hint.text, "有人举手会说一声：" + r._hint.text)
	var kinds := {}
	var bad := []
	var same := 0
	var was: Object
	for i in 60:
		r._change()
		await get_tree().process_frame
		kinds[r.shot["kind"]] = kinds.get(r.shot["kind"], 0) + 1
		var c := r.cam.global_position
		if office.room.room_at(Vector2(c.x, c.z)).is_empty() or office.room.nav.props.any(func(x): return x.has_point(Vector2(c.x, c.z))):
			bad.append(["镜头在屋外或家具里", r.shot["kind"], c])
		if r.shot["kind"] == "pet":
			same += int(r.shot["who"] == was)
			was = r.shot["who"]
			var at: Vector3 = r._head(was)
			if r._clear(at, c) < at.distance_to(c) - 0.05:          # 头动了一下、刚好被挡：镜头会自己凑近
				await _rest(2.6)
				if r.shot.get("who") != was:                      # 一直被挡着，自己换掉了
					was = r.shot.get("who")
					continue
				at = r._head(was)
				c = r.cam.global_position
			if r._clear(at, c) < at.distance_to(c) - 0.05 or r.cam.is_position_behind(at) or c.distance_to(at) > 2.6:
				bad.append(["看不见", at, c, r._clear(at, c)])
	check(kinds.get("pet", 0) > 20 and kinds.get("view", 0) > 8, "有时跟着小动物，有时看窗外 " + str(kinds))
	check(bad.is_empty(), "每个镜头都在屋里、看得见 " + str(bad.slice(0, 3)))
	check(same == 0, "不会连着拍同一只")
	# 走动的：镜头跟着走
	var a: Animal = office._at("e0").animal
	while r.shot["kind"] != "pet" or r.shot["who"] != a:
		r._change()
	office.on_employee(fake(0, office.looks[0], "idle", {"presence": "away"}), false)
	await _wait(func(): return office._free.has("e0"), 12.0)
	if r.shot.get("who") != a or r._cut >= 0.0:           # 收拾东西时被桌子挡久了，镜头已经自己换走：重新对准 ta
		r._cut = -1.0
		r._veil.color.a = 0.0
		r._film(a, true)
	r.shot["left"] = 30.0
	await _rest(2.0)
	check(office._free.has("e0") and a.mode == Animal.Mode.WALK and r.shot.get("who") == a and r.cam.global_position.distance_to(r._head(a)) < 3.2 and not r.cam.is_position_behind(r._head(a)), "走起来镜头跟着走")
	await _wait(func(): return not office._free.has("e0"), 25.0)
	await _rest(1.4)
	check(not r.shot.is_empty() and (r.shot["kind"] == "view" or r.shot["who"] != a), "ta 回家了就换一个拍")
	r.shot["left"] = 0.05
	var old := r.shot
	await _rest(1.6)
	check(r.shot != old, "过一阵自己换")
	# 任意键回来，这个键不再干别的
	_key(KEY_N)
	_key(KEY_E)
	await _wait(func(): return not r.on, 1.5)
	check(not r.on and hud.visible and not hud.is_open() and p.looking and not p.frozen and get_viewport().get_camera_3d() == p.cam and office.stations["A1"].viewer == p.cam, "按任意键回到办公室，这一下不会顺便打开别的")
	check(hud._toast.visible and hud._toast.text == "后来的话", "休息时来的通知，回来还看得到")
	office.start_rest()
	await _rest(0.6)
	_click(_mid())
	await _wait(func(): return not r.on, 1.5)
	check(not r.on, "点鼠标也行")
	hud.asks.clear()

## 双击打开文件、看过就空闲
func _open_test() -> void:
	var tmp := OS.get_temp_dir().replace("\\", "/")
	for x in [["C:/a/图.PNG", "view"], ["C:/a/论文.pdf", "view"], ["C:/a/b.py", "edit"], ["C:/a/b.js", "edit"], ["C:/a/笔记.md", "edit"], ["C:/a/网页.html", "edit"], ["C:/a/b.exe", ""], ["C:/a/图.png.exe", ""], ["C:/a/b.bat", ""], ["C:/a/b.lnk", ""], ["C:/a/表.docx", ""], ["\\\\别人的电脑\\a.pdf", ""], ["//host/a.pdf", ""], ["C:/a/b.txt:c.pdf", ""], ["a.pdf", ""], ["C:/a/b.pdf ", ""], ["file:///C:/a.pdf", ""]]:
		if Opener.way(x[0]) != x[1]:
			check(false, "%s 应该是“%s”" % x)
	check(Opener.way(_file("好.svg", CAT)) == "view" and Opener.way(_file("坏.svg", CAT.replace("<g>", "<script>alert(1)</script><g>"))) == "edit" and Opener.way(_file("坏2.svg", CAT.replace("<g>", "<g onclick=\"a()\">"))) == "edit" and Opener.way(_file("坏3.svg", CAT.replace("<g>", "<a href=\"https://x.y\"/><g>"))) == "edit", "带脚本或外链的 SVG 只当代码看")
	check(Opener.open(tmp.path_join("没有这个.pdf")) == "文件已经不在了" and "不能直接打开" in Opener.open("C:/a/b.exe") and Opener.did.is_empty(), "不该开的一个都没开")
	var hud: Hud = office.hud
	office.on_employee(fake(0, "cat", "done"), true)
	var list := many()
	office.on_works("e0", list)
	var st: Station = office._at("e0")
	var out: Array[Dictionary] = []
	var rec := func(m): out.append(m)
	Link.sent.connect(rec)
	await _face(st)
	st.turn_to(0)
	await _rest(0.3)
	check(["双击", "打开文件"] in office._pages(st), "对着屏幕时提示能双击")
	_twice(_mid())
	check(Opener.did.size() == 1 and Opener.did[0][0] == "view" and "小猫.svg" in Opener.did[0][1], "对着屏幕双击：打开正显示的图")
	office.open(st)
	await _rest(0.4)
	var mid := hud._screen.get_global_rect().get_center()
	_twice(mid)
	await _rest(0.5)
	check(Opener.did.size() == 2 and not hud._zoom.visible, "面板里双击大图：打开，不放大")
	_click(mid)
	check(not hud._zoom.visible, "单击先等一下")
	await _rest(0.5)
	check(hud._zoom.visible, "不是双击才放大")
	_twice(mid)
	check(Opener.did.size() == 3, "放大以后双击也能打开")
	_key(KEY_ESCAPE)
	await _rest(0.2)
	var code: int = range(list.size()).filter(func(i): return list[i]["name"] == "scan.py")[0]
	st.turn_to(code)                                  # 先滚到看得见的地方
	await _rest(0.3)
	_twice(hud._tiles.get_child(code + 1).get_global_rect().get_center())
	await _rest(0.2)
	check(Opener.did.size() == 4 and Opener.did[3][0] == "edit" and "scan.py" in Opener.did[3][1], "双击缩略图：代码交给编辑器，不运行")
	_click(hud._launch.get_global_rect().get_center())
	check(Opener.did.size() == 5 and hud._launch.visible, "“打开”按钮也一样")
	Opener.did.clear()
	var f := Opener._editor()
	check(f.is_absolute_path() and FileAccess.file_exists(f), "找得到编辑器：" + f)
	# 看过就空闲
	out.clear()
	hud.close()
	check(out.any(func(m): return m["type"] == "seen" and m["id"] == "e0"), "看完交付、离开面板：告诉后台看过了")
	out.clear()
	office.on_employee(fake(0, "cat", "idle", {"result": "画好了。"}), true)
	office.open(st)
	hud.close()
	check(not out.any(func(m): return m["type"] == "seen"), "已经空闲的不用再说")
	office.on_employee(fake(0, "cat", "done"), true)
	await _face(st)
	await _rest(3.0)
	check(not out.any(func(m): return m["type"] == "seen"), "还站在屏幕前看：先不变")
	office.player.rotation.y += PI
	await _rest(0.2)
	check(out.any(func(m): return m["type"] == "seen" and m["id"] == "e0"), "站着看了一会儿，走开也算看过")
	Link.sent.disconnect(rec)

func _snap(n: String) -> void:
	if _o.has("snap"):
		await _save(opt("snap", "") + n + ".png")

func _site_for(kind: String) -> Dictionary:
	return Plan.sites(office.plan, office.rooms).filter(func(s): return Plan.why_not(office.rooms, kind, s) == "")[0]

## 新公司第一次开门，连着后台走一遍
func _newco() -> void:
	check(await _wait(func(): return office.met, 20.0), "连上后台")
	print("  存档在 ", Host.home() if Host.mine else "测试文件夹", "，设置在 ", OS.get_user_data_dir(), "，", office.hud._mode)
	await _wait(func(): return office.staff.size() == 2 and office.staff.keys().all(func(k): return office._at(k) != null), 10.0)
	check(office.layout_id == "starter" and office.rooms.size() == 2 and office.stations.size() == 3 and office.staff.size() == 2 and office.staff.values().all(func(e): return e.get("sample", false) and office._at(e["id"]) != null) and Prefs.take("layout", "") == "starter", "开局的平面图：两间房、三张桌，两位示例员工坐着（用户 2026-12-29），并且记住")
	check(not office.room.room_at(Vector2(office.player.position.x, office.player.position.z)).is_empty(), "老板站在屋里")
	office.start_rest(true)
	await _rest(2.5)
	await _snap("1")
	_key(KEY_SPACE)
	await _wait(func(): return not office.rest.on, 2.0)
	await _rest(0.3)
	check(not office.rest.on, "回到办公室")
	await _rest(0.5)
	await _snap("2")
	_key(KEY_N)
	await _rest(0.4)
	if _o.has("model"):
		_click(office.hud.hire._groups["model"][opt("model", "")].get_global_rect().get_center())
	_click(office.hud.hire._blank.get_global_rect().get_center())
	await _rest(0.2)
	await _snap("3")
	_click(office.hud.hire._auto.get_global_rect().get_center())
	await _wait(func(): return office.staff.size() == 3, 5.0)
	check(office.staff.size() == 3, "招到一位新人（坐第三张桌）")
	check(office.hud.hire.visible, "自动安排后人事页还开着，能接着招")
	_key(KEY_ESCAPE)                              # 招完了：关掉人事页
	await _rest(0.2)
	var fresh: Array = office.staff.keys().filter(func(k): return not office.staff[k].get("sample", false))
	if fresh.is_empty():
		_finish("新公司")
		return
	var id: String = fresh[0]
	check(office.staff[id]["name"] == "Claude" and office.staff[id]["title"] == "", "没取名：先叫 Claude")
	Link.send({"type": "assign", "id": id, "text": "帮我画一只小猫"})
	await _wait(func(): return office.staff[id]["status"] in ["done", "error"], 100.0)
	print("  回话：", String(office.staff[id].get("result", "")).left(200))
	check(office.staff[id]["status"] == "done" and not office.staff[id]["name"].begins_with("Claude"), "交付了，显示的名字变成：" + office.staff[id]["name"])
	await _wait(func(): return office._at(id) != null and office._at(id).presence == "here", 30.0)
	office.open(office._at(id))
	await _rest(0.5)
	check(office.staff[id]["status"] == "done", "正看着时还是交付")
	await _snap("4")
	_key(KEY_ESCAPE)
	await _wait(func(): return office.staff[id]["status"] == "idle", 3.0)
	check(office.staff[id]["status"] == "idle" and not office.works.get(id, []).is_empty(), "看完离开就空闲，做的东西还在")
	Link.send({"type": "assign", "id": id, "text": "再画一只"})
	await _wait(func(): return office.staff[id]["status"] == "working", 5.0)
	check(office.staff[id]["status"] == "working" and not office.staff[id]["name"].begins_with("Claude"), "再说一句就接着干")
	var s: Dictionary = _site_for("lounge")
	Link.send({"type": "rooms_set", "rooms": office.rooms + [{"id": "r1", "kind": "lounge", "name": "娱乐室", "side": s["side"], "x": Plan.start(s, "lounge")}], "drop": []})
	await _wait(func(): return office.rooms.size() == 3, 5.0)
	check(office.rooms.size() == 3, "自己盖了一间娱乐室")
	_finish("新公司")

## 新公司：只有大办公室和老板办公室，三张空桌，没有员工
func _starter_test() -> void:
	var hud: Hud = office.hud
	var p: Player = office.player
	var out: Array[Dictionary] = []
	var rec := func(m): out.append(m)
	Link.sent.connect(rec)
	check(office.rooms.size() == 2 and office.stations.size() == 3 and office.staff.is_empty() and not office.meeting.exists(), "开局：两间房，三张空桌，没有员工")
	check(not office.room.room_at(Vector2(p.position.x, p.position.z)).is_empty() and office.room.nav.reachable(p.position, office._boss.to_global(Vector3(0, 0, 1.2))) and office.stations.values().all(func(s): return office.room.nav.reachable(office._spawn(), s.side_point())), "从门口走得到老板桌和每张工位")
	var r: Rest = office.rest
	office.start_rest(true)
	await _rest(1.0)
	check(r.shot.is_empty() and r._veil.color.a > 0.99 and not is_instance_valid(r._guest), "刚打开时先盖着幕布，等员工到齐")
	office.met = true
	await _rest(1.5)
	check(not r.shot.is_empty() and r._veil.color.a < 0.01, "到齐了就拉开")
	check(is_instance_valid(r._guest) and r.views().size() >= 2, "没有员工时，有一只小动物来串门；窗外有 %d 处可看" % r.views().size())
	r._change()
	while r.shot["kind"] != "pet":
		r._change()
	var at: Vector3 = r._guest.global_position
	check(await _wait(func(): return r._guest.global_position.distance_to(at) > 0.8, 9.0), "ta 会自己走走")
	_key(KEY_SPACE)
	await _wait(func(): return not r.on, 1.5)
	await get_tree().process_frame
	check(not is_instance_valid(r._guest) and hud._toast.visible and "按 N" in hud._toast.text, "回到办公室：客人走了，提示怎么招人")
	_key(KEY_C)
	check("还没有会议室" in hud._toast.text and not hud.is_open(), "没有会议室：按 C 说一声")
	_key(KEY_N)
	await _rest(0.2)
	hud.hire.submit(true)
	check(out.size() > 0 and out[-1]["type"] == "hire" and office.stations.has(out[-1]["desk"].get("id", "")), "自动安排：坐现成的空桌")
	var d: String = out[-1]["desk"].get("id", "A1")
	office.on_employee(fake(0, "cat", "idle", {"desk": d, "name": out[-1]["name"]}), false)
	var st: Station = office.stations[d]
	check(st.presence == "arriving", "新人从门口进来")
	await _wait(func(): return st.presence == "here", 25.0)
	check(st.presence == "here", "走到工位坐下")
	office.lounge.auto = true
	office.lounge._desk[st.occupant] = {"stay": 0.0, "act": "", "left": 0.0}
	await _rest(3.0)
	check(not st.out or office.lounge.where(st.occupant) != "", "没有娱乐间时，闲下来也不会卡住")
	for k in ["lounge", "meeting"]:                      # 盖起来就能用
		var s: Dictionary = _site_for(k)
		var l: Array = office.rooms.duplicate(true)
		l.append({"id": "t" + k, "kind": k, "name": Plan.kinds()[k]["name"], "side": s["side"], "x": s["x"]})
		office.on_rooms(l)
		await _rest(0.5)
	check(office.rooms.size() == 4 and office.meeting.exists(), "自己加了娱乐间和会议室")
	var spots := []
	for i in 9:
		var spot: Dictionary = office.seating.find(false, [], "", p.global_position, office._spawn())
		if spot.is_empty():
			break
		spots.append(spot)
		var ds: Array = office._desk_list().map(func(x): return {"id": x["id"], "x": x["x"], "z": x["z"], "rot": x["rot"], "big": x["big"]})
		ds.append({"id": "n%d" % i, "x": spot["x"], "z": spot["z"], "rot": spot["rot"], "big": false})
		office.on_desks(ds, true)
	check(spots.size() >= 4, "不加房间也还能再放 %d 张桌子" % spots.size())
	Link.sent.disconnect(rec)

## 自动选画质（auto_quality.gd，2026-12-30）：不量真的，喂假的帧（每帧几秒、显卡几毫秒）。新玩家默认自动、选过的照旧；先量几秒挑一档；
## 持续慢、而且是显卡忙才降；防抖（冷却、降下来的不再升回去、处理器卡不降、最多换几次）；手动选了就不动
func _auto_quality_test() -> void:
	var aq = office.auto_q
	var Q: GDScript = preload("res://scripts/auto_quality.gd")      # 常量从这里拿（新类名不一定已经进了类名缓存）
	var mp: MoodPanel = office.hud.mood
	var was: String = office.quality_id
	var fps_was: String = Prefs.take("fps", "60")
	var q_was: String = Prefs.take("quality", "")
	var run := func(sec: float, dt: float, gpu: float):      # 喂 sec 秒的帧
		var n := int(round(sec / dt))
		for i in n:
			aq.feed(dt, gpu)
	Prefs.keep("fps", "60")                         # 目标 60 帧：每帧 16.7 毫秒
	Prefs._d.erase("quality")
	check(office.first_quality(false) == "auto", "没选过画质的新玩家：开门用自动")
	Prefs.keep("quality", "high")
	check(office.first_quality(false) == "high", "选过的玩家照旧（精细就是精细）")
	Prefs.keep("quality", "auto")
	check(office.first_quality(false) == "auto", "选过自动的还是自动")
	aq.fake = true
	Prefs.keep("quality_auto", "medium")
	office.set_mood("quality", "low")
	office.set_mood("quality", "auto")
	check(office.quality_id == "auto" and aq.on and office.level_id == "medium" and mp._rows["quality"]["auto"].button_pressed, "选了自动：先用上次自动选到的那档，“自动”按下去了")
	check(mp._level_tag.visible and mp._rows["quality"]["medium"].text in mp._level_tag.text, "“自动”旁边写着现在实际是哪档：%s" % mp._level_tag.text)
	run.call(Q.SETTLE - 0.1, 1.0 / 60, 3.0)
	check(aq.level == "medium" and not aq._picked, "开门（换场景、换档）后先等几秒，不量")
	run.call(Q.FIRST + 0.3, 1.0 / 60, 3.0)
	check(aq.level == "high" and office.level_id == "high" and aq.changes == 1 and mp._rows["quality"]["high"].text in mp._level_tag.text, "量了几秒，显卡很闲：挑最高那档，旁边的字跟着换")
	run.call(Q.SETTLE + 5.0, 1.0 / 40, 15.0)
	check(aq.level == "high", "刚换过一档：马上又慢也先不动（冷却）")
	run.call(Q.COOL, 1.0 / 60, 9.0)
	run.call(Q.WINDOW + 1.5, 1.0 / 40, 15.0)
	check(aq.level == "medium" and office.level_id == "medium" and aq.changes == 2, "十几秒平均只有 40 帧（低于 60 的八成）、显卡忙：降一档")
	run.call(Q.SETTLE + Q.COOL + Q.WINDOW * 3, 1.0 / 60, 2.0)
	check(aq.level == "medium" and aq.changes == 2, "降下来以后又很宽裕：这次开门不再升回刚降下来的那档（不来回跳）")
	run.call(Q.WINDOW + 1.5, 1.0 / 40, 4.0)
	check(aq.level == "medium", "帧数低但显卡很闲（处理器卡）：降画质没用，不降")
	run.call(Q.WINDOW + 1.5, 1.0 / 40, 15.0)
	check(aq.level == "low" and aq.changes == 3, "又持续慢、显卡忙：再降一档")
	run.call(Q.SETTLE + Q.COOL + Q.WINDOW * 2, 1.0 / 40, 15.0)
	check(aq.level == "low" and aq.changes <= Q.MOST, "最低一档不再降；一次开门最多换 %d 次（这次 %d 次）" % [Q.MOST, aq.changes])
	office.set_mood("quality", "auto")
	check(aq.level == "low" and aq.changes == 3, "已经是自动又点一下：照旧，不重新计数")
	office.set_mood("quality", "high")
	run.call(Q.SETTLE + Q.COOL + Q.WINDOW * 2, 1.0 / 30, 16.0)
	check(office.quality_id == "high" and office.level_id == "high" and not aq.on and not mp._level_tag.visible and Prefs.take("quality", "") == "high", "手动选了精细：再怎么慢也不自动换，旁边的字收起来")
	Prefs.keep("quality_auto", "medium")
	office.set_mood("quality", "auto")
	run.call(Q.SETTLE + Q.FIRST + 0.3, 1.0 / 30, 0.0)
	check(aq.level == "low", "量不到显卡时间：只看帧数，太慢就降一档")
	# 没风扇的笔记本（MacBook Air，老板 2026-12-30：不掉帧也烫手）：默认 30 帧，自动挑出来的再低一档，最高到标准；玩家选过帧数就照玩家的
	check(Power._is_air("MacBookAir10,1") and Power._is_air("Mac14,2") and Power._is_air("Mac16,13") and not Power._is_air("MacBookPro18,3") and not Power._is_air("iMac21,1") and not Power._is_air("Macmini9,1") and not Power._is_air("Generic PC"), "认得出 MacBook Air（老型号、Apple 芯片的新型号），Pro、iMac、Mac mini、别的电脑不算")
	var fan_was: int = Power._fanless
	Power._fanless = 1
	Prefs._d.erase("fps")
	office.power.apply()
	check(Power.default_fps() == "30" and aq.target() == 30.0 and Engine.max_fps == 30, "MacBook Air 没选过帧数：默认每秒 30 帧")
	Prefs.keep("quality_auto", "high")
	office.set_mood("quality", "low")
	office.set_mood("quality", "auto")
	check(aq.level == "medium", "MacBook Air 上次记着精细：最高只到标准")
	run.call(Q.SETTLE + Q.FIRST + 0.3, 1.0 / 30, 3.0)
	check(aq.level == "medium", "MacBook Air 显卡很闲（换精细也只用三成预算）：挑出来的再低一档，用标准")
	run.call(Q.SETTLE + Q.COOL + Q.WINDOW * 3, 1.0 / 30, 1.0)
	check(aq.level == "medium", "MacBook Air 再宽裕也不升到精细")
	Prefs.keep("fps", "60")
	check(aq.target() == 60.0, "MacBook Air 上玩家自己选了 60 帧：照玩家的")
	Power._fanless = fan_was
	aq.fake = false
	office.set_quality(was)
	Prefs.keep("fps", fps_was)
	office.power.apply()
	if q_was == "":
		Prefs._d.erase("quality")

## 窗外、天气、声音、音乐、设置面板
## 设置文件的格式（prefs.gd、PLAN.md“存档兼容规则”）：写上版本号、不认识的设置项原样留着；新版游戏写的照着用、不往回写；读档遇到新版的不换
func _prefs_format_test() -> void:
	var was_d: Dictionary = Prefs._d.duplicate(true)
	var was_home := Prefs.home
	var box := "user://selftest_fmt_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(box)
	var file := box.path_join("settings.json")
	var put := func(d: Dictionary) -> void:
		var f := FileAccess.open(file, FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
	put.call({"music": 0.3, "future_thing": {"a": 1}})           # 没写版本号的：第 1 版
	Prefs.start(box)
	Prefs.keep("music", 0.5)
	var d := Mats.read_json(file)
	check(not Prefs.too_new and int(d.get("_format", 0)) == Prefs.FORMAT and d.get("future_thing", {}).get("a") == 1 and is_equal_approx(float(d.get("music", 0)), 0.5), "设置文件写上版本号；不认识的设置项原样留着")
	var newer := {"_format": Prefs.FORMAT + 1, "music": 0.9, "x": 1}
	put.call(newer)
	var text := FileAccess.get_file_as_string(file)
	Prefs.start(box)
	Prefs.keep("music", 0.1)
	check(Prefs.too_new and FileAccess.get_file_as_string(file) == text and is_equal_approx(float(Prefs.take("music", 0.0)), 0.1), "新版游戏写的设置：照着用，但不往回写")
	check(not Prefs.replace(newer), "读档遇到新版游戏存的设置：不换")
	check(Prefs.replace({"music": 0.2}) and not Prefs.too_new and int(Mats.read_json(file).get("_format", 0)) == Prefs.FORMAT and is_equal_approx(float(Prefs.take("music", 0.0)), 0.2), "读档：换成存档里的设置，写上版本号")
	Prefs.home = was_home
	Prefs._d = was_d
	Prefs.too_new = false

## 统计页的假数据：今天往前 45 天里，大约三天两头说过话
func fake_stats() -> Dictionary:
	var out := {}
	var now := int(Time.get_unix_time_from_system())
	for i in 45:
		var t := Time.get_date_dict_from_unix_time(now - i * 86400)
		var n := (i * 7 + 3) % 11
		if i > 0 and n < 3:
			continue
		out["%04d-%02d-%02d" % [t["year"], t["month"], t["day"]]] = {"messages": n * 4 + 2, "sessions": ["e0", "e1", "e2"].slice(0, 1 + n % 3), "seconds": n * 900 + 240}
	return out

## 导出日志（2026-12-30）：通用页有按钮；点了把桌面、游戏日志在哪、这台电脑的情况发给后台；后台说打好了就提示一句、在文件管理器里选中 zip
func _logs_test() -> void:
	var hud: Hud = office.hud
	office.start_mood()
	hud.mood.show_page("general")
	await _rest(0.1)
	var btn: Button = null
	for b in hud.mood.find_children("*", "Button", true, false):
		if (b as Button).text == Lang.t("导出日志"):
			btn = b
	check(btn != null and btn.is_visible_in_tree(), "通用页有“导出日志”")
	var got: Array = []
	var rec := func(m: Dictionary) -> void:
		if m.get("type") == "export_logs":
			got.append(m)
	Link.sent.connect(rec)
	if btn:
		btn.pressed.emit()
	Link.sent.disconnect(rec)
	var m: Dictionary = got[0] if got.size() > 0 else {}
	var info: Dictionary = m.get("info", {})
	var keys_ok := ["version", "os", "os_version", "gpu", "ram_gb", "renderer", "settings"].all(func(k: String) -> bool: return info.has(k))
	check(String(m.get("desktop", "")) != "" and String(m.get("logs", "")).ends_with("logs") and keys_ok and (info.get("settings", {}) as Dictionary).has("quality"), "发给后台：桌面、游戏日志在哪、版本、系统、显卡、内存、画质：" + str(info.keys()))
	var file := ProjectSettings.globalize_path("user://logs_test.zip")
	var fa := FileAccess.open(file, FileAccess.WRITE)
	fa.store_string("PK")
	fa.close()
	Opener.dry = true
	Opener.did.clear()
	Link._handle(JSON.stringify({"type": "logs_exported", "file": file}))
	check(hud._toast.visible and hud._toast.text == Words.say(Lang.t("日志已导出到桌面")) and Opener.did == [["reveal", file.replace("\\", "/")]], "打好了：提示一句，在文件管理器里选中它：" + str(Opener.did))
	Opener.dry = testing()
	DirAccess.remove_absolute(file)
	hud.mood.left.emit()
	await _rest(0.1)

## 工作统计：页面显示今天的三个数、月历能翻、点一天看那天、开关写进设置并告诉后台；员工面板开着、窗口在前台、没挂机才算工作时间
func _stats_test() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var sv := StatsView.new()
	layer.add_child(sv)
	await get_tree().process_frame
	var was: bool = Prefs.take("stats", true)
	Prefs.keep("stats", true)
	var today := StatsView.local_today()
	Link._handle(JSON.stringify({"type": "stats", "on": true, "today": today, "days": {today: {"messages": 7, "sessions": ["e0", "e1"], "seconds": 3725}}}))
	check(sv._nums[0].text == "7" and sv._nums[1].text == "2" and sv._nums[2].text == StatsView.span(3725), "统计页：今天说了 7 句、跟 2 位员工、工作 %s" % sv._nums[2].text)
	check(sv.cells.has(today) and sv.cells[today].text.contains("7"), "月历里今天那一格写着条数")
	var m0: Vector2i = sv.month
	sv.turn(-1)
	check(sv.month != m0 and not sv.cells.has(today), "月历能往前翻")
	sv.turn(1)
	check(sv.month == m0 and sv.cells.has(today) and sv._next.disabled, "翻回本月；以后的月份翻不过去")
	sv.cells[today].pressed.emit()
	check(sv.picked == today and sv._detail.text.contains("7"), "点一天看那天的三个数：" + sv._detail.text)
	var sent := []
	var grab := func(m: Dictionary): sent.append(m)
	Link.sent.connect(grab)
	sv._switch[1].pressed.emit()
	check(not Prefs.take("stats", true) and sent.any(func(m): return m.get("type") == "prefs" and m.get("prefs", {}).get("stats") == false) and sv._switch[1].button_pressed, "关掉统计：设置里记下，并告诉后台")
	sv._switch[0].pressed.emit()
	Link.sent.disconnect(grab)
	check(Prefs.take("stats", true) and sv._switch[0].button_pressed, "再打开")
	# 计时器：开着员工面板才算；窗口不在前台、挂机 5 分钟以上、关掉统计都不算
	var wc := WorkClock.current
	check(wc != null and wc.office == office, "办公室里有工作计时器")
	var real: Callable = wc.focused
	wc.focused = func() -> bool: return true
	office.hud.close()
	wc.got = 0.0
	wc.idle = 0.0
	wc.tick(3.0)
	var closed := wc.got
	office.open(office._at("e0"))
	await _rest(0.1)
	wc.got = 0.0
	wc.idle = 0.0
	wc.tick(5.0)
	var open_ := wc.got
	wc.focused = func() -> bool: return false
	wc.tick(5.0)
	var away := wc.got - open_
	wc.focused = func() -> bool: return true
	wc.idle = WorkClock.IDLE + 1.0
	wc.tick(5.0)
	var idle := wc.got - open_
	wc.idle = 0.0
	Prefs.keep("stats", false)
	wc.tick(5.0)
	var off := wc.got - open_
	Prefs.keep("stats", true)
	check(closed == 0.0 and absf(open_ - 5.0) < 0.01 and away == 0.0 and idle == 0.0 and off == 0.0, "开着员工面板才计时（关着 %.0f、开着 %.1f、不在前台 %.0f、挂机 %.0f、关掉统计 %.0f）" % [closed, open_, away, idle, off])
	office.hud.close()
	wc.focused = real
	wc.got = 0.0
	Prefs.keep("stats", was)
	layer.queue_free()

func _mood_test() -> void:
	var am: Ambience = office.ambience
	var room: Room = office.room
	var hidden := func(): return room.scenery._done.reduce(func(s, d): return s + d[3].size(), 0)
	# 声音跟着昼夜和天气走
	await _rest(0.1)
	check(am.when == "day" and "birds" in am.on() and "rain" not in am.on(), "晴天有鸟叫")
	office.set_weather("rain")
	await _rest(0.1)
	check(am.on().has("rain") and not am.on().has("birds"), "下雨有雨声，鸟不叫了")
	check(room.scenery._rain.visible and not room.scenery._snow.visible and not room.calm, "窗外在下雨")
	await _rest(Ambience.FADE + 0.5)
	check(am._layers["rain"]["p"].playing and not am._layers["birds"]["p"].playing, "旧的声音慢慢收掉，新的慢慢进来")
	office.set_weather("snow")
	await _rest(0.1)
	check(am.on() == ["wind"] and room.scenery._snow.visible and not room.scenery._rain.visible, "下雪只有一点风")
	office.set_weather("clear")
	office.set_time("evening")
	await _rest(0.1)
	check("crickets" in am.on() and "cicadas" in am.on() and "birds" not in am.on(), "晴朗的夜里有虫鸣")
	check(room.scenery._bugs["night"][0].visible and not room.scenery._bugs["day"][0].visible, "晚上是萤火虫，不是蝴蝶")
	office.set_time("day")
	# 站在窗边听得清，站在屋子里面闷
	var at := office.player.position as Vector3
	var win: Array = office.layout["openings"].filter(func(o): return o["type"] == "window")
	var w: Dictionary = win[0]
	var r := room.room_at(Vector2(w["x"], w["z"] + 0.5)) if not room.room_at(Vector2(w["x"], w["z"] + 0.5)).is_empty() else room.room_at(Vector2(w["x"], w["z"] - 0.5))
	var mid := Vector2(r["x"] + r["w"] / 2.0, r["z"] + r["d"] / 2.0)
	var by := Vector2(w["x"], w["z"]).move_toward(mid, 0.7)
	office.player.position = Vector3(by.x, 0, by.y)
	var close := am._nearness()
	office.player.position = Vector3(8.0, 0, 7.5)
	check(close > 0.9 and am._nearness() < close - 0.3, "窗边听得清（%.2f），离开窗就闷（%.2f）" % [close, am._nearness()])
	office.player.position = at
	# 换一套窗外，再换回来；房子盖到哪，哪里的花草就让开
	var was: String = office.plan["scenery"]
	for v: String in office.views.filter(func(x): return x != was) + [was]:
		office.set_mood("scenery", v)
		await _rest(0.1)
		check(room.scenery.id == v and am.on().size() > 0 and room.scenery.get_child_count() > 10, "窗外换成" + room.scenery.data["name"])
	var h0: int = hidden.call()
	var first: Array = office.rooms.duplicate(true)
	var site: Dictionary = Plan.sites(office.plan, first)[-1]
	office.on_rooms(first + [{"id": "x1", "kind": "gym", "name": "健身房", "side": site["side"], "x": site["x"]}])
	var h1: int = hidden.call()
	var clash := 0
	for d in room.scenery._done:
		for i in d[1].size():
			var p: Vector3 = d[1][i].origin
			if not d[3].has(i) and room.nav.rooms.any(func(q): return q.has_point(Vector2(p.x, p.z))):
				clash += 1
	check(h1 > h0 and clash == 0, "加盖的房子把脚下的花草收起来（%d → %d），屋里没长草" % [h0, h1])
	office.on_rooms(first)
	check(hidden.call() == h0, "拆掉以后花草又回来了")
	# 音乐
	var box := "user://selftest_%d" % Time.get_ticks_usec()              # 和真的设置在同一种地方，但另开一个文件夹
	var tmp := OS.get_temp_dir().path_join("agent_office_%d_" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(box)
	Prefs.start(box)
	var j: Jukebox = office.juke
	j.bin = func(p: String): return DirAccess.remove_absolute(p)
	j.scan()
	var own := j.list.size()
	check(own >= 5 and j.list.all(func(m): return Jukebox.open_file(m["path"]) != null and Jukebox.open_file(m["path"]).get_length() > 30.0), "自带 %d 首，都放得出来" % own)
	check(not j.playing, "不点就不放音乐")
	j.toggle()
	check(j.playing and j._p.playing and j.now == j.list[0]["id"], "点播放就放第一首")
	j.toggle()
	check(not j.playing and j._p.stream_paused, "暂停")
	j.toggle()
	j.step(1)
	check(j.now == j.list[1]["id"] and j.playing, "下一首")
	j.step(-1)
	j.step(-1)
	check(j.now == j.list[-1]["id"], "从头再往前是最后一首")
	Prefs.keep("shuffle", true)
	j._played = [j.now]
	var heard := {j.now: true}
	for i in own - 1:
		j.step(1)
		heard[j.now] = true
	check(heard.size() == own, "随机放：放完一轮才重复")
	j._p.finished.emit()
	Prefs.keep("one", true)
	var same := j.now
	await _rest(1.6)
	check(j.now == same and j.playing, "单曲循环")
	Prefs.keep("one", false)
	Prefs.keep("shuffle", false)
	j._p.finished.emit()
	check(await _wait(func(): return j.now != same, 3.0), "放完自动接下一首")
	# 玩家自己的歌
	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = 8000
	var raw := PackedByteArray()
	raw.resize(32000)
	tone.data = raw
	var song := tmp + "我的歌.wav"
	tone.save_to_wav(song)
	var junk := tmp + "不是歌.mp3"
	FileAccess.open(junk, FileAccess.WRITE).store_string("hello")
	j.toggle()
	office.start_mood()
	var mp: MoodPanel = office.hud.mood
	check(mp.visible and office.hud.is_open() and office.player.frozen and mp._rows["weather"]["clear"].button_pressed and not mp._rows["weather"]["rain"].button_pressed, "设置面板打开，标着现在的样子")
	# 重新载入在等大家做完：多一个“先只换界面”，原来的按钮变成“不等了”（用户 2026-12-28）
	check(not mp._ui_only.visible, "平时没有“先只换界面”")
	Link._handle(JSON.stringify({"type": "reload", "wait": true, "text": "后台也改过了：等 麻薯 这一轮做完"}))
	await get_tree().process_frame
	check(Reload.waiting and mp._ui_only.visible and mp._again.text == "不等了，先不载入", "等的时候：多一个“先只换界面”，原来的按钮变成“不等了”")
	Link._handle(JSON.stringify({"type": "reload", "wait": false, "text": ""}))
	await get_tree().process_frame
	check(not Reload.waiting and not mp._ui_only.visible and mp._again.text == "重新载入（测试用）", "不等了就收起来")
	# “高级”里窗外那几路的名字跟着窗外走，这套窗外没有的那一路收起来（用户 2026-12-28）
	mp._name_parts("valley")
	check("鸟叫" in mp._parts["weather"].get_child(0).text and "溪水" in mp._parts["water"].get_child(0).text and mp._parts["water"].visible, "溪谷庭院：鸟叫虫鸣、溪水竹筒")
	mp._name_parts("space")
	check("引擎" in mp._parts["weather"].get_child(0).tooltip_text and not mp._parts["water"].visible and not mp._parts["rain"].visible and mp._parts["keys"].visible, "太空：只有引擎、通风那一路，没有水声和雨声；屋里的几路照旧")
	mp._name_parts("shancheng")
	check("街上的车" in mp._parts["weather"].get_child(0).tooltip_text and "雷声" in mp._parts["rain"].get_child(0).tooltip_text and not mp._parts["water"].visible, "山城小街：街上的车、雨声雷声，没有水声")
	mp._name_parts(String(office.mood().get("scenery", "valley")))
	# 声音从哪出：列出声音设备，第一个是“跟着系统”；选了就换、记下来（用户 2026-12-28）
	check(mp._out.item_count >= 1 and mp._out.get_item_metadata(0) == "Default" and "系统" in mp._out.get_item_text(0), "声音从哪出：列出设备，默认跟着系统")
	mp._out.item_selected.emit(0)
	check(AudioServer.output_device == "Default" and Prefs.take("audio_device", "") == "Default", "选了就换、记在设置里")
	Prefs.keep("audio_device", "拔掉的耳机")
	MoodPanel.use_output()
	check(AudioServer.output_device == "Default", "上次选的设备不在了：回到系统默认")
	# 存档：设置里点“存档…”；存、读、开新档、删要点两下（用户 2026-12-28）
	var sv: SavePanel = office.hud.saves
	sv.dry = true
	var sent_s: Array[Dictionary] = []
	var spy_s := func(m): sent_s.append(m)
	Link.sent.connect(spy_s)
	var open_btn: Button = mp.find_children("*", "Button", true, false).filter(func(b): return b.text == "存档…")[0]
	_click(open_btn.get_global_rect().get_center())
	await _rest(0.1)
	check(sv.visible and not mp.visible and office.hud.is_open() and sent_s.any(func(m): return m["type"] == "saves"), "设置里点“存档…”打开存档，去要列表")
	Link._handle(JSON.stringify({"type": "saves", "home": "C:/x/存档", "list": [{"name": "我的公司", "at": 1798300000000.0, "people": 14, "layout": "starship", "bytes": 205000000}, {"name": "自动备份 2026-12-28", "at": 1798200000000.0, "people": 3, "auto": true, "bytes": 5000}]}))
	await _rest(0.1)
	var rows: Array = sv._list.get_children()
	check(rows.size() == 2 and "我的公司" in rows[0].get_child(0).get_child(0).text and "14 位员工" in rows[0].get_child(0).get_child(0).text and "205.0 MB" in rows[0].get_child(0).get_child(0).text, "列出存档：名字、时间、几位员工、多大")
	_click(sv.find_children("*", "Button", true, false).filter(func(b): return b.text == "存一份")[0].get_global_rect().get_center())
	check("起个名字" in sv._say.text and not sent_s.any(func(m): return m["type"] == "save_make"), "没起名字不存")
	sv._name.text = "周一的公司"
	sv._make()
	check(sent_s.any(func(m): return m["type"] == "save_make" and m["name"] == "周一的公司" and m["prefs"] is Dictionary), "存的时候带上这里的设置")
	var rd: Button = rows[0].get_child(0).get_child(1)
	_click(rd.get_global_rect().get_center())
	check(not sent_s.any(func(m): return m["type"] == "save_load") and "再点一次" in rd.text, "读档要点两下")
	_click(rd.get_global_rect().get_center())
	check(sent_s.any(func(m): return m["type"] == "save_load" and m["name"] == "我的公司"), "第二下才读")
	Link._handle(JSON.stringify({"type": "save_switch", "prefs": {"scene": "office"}, "backup": "自动备份 x", "name": "我的公司"}))
	check(sv.switched.get("name", "") == "我的公司", "后台换好了：游戏换设置、重开（测试里不真的重开）")
	sv.open(true)
	await _rest(0.1)
	check("欢迎" in sv._title.text and not sv._new.visible, "第一次开游戏：问从头开始还是读档，没有“开新档”")
	Link.sent.disconnect(spy_s)
	office.hud.close()
	office.start_mood()
	await _rest(0.1)
	# 手机遥控：开关在后台，设置里写地址和钥匙（用户 2026-12-28）
	var sent_p: Array[Dictionary] = []
	var spy_p := func(m): sent_p.append(m)
	Link.sent.connect(spy_p)
	mp.show_page("general")                          # 设置分页以后手机遥控在“通用”页
	await _rest(0.05)
	check(mp._pages["general"].is_visible_in_tree() and not mp._pages["scene"].visible and mp._tabs["general"].button_pressed and Prefs.take("settings_page", "") == "general", "设置分页：点一页只显示那一页，下次打开还在这页")
	check(mp._phone_btn[false].button_pressed and not mp._phone_btn[true].button_pressed and not mp._phone_say.visible, "手机遥控默认关着")
	_click(mp._phone_btn[true].get_global_rect().get_center())
	check(sent_p.any(func(m): return m["type"] == "phone_set" and m["on"] == true) and not mp._phone_btn[true].button_pressed, "点“开”：请后台打开，答复前不先标上")
	Link._handle(JSON.stringify({"type": "phone", "on": true, "url": "http://100.64.0.10:8762", "key": "ab3d-7fgh-k2mn", "error": "", "qr": range(21).map(func(_i): return "10".repeat(11).left(21))}))
	check(mp._phone_btn[true].button_pressed and "http://100.64.0.10:8762" in mp._phone_say.text and "ab3d-7fgh-k2mn" in mp._phone_say.text and mp._phone_new.visible and mp._phone_qr.visible and mp._phone_qr.texture.get_width() == 29, "开了：写着地址和钥匙、有二维码，能换钥匙")
	Link._handle(JSON.stringify({"type": "phone", "on": true, "url": "", "key": "x", "error": "这台电脑现在没连上 Tailscale"}))
	check("没连上 Tailscale" in mp._phone_say.text and not mp._phone_qr.visible, "开不了说清楚，不给二维码")
	Link._handle(JSON.stringify({"type": "phone", "on": false}))
	check(mp._phone_btn[false].button_pressed and not mp._phone_say.visible, "关了")
	Link.sent.disconnect(spy_p)
	mp.took([song, junk, tmp + "没有.ogg"])
	check(j.list.size() == own + 1 and j.now == "mine/" + song.get_file() and j.playing, "加自己的歌，加完就放")
	check("加了 1 首" in mp._say.text and "2 个放不了" in mp._say.text, "放不了的说一声：" + mp._say.text)
	j.remove(j.list[0]["id"])
	check(j.list.size() == own + 1, "自带的拿不掉")
	j.remove("mine/" + song.get_file())
	check(j.list.size() == own and FileAccess.file_exists(song) and not FileAccess.file_exists(box.path_join("music").path_join(song.get_file())) and j.playing, "拿掉自己的歌，原来的文件还在，接着放别的")
	mp.chosen.emit("weather", "rain")
	check(office.weather_id == "rain" and mp._rows["weather"]["rain"].button_pressed and not mp._rows["weather"]["clear"].button_pressed, "面板里换天气")
	mp.chosen.emit("theme", "warm_wood")
	check(Mats.theme_name == "warm_wood", "面板里换装潢")
	# 几路声音分开调；敲键盘
	check(mp._advanced and not mp._advanced.visible and mp._advanced.get_child_count() == 5, "环境音下面有“高级”，平时收着，里面五路")
	var routed := func(n: String) -> String: return AudioServer.get_bus_send(AudioServer.get_bus_index(n))
	check(routed.call("Weather") == "Outside" and routed.call("Rain") == "Outside" and routed.call("Water") == "Outside" and am._knock.bus == "Water" and am._thunder.bus == "Rain" and am._layers.keys().all(func(k): return am._layers[k]["p"].bus == ("Water" if k in Ambience.WATER else "Rain" if k in Ambience.WET else "Weather")), "鸟虫走“天气”，雨雪雷声走“雨雪”，溪水竹筒走“水声”，都隔墙变闷")
	# 雷雨：闪电，过一会儿打雷；雨雪声能单独关
	mp.chosen.emit("weather", "storm")
	await _rest(0.3)
	var rm: Room = office.room
	var f0 := rm.flashes
	var th0 := am.thunders
	rm._storm_wait = 0.0
	var peak := 0.0
	for n in 20:
		await get_tree().process_frame
		peak = maxf(peak, rm._bolt.light_energy if rm._bolt.visible else 0.0)
	check(rm.flashes == f0 + 1 and peak > 0.6 and am.thunders == th0, "雷雨天闪电：一下很亮（%.1f），雷声还没到" % peak)
	check(await _wait(func(): return am.thunders == th0 + 1, 6.0) and not rm._bolt.visible, "过一会儿才打雷，闪电已经灭了")
	check("rain" in am.on() and am._layers["rain"]["p"].bus == "Rain", "雷雨天也下着雨")
	Prefs.keep("vol_rain", 0.0)
	await _rest(0.3)
	rm.thunder.emit(true)
	check(am.thunders == th0 + 1 and AudioServer.is_bus_mute(AudioServer.get_bus_index("Rain")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Weather")), "雨雪雷声单独关掉：不打雷，鸟叫虫鸣还在")
	Prefs.keep("vol_rain", 1.0)
	mp.chosen.emit("weather", "rain")
	await _rest(0.3)
	var f1 := rm.flashes
	rm._storm_wait = 0.0
	await _rest(0.3)
	check(rm.flashes == f1, "普通下雨不打雷")
	mp.chosen.emit("theme", "wa_wood")
	check(Mats.theme_name == "wa_wood" and mp._rows["theme"].has("wa_wood"), "第三种装潢：和风原木")
	mp.chosen.emit("theme", "warm_wood")
	var cat: Animal = office._at("e0").animal
	office.on_employee(fake(0, cat.look_id, "code"), false)
	var t0 := cat.typed
	await _rest(4.0)
	check(cat._keys.bus == "Keys" and cat._voice.bus == "Voices" and cat.typed - t0 > 3, "写代码时敲键盘（4 秒敲了 %d 下）" % (cat.typed - t0))
	office.on_employee(fake(0, cat.look_id, "think"), false)
	await _wait(func(): return cat.kind == "think", 8.0)
	await _rest(0.2)
	t0 = cat.typed
	await _rest(2.0)
	check(cat.typed == t0, "想事情时不敲")
	Prefs.keep("vol_keys", 0.0)
	await _rest(0.3)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Keys")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Voices")), "敲键盘单独关掉，说话还在")
	Prefs.keep("vol_keys", 0.7)
	Prefs.keep("outside", 0.0)
	await _rest(Ambience.FADE + 0.5)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Keys")) and AudioServer.is_bus_mute(AudioServer.get_bus_index("Voices")), "环境音关到底：键盘声、说话声也一起关")
	check(am._layers.values().all(func(l): return not l["p"].playing), "窗外声关到底就真的停下")
	office.hud.close()
	check(not mp.visible and not office.player.frozen, "关掉面板接着走")
	# 画质和帧数
	for q: String in office.levels:
		mp.chosen.emit("quality", q)
		var d: Dictionary = office.room.quality
		check(office.quality_id == q and office.room.env.sdfgi_enabled == d["gi"] and office.room._ceil.all(func(x): return x.shadow_enabled == d["ceiling"]) and get_viewport().msaa_3d == int(d["msaa"]), "画质换成" + d["name"])
	mp.chosen.emit("quality", "low")
	office.on_rooms(first + [{"id": "x1", "kind": "gym", "name": "健身房", "side": site["side"], "x": site["x"]}])
	check(office.room._ceil.all(func(x): return not x.shadow_enabled), "省电档时新盖的房间也省电")
	office.on_rooms(first)
	mp.chosen.emit("quality", "medium")
	var pw: Power = office.power
	pw.watch = true
	pw.apply()
	check(Engine.max_fps == 60, "平时最多 60 帧")
	pw._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(Engine.max_fps == Power.AWAY, "切到别的窗口就降到 %d 帧" % Power.AWAY)
	pw._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(Engine.max_fps == 60, "回来马上恢复")
	pw.hidden = true
	pw.apply()
	check(Engine.max_fps == Power.HIDDEN, "最小化时几乎不画")
	pw.hidden = false
	Prefs.keep("rest", false)
	pw._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(Engine.max_fps == 60, "选了照常，在后台也不降")
	Prefs.keep("fps", "0")
	pw._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(Engine.max_fps == 0, "不限帧数")
	# 设置记得住
	Prefs.start(box)
	check(Prefs.pick("weather", office.weathers, "clear") == "rain" and Prefs.pick("theme", office.themes, "clear_blue") == "warm_wood" and Prefs.take("outside", 0.6) == 0.0 and Prefs.take("music_on", false) and Prefs.pick("quality", office.levels, "high") == "medium" and Prefs.take("fps", "60") == "0" and Prefs.take("rest", true) == false, "下次开门还是这样")
	check(Prefs.pick("theme", ["clear_blue"], "clear_blue") == "clear_blue", "记着的那种没有了，就用默认的")
	Prefs.home = ""
	j.toggle()
	for f in [song, junk, box.path_join("settings.json"), box.path_join("music"), box]:
		DirAccess.remove_absolute(f)
	check(not DirAccess.dir_exists_absolute(box), "测试留下的东西都清掉了")

## F3 换装：翻一下就发给后台；名册里写什么样子，画面上就是什么样子
func _wardrobe_test() -> void:
	var out: Array = []
	var rec := func(m): out.append(m)
	Link.sent.connect(rec)
	var w: Wardrobe = office.hud.wardrobe
	var a: Animal = office._at("e1").animal
	office.on_employee(fake(1, "duck", "idle", {"style": {"coat": "mallard", "wear": ["beret", "glasses"], "seed": 7.0}}), false)
	var was := a.look_key
	check(a.look_id == "duck" and a.look["accessories"] == ["beret", "glasses"] and a.look["fur"] == Style.coat("duck", {"coat": "mallard"})["fur"], "名册里的花色和配饰穿在身上")
	var m0 := a._model
	office.on_employee(fake(1, "duck", "code", {"style": {"coat": "mallard", "wear": ["beret", "glasses"], "seed": 7}}), false)
	check(a.look_key == was and a._model == m0, "样子没变就不重搭")
	office.start_wardrobe(office.staff["e1"])
	check(w.visible and office.hud.is_open() and w.rows.style["coat"] == "mallard" and w._pet.pet.look_key == was, "换装面板打开，预览是现在的样子")
	w.rows.step("coat", 1)
	check(out[-1]["type"] == "look" and out[-1]["id"] == "e1" and out[-1]["style"]["coat"] == "grey" and out[-1]["style"]["wear"] == ["beret", "glasses"], "换花色，配饰留着")
	w.rows.step("head", -1)
	check(out[-1]["style"]["wear"].size() == 2 and "glasses" in out[-1]["style"]["wear"] and "beret" not in out[-1]["style"]["wear"], "换头上的，别的不动")
	w.rows.step("look", 1)
	check(out[-1]["look"] == "fox" and Style.coats("fox").any(func(c): return c["id"] == out[-1]["style"]["coat"]), "换动物，花色跟着换成 ta 有的")
	check(w._pet.pet.look_id == "fox", "预览跟着变")
	w.rows.dice()
	check(out[-1]["look"] in office.looks, "随便来一套")
	office.hud.close()
	check(not w.visible and not office.player.frozen, "关掉后能接着走")
	var seen := {}
	for i in 60:
		var l: String = office.looks.pick_random()
		seen[Style.key(l, Style.random(l))] = true
	check(seen.size() > 55, "随机 60 只，%d 种样子" % seen.size())
	Link.sent.disconnect(rec)

## 人事页里的在岗员工：叫过来说话（远的抱着笔记本跑过来）、换个样子
## 极简模式：不画办公室，左边是名单，点一位打开对话；招人自动安排工位；鼠标不被抓走；能切回来
## 改名：标题旁的按钮打开输入框，回车发出去；Esc 只是不改了，面板还开着
func _rename_test() -> void:
	var hud: Hud = office.hud
	hud.close()
	office.on_employee(fake(0, "cat", "idle"), true)
	await _rest(0.3)
	office.open(office._at("e0"))
	await _rest(0.2)
	var got := []
	var take := func(id, n): got.append([id, n])
	hud.rename.connect(take)
	check(hud._rename.visible and not hud._new_name.visible, "面板标题旁有“改名”")
	hud._rename.pressed.emit()
	await _rest(0.1)
	check(hud._new_name.visible and not hud._title.visible and hud._new_name.text == office.staff["e0"]["name"], "点了以后标题换成输入框，里面是现在的名字")
	_key(KEY_ESCAPE)
	await _rest(0.1)
	check(not hud._new_name.visible and hud.is_open() and got.is_empty(), "Esc 只是不改了，面板还开着")
	hud._rename.pressed.emit()
	await _rest(0.1)
	hud._new_name.text = "新名字"
	hud._new_name.text_submitted.emit("新名字")
	check(got == [["e0", "新名字"]] and not hud._new_name.visible, "回车：把新名字发给后台")
	hud._rename.pressed.emit()
	hud._new_name.text_submitted.emit(String(office.staff["e0"]["name"]))
	check(got.size() == 1, "名字没变就不发")
	hud.rename.disconnect(take)
	# 在外面看：VS Code / 在终端里接着聊
	Opener.dry = true
	Opener.did.clear()
	var e0: Dictionary = office.staff["e0"].duplicate()
	e0["dir"] = OS.get_temp_dir()
	e0["resume"] = "11111111-2222-3333-4444-555555555555"
	hud.refresh(e0)
	hud._who = e0
	hud._out.id_pressed.emit(1)
	check(Opener.did.size() == 1 and "claude --resume 11111111-2222-3333-4444-555555555555" in String(Opener.did[0][1]) and "另开一条分支" in hud._toast.text, "在终端里接着聊：进到 ta 的文件夹接着那段对话：" + str(Opener.did))
	check(Opener.terminal(OS.get_temp_dir(), "x && del *") == "ta 还没有对话：先给 ta 派一件活" and Opener.did.size() == 1, "对话编号不对就不开（不会混进别的命令）")
	Opener.dry = testing()      # 测完还回“测试中不真的打开”（以前写 false：一次跑好几段时，后面“双击打开文件”那项会真的打开图片和编辑器，2026-12-29）
	hud.close()
	office._on_fired("e0")
	await _rest(0.2)

static func _sorted(l: Array) -> Array:
	var c := l.duplicate()
	c.sort()
	return c

func _mini_test() -> void:
	var hud: Hud = office.hud
	hud.close()
	await _rest(0.1)
	for i in 3:
		office.on_employee(fake(i, office.looks[i], ["code", "waiting", "idle"][i]), true)
	await _rest(0.3)
	office.set_mood("mini", "1")
	await _rest(0.7)
	var mv: MiniView = hud.mini_view
	check(office.minimal and mv.visible and get_viewport().disable_3d and not office.player.looking, "设置里换成极简：办公室不画，名单出来，鼠标放开")
	check(Engine.max_fps <= Power.MINIMAL and Engine.max_fps > 0 and not office.room.env.sdfgi_enabled and not office.room.env.ssao_enabled and not office.room.env.glow_enabled and get_viewport().msaa_3d == Viewport.MSAA_DISABLED, "极简模式省着用：最多 %d 帧，反弹光、角落阴影、泛光、抗锯齿都放掉（显存约省一半）" % Engine.max_fps)
	check(mv._list.get_child_count() == office.staff.size() and mv._list.get_children().any(func(b): return "举手等你" in b.text), "名单上每位一行，举手的标出来：%s" % str(mv._list.get_children().map(func(b): return b.text.get_slice("
", 0))))
	(mv._list.get_child(0) as Button).pressed.emit()
	await _rest(0.2)
	var first: Dictionary = office.staff.values().filter(func(e): return true)[0]
	check(hud.is_open() and hud._panel.offset_left > MiniView.WIDE and mv.current != "", "点一位：右边打开对话面板，名单还在左边")
	check(hud.wide and not hud._viewer.visible, "极简模式：对话占满右边，像聊天软件（要看文件点“显示文件”）")
	var ranks: Array = mv._list.get_children().map(func(b): return [b.text, MiniView.rank(office.staff.values().filter(func(e): return e["name"] in b.text)[0], office.budgets)])
	check(ranks.map(func(x): return x[1]) == ranks.map(func(x): return x[1]).duplicate().map(func(x): return x) and ranks.map(func(x): return x[1]) == _sorted(ranks.map(func(x): return x[1])), "名单按要你管、在忙、空闲、下班排：%s" % str(ranks))
	_key(KEY_ESCAPE)
	await _rest(0.2)
	check(not hud.is_open() and mv.visible and not office.player.looking and office.player.frozen, "Esc 关掉对话，回到名单，不会去抓鼠标")
	_key(KEY_C)
	_key(KEY_B)
	await _rest(0.1)
	check(not hud.is_open(), "极简模式里没有开会、盖房间这些按键")
	var asked := []
	var rec := func(m): asked.append(m)
	Link.sent.connect(rec)
	_key(KEY_N)
	await _rest(0.2)
	check(hud.hire.visible and not hud.hire._auto.visible and "招进来" in hud.hire._go.text, "按 N 招人：没有“自己选工位”，直接招进来")
	hud.hire.close()
	office._resume()
	Link.sent.disconnect(rec)
	office.set_mood("mini", "0")
	await _rest(0.3)
	check(not office.minimal and not mv.visible and not get_viewport().disable_3d and hud._panel.offset_left == 90.0, "换回办公室：一切照旧")
	check(office.room.env.sdfgi_enabled == bool(office.room.quality["gi"]) and office.room.env.glow_enabled and get_viewport().msaa_3d == int(office.room.quality["msaa"]) and Engine.max_fps != Power.MINIMAL, "换回办公室：画面效果按画质开回来")
	for i in 3:
		office._on_fired("e%d" % i)
	await _rest(0.2)

## 不在楼里的（下班了、远程工作）：人事“下班的员工”那页里，远程工作的标出来；看板、名单能直接打开对话；“回公司”叫回来坐下（用户 2026-12-29）
func _wfh_test() -> void:
	var hud: Hud = office.hud
	var hp: HirePanel = hud.hire
	hud.close()
	await _rest(0.2)
	var e := fake(2, office.looks[2], "code", {"desk": null})          # 有活在干，但没有工位：远程工作
	office.on_employee(e, false)
	await _rest(1.5)
	check(Hud.wfh(e) and Hud.offsite(e) and office._at("e2") == null, "没有工位的在岗员工算远程工作，不在楼里")
	var done_off := e.duplicate()
	done_off.merge({"status": "done", "kind": "done"}, true)
	check(MiniView.doing(done_off, {}) == Lang.t("交付了") and MiniView.doing(e, {}) == Lang.t("在忙"), "不在楼里的：交付了照常标出来，在干活的照常显示")
	var sits := []
	var spy_s := func(m): if m["type"] == "sit": sits.append(m)
	Link.sent.connect(spy_s)
	e["lastDesk"] = String(DESKS[2])
	office.staff["e2"] = e
	office._sitting.erase("e2")
	office._seat_all(false)
	check(sits.any(func(m): return m["id"] == "e2" and m["desk"].get("id", "") == String(DESKS[2])), "回楼里：原来的座位还空着就先坐回去（%s）" % [sits])
	office._sitting.erase("e2")
	sits.clear()
	office._hire_desk = String(DESKS[2])
	office.hud.hire.talk.emit("e0")
	await _rest(0.2)
	Link.sent.disconnect(spy_s)
	check(sits.any(func(m): return m["id"] == "e0" and m["desk"].get("id", "") == String(DESKS[2])) and office._hire_desk == "", "对着空工位打开人事，选一位在岗的：挪过来坐这张（用户 2026-12-29）")
	office.on_employee(fake(0, office.looks[0], "code"), true)
	await _rest(0.3)
	check(office.away_staff().any(func(x): return x["id"] == "e2"), "人事里在“下班的员工”那页")
	office.start_hire()
	await _rest(0.2)
	hp.show_tab("here")
	await _rest(0.2)
	var here_txt := []
	for i in hp._items.item_count:
		here_txt.append(hp._items.get_item_text(i))
	hp.show_tab("away")
	await _rest(0.2)
	var away_txt := []
	for i in hp._items.item_count:
		away_txt.append(hp._items.get_item_text(i))
	check(not here_txt.any(func(t): return "奶糖" in t) and away_txt.any(func(t): return "奶糖" in t and "远程工作" in t), "在岗那页没有 ta，下班那页标着远程工作：%s" % [away_txt])
	hp.cancelled.emit()
	await _rest(0.2)
	office._board_pick("e2")
	await _rest(0.3)
	check(hud.is_open() and hud._who.get("id") == "e2" and hud._st == office._remote_st.get("e2") and hud._remote_btn.visible and not hud._move.visible, "看板上点 ta：直接打开对话（看不见的工位），有“回公司”，没有“挪工位”")
	var sent := []
	var spy := func(m): sent.append(m)
	Link.sent.connect(spy)
	hud._remote_btn.pressed.emit()
	await _rest(0.5)
	Link.sent.disconnect(spy)
	check(not hud.is_open() and (sent.any(func(m): return m["type"] == "remote" and m["id"] == "e2" and m["on"] == false) or office.placer.active), "点“回公司”：叫回楼里（有空位就坐，没有就自己摆）")
	if office.placer.active:
		office.placer.stop()
	office.on_employee(fake(2, office.looks[2], "code"), true)          # 坐回 A3
	await _rest(0.5)
	check(not office._remote_st.has("e2") and office._at("e2") != null, "坐下以后那张看不见的工位收走")
	var away := fake(2, office.looks[2], "idle", {"presence": "away"})
	office.on_employee(away, false)
	await _rest(1.0)
	office._mini_pick("e2")
	await _rest(0.3)
	check(hud.is_open() and hud._who.get("id") == "e2" and not hud._home.visible, "下班的也能直接打开对话（说句话就远程工作）")
	hud.close()
	office.on_employee(fake(2, office.looks[2], "code"), true)
	await _rest(0.5)
	var seated_ids: Array = office.staff.keys().filter(func(k): return office._at(k) != null and not office._at(k).meet)
	for k in seated_ids:
		office.staff[k]["talkedAt"] = 5000.0
		office.staff[k]["status"] = "idle"
	var pick_id: String = seated_ids[-1]
	office.staff[pick_id]["talkedAt"] = 10.0
	var busy_id: String = seated_ids[0]
	office.staff[busy_id]["talkedAt"] = 1.0
	office.staff[busy_id]["status"] = "working"
	check(office._least_talked().get("id", "") == pick_id, "没有空位时先让谁下班：先挑手上没活、最久没跟老板说话的那位")
	for k in seated_ids:
		office.staff[k]["status"] = "working"
	check(office._least_talked().get("id", "") == busy_id, "都在忙也能挑：最久没说话的那位下班，在家接着干")
	for k in seated_ids:
		office.staff[k]["status"] = "idle"

func _call_test() -> void:
	var hud: Hud = office.hud
	var hp: HirePanel = hud.hire
	var st: Station = office.stations["A1"]
	var a: Animal = st.animal
	await _rest(1.0)
	office.on_employee(fake(0, office.looks[0], "code"), false)          # 在忙也能叫过来
	office.player.global_position = st.global_position + Vector3(0, 0, 9.0)
	var free := false
	for d in [9.0, 7.0, 6.0, 5.0, 8.0, 4.5]:
		for x in [0.0, 2.0, -2.0, 4.0, -4.0]:
			var p := st.global_position * Vector3(1, 0, 1) + Vector3(x, 0, d)
			if office.room.nav.is_free(p) and office.room.nav.reachable(p, st.side_point()):
				office.player.global_position = p
				free = true
				break
		if free:
			break
	_aim(st.global_position + Vector3(0, 0, 20.0))                       # 背对着工位
	await _rest(0.3)
	var far: float = office.player.global_position.distance_to(a.global_position)
	var far_at: Vector3 = office.player.global_position
	_key(KEY_N)
	await _rest(0.2)
	_click(hp._groups["tab"]["here"].get_global_rect().get_center())
	await _rest(0.2)
	var names := range(hp._items.item_count).map(func(i): return hp._items.get_item_text(i))
	check(hp.tab == "here" and names.size() == 3 and names.any(func(t): return "麻薯" in t and "在忙" in t) and hp._go.text.begins_with("叫 ta 过来") and hp._bye.text == "换个样子" and not hp._form.visible, "人事页能看到在岗的员工和 ta 们在做什么：" + str(names))
	for i in hp._items.item_count:
		if hp._items.get_item_metadata(i).get("id") == "e0":
			hp._items.select(i)
			hp._pick(hp._items.get_item_metadata(i))
	check(hp.who.get("id") == "e0" and "麻薯" in hp._note.text and "在工位上" in hp._note.text, "选中一位，写着 ta 在哪、在做什么")
	_click(hp._go.get_global_rect().get_center())
	await _rest(0.3)
	check(far > 3.5 and not hp.visible and office.caller.has("e0") and st.out and st.meet, "离得远（%.1f 米）：ta 从工位上下来往这边跑" % far)
	check(hud._panel.visible and hud._who.get("id") == "e0" and not office.caller.there("e0"), "对话面板马上打开，不等 ta 跑到跟前")
	check(await _wait(func(): return office.caller.there("e0") and hud._panel.visible and hud._who.get("id") == "e0", 25.0), "跑到跟前，面板一直开着")
	var lap: Node3D = office.caller._on["e0"].get("lap")
	var to: Vector3 = office.player.global_position - a.global_position
	check(a.global_position.distance_to(office.player.global_position * Vector3(1, 0, 1)) < 2.6 and is_instance_valid(lap) and lap.get_parent() == a and absf(angle_difference(a.rotation.y, atan2(to.x, to.z))) < 0.3, "站在老板跟前，捧着打开的笔记本")
	check(st.data["status"] == "working" and office.caller.has("e0"), "在忙也不会被叫回工位")
	hud.close()
	check(await _wait(func(): return not office.caller.has("e0") and not st.out and not st.meet and a.mode == Animal.Mode.SEATED, 30.0), "说完了合上笔记本，走回工位坐好")
	check(not is_instance_valid(lap), "笔记本收起来了")
	# 还在路上就把面板关了：不用过来了，掉头回去
	office.player.global_position = far_at
	await _rest(0.2)
	await office.caller.summon("e0")
	await _rest(1.2)
	check(hud._panel.visible and office.caller.has("e0") and not office.caller.there("e0"), "又叫一次：面板马上开，ta 在路上")
	hud.close()
	check(await _wait(func(): return not office.caller.has("e0") and not st.out and not st.meet and a.mode == Animal.Mode.SEATED, 30.0), "路上关了面板：掉头回工位坐好")
	check(not hud._panel.visible, "不会到了跟前又自己打开面板")
	# 离得近：直接打开面板，不用跑
	office.player.global_position = st.to_global(Vector3(0.4, 0, 1.6))
	await _rest(0.2)
	var why: String = await office.caller.summon("e0")
	check(why == "" and hud._panel.visible and hud._who.get("id") == "e0" and not office.caller.has("e0") and not st.out, "离得近就直接打开面板")
	hud.close()
	await _rest(0.2)
	# 换个样子
	office._resume()
	_key(KEY_N)
	await _rest(0.2)
	hp.show_tab("here")
	await _rest(0.1)
	_click(hp._bye.get_global_rect().get_center())
	await _rest(0.2)
	check(hud.wardrobe.visible and hud.wardrobe._who == hp._items.get_item_metadata(0)["id"] and not hp.visible, "“换个样子”打开换装")
	hud.close()
	office._resume()
	# 叫到跟前以后让 ta 下班、离职：合上笔记本走回工位，收拾好走人，不会一直站在老板跟前（用户 2026-12-29）
	for c in [["e1", "away"], ["e2", "fire"]]:
		var id: String = c[0]
		office.player.global_position = far_at
		await _rest(0.2)
		await office.caller.summon(id)
		check(await _wait(func(): return office.caller.there(id), 25.0), "%s 叫到跟前了" % id)
		var who: Animal = office._at(id).animal
		if c[1] == "away":
			office.on_employee(fake(1, office.looks[1], "idle", {"presence": "away"}), false)
		else:
			Link.fired.emit(id)
		hud.close()
		check(await _wait(func(): return office._at(id) == null and not office.caller.has(id), 40.0), "叫到跟前时%s：走回工位收拾好走了" % ("下班" if c[1] == "away" else "离职"))
		check(not is_instance_valid(who) or who.global_position.distance_to(office.player.global_position) > 2.0 or who.mode == Animal.Mode.WALK, "没有一直站在老板跟前")
	# 还没走到跟前就让 ta 下班、离职（刚跳下椅子 / 已经在路上）：掉头回工位收拾好走人（用户 2026-12-29）
	var n := 4
	for c in [["away", 0.15], ["away", 1.0], ["fire", 0.15], ["fire", 1.0]]:
		var id := "e%d" % n
		var e := fake(n, office.looks[n % office.looks.size()], "idle", {"desk": "A2" if n % 2 == 0 else "A3"})
		n += 1
		office.on_employee(e, true)
		await _rest(0.3)
		office.player.global_position = far_at
		await _rest(0.2)
		await office.caller.summon(id)
		await _rest(c[1])
		var how := "刚跳下椅子" if c[1] < 0.5 else "在路上"
		check(office.caller.has(id) and not office.caller.there(id), "%s：叫了还没到（%s）" % [id, how])
		if c[0] == "away":
			office.on_employee(e.merged({"presence": "away"}, true), false)
		else:
			Link.fired.emit(id)
		hud.close()
		check(await _wait(func(): return office._at(id) == null and not office.caller.has(id), 40.0), "%s就%s：掉头回工位收拾好走了" % [how, "下班" if c[0] == "away" else "离职"])
		if c[0] == "away":
			office.on_employee(e.merged({"presence": "away", "desk": ""}, true), false)      # 腾出工位给下一位
	for id in ["e4", "e5"]:                          # 下班的这两位不留着，后面的检查只认原来那几位
		Link.fired.emit(id)
	await _rest(0.2)

func _look_test() -> void:
	for t in office.themes:
		Mats.load_theme(t)
	for t in office.times:
		office.set_time(t)
	var a: Animal = office._at("e1").animal
	for l in office.looks:
		a.setup(l)
		check(a._parts.size() == Animal.PARTS.size() and a.bubble.get_parent() == a, "形象 %s 部件齐全" % l)
		var bad := []
		for c in Style.coats(l):                    # 每种花色、每件配饰都穿一遍
			a.setup(l, {}, {"coat": c["id"], "wear": [], "seed": 3})
			if a._parts.size() != Animal.PARTS.size() or c.get("name", "") == "":
				bad.append(c["id"])
		for w in Style.wears()["items"]:
			a.setup(l, {}, {"coat": "base", "wear": [w], "seed": 3})
			var got := false
			for n in a._model.find_children("*", "Node3D", true, false):
				got = got or n.scene_file_path.ends_with("/%s.glb" % w)
			if not got:
				bad.append(w)
		check(bad.is_empty() and Style.coats(l).size() >= 3 and Style.coats(l)[0]["id"] == "base", "%s 的花色和配饰都能换上 %s" % [l, bad])
	await _wardrobe_test()
	for k in ScreenView.NAMES:
		a.kind = k
		await _rest(0.2)

func _path_ok(p: Array[Vector3]) -> bool:
	var nav: Nav = office.room.nav
	for i in p.size() - 2:                     # 最后一小段是贴着椅子站好，不算
		var n := int(p[i].distance_to(p[i + 1]) / 0.05) + 1
		for k in n:
			var q := p[i].lerp(p[i + 1], k / float(n))
			for r in nav.walls + nav.props:
				if r.grow(0.08).has_point(Vector2(q.x, q.z)):
					print("    撞上 ", r, " 在 ", q, " 路线 ", p)
					return false
			for d in nav.desks.values():
				if d[1].has_point(Vector2(q.x, q.z)):
					print("    撞上桌子 ", d, " 在 ", q, " 路线 ", p)
					return false
	return true

func _path_test() -> void:
	for id in office.stations:
		var s: Station = office.stations[id]
		var p: Array[Vector3] = office.room.nav.path(office._spawn(), s.side_point())
		check(p.size() > 2 and _path_ok(p) and office.room.nav.reachable(office._spawn(), s.side_point()), "从门外走到工位 %s 不穿墙、不穿家具" % id)

func _seated(id: String, desk: String, sec := 40.0) -> bool:
	return await _wait(func(): return office.stations.has(desk) and office.stations[desk].occupant == id and office.stations[desk].presence == "here", sec)

func _presence_test(st: Station) -> void:
	check("麻薯" in st._plate.text, "坐着时名牌写着名字")
	var away := {"presence": "away"}
	office.on_employee(fake(0, "cat", "idle", away), false)
	check(st.presence == "leaving" and st._plate.text == "", "下班：先收拾东西，名牌马上变空")
	check(await _wait(func(): return st.occupant == "", 10.0) and st._personal.get_child(0).scale.x < 0.01, "人走了，桌子空出来，私人物品收走")
	check(await _wait(func(): return not office._free.has("e0"), 40.0), "走出门回家")
	office.on_employee(fake(0, "fox", "read"), false)
	check(st.presence == "arriving" and st.animal._box.visible and st._plate.text == "", "回来上班：抱着箱子进门")
	check(await _seated("e0", "A1"), "走到工位坐下")
	check(st.animal.global_position.distance_to(st.to_global(Station.SEAT)) < 0.02 and "麻薯" in st._plate.text, "坐在椅子上，名牌写上名字")
	check(st.animal.kind == "read" and not st.animal._box.visible, "坐下后开始做真实任务")
	await _rest(3.0)
	check(st._personal.get_child(0).scale.x > 0.9, "私人物品摆好")
	office.on_employee(fake(0, "fox", "idle", away), false)
	await _wait(func(): return office._free.has("e0") and office._free["e0"]["home"], 10.0)
	await _rest(2.0)
	var a: Animal = office._free["e0"]["a"]
	office.on_employee(fake(0, "fox", "code"), false)
	check(st.animal == a and st.presence == "arriving", "回家路上被叫回：直接转身回来")
	check(await _seated("e0", "A1"), "又坐回工位")
	office.on_employee(fake(0, "fox", "idle", away), false)
	await _wait(func(): return not office._free.has("e0") and st.occupant == "", 40.0)
	office.on_employee(fake(0, "fox", "code"), false)
	office.on_employee(fake(0, "fox", "idle", away), false)
	check(await _wait(func(): return st.presence == "leaving", 40.0), "进门途中被叫走：坐下后再离开")
	await _wait(func(): return st.occupant == "", 10.0)
	office.on_employee(fake(0, "cat", "idle"), false)
	await _seated("e0", "A1")

## 升为领导：同一只小动物收拾东西，走到领导工位
func _promote_test() -> void:
	var from: Station = office.stations["A1"]
	var to: Station = office.stations["L1"]
	var a: Animal = from.animal
	office.on_employee(fake(0, "cat", "delegate", {"desk": "L1", "role": "lead"}), false)
	check(from.presence == "leaving", "升职：先收拾东西")
	check(await _wait(func(): return to.animal == a, 10.0) and from.occupant == "" and from._plate.text == "", "同一只小动物走向领导工位，原工位空出来")
	check(await _seated("e0", "L1") and "麻薯" in to._plate.text and "领导" in to._plate.text, "在领导工位坐下，名牌写着领导")
	# 又有人升领导：有空着的领导办公室才搬；没有就留在原位，提醒能再盖一间（用户 2026-12-28）
	var sent_l: Array[Dictionary] = []
	var spy_l := func(m): if m["type"] == "sit": sent_l.append(m)
	Link.sent.connect(spy_l)
	var here: Dictionary = office.lead_room_for("e0")
	check(here.get("name", "") != "" and not here.has("spot"), "已经坐在领导办公室里的不用搬：%s" % str(here))
	var keep_rooms: Array = office.rooms
	if office.seating.desk_rooms(true).size() == 1:
		office._on_promoted({"id": "e1", "name": "豆包", "moved": false})
		check(sent_l.is_empty() and "豆包 升为领导了" in office.hud._toast.text and "按 B" in office.hud._toast.text and office.stations.size() == desks().size(), "领导办公室都有人：留在原位，不临时摆大桌，提醒能再盖一间")
	var site: Dictionary = Plan.sites(office.plan, office.rooms).filter(func(s): return s["last"] and Plan.why_not(office.rooms, "leader", s) == "")[0]
	office.on_rooms(office.rooms + [{"id": "tl9", "kind": "leader", "name": "二号领导室", "side": site["side"], "x": site["x"]}])
	await _rest(0.3)
	office._on_promoted({"id": "e1", "name": "豆包", "moved": false})
	var to_spot: Dictionary = sent_l[-1]["desk"] if sent_l else {}
	check(sent_l.size() == 1 and sent_l[0]["id"] == "e1" and to_spot.get("big", false) and String(office.seating.room_at(Vector2(to_spot.get("x", 0.0), to_spot.get("z", 0.0))).get("id", "")) == "tl9" and "搬去二号领导室" in office.hud._toast.text, "有一间空着的领导办公室：搬过去")
	office.on_rooms(keep_rooms)
	await _rest(0.3)
	Link.sent.disconnect(spy_l)
	# 空工位：能选中、挪走、撤掉
	var out: Array[Dictionary] = []
	var rec := func(m): out.append(m)
	Link.sent.connect(rec)
	await _face(from)
	check(office.target == from and "空工位" == office.hud._prompt_row.get_child(0).text, "空工位也能选中")
	_key(KEY_M)
	office.player.global_position = Vector3(-1.5, 0, 2.2)
	_aim(Vector3(-1.25, 0, 0.25))
	await _rest(0.1)
	_click(_mid())
	check(not out.is_empty() and out[-1]["type"] == "desk_move" and out[-1]["desk"] == "A1", "空工位能挪" + office.placer.reason)
	await _face(from)
	_key(KEY_X)
	check(out[-1] == {"type": "desk_remove", "desk": "A1"}, "空工位能撤掉")
	office.on_desks(desks().filter(func(d): return d["id"] != "A1"), false)
	check(not office.stations.has("A1") and not office.room.nav.desks.has("A1"), "撤掉后地方空出来")
	Link.sent.disconnect(rec)

func _helper_test() -> void:
	office.player.global_position = Vector3(1.4, 0, 2.6)
	var t := Time.get_ticks_msec()
	office.on_helper(helper("h1", "write").merged({"lead": "e0"}, true), false)
	var st: Station = office._at("h1")
	check(st != null and st.temp and st.presence == "arriving", "没有空的小桌时，给临时帮手支一张桌子（找位置用了 %d 毫秒）" % (Time.get_ticks_msec() - t))
	if st == null:
		return
	var id := st.id
	office.on_helper(helper("h1", "done").merged({"lead": "e0"}, true), false)
	check(await _seated("h1", id), "干得太快也会走进来坐下")
	check(st.shown["kind"] == "write", "先看到 ta 在写")
	await _rest(2.5)
	check(st.shown["kind"] == "done" and office.stations.has(id), "再看到交付的成果")
	check(await _wait(func(): return not office.helpers.has("h1"), 40.0) and not office.stations.has(id), "做完后回家，桌子收走")
	office.on_desks(desks(), false)
	office.on_helper(helper("h2", "write").merged({"lead": "e0"}, true), false)
	check(office._at("h2") == office.stations["A1"], "有空的小桌就直接坐")
	office.on_helper(helper("h2", "done").merged({"lead": "e0"}, true), false)
	await _wait(func(): return not office.helpers.has("h2"), 60.0)
	check(office.stations.has("A1") and office.stations["A1"].occupant == "", "走后桌子还在")

## 中文输入法会吞掉第一个字母的"松开"：打完字离开后，人不能自己走
func _walk_test() -> void:
	var p: Player = office.player
	var press := func(k: Key, down: bool):
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
	var walked := func(sec: float):
		var at := p.global_position
		await _rest(sec)
		return Vector2(p.global_position.x - at.x, p.global_position.z - at.z)
	office.open(office._at("e0"))
	await _rest(0.2)
	press.call(KEY_S, true)
	await _rest(0.2)
	office.hud.close()
	p.global_position = Vector3(3.25, 0, 5.0)
	p.rotation.y = 0.0
	check((await walked.call(0.6)).length() < 0.02, "打字时按下、没收到松开的键，离开后不会让人自己走")
	press.call(KEY_W, true)
	var d: Vector2 = await walked.call(0.6)
	check(d.y < -0.4, "这时按 W 照样往前走")
	press.call(KEY_W, false)
	await _rest(0.5)
	check((await walked.call(0.3)).length() < 0.02, "松开就停")
	press.call(KEY_S, false)

func _ask_test() -> void:
	var got := []
	var rec := func(id, how): got.append([id, how])
	office.hud.answer.connect(rec)
	office.hud.asks.add(ASK)
	office.hud.asks.add(ASK.merged({"id": "q2", "always": ""}, true))
	check(not office.hud.asks.visible and office.hud.asks.tag.visible, "有人举手不弹卡片，只在右上角留个小条")
	_key(KEY_H)
	_key(KEY_1)
	check(office.hud.asks.visible and got.is_empty(), "卡片刚弹出时按键不算数，免得误批")
	await _rest(0.8)
	_key(KEY_1)
	check(got == [["q1", "once"]], "按 1 这次允许")
	office.hud.asks.done("q1")
	await _rest(0.8)
	_key(KEY_2)
	check(got.size() == 1, "只能单次批准的事，2 不起作用")
	_key(KEY_3)
	check(got[-1] == ["q2", "no"], "按 3 不行")
	office.hud.asks.done("q2")
	check(not office.hud.asks.visible, "答复完卡片收起")
	# 先放着：能收起来，离开对话也会收起来
	var c: AskCard = office.hud.asks
	c.add(ASK)
	c.add(ASK.merged({"id": "q3", "who": "e1", "name": "豆包", "auto": false}, true))
	var shown := c.visible
	_key(KEY_ESCAPE)
	check(not c.visible and c.tag.visible and "麻薯" in c._tag_text.text and "2 件" in c._tag_text.text and office.hud.mood.visible != shown, "请示卡收在右上角（开着时 Esc 先收起来，收着时 Esc 打开设置）：" + c._tag_text.text)
	if office.hud.mood.visible:
		_key(KEY_ESCAPE)
	var n0 := got.size()
	await _rest(0.8)
	_key(KEY_1)
	check(got.size() == n0, "收起来以后按 1 不算答复")
	_key(KEY_H)
	check(c.visible and not c.tag.visible, "按 H 再打开")
	office.open(office._at("e1"))
	check(c.visible and "豆包" in c._title.text and not c._btns[3].visible, "细看谁就先放谁的那张；不好收回的事没有“改成自动”")
	office.hud.close()
	check(not c.visible and c.tag.visible, "离开对话，卡片跟着收起来")
	office.open(office._at("e0"))
	await _rest(0.8)
	check(c.visible and "麻薯" in c._title.text and c._btns[3].visible, "回来细看又打开")
	_click(c._btns[3].get_global_rect().get_center())
	await _rest(0.1)
	check(got[-1] == ["q1", "auto"], "第 4 个：改成自动")
	office.hud.close()
	c.clear()
	office.open(office._at("e1"))
	c.add(ASK)
	check(not c.visible and c.tag.visible, "和豆包说话时，麻薯举手不打开，只留小条")
	c.add(ASK.merged({"id": "q4", "who": "e1", "name": "豆包"}, true))
	check(c.visible and "豆包" in c._title.text, "正和谁说话，谁举手就直接打开")
	office.hud.close()
	c.clear()
	office.open(office._at("e0"))
	# 请示方式随时能换；在忙、在等答复时输入框说明会怎样
	var sent := []
	var spy := func(m): sent.append(m)
	Link.sent.connect(spy)
	office.on_employee(fake(0, "cat", "waiting", {"status": "waiting", "auto": false}), false)
	check("告诉 ta" in office.hud._entry.placeholder_text and "每次" in office.hud._auto.text, "等答复时，输入框写着可以告诉 ta 怎么做")
	_click(office.hud._auto.get_global_rect().get_center())
	await _rest(0.1)
	check(sent.any(func(m): return m["type"] == "auto" and m["id"] == "e0" and m["on"]), "点一下改成自动")
	office.on_employee(fake(0, "cat", "code", {"auto": true, "next": "再加个标题"}), false)
	check("自动" in office.hud._auto.text and "在忙" in office.hud._entry.placeholder_text and "再加个标题" in office.hud._task.text, "在忙时能排下一句，排着的看得见")
	Link.sent.disconnect(spy)
	office.hud.close()
	c.clear()
	check(not c.visible and not c.tag.visible, "都答复完，小条也没了")
	office.hud.answer.disconnect(rec)

func _screen_test(st: Station) -> void:
	await _rest(2.0)
	# 模型一瞬间就画完：画图过程和成果都要看得到
	office.on_employee(fake(0, "cat", "draw"), false)
	office.on_employee(fake(0, "cat", "done"), false)
	office.on_works("e0", [cat(TASKS["done"][0])])
	await _rest(0.4)
	check(st.shown["kind"] == "draw" and st._screens[0].live_art != null, "没写完的 SVG 也能边画边显示")
	st.watched = false
	office.player.global_position = st.to_global(Vector3(0, 0, 5))
	await _rest(0.8)
	check(not st._screens[0].detail, "远看只画个大概")
	check(st.shown["kind"] == "draw", "再快的任务，过程也至少停留一会儿")
	await _rest(1.0)
	office.player.global_position = st.to_global(Vector3(0.5, 0, 1.3))
	await _rest(0.1)
	check(st._screens[0].detail, "走近后显示细节")
	check(st.shown["kind"] == "done" and await _loaded(st, "小猫.svg"), "交付后屏幕显示画好的图")
	var e := fake(0, "cat", "done")
	e.merge({"status": "idle", "kind": "idle", "task": "", "label": ""}, true)
	office.on_employee(e, false)
	await _rest(2.0)
	check(st.shown["kind"] == "idle" and await _loaded(st, "小猫.svg"), "空闲时继续挂着上次的成果")
	check(Art.from_svg("<svg><rect") == null and Art.from_svg("乱写的") == null, "坏掉的图不会出错")

## 主屏上真的放着这样东西，而且图读好了
func _loaded(st: Station, n: String) -> bool:
	return await _wait(func(): return st.showing() >= 0 and st.works[st.showing()]["name"] == n and Works.ready(st.works[st.showing()], st.page, ScreenView.PX) and not st._screens[0].wants, 5.0)

## 成果：等任务时自动轮换；走近能翻；面板里有缩略图、能放大
func _works_test(st: Station) -> void:
	var hud: Hud = office.hud
	var list := many()
	office.on_works("e0", [])
	await _rest(0.5)
	check(st.showing() == -1, "什么都没做过时，照常显示空闲")
	office.player.global_position = st.to_global(Vector3(0, 0, 5))
	office.on_works("e0", list)
	check(await _loaded(st, "小猫.svg"), "请回来还没派活，屏幕上就是以前的图")
	check(await _wait(func(): return st.showing() == 1, 12.0) and await _wait(func(): return st.showing() == 2, 12.0) and await _wait(func(): return st.showing() == 0, 12.0), "远看时自动轮换图片，不放代码")
	await _face(st)
	check("翻看成果（6）" in _words(office.hud._prompt_row), "走近后提示能翻")
	var pr: PanelContainer = office.hud._prompt
	office.hud.prompt("一个名字很长的员工", [["E", "细看"], ["← →", "翻看成果（60）"], ["双击", "打开文件"], ["M", "挪工位"], ["G", "下班"], ["F3", "换形象"], ["X", "再多一项看看会不会超出"], ["Y", "还有一项"]])
	await get_tree().process_frame
	await get_tree().process_frame
	var vw := get_viewport().get_visible_rect().size.x
	check(pr.get_global_rect().position.x >= 0.0 and pr.get_global_rect().end.x <= vw and absf(pr.get_global_rect().get_center().x - vw / 2.0) < 4.0, "提示在屏幕正中，不超出（%d–%d / %d）" % [pr.get_global_rect().position.x, pr.get_global_rect().end.x, vw])
	office.set_process(false)                      # 别让准星对着的东西把提示改回去
	office.hud.prompt("一个名字很长的员工", Array(range(14)).map(func(n): return ["F%d" % n, "很长的一项说明第 %d 项" % n]))
	await _rest(0.2)
	office.set_process(true)
	check(pr.get_global_rect().position.x >= 0.0 and pr.get_global_rect().end.x <= vw and pr.size.y > 60, "再长就折成几行（%d 高）" % pr.size.y)
	office.hud.prompt("", [])
	_key(KEY_LEFT)
	check(st.showing() == 5 and st.pinned, "左键往前翻，头尾相接")
	_key(KEY_LEFT)
	_key(KEY_LEFT)
	check(st.showing() == 3 and Works.total(list[3]) > 1, "长文档分成几页")
	_key(KEY_DOWN)
	check(st.page == 1 and st.showing() == 3, "下键翻到第 2 页")
	while st.showing() == 3:
		_key(KEY_DOWN)
	check(st.showing() == 4 and st.page == 0, "翻到底就换下一样")
	await _rest(11.0)
	check(st.showing() == 4, "人在旁边时不会自己换走")
	office.player.global_position = st.to_global(Vector3(0, 0, 5))
	await _rest(5.0)
	check(not st.pinned and st.showing() == 0, "走开后恢复自动")
	# 开工：回到现场；没有实时内容的间隙放成果
	await _face(st)
	_key(KEY_RIGHT)
	office.on_employee(fake(0, "cat", "code"), false)
	await _rest(2.0)
	check(st.showing() == -1 and not st.pinned, "开始干活，屏幕回到现场")
	office.on_employee(fake(0, "cat", "search"), false)
	await _rest(2.0)
	check(st.showing() >= 0, "查资料这种没画面的时候，继续放做过的东西")
	office.on_employee(fake(0, "cat", "waiting"), false)
	await _rest(2.0)
	check(st.showing() == -1, "举手时不被图片盖住")
	# 只交了文字：先放汇报
	office.on_employee(fake(0, "cat", "poem"), false)
	await _rest(2.0)
	check(st.showing() == -1, "这次只交了文字，先放汇报")
	# 面板
	_key(KEY_E)
	await _rest(0.3)
	check(hud.is_open() and hud._tiles.get_child_count() == 7 and hud._screen.w.is_empty(), "面板里有一排缩略图，第一张是现场")
	_click(hud._next.get_global_rect().get_center())
	await _rest(0.2)
	check(hud._screen.w.get("name") == "小猫.svg" and "1 / 6" in hud._info.text, "点箭头翻到第一样")
	_key(KEY_RIGHT)
	await _rest(0.2)
	check(st.showing() == 1, "输入框空着时方向键也能翻")
	hud._entry.text = "写到一半"
	_key(KEY_RIGHT)
	check(st.showing() == 1, "正在打字时方向键留给输入框")
	hud._entry.text = ""
	_click(hud._tiles.get_child(3).get_global_rect().get_center())
	await _rest(0.2)
	check(st.showing() == 2, "点缩略图直接跳过去")
	_click(hud._screen.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	check(st.showing() == 3, "滚轮翻页")
	_click(hud._screen.get_global_rect().get_center())
	await _rest(0.5)
	check(hud._zoom.visible and hud._big.w.get("name") == "小结.md", "点一下铺满窗口")
	_key(KEY_ESCAPE)
	check(not hud._zoom.visible and hud.is_open(), "Esc 先退出大图")
	_click(hud._tiles.get_child(0).get_global_rect().get_center())        # 第一格是“现在的屏幕”
	await _rest(0.2)
	_click(hud._screen.get_global_rect().get_center())
	await _rest(0.5)
	check(st.showing() < 0 and hud._zoom.visible and hud._big.now == st.texture(), "“现在的屏幕”点一下也铺满窗口（用户 2026-12-29）")
	_key(KEY_ESCAPE)
	_click(hud._tiles.get_child(4).get_global_rect().get_center())
	await _rest(0.2)
	office.on_works("e0", [work("新图.svg", CAT, "image")] + list)
	await _rest(0.2)
	check(st.works[st.showing()]["name"] == "小结.md" and hud._tiles.get_child_count() == 8, "来了新东西，正在看的不会跳走")
	_key(KEY_ESCAPE)
	check(not hud.is_open(), "再按一下关面板")
	# 后台拍的图：PDF 两页并排
	var img := Image.create(70, 100, false, Image.FORMAT_RGB8)
	var png := OS.get_temp_dir().path_join("agent_office_test_p.png")
	img.save_png(png)
	var pdf := work("论文.pdf", "x", "pdf", "", {"shot": true})
	office.on_works("e0", [pdf])
	_key(KEY_RIGHT)
	Works._shot(pdf)
	Works.got({"file": pdf["file"], "total": 5, "pages": {"0": png, "1": png, "2": png, "3": png}})
	check(await _wait(func(): return Works.spread(pdf), 3.0) and Works.total(pdf) == 5, "竖版 PDF 两页并排")
	st.turn_to(0)
	_key(KEY_DOWN)
	check(st.page == 2, "一次翻两页")
	Works.got({"file": pdf["file"], "total": 0, "pages": {}})
	check(Works.ready(pdf, 0, 1024) and not Works.waiting(pdf, 0, 1024), "打不开的文件不会一直转圈")
	office.on_works("e0", [])
	office.on_employee(fake(0, "cat", "idle"), false)

## 摸头、给糖、请咖啡；没活时去娱乐间，有活或老板来找就回来
## 每个形象、每个动作都演一遍，量手臂的顶点有没有扎进脑袋
func _arms_test() -> void:
	var worst := 0.0
	var where_ := ""
	for id in Mats.list("res://data/looks"):
		var a := Animal.new()
		add_child(a)
		a.setup(id)
		a.set_process(false)
		var skull := Skull.of(a._skull_id, a._parts["head"])
		var pts := {}
		for p in ["arm_L", "arm_R"]:
			var v: PackedVector3Array = (a._parts[p] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			pts[p] = []
			for i in range(0, v.size(), maxi(1, v.size() / 70)):
				if v[i].y < -0.06:
					pts[p].append(v[i])
		for act in ["stand", "code", "read", "search", "think", "run", "waiting", "done", "error", "idle", "+coffee", "+pong", "+game", "+nap", "+phone", "+chat", "+chat2", "-pet", "-candy", "-coffee", "-full"]:
			a._t = 0.0
			a.mode = Animal.Mode.SEATED
			a.standing = act in ["stand", "+coffee", "+pong", "+chat2"]
			a.kind = "idle" if act[0] in "+-" or act == "stand" else act
			a.play = act.substr(1).trim_suffix("2") if act[0] == "+" else ""
			a.react = act.substr(1) if act[0] == "-" else ""
			a._react_left = 4.0
			var deep := 0.0
			for f in 200:
				a._t += 1.0 / 30.0
				a._react_left = 4.0
				a.swing = maxf(0.0, sin(a._t * 5.0))
				a.talking = f > 100
				a._pose(1.0 / 30.0)
				if f % 4 == 0 and f > 12:
					var to: Transform3D = (a._parts["head"] as Node3D).transform.affine_inverse()
					for p in pts:
						var t: Transform3D = to * (a._parts[p] as Node3D).transform
						for v in pts[p]:
							deep = maxf(deep, -skull.gap(t * v))
			if _o.has("arms"):
				print("    %s %s：%.1f 厘米" % [id, act, deep * 100])
			if deep > worst:
				worst = deep
				where_ = id + " " + act
		a.queue_free()
	check(worst < 0.012, "所有形象的所有动作，手都不扎进脑袋（最深 %.1f 厘米，%s）" % [worst * 100, where_])

func _fun_test(st: Station) -> void:
	var lo: Lounge = office.lounge
	var a: Animal = st.animal
	var nav: Nav = office.room.nav
	for s in lo.spots:
		var to: Vector3 = lo._door(s)
		check(nav.reachable(st.side_point(), to) and _path_ok(nav.path(st.side_point(), to)), "从工位能走到 %s（%.1f, %.1f），不穿墙不穿家具" % [s["act"], s["x"], s["z"]])
	office.on_employee(fake(0, "cat", "done"), false)
	await _rest(0.3)
	check(not lo._free_to_go(st) and not lo.send("e0"), "交付了（头上打勾）的不离开座位，等老板看过")
	office.on_employee(fake(0, "cat", "idle"), false)
	await _rest(0.3)
	for i in 40:                                    # 屏幕上“交付了”要停留一会儿才换
		if lo._free_to_go(st):
			break
		await _rest(0.25)
	check(lo._free_to_go(st), "看过、变回空闲以后才能走：%s" % str([st.presence, st.out, st.watched, st._queue.size(), st.data.get("status")]))
	office.on_employee(fake(0, "cat", "code"), false)
	await _rest(2.0)
	office.player.global_position = st.to_global(Vector3(0.75, 0, 1.1))
	_aim(a.head_top() - Vector3(0, 0.1, 0))
	await _rest(0.2)
	check(office.buddy == a and office.hud._buddy.visible, "看着小动物时提示能逗 ta")
	var hand: Hand = office.player.hand
	_key(KEY_F)
	check(await _wait(func(): return a.react in ["pet", "candy", "coffee"], 1.5) and hand.visible and a.react == hand._last, "按 F 随机逗一下，ta 有反应")
	await _wait(func(): return a.react == "" and not hand.busy, 8.0)
	var got := {}
	for i in 60:
		var w := hand.pick(a)
		if w == hand._last:
			check(false, "和上次不一样")
		got[w] = true
		hand._last = w
	a.play = "nap"
	check(got.size() == 3 and hand.pick(a) == "pet", "三种都会轮到，打盹的只摸头")
	a.play = ""
	hand.go("pet", a)
	check(await _wait(func(): return a.react == "pet", 1.0), "摸头")
	await _rest(0.4)
	var off := hand.global_position.distance_to(a.head_top() - Vector3(0, Hand.HEAD, 0)) - Hand.HEAD
	check(off > 0.02 and off < 0.06 and hand.global_position.distance_to(a.head_top()) < 0.24, "手贴着头顶（离脑袋表面 %.3f 米）" % off)
	check(a._parts["lids"].visible, "ta 眯起眼睛")
	check(st.shown["kind"] == "code" and st.out == false, "干活时摸头不影响工作")
	check(await _wait(func(): return a.react == "" and not office.player.hand.busy, 4.0), "摸完恢复原样")
	hand.go("candy", a)
	check(await _wait(func(): return a._held.has("lollipop"), 1.5) and not a._words.visible, "给糖：糖到了 ta 手里，不说话")
	check(await _wait(func(): return a.react == "" and not a._held.has("lollipop"), 7.0), "糖吃完了")
	for i in 3:
		a.treat("candy")
	check(a.react == "full" and not a._words.visible, "糖给多了吃不下，也不说话，只冒符号")
	await _wait(func(): return a.react == "", 6.0)
	hand.go("coffee", a)
	check(await _wait(func(): return a.boost > 0.0 and a._held.has("mug"), 1.5) and not a._words.visible, "请喝咖啡：动作变快，不说话")
	# 去娱乐间
	check(not lo.send("e0"), "有活的时候不会溜走")
	office.on_employee(fake(0, "cat", "idle"), false)
	await _rest(2.5)
	var plate := st._plate.text
	check(lo.send("e0", "game") and st.out, "没活时离开工位")
	check(await _wait(func(): return lo.where("e0") == "there" and a.play == "game", 40.0) and a.global_position.distance_to(lo._pos(lo._out["e0"]["spot"])) < 0.05, "走到沙发坐下打游戏")
	await _rest(0.3)
	check(office.room.tv._v.on and a._held.has("gamepad") and st._plate.text == plate, "电视亮着，手里有手柄，工位还留着名字")
	lo.send("e1", "pong")
	check(not lo.is_out("e1"), "同事在忙，叫不动")
	for i in [1, 2]:
		office.on_employee(fake(i, office.looks[i], "idle"), false)
	await _rest(3.0)
	lo.send("e1", "pong")
	lo.send("e2", "pong")
	check(await _wait(func(): return lo.where("e1") == "there" and lo.where("e2") == "there", 40.0), "两只一起打乒乓球")
	await _rest(2.0)
	var ball: Node3D = lo._tables["lounge"]["ball"]
	var b := ball.global_position
	check(ball.visible and b.y > 0.45 and b.y < 1.0 and absf(b.x - 9.5) < 1.2 and office._at("e1").animal.play == "pong", "球在桌上来回")
	check(lo._pick("pong").is_empty(), "位置满了不会再挤")
	_o_desk(st)
	office.on_works("e0", many())
	await _face(st)
	check(office.target == st, "人不在，工位也能看")
	_key(KEY_E)
	check(office.hud.is_open() and lo.where("e0") == "there", "在工位按 E：面板打开，ta 接着玩，不叫回来")
	_key(KEY_RIGHT)
	_key(KEY_ESCAPE)
	await _rest(0.2)
	check(lo.where("e0") == "there", "翻成果也不叫 ta 回来")
	_key(KEY_R)
	check(lo.where("e0") == "back", "按 R：ta 往回跑")
	office.on_employee(fake(0, "cat", "code"), false)
	check(await _wait(func(): return not st.out, 25.0) and a.global_position.distance_to(st.to_global(Station.SEAT)) < 0.02 and a.play == "" and a._held.is_empty(), "跑回来坐好，手里东西放下了")
	check(await _wait(func(): return st.shown["kind"] == "code" and a.kind == "code", 4.0), "接着干活")
	office.on_employee(fake(1, office.looks[1], "code"), false)
	check(await _wait(func(): return not office._at("e1").out, 25.0), "来了新任务，自己跑回来")
	office.on_employee(fake(2, office.looks[2], "idle", {"presence": "away"}), false)
	check(await _wait(func(): return office.stations["A3"].occupant == "", 40.0), "在娱乐间被叫下班：先回工位收拾东西")
	office.on_employee(fake(2, office.looks[2], "code"), false)
	await _seated("e2", "A3")
	office.on_works("e0", [])
	office.on_employee(fake(0, "cat", "idle"), false)
	await _rest(2.0)
	await _idle_test(st, lo)

## 闲着的时候：玩手机、串门闲聊、出门、换地方
func _idle_test(st: Station, lo: Lounge) -> void:
	var a := st.animal
	office.player.global_position = Vector3(3, 0, 2.6)
	lo.phone("e0", 99.0)
	await _rest(0.4)
	check(a.play == "phone" and a._held.has("phone") and not st.out, "在工位上玩手机")
	office.on_employee(fake(0, "cat", "code"), false)
	check(await _wait(func(): return a.play == "" and a._held.is_empty() and a.kind == "code", 4.0), "来活了，放下手机干活")
	check(not lo.visit("e0"), "有活的时候不串门")
	for i in [0, 1]:
		office.on_employee(fake(i, office.looks[i], "idle"), false)
	await _rest(2.5)
	var h: Station = office._at("e1")
	lo.phone("e1", 99.0)
	check(lo.visit("e0", "e1") and st.out, "去同事那里串门")
	check(await _wait(func(): return lo._chats.has("e0"), 25.0) and h.animal.play == "chat" and not h.animal._held.has("phone") and a.play == "chat", "到了就聊起来，同事放下手机")
	var said := {}
	await _wait(func():
		for x: Animal in [a, h.animal]:
			if x.talking and x._voice.stream:
				said.get_or_add(x.look_id, {})[x._voice.stream] = true
			if x._words.visible:
				said["有字"] = {}
		return said.size() >= 2 and said.values().all(func(v): return v.size() >= 3), 14.0)
	var to := (a.global_position - h.animal.global_position)
	check(said.size() == 2 and not said.has("有字") and not (a.talking and h.animal.talking) and absf(wrapf(h.animal.rotation.y - atan2(to.x, to.z), -PI, PI)) < 0.6, "面对面轮流叽咕叽呱，没有台词（%s）" % " / ".join(said.keys().map(func(k): return "%s 用了 %d 种音节" % [k, said[k].size()])))
	lo._chats["e0"]["turns"] = 1
	check(await _wait(func(): return not lo._chats.has("e0"), 14.0) and h.animal.play == "" and lo.where("e0") in ["back", "going"], "聊完了各忙各的")
	lo.recall("e0")
	await _wait(func(): return not st.out, 30.0)
	check(await _wait(func(): return absf(h._turn) < 0.01, 3.0), "椅子转回来")
	lo.visit("e0", "e1")
	await _wait(func(): return lo._chats.has("e0"), 25.0)
	office.on_employee(fake(1, office.looks[1], "code"), false)
	check(await _wait(func(): return lo.where("e0") == "back" and h.animal.play == "" and h.animal.kind == "code", 4.0), "聊到一半同事来活了，串门的自己回去")
	check(await _wait(func(): return not st.out and a.play == "", 25.0), "回到自己工位坐好")
	office.on_employee(fake(1, office.looks[1], "done", {"status": "done"}), false)
	await _rest(0.3)
	check(not lo.visit("e0", "e1") and not st.out, "刚交付、成果还挂在屏幕上的同事，不去找 ta 聊")
	office.on_employee(fake(1, office.looks[1], "code"), false)          # 还原：后面几项要 ta 在忙
	await _rest(0.3)
	# 从站着的位置换到别处，要真的走过去
	lo.send("e0", "coffee")
	await _wait(func(): return lo.where("e0") == "there", 40.0)
	var old: Dictionary = lo._out["e0"]["spot"]
	for i in 40:
		if lo._out["e0"]["spot"] != old or lo.where("e0") == "back":
			break
		seed(i)
		lo._next("e0")
	if lo.where("e0") == "back":
		await _wait(func(): return not st.out, 30.0)
		lo.send("e0", "coffee")
		await _wait(func(): return lo.where("e0") == "there", 40.0)
		old = lo._out["e0"]["spot"]
		var s := lo._pick("game")
		old["who"] = ""
		s["who"] = "e0"
		lo._out["e0"].merge({"spot": s, "state": "going"}, true)
		lo._get_up("e0", old)
	var from := a.global_position
	await _wait(func(): return lo.where("e0") == "there", 40.0)
	check(await _wait(func(): return a.global_position.distance_to(lo._pos(lo._out["e0"]["spot"])) < 0.05, 2.0) and a.global_position.distance_to(from) > 0.5, "换地方时真的走过去了")
	lo.recall("e0")
	await _wait(func(): return not st.out, 30.0)
	# 自己安排
	var did := {}
	lo.auto = true
	for i in 40:
		lo._desk["e0"] = {"stay": 100.0, "act": "", "left": 0.0}
		await get_tree().process_frame
		did[lo.doing("e0")] = true
		if st.out:
			check(false, "还坐得住就不该出门")
		lo._stop("e0")
	check(did.has("phone"), "闲下来会自己玩手机")
	lo._desk["e0"] = {"stay": 0.0, "act": "", "left": 0.0}
	check(await _wait(func(): return st.out, 3.0), "坐久了自己会出门玩")
	lo.auto = false
	lo.recall("e0")
	await _wait(func(): return not st.out, 30.0)

func _o_desk(st: Station) -> void:
	# 人在外面时挪桌子，不会把人瞬移回来
	var ds := desks()
	ds[0]["x"] += 0.1
	office.on_desks(ds, false)
	check(st.out and st.animal.play == "game", "人在外面时挪桌子，人不受影响")
	office.on_desks(desks(), false)

func _move(rel: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = get_viewport().get_visible_rect().size / 2      # 锁定时事件就在正中
	m.global_position = m.position
	m.relative = rel
	get_viewport().push_input(m, true)

func _click(at: Vector2, btn := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = btn
		b.pressed = down
		b.position = at
		b.global_position = at
		get_viewport().push_input(b, true)

## 一排提示里的所有字（按键和说明包在小盒子里）
func _words(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(c): return c.text)

func _key(k: Key, shift := false, ctrl := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		e.pressed = down
		get_viewport().push_input(e, true)

func _mid() -> Vector2:
	return get_viewport().get_visible_rect().size / 2

func _aim(p: Vector3) -> void:
	var d: Vector3 = p - office.player.cam.global_position
	office.player.rotation.y = atan2(-d.x, -d.z)
	office.player.cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

func _face(st: Station) -> void:
	office.player.global_position = st.to_global(Vector3(0.1, 0, 1.5))
	office.player.rotation.y = st.rotation.y
	office.player.cam.rotation.x = -0.3
	await _wait(func(): return office.target == st, 1.0)

## 关掉对话再打开（几分钟内）：放大没放大、往上翻到哪，都和关掉时一样（用户 2026-12-29）
func _view_keep_test() -> void:
	var hud: Hud = office.hud
	var st: Station = office._at("e0")
	var d := md_log()
	for i in 60:
		d["log"].append({"t": 1798300100000.0 + i * 1000.0, "kind": "task", "label": "第 %d 句：说点什么让对话变长" % i, "detail": ""})
	hud.close()
	office.open(st)
	await _rest(0.2)
	hud.set_detail(d)
	hud.set_wide(true)
	await _rest(0.3)
	var bar := hud._log.get_v_scroll_bar()
	bar.value = bar.max_value * 0.3
	await _rest(0.1)
	var keep := bar.value
	hud.close()
	await _rest(0.2)
	office.open(st)
	await _rest(0.2)
	hud.set_detail(d)
	await _rest(0.3)
	check(hud.wide and keep > 0.0 and absf(hud._log.get_v_scroll_bar().value - keep) < 40.0, "关掉再打开：对话还是放大的，停在刚才翻到的地方（%d → %d）" % [keep, hud._log.get_v_scroll_bar().value])
	hud._views.clear()
	hud.close()
	await _rest(0.2)
	office.open(st)                                   # 后面的测试接着用开着的面板
	hud.set_wide(false)
	await _rest(0.2)

## 对话记录：过程折起来，Markdown、表格、公式按格式显示
func _md_test() -> void:
	var hud: Hud = office.hud
	var asked := []
	var spy := func(m): if m["type"] == "math": asked.append(m)
	Link.sent.connect(spy)
	hud.show_steps = false
	hud.set_detail(md_log())
	var txt := hud._log.get_parsed_text()
	check("你" in txt and "结论" in txt and not "## " in txt and not "**基态" in txt and "• 第一步" in txt and "0.44" in txt and "print(k ** 2)" in txt, "标题、粗体、列表、表格、代码块按格式显示")
	check(not "import numpy" in txt and not "python scan.py" in txt and "看了 1 处" in txt and "运行了 1 条命令" in txt, "过程折成一行：" + txt.substr(txt.find("（"), 30))
	check(txt.count("能量本征值") == 1, "交付的内容和最后那段话一样，不重复显示")
	check(asked.size() == 3 and asked.any(func(m): return m["display"]) and "$E_n" in txt, "公式请后台排版，排好之前先显示原文（%d 条）" % asked.size())
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"20\" viewBox=\"0 0 40 20\"><rect x=\"2\" y=\"2\" width=\"36\" height=\"16\" fill=\"#ffffff\"/></svg>"
	for m in asked:
		hud.got_math({"key": m["key"], "ok": true, "svg": svg, "w": 40, "h": 20, "down": 5})
	await _rest(0.4)
	txt = hud._log.get_parsed_text()
	check(not "$E_n" in txt and not "\\frac" in txt, "排好的公式换成图")
	hud.got_math({"key": Md.key("\\bad{", false), "ok": false})
	hud._steps.button_pressed = true
	await get_tree().process_frame
	txt = hud._log.get_parsed_text()
	check(hud.show_steps and "import numpy" in txt and "python scan.py" in txt and hud._steps.text == "隐藏过程", "点“显示过程”能看到每一步和命令输出")
	hud._steps.button_pressed = false
	Link.sent.disconnect(spy)
	var entry_y := hud._entry.get_global_rect().position.y
	hud.refresh(fake(0, "cat", "code", {"next": "\n".join(range(40).map(func(n): return "第 %d 句排着的话，写得比较长一点，看看会不会把输入框挤下去" % n))}))
	await _rest(0.2)
	check(hud._task_box.size.y < 130 and absf(hud._entry.get_global_rect().position.y - entry_y) < 140 and hud._entry.get_global_rect().end.y <= hud.get_viewport().get_visible_rect().size.y, "排着的话再多，任务栏最多 4 行高，输入框还在（%d）" % hud._task_box.size.y)
	await _link_test()

## 对话里的文件链接：在做过的东西里就显示在左边；不在就请后台找；网址、文件名做成能点的（用户 2026-12-28）
func _link_test() -> void:
	var hud: Hud = office.hud
	var at := 1798300000000.0
	var mk := func(f: String, more := {}) -> Dictionary: return {"file": f, "name": f.get_file(), "kind": "pdf" if f.ends_with(".pdf") else "image", "task": "", "at": at, "shot": false}.merged(more, true)
	var list: Array = [mk.call("C:/tmp/ws/design/shots6/sheet.png"), mk.call("C:/tmp/ws/design/shots5/sheet.png"), mk.call("C:/tmp/ws/sheet2.png"), mk.call("C:/tmp/ws/远程/home/me/p/fig.pdf", {"far": "/home/me/p/fig.pdf"})]
	check(Hud.find_work(list, "design\\shots6\\sheet.png") == 0 and Hud.find_work(list, "design/shots5/sheet.png") == 1 and Hud.find_work(list, "./sheet2.png") == 2, "相对路径对得上清单上的文件")
	check(Hud.find_work(list, "sheet.png") == 0 and Hud.find_work(list, "other/sheet.png") == -1 and Hud.find_work(list, "/c/tmp/ws/sheet2.png") == 2 and Hud.find_work(list, "C:\\tmp\\ws\\sheet2.png") == 2, "只写文件名挑最新的同名；路径不对不乱认；Git Bash、Windows 写法都认")
	check(Hud.find_work(list, "/home/me/p/fig.pdf") == 3 and Hud.find_work(list, "p/fig.pdf") == 3 and Hud.find_work(list, "") == -1, "远程的按那边的路径也认")
	check(Md.is_file("design\\shots6\\sheet.png") and Md.is_file("E:/x/a.PDF") and Md.is_file("report.md") and not Md.is_file("Plan.expand") and not Md.is_file("a b.png") and not Md.is_file("x.png/"), "哪些行内代码算文件名")
	var rtl := RichTextLabel.new()
	rtl.position = Vector2(40, 40)
	rtl.size = Vector2(900, 160)
	rtl.z_index = 100
	hud.add_child(rtl)
	Md.style(rtl)
	Md.render(rtl, "`design/shots6/sheet.png` 是图。普通的 `Plan.expand` 不算。\n[报告](C:/tmp/ws/r.pdf)\nout/fig.png 也是\nhttps://example.com/a")
	var hits: Array[String] = []
	rtl.meta_clicked.connect(func(m): hits.append(String(m)))
	await _rest(0.1)
	var line_h: float = rtl.get_content_height() / 4.0
	for y in 4:
		_click(rtl.global_position + Vector2(12, line_h * (y + 0.5)))
		await get_tree().process_frame
	check(hits == ["design/shots6/sheet.png", "C:/tmp/ws/r.pdf", "out/fig.png", "https://example.com/a"] and "Plan.expand" in rtl.get_parsed_text(), "对话里的文件名、[文字](链接)、带路径的文件、网址都点得开：%s" % str(hits))
	# 中文文件名（2026-12-30）：不带反引号、不带文件夹的也点得开；文件夹名是中文的也行；英文的 Node.js、一整句话以 .png 结尾的不算
	rtl.clear()
	hits.clear()
	Md.render(rtl, "宣传片_横屏_占位预览.mp4\nD:\\项目\\图表\\结果图.png 在这里\n用 Node.js 跑一下\n我把结论写成了一句很长很长很长很长很长很长很长很长很长的话.png")
	await _rest(0.1)
	line_h = rtl.get_content_height() / 4.0
	for y in 4:
		_click(rtl.global_position + Vector2(12, line_h * (y + 0.5)))
		await get_tree().process_frame
	check(hits == ["宣传片_横屏_占位预览.mp4", "D:\\项目\\图表\\结果图.png"], "中文文件名不带反引号也点得开，Node.js、整句话不算：%s" % str(hits))
	rtl.queue_free()
	var sent: Array[Dictionary] = []
	var spy := func(m): sent.append(m)
	Link.sent.connect(spy)
	var root := OS.get_temp_dir().path_join("agent_office_links")              # 真文件：读不出来的会被跳过
	var real: Array = []
	for f: String in ["design/shots6/sheet.svg", "design/shots5/sheet.svg", "sheet2.svg", "远程/home/me/p/fig.svg"]:
		DirAccess.make_dir_recursive_absolute(root.path_join(f).get_base_dir())
		var fa := FileAccess.open(root.path_join(f), FileAccess.WRITE)
		fa.store_string(CAT)
		fa.close()
		real.append(mk.call(root.path_join(f), {"far": "/home/me/p/fig.svg"} if f.begins_with("远程") else {}))
	office.on_employee(fake(0, "cat", "idle"), false)                         # 上一项留下的“在写代码”先放完
	await _wait(func(): return hud._st._queue.is_empty() and hud._st.shown.get("kind") == "idle", 6.0)
	office.on_works("e0", real)
	await _rest(0.1)
	hud.set_wide(true)
	hud._on_link("design\\shots6\\sheet.svg")
	await _rest(0.1)
	check(hud._st.showing() == 0 and not hud.wide, "点对话里的文件名：左边显示那一样，对话放大时先收回来")
	hud._on_link("p/fig.svg")
	await _rest(0.1)
	check(hud._st.showing() == 3, "远程拿回来的也能点开")
	hud._on_link("missing/x.png")
	check(sent.any(func(m): return m["type"] == "works_refresh" and m.get("add", []) == ["missing/x.png"]), "不在清单上：请后台去 ta 的文件夹里找")
	Link.works_fresh.emit({"id": "e0", "n": 0, "add": ["missing/x.png"]})
	await _rest(0.1)
	check("没找到" in hud._toast.text, "找不到就说一声")
	hud._on_link("design/shots5/sheet.svg")
	Link.works_fresh.emit({"id": "e0", "n": 0, "add": []})
	await _rest(0.1)
	check(hud._st.showing() == 1 and "都是最新的" in hud._toast.text, "刷新后说一声换了几样")
	sent.clear()
	_click(hud._refresh.get_global_rect().get_center())
	check(hud._refresh.is_visible_in_tree() and sent.any(func(m): return m["type"] == "works_refresh" and m["far"] == true), "“刷新”按钮：连远程的一起看")
	Link.sent.disconnect(spy)

## 坐下：老板椅（坐着也能开招聘）、沙发长椅这些、空工位的椅子；空格或走路键站起来；挂画避开窗户，画面各不一样
func _sit_test() -> void:
	var p: Player = office.player
	var hud: Hud = office.hud
	office._resume()
	var boss: Station = office._boss
	var face := boss.global_position - boss.to_global(Station.SEAT)
	p.global_position = boss.to_global(Station.SEAT * Vector3(1, 0, 1)) - face.normalized() * 0.6 * Vector3(1, 0, 1)
	p.rotation.y = atan2(-face.x, -face.z)
	p.cam.rotation.x = -0.35
	await _rest(0.3)
	var seat: Dictionary = office.seat_ahead()
	check(seat.get("name") == "老板椅", "对着老板椅：提示能坐（%s）" % seat.get("name", "没有"))
	var stood := p.global_position
	_key(KEY_SPACE)
	await _rest(0.5)
	check(p.seated and p.cam.position.y < 1.3 and "站起来" in _prompt_text(), "空格坐下：视线放低，提示怎么站起来")
	check(office._at_boss_pc() and "打开招聘" in _prompt_text(), "坐在老板椅上，对着电脑也能开招聘")
	var at: Vector3 = p.global_position
	await _rest(0.3)
	check(p.global_position.distance_to(at) < 0.01, "坐着不会滑走")
	_key(KEY_SPACE)
	await _rest(0.4)
	check(not p.seated and p.global_position.distance_to(stood) < 0.05 and p.cam.position.y > 1.4, "再按空格站起来，回到原来站的地方")
	check(office.room.seats.size() > 0 and office.room.seats.all(func(s): return s["h"] > 0.2 and s["face"].length() > 0.9), "屋里的沙发、长椅、凳子都能坐（%d 处）" % office.room.seats.size())
	var s2: Dictionary = office.room.seats[0]
	p.sit(s2["at"], s2["face"], s2["h"])
	await _rest(0.2)
	_key(KEY_W)
	await _rest(0.2)
	check(not p.seated, "坐着按走路键也站起来")
	_key(KEY_W)
	# 挂画：压在窗上就挪开；画面各不相同
	var rm: Room = office.room
	var win: Dictionary = {}
	for o in rm.layout["openings"]:
		if o["type"] == "window" and o["w"] < 3.0:
			win = o
			break
	if win:
		var q: Dictionary = rm._wall_spot({"prop": "picture", "x": win["x"], "z": win["z"] + 0.12, "y": 1.7, "rot": 180})
		var hit: bool = not q.is_empty() and absf(q["x"] - win["x"]) < win["w"] / 2.0 + 0.5
		check(not hit, "挂画压在窗户上就顺着墙挪开（或者不挂）：%s" % (str(q.get("x", "不挂")) if q else "不挂"))
	var a: Texture2D = Paint.make(11)
	var b: Texture2D = Paint.make(12)
	check(a != b and a.get_image().get_data() != b.get_image().get_data() and Paint.make(11) == a, "挂画按位置画，各不一样，同一处总是同一幅")

## 额度用完：员工收拾东西抱着箱子回家，工位留着，看板写几点来上班；恢复了抱着箱子回来坐好（用户 2026-12-28）
func _rest_pay_test() -> void:
	var st: Station = office._at("e0")
	var a: Animal = st.animal
	var lo: Lounge = office.lounge
	office.on_employee(fake(0, a.look_id, "idle"), false)
	office.hud._online = true                      # 测试时没有后台，假装连上了，左上角才显示额度
	office.hud._mode = "real"
	var until := Time.get_unix_time_from_system() * 1000.0 + 3 * 3600 * 1000.0
	var out := {"claude": {"fiveHour": 1.0, "sevenDay": 0.4, "out": true, "until": until}}
	Link.budgets.emit(out)
	check(await _wait(func(): return lo.is_home("e0") and st.out, 10.0), "额度用完：坐一小会儿就起身回家")
	check("额度用完" in office.hud._status.text and "恢复" in office.hud._status.text, "左上角写着额度用完、几点恢复：" + office.hud._status.text.replace("
", " / "))
	check(await _wait(func(): return lo.where("e0") == "leaving" and a._box.visible, 10.0), "收拾好东西，抱着箱子往门口走")
	check(st.occupant == "e0" and st.animal == a and st._personal.get_child(0).scale.x < 0.01, "工位还是 ta 的，私人物品收起来了")
	check(await _wait(func(): return lo.where("e0") == "home" and not a.visible, 40.0), "走到门口就不见了")
	office.open(st)
	await _rest(0.3)
	check(lo.is_home("e0") and office.hud._panel.visible, "老板看 ta 的屏幕：面板照开，不把人叫回来")
	office.hud.close()
	office.player.frozen = false
	check(office.meeting.summon("e0") != "" or not office.meeting.exists(), "开会叫不来：额度用完回家了")
	Link.budgets.emit({"claude": {"fiveHour": 0.1, "sevenDay": 0.4, "out": false, "until": null}})
	await _rest(0.3)
	check(office.resting("e0") < 0.0 and a.visible and a._box.visible and lo.where("e0") == "returning" and "5 小时 10%" in office.hud._status.text, "额度恢复：抱着箱子回来上班，左上角回到用了多少")
	check(await _wait(func(): return not st.out and not lo.is_out("e0") and a.mode == Animal.Mode.SEATED and not a._box.visible, 40.0), "回到工位坐好，箱子放下")
	check(st._personal.get_child(0).scale.x > 0.5, "私人物品又摆出来了")
	Link.budgets.emit(out)
	check(await _wait(func(): return lo.is_home("e0"), 10.0), "又用完了：再回家")
	office.on_employee(fake(0, a.look_id, "code"), false)
	check(await _wait(func(): return not st.out and a.mode == Animal.Mode.SEATED, 40.0), "来了活（额度用完时派活会出错，但万一在做）：先回来")
	office.on_employee(fake(0, a.look_id, "idle"), false)
	office.hud._online = false
	Link.budgets.emit({})
	await _rest(0.3)

## 没发出去的话：每位各存各的；没有自己的，就把上一位的带过来；带过来的在这里发了，原来那位那里也不留
func _draft_test() -> void:
	var hud: Hud = office.hud
	var A: Station = office._at("e0")
	var B: Station = office._at("e1")
	var C: Station = office._at("e2")
	var sent := []
	var rec := func(id, text, _f): sent.append([id, text])
	hud.assign.connect(rec)
	hud.open(A, office.staff["e0"])
	hud._entry.text = "这句本来是问甲的"
	hud.close()
	hud.open(B, office.staff["e1"])
	check(hud._entry.text == "这句本来是问甲的", "到乙那里，甲那里没发的话跟过来（问错人不用重打）")
	hud._entry.text = "给乙的另一句"
	hud.close()
	hud.open(A, office.staff["e0"])
	check(hud._entry.text == "这句本来是问甲的", "回到甲：还是甲自己的那句，乙那里打的不跟回来")
	hud.close()
	hud.open(B, office.staff["e1"])
	check(hud._entry.text == "给乙的另一句", "乙那里打的留在乙那里")
	hud._entry.text = ""
	hud.close()
	hud.open(A, office.staff["e0"])
	hud.close()
	hud.open(C, office.staff["e2"])
	check(hud._entry.text == "这句本来是问甲的", "丙没有自己的话：把甲的带过来")
	hud._entry.grab_focus()
	_key(KEY_ENTER)
	check(sent.size() == 1 and sent[0] == ["e2", "这句本来是问甲的"], "在丙这里发了")
	hud.close()
	hud.open(A, office.staff["e0"])
	check(hud._entry.text == "", "已经在丙那里发出去了：甲那里不再留着")
	hud.close()
	hud.assign.disconnect(rec)
	office._resume()

const FAR := [{"id": "r1", "title": "训练脚本为什么变慢", "cwd": "/home/me/train", "folder": "train", "at": 1798350000000.0, "tokens": 90000, "model": "opus", "department": "claude", "host": "机房那台", "far": true, "open": true}, {"id": "r2", "title": "整理数据集", "cwd": "/home/me/data", "folder": "data", "at": 1798000000000.0, "tokens": 0, "model": "opus", "department": "claude", "host": "机房那台", "far": true}]
const OLD := {"id": "o1", "title": "旧电脑上的笔记", "cwd": "D:\\old\\notes", "folder": "notes", "at": 1797000000000.0, "tokens": 0, "model": "opus", "department": "claude", "host": "旧电脑", "far": false, "gone": true}
const HOSTS := {"known": ["my-server", "gpu-box", "lab-1.example.com", "lab-2.example.com", "cluster-login.example.org", "backup", "pi", "nas.local", "build-box", "old-gpu", "office-pc"], "here": {"claude": {"dir": "C:\\Users\\me\\.claude", "count": 41, "gone": 3}, "codex": {"dir": "", "count": 18, "gone": 0, "missing": false}}, "found": [{"label": "WSL Ubuntu", "m": {"wsl": "Ubuntu"}}], "hosts": [{"name": "旧电脑", "folder": "D:\\old\\.claude", "kind": "claude", "far": false, "count": 1, "error": "", "busy": false, "at": 1.0}, {"name": "机房那台", "far": true, "host": "me@10.0.0.2", "port": 2222, "dir": "/data/me/.claude", "where": "/data/me/.claude", "count": 2, "error": "", "busy": false, "at": 1.0}, {"name": "old-box", "far": true, "host": "old-box", "count": 0, "error": "连不上：那边没开机、没联网，或者要先连公司 VPN", "busy": false, "at": 1.0}]}

## 远程电脑：加一台、看列表、看记录（只读）、正开着的自己更新；选回本机的对话一切照旧
func _far_test(hp: HirePanel) -> void:
	var hud: Hud = office.hud
	var out: Array[Dictionary] = []
	var rec := func(m): out.append(m)
	Link.sent.connect(rec)
	check(hp._far_open.visible and not hp.far.visible, "以前的对话那一页有“在哪里找对话”，平时收着")
	hp._far_open.button_pressed = true
	check(out[-1] == {"type": "remote_find"}, "一展开就看看这台电脑上还有没有别的地方")
	Link.remotes.emit(HOSTS)
	await get_tree().process_frame
	await get_tree().process_frame
	var f: FarBox = hp.far
	var here := f._here.get_children().map(func(c): return c.text if c is Label else c.get_child(0).text)
	check(here.size() == 3 and "41 段" in here[0] and "3 段没列出来" in here[0] and "Codex　18 段" in here[1] and "旧电脑" in here[2], "这台电脑：默认的位置各有几段、漏了几段是为什么，加的文件夹也在：" + str(here))
	(f._found.get_child(0) as Button).pressed.emit()
	check(out[-1] == {"type": "remote_add", "wsl": "Ubuntu"}, "找到的点一下就加上")
	f._folder.dir_selected.emit("D:\\old\\.claude")
	check(out[-1] == {"type": "remote_add", "folder": "D:\\old\\.claude"}, "自己选一个文件夹")
	(f._here.get_child(2).get_child(1) as Button).pressed.emit()
	check(out[-1] == {"type": "remote_remove", "name": "旧电脑"}, "加的文件夹可以不看了")
	check(hp._items.size.y > 180.0 and hp.get_global_rect().end.y < get_viewport().get_visible_rect().size.y, "展开以后对话列表还看得见，面板没超出屏幕（列表 %d 高）" % hp._items.size.y)
	check(f.visible and f.size.y <= FarBox.TALL + 1.0 and f._list.get_child_count() == 2 and f._tips.get_child_count() == 11 and "2 段对话" in f._list.get_child(0).get_child(0).text and "VPN" in f._list.get_child(1).get_child(0).text, "每台写着看到几段、连不上是为什么，ssh 设置里已有的列出来")
	f._host.text = "me@10.0.0.9"
	f._port.text = "2200"
	f._host.grab_focus()
	_key(KEY_ENTER)
	check(hp.visible and out[-1]["type"] == "remote_add" and out[-1]["host"] == "me@10.0.0.9" and out[-1]["port"] == "2200", "填好地址按回车就去连，不会当成招人")
	Link.remote_added.emit("me@10.0.0.9")
	check(f._host.text == "" and f._port.text == "", "加好了，表清空")
	f._tips.get_child(1).pressed.emit()
	check(out[-1] == {"host": "gpu-box", "type": "remote_add"}, "点已有的名字就连")
	Opener.dry = true
	Opener.did.clear()
	(f._list.get_child(1).get_child(1) as Button).pressed.emit()
	(f._list.get_child(0).get_child(1) as Button).pressed.emit()
	check(Opener.did == [["ssh", PackedStringArray(["/k", "ssh", "old-box"])]] and f._host.text == "me@10.0.0.2" and f._port.text == "2222" and f._name.text == "机房那台" and f._dir.text == "/data/me/.claude", "连不上的能开终端连一次；“改”把现在的填回来")
	f._name.text = "新机房"
	f.submit()
	check(out[-1]["was"] == "机房那台" and out[-1]["name"] == "新机房" and out[-1]["dir"] == "/data/me/.claude", "改名字算改原来那台，对话文件夹一起送去")
	Opener.dry = testing()      # 测完还回“测试中不真的打开”（以前写 false：一次跑好几段时，后面“双击打开文件”那项会真的打开图片和编辑器，2026-12-29）
	f.added()
	hp._far_open.button_pressed = false
	hp.set_history(FAR + PAST + [OLD])
	check(hp._items.item_count == 6 and "📁 旧电脑" in hp._items.get_item_text(5) and "只能看" in hp._items.get_item_text(5), "旧电脑拷来的标着只能看")
	hp._items.select(5)
	hp._pick(OLD)
	check(not hp._form.visible and not hp._peek.visible and "看记录" in hp._go.text and "只能看记录" in hp._note.text and not hp.who.has("resume"), "工作的文件夹不在了：只能看记录")
	hp.set_history(FAR + PAST)
	check(hp._items.item_count == 5 and "🖥 机房那台" in hp._items.get_item_text(0) and hp._vendors.get_child_count() == 4 and "机房那台 2" in hp._vendors.get_child(3).text and "Claude 2" in hp._vendors.get_child(1).text, "远程的混在一起按时间排，标着是哪台，也能单独看：" + str(hp._vendors.get_children().map(func(b): return b.text)))
	hp._items.select(0)
	hp._pick(FAR[0])
	check(hp._form.visible and hp._peek.visible and hp.who["resume"] == "r1" and hp.who["place"] == "机房那台" and "另开分支" in hp._note.text and not hp._back.visible, "选了远程的：能请来上班；那边正开着的提醒一声")
	hp._pick(PAST[0])
	check(not hp.who.has("place") and not hp._peek.visible, "换选这台电脑上的，就不在那边干活了")
	hp._pick(FAR[0])
	hp.set_history(FAR + PAST)
	check(hp._items.is_selected(0) and not hp._go.disabled, "名单更新时选好的不丢")
	var hired := out.filter(func(m): return m["type"] == "hire").size()
	hp._peek.pressed.emit()
	await get_tree().process_frame
	var r: RecordView = hud.record
	check(r.visible and hp.visible and out[-1] == {"type": "remote_log", "host": "机房那台", "id": "r1", "seen": 0} and out.filter(func(m): return m["type"] == "hire").size() == hired, "看记录：打开窗口去要，不会招人")
	Link.remote_log.emit({"host": "别的电脑", "id": "r1", "size": 1, "log": []})
	Link.remote_log.emit({"host": "机房那台", "id": "r1", "size": 5000, "log": md_log()["log"].slice(0, 6)})
	await get_tree().process_frame
	var txt := r._log.get_parsed_text()
	check("帮我解释一下谐振子的能级" in txt and "结论" in txt and not "python scan.py" in txt and "最近 6 条" in r._sub.text, "记录按格式显示，过程折起来")
	r._steps.button_pressed = true
	check("python scan.py" in r._log.get_parsed_text(), "点“显示过程”能展开")
	var n0 := out.size()
	r._tick = RecordView.EVERY
	await _rest(0.2)
	check(out.size() == n0 + 1 and out[-1]["seen"] == 5000, "那边正开着：隔一会儿自己看有没有新的，带上上次读到多大")
	Link.remote_log.emit({"host": "机房那台", "id": "r1", "same": true})
	check("帮我解释一下谐振子的能级" in r._log.get_parsed_text() and not r._again.disabled, "没有新的就不动")
	Link.remote_log.emit({"host": "机房那台", "id": "r1", "error": "连不上"})
	check("连不上" in r._sub.text and "结论" in r._log.get_parsed_text(), "中途断了说一声，已经读到的还在")
	_key(KEY_ESCAPE)
	check(not r.visible and hp.visible, "Esc 先关记录，人事页还在")
	hp._items.select(2)
	hp._pick(PAST[0])
	check(hp._form.visible and hp._looks.visible and hp.who.get("resume") == "p1" and not "看记录" in hp._go.text, "选回本机的对话：照常能请来")
	hp.set_history(PAST)
	# 新人直接在别处上班
	hp.show_tab("new")
	check(hp._spot_row.visible and hp._groups["place"].keys() == ["", "机房那台", "old-box"] and hp._groups["place"][""].button_pressed and not hp._spot_dir.visible, "新人能选在哪干活：这台电脑，或者加过的远程电脑（只放对话的文件夹不算）")
	hp._groups["place"]["机房那台"].pressed.emit()
	check(hp.who["place"] == "机房那台" and hp.who["department"] == "claude" and hp._dep_row.visible and not hp._groups["department"]["chatgpt"].disabled and hp._spot_dir.visible, "选了远程的：能填那边的文件夹，Claude 和 Codex 都能选（2026-12-29）")
	await get_tree().process_frame
	check(hp.get_global_rect().end.y < get_viewport().get_visible_rect().size.y, "面板没超出屏幕")
	hp._spot_dir.text = "~/proj"
	var got := []
	var take := func(w, a): got.append([w.duplicate(), a])
	hp.confirmed.disconnect(office._on_hire)
	hp.confirmed.connect(take)
	hp.submit(true)
	check(got.size() == 1 and got[0][0]["place"] == "机房那台" and got[0][0]["folder"] == "~/proj", "招的时候带上哪台、哪个文件夹")
	hp.visible = true                               # 上面招完面板关了
	hp._groups["place"][""].pressed.emit()
	check(hp._home_row.visible and not hp._spot_dir.visible, "这台电脑上：能填新人在哪个文件夹干活")
	hp._home_dir.text = "D:/work/proj"
	hp.submit(true)
	check(got.size() == 2 and got[1][0].get("folder") == "D:/work/proj" and got[1][0].get("place", "") == "", "招的时候带上这个文件夹")
	# 以前的对话自动安排：面板不关，那条标上已有员工、取消选中，换一副样子（用户 2026-12-30）
	var keep_past: Array = hp._past
	var keep_here: bool = hp._here
	hp._here = false
	hp.visible = true
	hp._past = [{"id": "old1", "title": "整理笔记", "folder": "notes", "cwd": "/tmp/notes", "at": 0.0, "tokens": 100, "model": "sonnet", "department": "claude", "nick": "笔记君"}]
	hp.show_tab("past")
	hp._pick(hp._past[0])
	var name0: String = hp._name.text
	hp.submit(true)
	check(got.size() == 3 and got[2][0].get("resume") == "old1" and hp.visible and not hp.who.has("resume") and hp._go.disabled and hp._past[0].get("taken") == [name0] and hp._name.text != name0, "以前的对话自动安排后：面板不关，那条标上已有员工，等选下一条 %s" % [[got.size(), got[-1][0].get("resume"), hp.visible, hp.who.has("resume"), hp._go.disabled, hp._past[0].get("taken"), name0, hp._name.text]])
	hp._past = keep_past
	hp._here = keep_here
	hp.show_tab("new")
	hp.confirmed.disconnect(take)
	hp.confirmed.connect(office._on_hire)
	# 自动安排工位时坐哪间
	var keep_rooms: Array = office.rooms
	var halls: Array = office.rooms.filter(func(r): return r["side"] == "north")
	var extra := {"id": "th2", "kind": "hall2", "name": "绿办公室", "side": "north", "x": Plan.sites(office.plan, office.rooms).filter(func(t): return t["last"] and t["side"] == "north")[0]["x"]}
	office.on_rooms(office.rooms + [extra])
	await _rest(0.2)
	var was_here := hp._here
	hp._here = false                                # 对着空工位打开的不用选：直接坐那张
	hp.show_tab("new")
	check(hp._room_row.visible and hp._groups["room"].has("th2") and hp._groups["room"][""].button_pressed, "能放工位的房间不止一间：招人时能选坐哪间，默认随便 %s" % [[hp._room_row.visible, hp._here, hp._groups["room"].keys(), hp._groups["room"][""].button_pressed]])
	hp._groups["room"]["th2"].pressed.emit()
	check(hp.who["room"] == "th2", "选了绿办公室")
	var spot: Dictionary = office.seating.find(false, [], "", office.player.global_position, office._spawn(), "th2")
	var at := Vector2(spot.get("x", 0.0), spot.get("z", 0.0)) if not spot.has("id") else Vector2(office.stations[spot["id"]].position.x, office.stations[spot["id"]].position.z)
	check(not spot.is_empty() and office.seating.room_at(at).get("id", "") == "th2", "自动找位子就只在那一间里找")
	office.on_rooms(keep_rooms)
	await _rest(0.2)
	hp.show_tab("new")
	check(not hp._room_row.visible or office.seating.desk_rooms().size() > 1, "只有一间能放工位时不显示这一行")
	hp._here = was_here
	hp.visible = true
	hp._pets.on(true)
	Link.remotes.emit(HOSTS.merged({"hosts": []}, true))
	check(not hp._spot_row.visible and hp.who["place"] == "" and hp._dep_row.visible, "没有别处可去就不显示这一行")
	Link.sent.disconnect(rec)
	# 在那边上班的员工：标着在哪，VS Code 去那边打开，额度分开记
	Opener.dry = true
	Opener.did.clear()
	var said := Opener.folder("/home/me/我的 项目", "ssh-remote+my-server")
	check("没有找到 VS Code" in said or Opener.did == [["away", "vscode-remote://ssh-remote+my-server/home/me/%E6%88%91%E7%9A%84%20%E9%A1%B9%E7%9B%AE"]], "在 VS Code 里打开那边的文件夹：" + str(Opener.did))
	Opener.did.clear()
	said = Opener.folder("C:\\Users\\me\\我的 项目", "ssh-remote+my-pc")
	check("没有找到 VS Code" in said or Opener.did == [["away", "vscode-remote://ssh-remote+my-pc/C%3A/Users/me/%E6%88%91%E7%9A%84%20%E9%A1%B9%E7%9B%AE"]], "那边是 Windows：VS Code 打开 /C:/Users/… 的写法：" + str(Opener.did))
	Opener.dry = testing()      # 测完还回“测试中不真的打开”（以前写 false：一次跑好几段时，后面“双击打开文件”那项会真的打开图片和编辑器，2026-12-29）
	var was: String = hud._mode
	var on: bool = hud._online
	hud._mode = "real"
	hud._online = true
	var kept: Dictionary = office.budgets
	Link.budgets.emit({"claude": {"fiveHour": 0.1, "sevenDay": 0.4, "out": false}, "claude@机房那台": {"fiveHour": 1.0, "sevenDay": 0.4, "out": true, "until": null}})
	check("Claude 额度已用：5 小时 10%" in hud._status.text and "Claude（机房那台） 额度用完" in hud._status.text and Hud.purse({"department": "claude", "purse": "claude@机房那台"}) == "claude@机房那台", "那边登录的账号额度分开算：" + hud._status.text)
	hud._mode = was
	hud._online = on
	Link.budgets.emit(kept)
	hp.show_tab("past")
	hp.set_history(PAST)

## 手柄：左摇杆走、右摇杆看、A 细看、B 返回；面板开着时 A 是点鼠标；有人举手时 A 是这次允许
func _pad_test(st: Station) -> void:
	var pad: Pad = office.pad
	var p: Player = office.player
	var hud: Hud = office.hud
	hud.close()
	office._resume()
	pad.device = 0
	var axis := func(a: JoyAxis, v: float):
		var e := InputEventJoypadMotion.new()
		e.device = 0
		e.axis = a
		e.axis_value = v
		Input.parse_input_event(e)
	var btn := func(b: JoyButton):
		for d in [true, false]:
			var e := InputEventJoypadButton.new()
			e.device = 0
			e.button_index = b
			e.pressed = d
			Input.parse_input_event(e)
			await get_tree().process_frame
	await _face(st)
	var from := p.global_position
	var yaw := p.rotation.y
	axis.call(JOY_AXIS_LEFT_Y, 0.9)                # 往后退，离开桌子
	await _rest(0.6)
	axis.call(JOY_AXIS_LEFT_Y, 0.0)
	check(p.global_position.distance_to(from) > 0.4, "左摇杆走路（走了 %.2f 米）" % p.global_position.distance_to(from))
	axis.call(JOY_AXIS_RIGHT_X, 1.0)
	await _rest(0.3)
	axis.call(JOY_AXIS_RIGHT_X, 0.0)
	check(absf(angle_difference(p.rotation.y, yaw)) > 0.3, "右摇杆转头")
	axis.call(JOY_AXIS_LEFT_Y, 0.08)
	await _rest(0.2)
	check(p.pad_move == Vector2.ZERO, "摇杆中间轻轻碰一下不算")
	axis.call(JOY_AXIS_LEFT_Y, 0.0)
	await _face(st)
	await btn.call(JOY_BUTTON_A)
	await _rest(0.1)
	check(hud._panel.visible and hud._who.get("id") == st.occupant, "对着工位按 A：细看")
	var got := []
	var rec := func(ev): if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT: got.append(ev.pressed)
	hud._leave.gui_input.connect(rec)
	await get_tree().process_frame
	pad.cursor = hud._leave.get_global_rect().get_center()
	await btn.call(JOY_BUTTON_A)
	await _rest(0.1)
	check(not hud._panel.visible, "面板开着时，A 就是在鼠标那里点一下（点了“离开”）")
	hud._leave.gui_input.disconnect(rec)
	await _face(st)
	await btn.call(JOY_BUTTON_A)
	await _rest(0.1)
	await btn.call(JOY_BUTTON_B)
	await _rest(0.1)
	check(not hud._panel.visible, "B 返回")
	office._resume()
	var ans := []
	var rec2 := func(id, how): ans.append([id, how])
	hud.answer.connect(rec2)
	hud.asks.add(ASK.merged({"id": "qp"}, true))
	_key(KEY_H)
	await _rest(0.8)
	await btn.call(JOY_BUTTON_A)
	check(ans == [["qp", "once"]], "有人举手、卡片开着：A 是这次允许")
	hud.answer.disconnect(rec2)
	hud.asks.done("qp")
	hud.asks.clear()
	# 组合键（2026-12-29 补全）：按住 LB / RB 再按别的键，键盘上剩下的那些也都能按
	var hold := func(m: JoyButton, b: JoyButton):
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = m
		e.pressed = true
		Input.parse_input_event(e)
		await get_tree().process_frame
		await btn.call(b)
		var u := InputEventJoypadButton.new()
		u.device = 0
		u.button_index = m
		u.pressed = false
		Input.parse_input_event(u)
		await get_tree().process_frame
	office._resume()
	await _rest(0.1)
	await hold.call(JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_Y)
	await _rest(0.2)
	check(hud.plan.visible, "LB+Y：盖房间")
	hud.plan.close()
	office._resume()
	await _rest(0.1)
	await hold.call(JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_A)
	await _rest(0.2)
	check(hud.meet.visible, "LB+A：开会")
	hud.meet.close()
	office._resume()
	await _rest(0.1)
	await hold.call(JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_BACK)
	await _rest(0.2)
	check(hud._grants_panel.visible, "LB+Back：许可")
	hud.close()
	office._resume()
	await _rest(0.1)
	var th := Mats.theme_name
	var tm: String = office.time_id
	await hold.call(JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_Y)
	await hold.call(JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_B)
	await _rest(0.1)
	check(Mats.theme_name != th and office.time_id != tm, "RB+Y 换装潢，RB+B 换昼夜")
	office.set_theme(th)
	office.set_time(tm)
	await btn.call(JOY_BUTTON_LEFT_SHOULDER)
	await _rest(0.1)
	check(not hud.is_open() and not office.placer.active, "LB、RB 单按什么都不做（方向键在十字键上）")
	# 摆工位：X 转 90°，LB 往回转，B 取消
	office.start_move(st)
	await _rest(0.2)
	var pl: Placer = office.placer
	var r0: float = pl.rot
	await btn.call(JOY_BUTTON_X)
	var r1: float = pl.rot
	await btn.call(JOY_BUTTON_LEFT_SHOULDER)
	var r2: float = pl.rot
	await btn.call(JOY_BUTTON_B)
	await _rest(0.1)
	check(pl.active == false and is_equal_approx(fposmod(r1 - r0, 360.0), 90.0) and is_equal_approx(r2, r0), "摆工位时：X 转 90°，LB 往回转，B 取消（%.0f → %.0f → %.0f）" % [r0, r1, r2])
	office._resume()
	# 有人举手：RB+Y 设成自动
	var ans3 := []
	var rec3 := func(id, how): ans3.append([id, how])
	hud.answer.connect(rec3)
	hud.asks.add(ASK.merged({"id": "qp2"}, true))
	_key(KEY_H)
	await _rest(0.8)
	await hold.call(JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_Y)
	check(ans3 == [["qp2", "auto"]], "有人举手：RB+Y 是设成自动")
	hud.answer.disconnect(rec3)
	hud.asks.done("qp2")
	hud.asks.clear()
	# 设置“通用”页里的键位表
	var help := Pad.help()
	check((help.get_child(1) as GridContainer).get_child_count() == Pad.ROWS.size() * 2 and Pad.ROWS.size() >= 20, "设置里有手柄键位表（%d 项）" % Pad.ROWS.size())
	help.free()
	# 1 号手柄（0 号可能被虚拟手柄、方向盘占着，老板 2026-12-29 蓝牙 Xbox 手柄没反应）：谁按键、推摇杆就用谁
	hud.close()
	office._resume()
	await _rest(0.1)
	pad.device = 0
	for d in [true, false]:
		var e1 := InputEventJoypadButton.new()
		e1.device = 1
		e1.button_index = JOY_BUTTON_Y
		e1.pressed = d
		Input.parse_input_event(e1)
		await get_tree().process_frame
	await _rest(0.2)
	check(pad.device == 1 and hud.hire.visible, "1 号手柄按键也能用（按 Y 打开人事）")
	hud.hire.close()
	hud.close()
	office._resume()
	await _rest(0.1)
	pad.device = 0
	var at1 := p.global_position
	var m1 := InputEventJoypadMotion.new()
	m1.device = 1
	m1.axis = JOY_AXIS_LEFT_Y
	m1.axis_value = 0.9
	Input.parse_input_event(m1)
	await _rest(0.5)
	var m0 := InputEventJoypadMotion.new()
	m0.device = 1
	m0.axis = JOY_AXIS_LEFT_Y
	m0.axis_value = 0.0
	Input.parse_input_event(m0)
	await _rest(0.1)
	check(pad.device == 1 and p.global_position.distance_to(at1) > 0.3, "1 号手柄的摇杆也能走（走了 %.2f 米）" % p.global_position.distance_to(at1))
	# 屏幕上的按键提示跟着最近用的设备走（2026-12-29）：手柄一按变成 A / B / LB+A……，键盘一按变回来
	Pad.use(false)
	pad.device = 0
	await _face(st)
	await _rest(0.2)
	hud.asks.add(ASK.merged({"id": "qp3"}, true))
	await _rest(0.1)
	var keys_of := func() -> Array:
		var out := []
		for c in hud._prompt_row.get_children():
			if c is HBoxContainer:
				out.append(String((c.get_child(0) as Label).text).strip_edges())
		return out
	var kb_keys: Array = keys_of.call()
	var kb_bar: String = hud._keys.text
	await btn.call(JOY_BUTTON_LEFT_STICK)
	await _rest(0.2)
	var pad_keys: Array = keys_of.call()
	check(Pad.on and hud._keys.text.contains("LB+A") and hud._keys.text.contains("Y ") and not hud._keys.text.contains("F11"), "用了手柄：左下角那条换成手柄键（%s）" % hud._keys.text)
	check("E" in kb_keys and "A" in pad_keys and not "E" in pad_keys, "用了手柄：走近时的提示换成手柄键（%s → %s）" % [kb_keys, pad_keys])
	check(hud._leave.text.ends_with("(B)") and hud.asks._btns[0].text.begins_with("A ") and hud.asks._btns[3].text.begins_with("RB+Y "), "用了手柄：按钮上的 (Esc) 写成 (B)，举手卡片写 A / RB+Y")
	check(not office.placer.message().contains("Q") and not office.placer.message().contains(Lang.t("左键")) and not office.placer.message().contains(Lang.t("右键")) and office.placer.message().contains("Y"), "用了手柄：摆工位的提示也是手柄键（%s）" % office.placer.message())
	check(Pad.key("回车") == "" and Pad.key("双击") == "" and Pad.key("F4") == "RB+X", "手柄上没有的键（回车、双击）不写")
	var k := InputEventKey.new()
	k.keycode = KEY_SHIFT
	k.physical_keycode = KEY_SHIFT
	for d in [true, false]:
		k.pressed = d
		Input.parse_input_event(k)
		await get_tree().process_frame
	await _rest(0.2)
	check(not Pad.on and hud._keys.text == kb_bar and keys_of.call() == kb_keys and hud._leave.text.ends_with("(Esc)") and hud.asks._btns[0].text.begins_with("1 "), "按了键盘：提示都换回键盘的")
	hud.asks.done("qp3")
	hud.asks.clear()
	pad.device = -1

## Mac 键位和全屏（老板 2026-12-30 在 Mac 上试）：F 那一排要按 fn、F11 被系统占了。假装是 Mac 测：⌘1–⌘5 当 F1–F5、⌃⌘F 全屏、提示写 ⌘ 键；
## 设置“画面”页的 窗口 / 全屏 记进设置，和快捷键一致；面板开着、休息页也认全屏键；Windows 上 F11、Alt+Enter
func _mac_keys_test() -> void:
	var hud: Hud = office.hud
	hud.close()
	office._resume()
	await _rest(0.1)
	var press := func(k: Key, meta := false, ctrl := false, alt := false):
		for d in [true, false]:
			var e := InputEventKey.new()
			e.keycode = k
			e.physical_keycode = k
			e.meta_pressed = meta
			e.ctrl_pressed = ctrl
			e.alt_pressed = alt
			e.pressed = d
			Input.parse_input_event(e)
			await get_tree().process_frame
	WindowMode.set_full(false)
	Keys.pretend = 1
	hud._keys.text = hud._key_bar()
	check(Keys.name("F4") == "⌘4" and Pad.key("F11") == "⌃⌘F" and Pad.key("F1") == "⌘1" and Pad.key("E") == "E" and Keys.text("Ctrl+V 粘贴") == "⌘V 粘贴", "假装是 Mac：F 键写成 ⌘ 键（⌘4、⌃⌘F），别的键不变，Ctrl+ 写成 ⌘")
	check(hud._keys.text.contains("⌘4") and hud._keys.text.contains("⌃⌘F") and not hud._keys.text.contains("F11"), "Mac 上左下角那条写 ⌘4 排工位、⌃⌘F 全屏（%s）" % hud._keys.text.replace("\n", " / "))
	var th := Mats.theme_name
	var tm: String = office.time_id
	await press.call(KEY_1, true)
	await press.call(KEY_2, true)
	await _rest(0.1)
	check(Mats.theme_name != th and office.time_id != tm, "Mac 上 ⌘1 换装潢、⌘2 换昼夜（不用按 fn）")
	await press.call(KEY_M, true)
	await press.call(KEY_C, false, true)
	await _rest(0.2)
	check(not office.placer.active and not hud.meet.visible, "⌘M（Mac 最小化）、Ctrl+C 这类组合键不当成游戏键（不会挪工位、开会）")
	office.placer.stop()
	hud.close()
	office._resume()
	office.set_theme(th)
	office.set_time(tm)
	var ans := []
	var rec := func(id, how): ans.append([id, how])
	hud.answer.connect(rec)
	hud.asks.add(ASK.merged({"id": "qmac"}, true))
	_key(KEY_H)
	await _rest(0.8)
	await press.call(KEY_1, true)
	await _rest(0.1)
	check(ans.is_empty() and hud.asks.visible, "有人举手时按 ⌘1 不会当成“这次允许”")
	hud.answer.disconnect(rec)
	hud.asks.done("qmac")
	hud.asks.clear()
	await press.call(KEY_F, true, true)
	await _rest(0.1)
	var on1 := WindowMode.wanted()
	office.start_mood()
	await _rest(0.2)
	var btns: Array = hud.mood._win_btns
	var lit := func() -> bool: return btns.filter(func(p): return p[0].button_pressed and p[1]).size() == 1
	var lit1: bool = lit.call()
	await press.call(KEY_F, true, true)          # 设置开着也认
	await _rest(0.1)
	check(on1 and lit1 and not WindowMode.wanted() and not lit.call(), "Mac 上 ⌃⌘F 切全屏，设置开着也认；设置里“全屏”跟着亮 / 灭")
	(btns.filter(func(p): return p[1])[0][0] as Button).pressed.emit()
	await _rest(0.1)
	check(WindowMode.wanted() and Prefs.take("window", "") == "full" and lit.call(), "设置里点“全屏”：记进设置（下次开门照旧）")
	(btns.filter(func(p): return not p[1])[0][0] as Button).pressed.emit()
	await _rest(0.1)
	check(not WindowMode.wanted() and Prefs.take("window", "") == "windowed", "设置里点“窗口”：换回窗口")
	hud.close()
	office._resume()
	await _rest(0.1)
	office.start_rest()
	await _rest(0.7)
	await press.call(KEY_F11)
	await _rest(0.2)
	check(office.rest.on and WindowMode.wanted(), "休息页上按 F11：切全屏，不会退出休息页")
	office.rest.stop()
	await _rest(1.5)
	hud.close()
	office._resume()
	Keys.pretend = 0
	WindowMode.set_full(false)
	await press.call(KEY_F11)
	var f11 := WindowMode.wanted()
	await press.call(KEY_ENTER, false, false, true)
	var alt := not WindowMode.wanted()
	await press.call(KEY_F, true, true)
	check(f11 and alt and not WindowMode.wanted() and Pad.key("F11") == "F11", "Windows：F11、Alt+Enter 切全屏，⌃⌘F 不算；键名照旧写 F11")
	Keys.pretend = -1
	WindowMode.set_full(false)
	hud._keys.text = hud._key_bar()
	await _rest(0.1)

## 只用手柄把面板走一遍（老板 2026-12-30 用真 Xbox 手柄试：看板滚不动、对话放大后点不到“显示文件”）：
## 每个面板能用手柄打开、右摇杆滚得动（鼠标不在列表上也行）、B 退得出去
func _pad_ui_test() -> void:
	var pad: Pad = office.pad
	var hud: Hud = office.hud
	Opener.dry = true                                  # 下面“A 连按两下是双击”会打开文件：测试里只记下来
	hud.close()
	office._resume()
	pad.device = 0
	pad.cursor = Vector2(-1, -1)
	Pad.use(true)
	var axis := func(a: JoyAxis, v: float):
		var e := InputEventJoypadMotion.new()
		e.device = 0
		e.axis = a
		e.axis_value = v
		Input.parse_input_event(e)
	var push := func(a: JoyAxis, v: float, sec: float):
		axis.call(a, v)
		var t := 0.0
		var was := pad.cursor
		while t < sec:
			await get_tree().process_frame
			t += get_process_delta_time()
			if pad.cursor != was and pad.cursor.x >= 0.0:      # 真窗口里挪鼠标会收到一条鼠标移动：照样送一条
				var m := InputEventMouseMotion.new()
				m.position = pad.cursor
				m.global_position = pad.cursor
				m.relative = pad.cursor - was
				get_viewport().push_input(m, true)
				was = pad.cursor
		axis.call(a, 0.0)
		await get_tree().process_frame
	var press := func(b: JoyButton, down: bool):
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
	var btn := func(b: JoyButton):
		await press.call(b, true)
		await press.call(b, false)
	var hold := func(m: JoyButton, b: JoyButton):
		await press.call(m, true)
		await btn.call(b)
		await press.call(m, false)
	var room := func(root: Node) -> Array:          # 开着的、内容放不下要滚的
		var out := []
		var todo: Array[Node] = [root]
		while todo:
			var n: Node = todo.pop_back()
			if n is CanvasItem and not (n as CanvasItem).visible or n is Window:
				continue
			if Pad._room(n) > 0.0:
				out.append(n)
			todo.append_array(n.get_children())
		return out
	var rolled := func(list: Array) -> float:
		var t := 0.0
		for n in list:
			t += Pad._bar(n).value
		return t
	var can_scroll := func(root: Node, what: String) -> void:
		var list: Array = room.call(root)
		if list.is_empty():
			print("  （%s：内容放得下，不用滚）" % what)
			return
		for n in list:
			Pad._bar(n).value = 0.0
		pad.cursor = Vector2(2, 2)                     # 鼠标在角上，不在列表上：滚最大那块
		await push.call(JOY_AXIS_RIGHT_Y, 1.0, 0.4)
		var down: float = rolled.call(list)
		await push.call(JOY_AXIS_RIGHT_Y, -1.0, 0.4)
		check(down > 0.0 and rolled.call(list) < down, "%s：右摇杆上下能滚（%d → %d）" % [what, down, rolled.call(list)])
		list.sort_custom(func(a, b): return (a as Control).get_global_rect().get_area() < (b as Control).get_global_rect().get_area())
		var small: Control = list[0]                   # 鼠标在最小那块上：滚的是它
		Pad._bar(small).value = 0.0
		pad.cursor = small.get_global_rect().get_center()
		await push.call(JOY_AXIS_RIGHT_Y, 1.0, 0.3)
		check(Pad._bar(small).value > 0.0, "%s：鼠标在哪块上就滚哪块（%s）" % [what, small.get_class()])
	var leaves := func(what: String, still: Callable) -> void:
		await btn.call(JOY_BUTTON_B)
		await _rest(0.2)
		check(not still.call(), "%s：B 退出来" % what)
		hud.close()
		office._resume()
		await _rest(0.1)

	# ---- 看板：A 打开；右摇杆滚（真鼠标在窗口外也行）；按住 A 挪是拖；B 离开
	var bp: BoardPanel = hud.board
	var c: Vector3 = office.room.board.spots()[0]
	var front: Vector3 = (office.room.board.screens[0] as MeshInstance3D).global_basis.z * Vector3(1, 0, 1)
	office.player.global_position = Vector3(c.x, 0, c.z) + front.normalized() * 2.5
	await _rest(0.1)
	office.player.cam.look_at(c)
	await _rest(0.1)
	await btn.call(JOY_BUTTON_A)
	await _rest(0.3)
	for i in 20:
		office.staff["x%d" % i] = {"id": "x%d" % i, "name": "路人%d" % i, "title": "员工", "presence": "here", "kind": "idle", "status": "idle", "task": "", "department": "claude"}
	office.room.board.staff = office.staff
	bp.refresh()
	await _rest(0.2)
	check(bp.visible and Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(pad.cursor), "手柄 A 打开看板；手柄的鼠标在窗口里（真鼠标在窗口外时放到中间）：%s" % pad.cursor)
	await push.call(JOY_AXIS_RIGHT_Y, 1.0, 0.5)
	check(bp._scroll.scroll_vertical > 50, "看板：右摇杆往下滚（%d）" % bp._scroll.scroll_vertical)
	await can_scroll.call(bp, "看板")
	bp.scroll_to(0)
	pad.cursor = bp._scroll.get_global_rect().get_center()
	await press.call(JOY_BUTTON_A, true)
	await push.call(JOY_AXIS_LEFT_Y, -1.0, 0.3)
	await press.call(JOY_BUTTON_A, false)
	await _rest(0.1)
	check(bp.visible and bp._scroll.scroll_vertical > 30, "看板：按住 A 挪是拖（%d），松开不算点了谁" % bp._scroll.scroll_vertical)
	for i in 20:
		office.staff.erase("x%d" % i)
	office.room.board.staff = office.staff
	await leaves.call("看板", func(): return bp.visible)

	# ---- 员工面板：A 点对话放大；十字键 / “显示文件”退回来；A 按着时面板关了，松开不会变成按 E
	var st: Station = office._at("e0")
	office.player.cam.rotation = Vector3.ZERO                # 上面对着看板 look_at 过，镜头歪着
	await _face(st)
	await btn.call(JOY_BUTTON_A)
	await _rest(0.2)
	check(hud._panel.visible, "手柄 A 打开员工面板（对着 %s，%s）" % [office.target.id if office.target else "-", st.id])
	var d := md_log()
	for i in 60:
		d["log"].append({"t": 1798300100000.0 + i * 1000.0, "kind": "task", "label": "第 %d 句：说点什么让对话变长" % i, "detail": ""})
	hud.set_detail(d)
	await _rest(0.3)
	await can_scroll.call(hud._panel, "员工面板的对话")
	pad.cursor = hud._log.get_global_rect().get_center()
	await btn.call(JOY_BUTTON_A)
	await _rest(0.6)
	check(hud.wide, "手柄 A 点对话：放大（盖住文件）")
	await btn.call(JOY_BUTTON_DPAD_LEFT)
	await _rest(0.2)
	check(not hud.wide and hud._viewer.visible, "放大时按十字键：退回看文件")
	hud.set_wide(true)
	await _rest(0.2)
	await push.call(JOY_AXIS_LEFT_X, -1.0, 1.2)
	await push.call(JOY_AXIS_LEFT_Y, -1.0, 1.0)
	var nr: Rect2 = hud._narrow.get_global_rect()
	check(pad.cursor.x < nr.position.x and pad.cursor.y < nr.position.y, "放大时手柄的鼠标挪得到最左上（%s，按钮在 %s）" % [pad.cursor, nr.position])
	pad.cursor = nr.get_center()
	await btn.call(JOY_BUTTON_A)
	await _rest(0.3)
	check(not hud.wide, "放大时手柄 A 点“显示文件”退回来")
	pad.cursor = hud._log.get_global_rect().get_center()
	await press.call(JOY_BUTTON_A, true)
	hud.close()
	office._resume()
	await _rest(0.1)
	await press.call(JOY_BUTTON_A, false)
	await _rest(0.1)
	check(not pad._click and not Input.is_physical_key_pressed(KEY_E) and not hud._panel.visible, "A 按着时面板关了：松开照样是鼠标松开，不会变成按 E")
	hud._views.clear()

	# ---- 看大图：A 点屏幕放大看；RB 放大、按住 A 挪是拖、右摇杆上下挪；B 只退出大图；A 连按两下是双击
	office.on_works("e0", [cat(TASKS["done"][0])])
	await _face(st)
	await btn.call(JOY_BUTTON_A)
	await _rest(0.3)
	pad.cursor = hud._screen.get_global_rect().get_center()
	await btn.call(JOY_BUTTON_A)
	await _rest(0.5)
	check(hud._zoom.visible, "手柄 A 点屏幕：放大看")
	await btn.call(JOY_BUTTON_RIGHT_SHOULDER)
	await btn.call(JOY_BUTTON_RIGHT_SHOULDER)
	await _rest(0.1)
	var z0: float = hud._big.zoom
	var o0: Vector2 = hud._big.off
	pad.cursor = hud._big.get_global_rect().get_center()
	await press.call(JOY_BUTTON_A, true)
	await push.call(JOY_AXIS_LEFT_X, 1.0, 0.3)
	await press.call(JOY_BUTTON_A, false)
	var o1: Vector2 = hud._big.off
	await push.call(JOY_AXIS_RIGHT_Y, 1.0, 0.3)
	await _rest(0.4)
	check(z0 > 1.0 and absf(o1.x - o0.x) > 5.0 and absf(hud._big.off.y - o1.y) > 5.0 and hud._zoom.visible, "大图：RB 放大（%.1f 倍），按住 A 挪是拖，右摇杆上下挪" % z0)
	var launched := []
	var lr := func(ev): if ev is InputEventMouseButton and ev.double_click: launched.append(1)
	hud._big.gui_input.connect(lr)
	await btn.call(JOY_BUTTON_A)
	await btn.call(JOY_BUTTON_A)
	hud._big.gui_input.disconnect(lr)
	hud._pending = 0.0
	check(launched.size() == 1, "大图：A 连按两下是双击（用电脑上的程序打开）")
	hud._zoom.visible = true
	await btn.call(JOY_BUTTON_B)
	await _rest(0.2)
	check(not hud._zoom.visible and hud._panel.visible, "大图：B 只退出大图，面板还开着")
	await leaves.call("员工面板", func(): return hud._panel.visible)
	office.on_works("e0", [])

	# ---- 换形象：RB+A
	await _face(st)
	await hold.call(JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_A)
	await _rest(0.3)
	check(hud.wardrobe.visible, "RB+A 换形象")
	await leaves.call("换形象", func(): return hud.wardrobe.visible)

	# ---- 人事各页
	hud.close()
	office._resume()
	await _rest(0.1)
	await btn.call(JOY_BUTTON_Y)
	await _rest(0.3)
	check(hud.hire.visible, "Y 打开人事")
	for t in HirePanel.TABS:
		hud.hire.show_tab(t[0])
		await _rest(0.15)
		await can_scroll.call(hud.hire, "人事·" + t[1])
	hud.record.open({"host": "pc", "id": "r1", "title": "远程的一段对话", "folder": "D:/x"})      # 以前的对话：看远程记录
	var lines := []
	for i in 80:
		lines.append({"t": 1798300100000.0 + i * 1000.0, "kind": "task", "label": "第 %d 句" % i, "detail": ""})
	hud.record._got({"host": "pc", "id": "r1", "log": lines, "size": 100})
	await _rest(0.3)
	await can_scroll.call(hud.record, "远程对话记录")
	await btn.call(JOY_BUTTON_B)
	await _rest(0.2)
	check(not hud.record.visible and hud.hire.visible, "远程对话记录：B 只关记录，人事还开着")
	await leaves.call("人事", func(): return hud.hire.visible)

	# ---- 设置各页
	await btn.call(JOY_BUTTON_START)
	await _rest(0.3)
	check(hud.mood.visible, "Start 打开设置")
	for id in hud.mood._pages:
		hud.mood.show_page(id)
		await _rest(0.15)
		await can_scroll.call(hud.mood, "设置·" + str(id))
	hud.mood.show_page("sound")                        # 下拉框：A 打开、A 选一项、B 只收起下拉框
	await _rest(0.15)
	var sl: HSlider = hud.mood._pages["sound"].find_children("*", "HSlider", true, false)[0]      # 滑块：按住 A 左右挪
	var v0 := sl.value
	pad.cursor = sl.get_global_rect().get_center()
	await press.call(JOY_BUTTON_A, true)
	await push.call(JOY_AXIS_LEFT_X, -1.0 if v0 > (sl.min_value + sl.max_value) / 2.0 else 1.0, 0.25)
	await press.call(JOY_BUTTON_A, false)
	check(absf(sl.value - v0) > (sl.max_value - sl.min_value) * 0.05, "设置里的滑块：按住 A 左右挪（%.2f → %.2f）" % [v0, sl.value])
	sl.value = v0
	var ob: OptionButton = hud.mood._out
	var pm := ob.get_popup()
	pad.cursor = ob.get_global_rect().get_center()
	await btn.call(JOY_BUTTON_A)
	await _rest(0.2)
	var shown := pm.visible
	var item := Vector2(pm.position) + Vector2(pm.size.x / 2.0, minf(pm.size.y, 60.0) / 2.0)
	pad.cursor = item
	var mm := InputEventMouseMotion.new()
	mm.position = item
	mm.global_position = item
	get_viewport().push_input(mm, true)
	await _rest(0.6)
	await btn.call(JOY_BUTTON_A)
	await _rest(0.2)
	check(shown and not pm.visible and hud.mood.visible, "设置里的下拉框：手柄 A 打开、A 点一项收起（%s，%d 项）" % [shown, pm.item_count])
	pad.cursor = ob.get_global_rect().get_center()
	await btn.call(JOY_BUTTON_A)
	await _rest(0.2)
	await btn.call(JOY_BUTTON_B)
	await _rest(0.2)
	check(not pm.visible and hud.mood.visible, "下拉框开着：B 只收起下拉框，设置还开着")
	await leaves.call("设置", func(): return hud.mood.visible)

	# ---- 开会、盖房间、许可、存档
	await hold.call(JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_A)
	await _rest(0.3)
	if hud.meet.visible:
		await can_scroll.call(hud.meet, "开会")
		await leaves.call("开会", func(): return hud.meet.visible)
	await hold.call(JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_Y)
	await _rest(0.3)
	check(hud.plan.visible, "LB+Y 打开盖房间")
	await can_scroll.call(hud.plan, "盖房间")
	await leaves.call("盖房间", func(): return hud.plan.visible)
	await hold.call(JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_BACK)
	await _rest(0.3)
	await can_scroll.call(hud._grants_panel, "许可")
	await leaves.call("许可", func(): return hud._grants_panel.visible)
	office.player.frozen = true
	office.player.look(false)
	hud.saves.open()
	await _rest(0.3)
	await can_scroll.call(hud.saves, "存档")
	await leaves.call("存档", func(): return hud.saves.visible)

	# ---- 走路时举手卡片开着：十字键上下翻卡片
	var long := ""
	for i in 40:
		long += "第 %d 行：要跑的命令很长很长\n" % i
	hud.asks.add(ASK.merged({"id": "qpad", "detail": long}, true))
	await btn.call(JOY_BUTTON_BACK)
	await _rest(0.8)
	var bar := hud.asks._detail.get_v_scroll_bar()
	bar.value = 0.0
	await btn.call(JOY_BUTTON_DPAD_DOWN)
	await btn.call(JOY_BUTTON_DPAD_DOWN)
	await _rest(0.1)
	check(hud.asks.visible and bar.value > 0.0 and hud.asks._more.text.contains(Lang.t("十字键")), "走路时举手卡片开着：十字键往下翻（%d），提示写十字键" % bar.value)
	hud.asks.done("qpad")
	hud.asks.clear()

	# ---- 极简模式：一直是鼠标；Y 人事、B 关掉
	office.set_mini(true)
	await _rest(0.3)
	check(pad._menu(), "极简模式：摇杆挪的是鼠标")
	await btn.call(JOY_BUTTON_Y)
	await _rest(0.3)
	check(hud.hire.visible, "极简模式：Y 打开人事")
	await btn.call(JOY_BUTTON_B)
	await _rest(0.2)
	check(not hud.hire.visible, "极简模式：B 关掉人事")
	office.set_mini(false)
	await _rest(0.3)
	hud.close()
	office._resume()

	# ---- 休息页：手柄按一下回来
	office.start_rest()
	await _rest(0.7)
	await btn.call(JOY_BUTTON_B)
	await _rest(2.0)
	check(not office.rest.on, "休息页：手柄按键回来")
	hud.close()
	office._resume()
	await _rest(0.1)
	Pad.use(false)
	pad.device = -1

## 声明得特别大的 SVG：直接按比例缩小再画，不会先画一张巨图把主线程卡住；卡住时记录写明停在哪一步
func _svg_guard_test() -> void:
	var t0 := Time.get_ticks_msec()
	var im := Art._svg_image("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200000\" height=\"150000\"><rect width=\"200000\" height=\"150000\" fill=\"#d97b4f\"/></svg>", 960)
	var ms := Time.get_ticks_msec() - t0
	check(im != null and maxi(im.get_width(), im.get_height()) <= 960 and ms < 1500, "声明 20 万像素宽的 SVG 也很快画好、大小正常（%d 毫秒，%s）" % [ms, im.get_size() if im else "没画出来"])
	var vb := Art._svg_image("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 90000 60000\"><circle cx=\"45000\" cy=\"30000\" r=\"20000\" fill=\"#3fa98b\"/></svg>", 960)
	check(vb != null and maxi(vb.get_width(), vb.get_height()) <= 960, "只写 viewBox 的大 SVG 也一样")
	Stall.at("测试里的一步")
	var sn := Stall.new()
	check(sn._where().begins_with("测试里的一步"), "卡住时的记录写明停在哪一步")
	sn.free()

## 放大看：Ctrl+滚轮放大、按住拖动、整页，多页文件单页 / 双页
func _reader_test(st: Station) -> void:
	var hud: Hud = office.hud
	office.on_works("e0", many())
	await _rest(0.3)
	office.open(st)
	var i: int = st.works.find_custom(func(w): return w["name"] == "小结.md")
	st.turn_to(i)
	await _rest(0.2)
	hud._zoom.visible = true
	hud._seen_at = ""
	await _rest(0.2)
	var big: WorkView = hud._big
	check(hud._read.visible and big.zoom == 1.0, "放大看时右上角有缩放按钮")
	var wheel := func(up: bool, ctrl: bool):
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		e.pressed = true
		e.ctrl_pressed = ctrl
		e.position = big.size * Vector2(0.3, 0.3)
		hud._on_big_input(e)
	for k in 4:
		wheel.call(true, true)
	check(big.zoom > 1.7 and big.off.x < 0.0 and "放大" in hud._big_info.text, "Ctrl+滚轮在鼠标那里放大（%.2f 倍）" % big.zoom)
	var at := big.off
	var btn := func(down: bool, pos: Vector2):
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		hud._on_big_input(e)
	btn.call(true, big.size / 2)
	for k in 3:
		var m := InputEventMouseMotion.new()
		m.position = big.size / 2 + Vector2(20, 15) * (k + 1)
		m.relative = Vector2(20, 15)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		hud._on_big_input(m)
	btn.call(false, big.size / 2 + Vector2(60, 45))
	await _rest(0.4)
	check(big.off != at and hud._zoom.visible, "按住拖动能挪，松开不会退出放大")
	var page := st.page
	wheel.call(false, false)
	check(st.page == page and big.zoom > 1.0, "放大后滚轮是上下挪，不翻页")
	_key(KEY_0)
	check(big.zoom == 1.0 and big.off == Vector2.ZERO, "按 0 回到整页")
	wheel.call(false, false)
	await _rest(0.1)
	check(st.page == page + 1 or st.showing() != i, "整页时滚轮照样翻页")
	var pdf := {"file": "D:/work/x.pdf", "at": 1.0, "kind": "pdf", "shot": true}
	Works._tall[Works.key(pdf)] = true
	Works._shots[Works.key(pdf)] = {"total": 6, "pages": {}, "asked": {}}
	hud._set_single(false)
	check(Works.spread(pdf), "竖着的多页文件默认两页并排")
	_key(KEY_D)
	check(not Works.spread(pdf) and Works.single and Prefs.take("single_page", false) and hud._single.text == "单页", "按 D 换成一页一页看，记在设置里")
	hud._set_single(false)
	btn.call(true, big.size / 2)
	btn.call(false, big.size / 2)
	await _rest(0.5)
	check(not hud._zoom.visible, "点一下（不拖）回到面板")
	hud.close()
	office._resume()

func _mouse_test(st: Station) -> void:
	var p: Player = office.player
	check(p.looking, "启动后鼠标直接控制视角")
	var y := p.rotation.y
	_move(Vector2(100, 0))
	check(absf(p.rotation.y - y) > 0.1, "移动鼠标能转视角")
	_key(KEY_ESCAPE)
	y = p.rotation.y
	_move(Vector2(100, 0))
	check(not p.looking and p.rotation.y == y and office.hud.mood.visible, "Esc 放开鼠标、打开设置（用户 2026-12-29）")
	_key(KEY_ESCAPE)
	await get_tree().process_frame
	check(not office.hud.mood.visible, "再按 Esc 关掉设置")
	var esc_bad := []
	for k in [KEY_N, KEY_B, KEY_P, KEY_C]:             # 别的窗口开着时，Esc 只关那个窗口，不打开设置（用户 2026-12-29）
		_key(k)
		await _rest(0.1)
		var was_open: bool = office.hud.is_open()
		_key(KEY_ESCAPE)
		await _rest(0.1)
		if office.hud.hire.visible and k == KEY_N:   # 人事面板：Esc 先取消，再按才关
			_key(KEY_ESCAPE)
			await _rest(0.1)
		if was_open and (office.hud.is_open() or office.hud.mood.visible):
			esc_bad.append(OS.get_keycode_string(k))
	office.start_board()
	await _rest(0.1)
	var board_open: bool = office.hud.board.visible
	_key(KEY_ESCAPE)
	await _rest(0.1)
	if board_open and (office.hud.board.visible or office.hud.mood.visible):
		esc_bad.append("board")
	check(esc_bad.is_empty() and board_open, "人事、盖房间、许可、开会、看板开着时 Esc 只关那个窗口，不打开设置：%s" % [esc_bad])
	office.hud.close()
	await _rest(0.1)
	var st0: Station = office.stations.values().filter(func(s): return not s.temp and s.animal != null)[0]
	var d0 := {"id": st0.id, "x": st0.position.x, "z": st0.position.z, "rot": st0.rotation_degrees.y}
	var was_big := st0.big
	office._put_desk(d0.merged({"big": not was_big}), true)
	await _rest(0.1)
	var grew := st0.big != was_big and st0.find_children("*", "StaticBody3D", false, false).size() == 1 and st0.animal != null
	office._put_desk(d0.merged({"big": was_big}), true)
	await _rest(0.1)
	check(grew and st0.big == was_big and st0._plate.text != "", "桌子挪到 / 挪出领导的位置：换成大桌 / 普通桌，人和名牌还在（用户 2026-12-29）")
	p.look(false)                                    # 鼠标放开（比如切到别的窗口）时
	await get_tree().process_frame
	check(office.hud._hint.visible, "放开后有提示")
	_click(_mid())
	check(p.looking, "点一下画面重新控制视角")
	await _face(st)
	check(office.target == st, "看向工位时认出员工")
	_key(KEY_E)
	check(office.hud.is_open() and not p.looking, "按 E 打开面板，鼠标放开")
	await _rest(0.3)
	var got := []
	var rec := func(id, text, files): got.append([id, text] + ([files] if files else []))
	office.hud.assign.connect(rec)
	_click(office.hud._entry.get_global_rect().get_center())
	office.hud._entry.text = "测试任务"
	_key(KEY_ENTER)
	check(got == [["e0", "测试任务"]], "点输入框、回车能派活")
	# 带文件
	var hud: Hud = office.hud
	var picked := []
	var on_pick := func(id, l): picked.append([id, l])
	hud.effort.connect(on_pick)
	hud._list_models()
	var at_high: int = hud._ids.find("effort:high")
	check(at_high > 0 and hud._ids.find("effort:") > hud._ids.find("opus") and hud._models.is_item_checked(hud._ids.find("effort:")), "换模型的菜单里能选 effort，没选过的是默认")
	hud._models.index_pressed.emit(at_high)
	check(picked == [["e0", "high"]], "选了 effort 就换")
	hud.effort.disconnect(on_pick)
	# 没发出去的话：放回输入框，图片附件也回来
	hud._entry.text = ""
	hud._attached.clear()
	hud.unsend("e0", "看看这张图", [{"name": "粘贴的图片.png", "data": "AAAA"}])
	check(hud._entry.text == "看看这张图" and hud._attached.size() == 1 and hud._chips.visible, "没发出去：字和粘贴的图片放回输入框")
	hud._entry.text = ""
	hud._attached.clear()
	hud._show_chips()
	var big := {"type": "assign", "id": "e0", "text": "x", "files": [{"name": "a.png", "data": "A".repeat(3 << 20)}]}
	check(JSON.stringify(big).length() > 64 << 10 and (Link._ws == null or Link._ws.outbound_buffer_size >= 96 << 20), "几 MB 的图片也能整条发出去（发送缓冲够大）")
	var f1 := _file("资料.pdf", "%PDF-1.4")
	var f2 := _file("草图.png", "x")
	check(hud.attach([f1, f2, f1, OS.get_temp_dir()]) == 2 and hud._chips.visible and hud._chips.get_child_count() == 2 and "资料" in hud._chips.get_child(0).text, "带上两个文件，重复的、文件夹不算")
	hud._chips.get_child(1).pressed.emit()
	await get_tree().process_frame
	check(hud._attached.size() == 1 and hud._chips.get_child_count() == 1, "点一下拿掉一个")
	got.clear()
	hud._entry.text = ""
	hud._entry.grab_focus()
	_key(KEY_ENTER)
	check(got.size() == 1 and got[0][1] == "看一下这些文件。" and got[0][2] == [{"path": f1}] and hud._attached.is_empty() and not hud._chips.visible, "只带文件不写字也能发，发完附件清空")
	var asked := []
	var spy := func(m): asked.append(m)
	Link.sent.connect(spy)
	DisplayServer.clipboard_set("")
	hud._entry.grab_focus()
	_key(KEY_V, false, true)
	Link.sent.disconnect(spy)
	check(asked.any(func(m): return m["type"] == "clipfiles"), "剪贴板里不是字：Ctrl+V 去问有没有复制的文件")
	Link.clipfiles.emit([f2])
	check(hud._attached.size() == 1 and hud._attached[0]["path"] == f2, "复制的文件粘进来就带上")
	hud._attached.clear()
	hud._show_chips()
	DisplayServer.clipboard_set("一句话")
	if DisplayServer.clipboard_get() == "一句话":       # 没有窗口时剪贴板不存东西，这条只在有窗口时查
		_key(KEY_V, false, true)
		await get_tree().process_frame
		check("一句话" in hud._entry.text and hud._attached.is_empty(), "剪贴板里是字：照常粘贴")
	hud._entry.text = ""
	Opener.dry = true
	Opener.did.clear()
	var dir := OS.get_temp_dir()
	office.on_employee(fake(0, "cat", "code", {"dir": dir}), false)
	await get_tree().process_frame
	office.hud.open(st, office.staff["e0"])
	await get_tree().process_frame
	_click(office.hud._code.get_global_rect().get_center())
	check(office.hud._code.visible and (Opener.did.is_empty() or Opener.did[-1] == ["folder", dir]) and office.hud._toast.text != "", "“在 VS Code 里看”打开员工的文件夹：" + office.hud._toast.text)
	check(not office.hud._resync.visible, "自己招的员工没有“同步原对话”")
	var sent2 := []
	var spy2 := func(m): sent2.append(m)
	Link.sent.connect(spy2)
	office.on_employee(fake(0, "cat", "idle", {"dir": dir, "from": "整理实验数据", "folder": "data"}), false)
	await get_tree().process_frame
	check(office.hud._resync.visible and not office.hud._resync.disabled, "请回来的、闲着的员工：面板上有“同步原对话”")
	_click(office.hud._resync.get_global_rect().get_center())
	check(sent2.any(func(m): return m["type"] == "resync" and m["id"] == "e0"), "点一下就去同步")
	office.on_employee(fake(0, "cat", "code", {"dir": dir, "from": "整理实验数据", "folder": "data"}), false)
	await get_tree().process_frame
	check(office.hud._resync.disabled, "在忙时点不了")
	Link.sent.disconnect(spy2)
	Opener.dry = testing()      # 测完还回“测试中不真的打开”（以前写 false：一次跑好几段时，后面“双击打开文件”那项会真的打开图片和编辑器，2026-12-29）
	await _md_test()
	await _view_keep_test()
	var box: Entry = office.hud._entry
	var low := box.size.y
	box.text = "第一行"
	box.set_caret_column(3)
	_key(KEY_ENTER, true)
	box.insert_text_at_caret("第二行，" + "很长的一句话".repeat(30))
	await get_tree().process_frame
	await get_tree().process_frame
	check(got.size() == 1 and box.text.begins_with("第一行
第二行") and box.size.y > low * 2.0, "Shift+回车换行，字多了框会长高（%d → %d）" % [low, box.size.y])
	# 撤销、重做和别的编辑快捷键（用户 2026-12-28：Ctrl+Z 没用）
	box.text = ""
	box.grab_focus()
	await get_tree().process_frame
	for ch in "你好世界":
		for down in [true, false]:
			var e := InputEventKey.new()
			e.unicode = ch.unicode_at(0)
			e.pressed = down
			get_viewport().push_input(e, true)
		await get_tree().process_frame
	var typed := box.text
	_key(KEY_Z, false, true)
	await get_tree().process_frame
	var undone := box.text
	check(typed == "你好世界" and undone == "", "Ctrl+Z 撤销打的字，连着打的算一步（%s → %s）" % [typed, undone])
	_key(KEY_Y, false, true)
	await get_tree().process_frame
	check(box.text == "你好世界", "Ctrl+Y 重做")
	_key(KEY_Z, false, true)
	_key(KEY_Z, true, true)
	await get_tree().process_frame
	check(box.text == "你好世界", "Ctrl+Shift+Z 也是重做")
	await _rest(1.0)
	box.insert_text_at_caret("。再见")
	await _rest(1.0)
	box.select_all()
	box.delete_selection()
	check(box.text == "", "全选删掉")
	_key(KEY_Z, false, true)
	check(box.text == "你好世界。再见", "删掉的一下撤回来")
	_key(KEY_Z, false, true)
	check(box.text == "你好世界", "隔了一会儿打的另算一步")
	box.text = "换了一位员工的草稿"
	_key(KEY_Z, false, true)
	check(box.text == "换了一位员工的草稿", "换人、发出去以后不会撤回到别人的字")
	box.text = ""
	box.text = "很长".repeat(400)
	await get_tree().process_frame
	await get_tree().process_frame
	var tall := box.size.y
	check(tall < box.get_line_height() * 7.5 + 30, "最多长到 6 行左右，再多就在框里滚动（%d）" % tall)
	box.text = "第一行
第二行"
	_key(KEY_ENTER)
	await get_tree().process_frame
	check(got.size() == 2 and got[1] == ["e0", "第一行
第二行"] and box.text == "", "回车把几行一起发出去，框清空")
	await get_tree().process_frame
	await get_tree().process_frame
	check(box.size.y < low + 2.0, "发完缩回一行")
	office.hud.assign.disconnect(rec)
	_click(office.hud._leave.get_global_rect().get_center())
	check(not office.hud.is_open() and p.looking, "鼠标点按钮能关掉面板")
	office.open(st)
	await _rest(0.3)
	_key(KEY_ESCAPE)
	check(not office.hud.is_open(), "一下 Esc 就能关掉面板")

## 会议室：叫来、坐下、同一个画面、对大家说、走到跟前看、散会
func _meeting_test() -> void:
	var m: Meeting = office.meeting
	var hud: Hud = office.hud
	var nav: Nav = office.room.nav
	var p: MeetingPanel = hud.meet
	for i in 3:
		office.on_employee(fake(i, office.looks[i], ["code", "idle", "idle"][i]), false)
	office.on_works("e1", many())
	await _rest(1.0)
	for s in m.seats:
		var to := m._at(s["a"], m.spec["r"] + 0.6)
		check(nav.reachable(office._spawn(), to) and _path_ok(nav.path(office._spawn(), to)), "走得到会议室的座位（%.0f 度）" % rad_to_deg(s["a"]))
	office.player.global_position = Vector3(1.4, 0, 2.6)
	_key(KEY_C)
	await _rest(0.2)
	check(p.visible and hud.is_open() and p._names.get_child_count() == office.staff.size() and p._empty.visible, "按 C 打开会议面板，在岗的都能叫")
	office.lounge.send("e2", "coffee")
	await _rest(2.0)
	for i in 3:
		_click(p._names.get_children().filter(func(b): return b.get_meta("id") == "e%d" % i)[0].get_global_rect().get_center())
		await _rest(0.1)
	check(m.list().size() == 3 and p._tiles.size() == 3 and p._send.text == "说给 3 位", "点名字叫三位来")
	var st: Station = office._at("e0")
	check(await _wait(func(): return m.there("e0") and m.there("e1") and m.there("e2"), 60.0), "三位都走到会议室坐下（在喝咖啡的先回工位拿电脑）")
	await _rest(0.8)
	var a := st.animal
	var s0: Dictionary = m.seats[m._in["e0"]["seat"]]
	check(a.global_position.distance_to(m._at(s0["a"], m.spec["r"], Station.SEAT.y)) < 0.02 and s0["lap"] != null and not a._held.has("laptop_shut"), "坐在椅子上，笔记本打开放在桌上")
	var tex: Texture2D = ((s0["lid"] as Node3D).find_children("screen*", "MeshInstance3D", true, false)[0].get_surface_override_material(0) as StandardMaterial3D).albedo_texture
	check(tex == st.texture() and st.occupant == "e0" and "麻薯" in st._plate.text, "笔记本和工位是同一个画面，工位还留着")
	check(a.kind == "code" and st.shown["kind"] == "code", "手上的活没停")
	office.on_employee(fake(0, "cat", "done"), false)
	check(await _wait(func(): return st.shown["kind"] == "done", 5.0), "开着会，屏幕照样更新")
	check(not office.lounge.send("e1"), "开会时不会溜去玩")
	# 等着没事干：玩手机、和旁边的小声聊，就是不走；有活马上坐正
	var pet := func(id): return office._at(id).animal as Animal
	m.phone("e1", 60.0)
	await _rest(0.3)
	check(pet.call("e1")._held.has("phone") and pet.call("e1").play == "phone" and m.there("e1"), "没活时在座位上玩手机")
	m.chat("e1", "e2")
	check(await _wait(func(): return pet.call("e1").talking or pet.call("e2").talking, 4.0) and pet.call("e2").play == "chat" and not pet.call("e1")._held.has("phone"), "放下手机，和旁边的聊起来")
	var home: float = m._yaw(m.seats[m._in["e1"]["seat"]]["a"] + PI)
	await _rest(0.5)
	check(absf(angle_difference(pet.call("e1").rotation.y, home)) > 0.2, "聊天时转向对方")
	office.on_employee(fake(2, office.looks[2], "run"), false)
	await _rest(0.6)
	check(pet.call("e2").play == "" and pet.call("e1").play == "" and office.lounge._chats.is_empty() and absf(angle_difference(pet.call("e1").rotation.y, home)) < 0.02, "来活了，聊天散掉，都坐正")
	office.on_employee(fake(2, office.looks[2], "idle"), false)
	office.lounge.auto = true
	var did := {}
	for k in 60:
		for id in ["e1", "e2"]:
			m._in[id]["left"] = 0.0
			did[m._in[id]["act"]] = true
		if k % 10 == 0:
			for id in office.lounge._chats:
				office.lounge._chats[id].merge({"turns": 0, "gap": true, "t": 0.0}, true)
		await _rest(0.03)
	office.lounge.auto = false
	check(did.has("phone") and did.has("chat") and m.there("e1") and m.there("e2") and not office.lounge.is_out("e1") and not office.lounge.is_out("e2"), "自己会找事打发时间，但一直待在会议室")
	for id in ["e1", "e2"]:
		m._calm(id)
	# 对大家说
	var out: Array[Dictionary] = []
	var rec := func(x): out.append(x)
	Link.sent.connect(rec)
	office.on_employee(fake(1, office.looks[1], "code"), false)
	p._entry.text = "各自说说进度"
	_key(KEY_ENTER)
	var got := out.filter(func(x): return x["type"] == "assign")
	check(got.size() == 3 and got.all(func(x): return x["text"] == "各自说说进度" and x.get("queue")) and "豆包 在忙，做完手上的就看" in hud._toast.text and m.said == "各自说说进度", "一句话说给大家，在忙的也记下，做完手上的再看")
	_click(p._tiles["e0"]["view"].get_global_rect().get_center())
	await _rest(0.1)
	check(p.to() == m.list().filter(func(x): return x != "e0") and p._send.text == "说给 2 位", "点一下画面，这句不说给 ta")
	_click(p._tiles["e1"]["box"].find_children("*", "Button", true, false)[0].get_global_rect().get_center())
	await _rest(0.2)
	check(not p.visible and hud._panel.visible and hud._who["id"] == "e1" and m.there("e1"), "点细看打开 ta 的面板，ta 不用回工位")
	_key(KEY_ESCAPE)
	check(p.visible and not hud._panel.visible, "关掉后回到会议面板")
	_click(p._go.get_global_rect().get_center())
	await _rest(0.3)
	check(not hud.is_open() and office.player.looking and office.seating.room_at(Vector2(office.player.global_position.x, office.player.global_position.z)).get("id") == "meeting", "直接去会议室")
	var seen := {}
	for id in ["e0", "e1", "e2"]:                # 站在中间，转个头就能看到每一位
		_aim(office._at(id).eye + Vector3(0, 0.1, 0))
		await _rest(0.1)
		if office.target == office._at(id) and office.target._near:
			seen[id] = true
	check(seen.size() == 3 and "（在开会）" in hud._prompt_row.get_child(0).text, "站在中间转头就能看清每一位")
	_aim(office._at("e1").eye + Vector3(0, 0.1, 0))
	await _rest(0.1)
	_key(KEY_RIGHT)
	check(office._at("e1").pinned, "在会议室也能翻 ta 做过的东西")
	_key(KEY_M)
	check(not office.placer.active, "开会时不能挪工位")
	# 挪了桌子、下班、散会
	var ds := desks()
	ds[0]["x"] -= 0.1
	office.on_desks(ds, false)
	check(m.there("e0") and st.animal.global_position.distance_to(m._at(s0["a"], m.spec["r"], Station.SEAT.y)) < 0.02, "工位挪了，开会的人不受影响")
	office.on_employee(fake(2, office.looks[2], "idle", {"presence": "away"}), false)
	check(await _wait(func(): return office.stations["A3"].occupant == "", 40.0), "开会时叫 ta 下班：回工位收拾东西再走")
	office.on_employee(fake(0, "cat", "delegate", {"desk": "L1", "role": "lead"}), false)
	await _rest(1.0)
	check(m.there("e0"), "开会时升职，散会后再搬")
	m.end()
	check(await _wait(func(): return office._at("e1").presence == "here" and not office._at("e1").out, 40.0), "散会，走回自己工位")
	check(await _seated("e0", "L1", 60.0), "升职的散会后搬去领导工位")
	check(m.list().is_empty() and m._in.is_empty() and m.seats.all(func(s): return s["who"] == "" and s["lap"] == null), "会议桌收拾干净")
	Link.sent.disconnect(rec)
	office.on_desks(desks(), false)
	office.on_employee(fake(0, "cat", "idle", {"desk": "A1"}), false)
	office.on_employee(fake(2, office.looks[2], "idle"), false)
	office.on_works("e1", [])
	await _seated("e0", "A1", 60.0)
	await _seated("e2", "A3", 60.0)

## 平面图：盖房间、改名、拆掉；小动物会去新房间玩。后台由这里代答。
func _plan_test() -> void:
	var hud: Hud = office.hud
	var pp: PlanPanel = hud.plan
	var out: Array[Dictionary] = []
	var rec := func(m): if m["type"] == "rooms_set": out.append(m)
	Link.sent.connect(rec)
	for i in 3:
		office.on_employee(fake(i, office.looks[i], "idle"), true)
	await _rest(0.4)
	var first: Array = office.rooms
	_key(KEY_B)
	await _rest(0.2)
	check(pp.visible and hud.is_open() and not office.player.looking, "按 B 打开平面图")
	var sites := Plan.sites(office.plan, office.rooms)
	var east: Dictionary = sites.filter(func(s): return s["last"] and s["side"] == "north")[0]
	check(sites.size() == 3 and sites.all(func(s): return Rect2(Vector2.ZERO, pp._map.size).encloses(pp._map.site_rect(s))), "图上有三块能盖的空地")
	_click(pp._map.global_position + pp._map.site_rect(east).get_center())
	await _rest(0.1)
	var cards := func(): return pp._side.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("kind"))
	check(cards.call().size() == Plan.kinds().size() - 1 and cards.call().all(func(b): return b.disabled == (b.get_meta("kind") == "meeting")), "点空地列出能盖的房间，会议室已经有了不能再盖")
	_click(cards.call().filter(func(b): return b.get_meta("kind") == "gym")[0].get_global_rect().get_center())
	check(out.size() == 1 and out[0]["rooms"].size() == first.size() + 1 and out[0]["rooms"][-1]["kind"] == "gym" and out[0]["drop"].is_empty() and office.rooms == first, "点健身房：只提要求，等后台答应")
	Link.rooms.emit(out[0]["rooms"])
	await _rest(0.3)
	var gid: String = office.rooms[-1]["id"]
	check(office.rooms.size() == first.size() + 1 and "健身房盖好了" in hud._toast.text and pp._name != null and pp._name.text == "健身房" and office.meeting.exists(), "盖好了，直接能改名")
	# 改名
	pp._name.text = "举铁房"
	_click(pp._side.find_children("*", "Button", true, false)[0].get_global_rect().get_center())
	check(out.size() == 2 and out[1]["rooms"][-1]["name"] == "举铁房", "改名")
	Link.rooms.emit(out[1]["rooms"])
	await _rest(0.2)
	_key(KEY_ESCAPE)
	await _rest(0.1)
	check(not pp.visible and office.player.looking, "Esc 关掉")
	# 去新房间玩
	var lo: Lounge = office.lounge
	check(office.room._signs.any(func(s): return s[1].text == "举铁房"), "门牌换了新名字")
	await _wait(func(): return lo._free_to_go(office._at("e1")) and lo._free_to_go(office._at("e2")), 30.0)      # 屏幕上的上一件事放完
	check(lo.send("e1", "run") and lo.send("e2", "punch"), "新房间里能玩的，小动物都会去")
	check(await _wait(func(): return lo.where("e1") == "there" and lo.where("e2") == "there", 60.0), "走得到健身房")
	await _rest(0.6)
	var a: Animal = office._at("e1").animal
	check(a.play == "run" and a.standing and a.position.y > 0.1 and lo.place("e1") == "举铁房", "站在跑步机上跑")
	# 拆掉
	start_plan_room(gid)
	await _rest(0.2)
	_click(pp._sure.get_global_rect().get_center())
	check(out.size() == 2 and "再点一次" in pp._sure.text, "拆之前要再点一次")
	_click(pp._sure.get_global_rect().get_center())
	check(out.size() == 3 and out[2]["rooms"].size() == first.size(), "第二下才拆")
	Link.rooms.emit(out[2]["rooms"])
	await _rest(0.2)
	check(office.rooms.size() == first.size() and pp.pick.is_empty(), "拆掉了")
	await _rest(0.2)
	var seat_ok := func(id: String) -> bool: return office._at(id).animal.global_position.distance_to(office._at(id).to_global(Station.SEAT)) < 0.05 and office._at(id).animal.mode == Animal.Mode.SEATED
	check(not lo.is_out("e1") and not lo.is_out("e2") and seat_ok.call("e1") and seat_ok.call("e2"), "正在里面玩的直接回到工位坐好，不从拆掉的墙里走出来")
	# 不能拆的
	pp.choose({"room": "main"})
	check(pp._sure.disabled and "麻薯" in pp._side.get_child(1).text, "有人的工位在里面，不能拆")
	pp.choose({"room": "boss"})
	check(pp._sure.disabled, "老板办公室不能拆")
	var ds := desks()
	ds.append({"id": "Z1", "x": 6.0, "z": 0.0, "rot": 0.0, "big": false})
	office.on_desks(ds, false)
	pp.choose({"room": "main2"})
	await _rest(0.1)
	check(not pp._sure.disabled and "1 张空工位" in pp._side.get_child(1).text, "只有空工位：说清楚会一起撤掉")
	pp.tear()
	pp.tear()
	check(out[-1]["drop"] == ["Z1"], "空工位跟着撤")
	office.on_desks(desks(), false)
	# 每种房间放在两侧都要能用：位置走得到，工位合规
	hud.close()
	for side in ["north", "south"]:
		var list: Array = first.duplicate(true)
		for k in ["gym", "restaurant", "library", "lounge", "office"]:
			var s: Dictionary = Plan.sites(office.plan, list).filter(func(x): return x["last"] and x["side"] == side)[0]
			list.append({"id": "x_" + k, "kind": k, "name": k, "side": side, "x": s["x"]})
		office.on_rooms(list)
		await _rest(0.1)
		var nav: Nav = office.room.nav
		var bad := []
		for s in lo.spots:
			var d: Vector3 = lo._door(s)
			var g := Vector2(nav._near(Vector2(d.x, d.z))) * Nav.CELL
			if String(s["room"]).begins_with("x_") and not (g.distance_to(Vector2(d.x, d.z)) < 0.32 and nav.reachable(office._spawn(), d)):
				bad.append("%s %s (%.2f, %.2f)" % [s["room"], s["act"], s["x"], s["z"]])
		for r in office.layout["rooms"]:
			for d in r.get("desks", []):
				if nav.why_not(d["x"], d["z"], d["rot"], d.get("big", false)) and String(r["id"]).begins_with("x_"):
					bad.append("%s 的工位 (%.2f, %.2f, %d) %s" % [r["id"], d["x"], d["z"], d["rot"], nav.why_not(d["x"], d["z"], d["rot"], d.get("big", false))])
		check(bad.is_empty(), "%s侧：新房间里每个位置都走得到 %s" % ["北" if side == "north" else "南", bad])
	# 全拆光也不出错（只剩老板办公室和一间办公室）
	office.on_rooms(first.filter(func(r): return r["id"] in ["boss", "main"]))
	await _rest(0.3)
	check(not office.meeting.exists() and lo.spots.is_empty() and not lo.send("e1"), "没有会议室和娱乐间也照常")
	_key(KEY_C)
	check("按 B 盖一间" in hud._toast.text and not hud.is_open(), "没有会议室时按 C 会提醒")
	office.on_rooms([])
	await _rest(0.3)
	check(office.rooms == first and office.meeting.exists() and not lo.spots.is_empty(), "恢复默认格局")
	# 走廊上的"可加房间"
	var o: Dictionary = office.layout["openings"].filter(func(x): return x["type"] == "reserved")[0]
	office.player.global_position = Vector3(o["x"], 0, o["z"] + (1.4 if o["z"] < 4 else -1.4))
	office.player.velocity = Vector3.ZERO
	_aim(Vector3(o["x"], 1.3, o["z"]))
	await _rest(0.2)
	check("盖一间新房间" in _prompt_text(), "对着空门有提示")
	_key(KEY_E)
	await _rest(0.1)
	check(pp.visible and pp.pick.has("site") and absf(pp.pick["site"]["x"] - (o["x"] - 1.05)) < 0.06, "按 E 直接选好这块地")
	# 太窄的空隙：房间能挪过去挤掉；西头也能往外接
	var keep: Array = office.rooms
	var main: Dictionary = office.rooms.filter(func(r): return r["side"] == "north")[0]
	var lead := {"id": "tl", "kind": "leader", "name": "领导办公室", "side": "north", "x": main["x"] - 3.0 - 3.4}
	var before := Plan.span(office.plan, office.rooms + [lead])
	office.on_rooms(office.rooms + [lead])
	await _rest(0.2)
	var spots := Plan.sites(office.plan, office.rooms)
	check(not spots.any(func(t): return t["side"] == "north" and not t.get("west") and t["x"] > lead["x"] and t["x"] < main["x"]), "3 米的空隙放不下任何房间，就不算能盖的地方")
	check(not office.layout["openings"].any(func(x): return x["type"] == "reserved" and x["z"] == office.plan["corridor"]["z"][0] and x["x"] > lead["x"] + 3.4 and x["x"] < main["x"]), "那里也不再留“可加房间”的门")
	var slack := Plan.room_slack(office.plan, office.rooms, lead)
	check(absf(slack.y - 3.0) < 0.02 and slack.x == 0.0, "领导办公室能往东挪 3 米，西边没有东西顶着就不往西挪")
	var shifted := []
	var take := func(l, m): shifted.append([l, m])
	pp.shift.connect(take)
	office.start_plan()
	pp.choose({"room": "tl"})
	pp.slide("tl", slack.y)
	check(shifted.size() == 1 and shifted[0][0].filter(func(r): return r["id"] == "tl")[0]["x"] == main["x"] - 3.4, "往东靠：挨上大办公室")
	pp.shift.disconnect(take)
	var moved: Array = shifted[0][0]
	office.on_rooms(moved)
	await _rest(0.2)
	var west: Array = Plan.sites(office.plan, office.rooms).filter(func(t): return t["side"] == "north" and t.get("west"))
	check(west.size() == 1 and west[0]["end"] == main["x"] - 3.4 and Plan.why_not(office.rooms, "office", west[0]) == "", "西头空出来的那块：什么房间都能盖，不够就往西接长走廊")
	pp.choose({"site": west[0]})
	var n0 := out.size()
	pp.add_room("office", west[0])
	var made: Dictionary = out[-1]["rooms"].filter(func(r): return r["kind"] == "office")[0] if out.size() > n0 else {}
	check(absf(float(made.get("x", 0.0)) - (main["x"] - 3.4 - 7.0)) < 0.02 and made["x"] < before.x, "盖在领导办公室西边，紧挨着它：%s" % str(made))
	# 挨着的两间房之间有门，走得过去；老板办公室不开
	office.on_rooms(keep)
	await _rest(0.2)
	var end_site: Dictionary = Plan.sites(office.plan, office.rooms).filter(func(t): return t["last"] and t["side"] == "north")[0]
	var west_room: Dictionary = Plan.on_side(office.rooms, "north")[-1]
	var near: bool = absf(west_room["x"] + Plan.width(west_room) - end_site["x"]) < 0.05
	office.on_rooms(office.rooms + [{"id": "tg", "kind": "gym", "name": "健身房", "side": "north", "x": end_site["x"]}])
	await _rest(0.3)
	var links: Array = office.layout["openings"].filter(func(o): return o.get("link", false) and absf(o["x"] - end_site["x"]) < 0.01)
	check(not near or (links.size() == 1 and office.room.nav.is_free(Vector3(links[0]["x"], 0, links[0]["z"]))), "挨着的两间房之间开了一扇门，走得过去")
	var boss: Dictionary = office.rooms.filter(func(r): return r["kind"] == "boss")[0]
	check(not office.layout["openings"].any(func(o): return o.get("link", false) and (absf(o["x"] - boss["x"]) < 0.01 or absf(o["x"] - boss["x"] - Plan.width(boss)) < 0.01) and (o["z"] > office.plan["corridor"]["z"][1]) == (boss["side"] == "south")), "老板办公室不和别的房间开门")
	# 公司看板：老板办公室默认有一块；不挂在门、玻璃、窗上；B 里每间房都能去掉、挂上（用户 2026-12-28）
	var boards := func(id: String) -> Array: return office.layout["props"].filter(func(q): return q["prop"] == "wall_screen" and q.get("room", "") == id)
	var covers := func(q: Dictionary, o: Dictionary) -> bool:
		var ax: bool = is_zero_approx(fposmod(float(q["rot"]), 180.0))
		var gap: float = absf(float(o["z"] if ax else o["x"]) - float(q["z"] if ax else q["x"]))
		var d: float = absf(float(o["x"] if ax else o["z"]) - float(q["x"] if ax else q["z"]))
		return gap < 0.2 and d < float(o["w"]) / 2.0 + 1.25
	var clear := func() -> bool: return not office.layout["props"].any(func(q): return q["prop"] == "wall_screen" and office.layout["openings"].any(func(o): return covers.call(q, o)))
	var all_boards := func() -> int: return office.layout["props"].filter(func(q): return q["prop"] == "wall_screen").size()
	check(boards.call(boss["id"]).size() == 1 and all_boards.call() >= 2 and office.room.board.spots().size() == all_boards.call(), "老板办公室默认有公司看板，大厅那块也还在，都亮着")
	check(clear.call(), "看板都没挂在门、玻璃、窗户上")
	check(await _board_toggle(boss["id"], out) and out[-1]["rooms"].filter(func(r): return r["id"] == boss["id"])[0].get("board") == false, "B 里点“去掉公司看板”")
	check(boards.call(boss["id"]).is_empty() and office.room.board.spots().size() == all_boards.call(), "老板办公室的看板拿掉了")
	var ok_tg: bool = await _board_toggle("tg", out)
	var bad_boards: Array = office.layout["props"].filter(func(q): return q["prop"] == "wall_screen" and office.layout["openings"].any(func(o): return covers.call(q, o)))
	check(ok_tg and boards.call("tg").size() == 1 and bad_boards.is_empty(), "健身房挂上一块，也不在玻璃上：%s" % str(bad_boards))
	check(await _board_toggle(boss["id"], out) and boards.call(boss["id"]).size() == 1, "老板办公室再挂回去")
	hud.close()
	office.on_rooms(keep)
	Link.sent.disconnect(rec)

## 战舰上的“飞船状态”：舰桥那块能去掉、挂回；舱室里也能挂，和办公楼同一套挑墙（用户 2026-12-28）
func _ship_board_test() -> void:
	var was := Plan.scene
	var keep: bool = Prefs.take("board_bridge", true)
	Plan.use_scene("ship")
	var ship: Dictionary = Mats.read_json("res://data/layouts/starship.json")
	var screens := func(lay: Dictionary, id := "*") -> Array: return lay["props"].filter(func(q): return q["prop"] == "wall_screen" and (id == "*" or q.get("room", "") == id))
	Prefs.keep("board_bridge", true)
	check(screens.call(Plan.expand(ship, [])).size() == 1, "舰桥默认挂着一块飞船状态")
	Prefs.keep("board_bridge", false)
	check(screens.call(Plan.expand(ship, [])).is_empty(), "舰桥的可以去掉")
	Prefs.keep("board_bridge", true)
	var bad := []
	for kind in ["ship_cabin", "ship_hall", "ship_lounge", "ship_mess", "ship_gym", "ship_meeting", "ship_lead", "ship_hydro"]:
		for side in ["north", "east", "south", "west"]:          # 四边都试：东西两边的舱室转了 90 度（大工作舱的看板曾压在窗上）
			var sites: Array = Plan.sites(ship, []).filter(func(st): return st["side"] == side and Plan.why_not([], kind, st) == "")
			if sites.is_empty():
				continue
			var r := {"id": "c1", "kind": kind, "name": kind, "side": sites[0]["side"], "x": Plan.start(sites[0], kind), "board": true}
			var lay: Dictionary = Plan.expand(ship, [r])
			var mine: Array = screens.call(lay, "c1")
			var rect: Rect2 = RingPlan.box(ship, r["side"], r["x"], r["x"] + Plan.width(r), Plan.depth(r)).grow(0.05)
			var on_hole: bool = mine.any(func(q): return lay["openings"].any(func(o):
				var ax: bool = is_zero_approx(fposmod(float(q["rot"]), 180.0))
				return absf(float(o["z"] if ax else o["x"]) - float(q["z"] if ax else q["x"])) < 0.2 and absf(float(o["x"] if ax else o["z"]) - float(q["x"] if ax else q["z"])) < float(o["w"]) / 2.0 + 1.25))
			var blocked := []                                     # 看板跟前还摆着的东西（装饰的该拿掉，有用的就不该挂这儿）
			for q in mine:
				var f := Vector2(sin(deg_to_rad(float(q["rot"]))), cos(deg_to_rad(float(q["rot"]))))
				var ax: bool = absf(f.x) < 0.5
				var line: float = (float(q["z"]) - 0.15 * f.y) if ax else (float(q["x"]) - 0.15 * f.x)
				var c: float = float(q["x"] if ax else q["z"])
				var s := [ax, line, c - 1.35, c + 1.35, q]
				for o in lay["props"]:
					if o != q and Plan._in_front(o, s, lay, r) != 0:
						blocked.append(o["prop"])
			if mine.size() != 1 or not rect.has_point(Vector2(mine[0]["x"], mine[0]["z"])) or on_hole or blocked:
				bad.append("%s %s %s 跟前有 %s" % [kind, side, str(mine), str(blocked)])
	check(bad.is_empty(), "每种舱室都挂得上一块，在舱室里面、不压门窗：%s" % str(bad))
	var blocking := []                                        # 舱室的默认工位不挡门：门宽两边各 0.1 米、往里 2.5 米留出一条道（用户 2026-12-28）
	for id in Plan.kinds():
		var k: Dictionary = Plan.kinds()[id]
		for o in k.get("front", []):
			if o.get("type", "") != "door":
				continue
			var lane := Rect2(float(o["at"]) - float(o["w"]) / 2.0 - 0.1, 0.0, float(o["w"]) + 0.2, 2.5)
			for dk in k.get("desks", []):
				if Nav.footprint(float(dk["x"]), float(dk["z"]), float(dk.get("rot", 0.0)), dk.get("big", false))[0].intersects(lane):
					blocking.append("%s (%s, %s)" % [id, dk["x"], dk["z"]])
	check(blocking.is_empty(), "舱室的默认工位都不挡门：%s" % str(blocking))
	Prefs.keep("board_bridge", keep)
	Plan.use_scene(was)

## B 里选这间房，点"去掉 / 挂一块公司看板"，再像后台一样答应
func _board_toggle(id: String, out: Array[Dictionary]) -> bool:
	start_plan_room(id)
	await _rest(0.1)
	var pp: PlanPanel = office.hud.plan
	var bs: Array = pp._side.find_children("*", "Button", true, false).filter(func(b): return "公司看板" in b.text and b.visible)
	if bs.is_empty():
		return false
	var n1 := out.size()
	_click((bs[0] as Button).get_global_rect().get_center())
	if out.size() == n1:
		return false
	Link.rooms.emit(out[-1]["rooms"])
	await _rest(0.3)
	return true

## 平面图里选几位，一起搬到别的房间的默认位置；满了不搬；选同一间就是重新排一个默认位（用户 2026-12-29）
func _desk_assign_test() -> void:
	var pp: PlanPanel = office.hud.plan
	var out: Array[Dictionary] = []
	var rec := func(m): if m["type"] == "desks_arrange": out.append(m)
	Link.sent.connect(rec)
	office.on_desks(desks(), false)
	for i in 3:
		office.on_employee(fake(i, office.looks[i], "idle"), true)
	await _rest(0.3)
	office.start_plan()
	await _rest(0.2)
	var room_of := func(d) -> String: return office.seating.room_at(Vector2(float(d["x"]), float(d["z"]))).get("id", "")
	var at := func(id: String) -> Dictionary: return {"x": office.stations[id].position.x, "z": office.stations[id].position.z}
	var home: String = room_of.call(at.call("A1"))
	var cards := func(): return pp._side.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("room"))
	_click(pp._map.global_position + pp._map._to(at.call("A1")["x"], at.call("A1")["z"]))
	await _rest(0.1)
	check(pp.chosen == ["A1"] and "麻薯" in pp._side.get_child(0).get_child(0).text and cards.call().size() >= 2, "点有人的工位：选上这位，列出能搬去的房间")
	var other: Array = cards.call().filter(func(b): return b.get_meta("room") != home and not b.disabled)
	check(other.size() >= 1, "有别的房间能搬")
	var to: String = other[0].get_meta("room")
	_click(other[0].get_global_rect().get_center())
	var m: Dictionary = out[-1]["desks"][0] if out else {}
	check(out.size() == 1 and out[0]["desks"].size() == 1 and m["id"] == "A1" and room_of.call(m) == to and office.seating.slots(false, to).any(func(s): return Seating._same(s, m)) and pp.chosen.is_empty(), "点一间：工位搬到那间的默认位置，选的清空")
	var ds := desks().map(func(d): return d.merged(m, true) if d["id"] == "A1" else d)
	office.on_desks(ds, false)                   # 后台照做
	await _rest(0.3)
	check(room_of.call(at.call("A1")) == to, "搬过去了")
	# 那间的默认位置都被空工位占了：显示已满，点了不搬
	var fill: Array = office.seating.slots(false, to).filter(func(s): return not Seating._same(s, m)).map(func(s): return s.merged({"big": false}))
	var full := ds.duplicate()
	for i in fill.size():
		full.append(fill[i].merged({"id": "Z%d" % i}))
	office.on_desks(full, false)
	await _rest(0.2)
	pp.choose({"desk": "A2"})
	var to_card: Array = cards.call().filter(func(b): return b.get_meta("room") == to)
	check(to_card.size() == 1 and to_card[0].disabled and "已满" in to_card[0].text, "默认位置满了：那间显示已满，点不了")
	check(not pp.move_to(to) and out.size() == 1 and "已满" in office.hud._toast.text, "硬要搬也不挪，说一声")
	# 选同一间：拆掉原来的，重新排一个默认位
	pp.chosen.assign(["A2"])
	check(pp.move_to(home) and out.size() == 2 and out[1]["desks"][0]["id"] == "A2" and room_of.call(out[1]["desks"][0]) == home and office.seating.slots(false, home).any(func(s): return Seating._same(s, out[1]["desks"][0])), "选他现在待的那间：重新排到这间的默认位置")
	# 拖一个框、整间选上
	office.on_desks(ds, false)
	await _rest(0.2)
	pp.grab(Rect2(Vector2.ZERO, pp._map.size))
	check(pp.chosen.size() == 3, "拖框把框里有人的工位都选上")
	pp.chosen.clear()
	pp.choose({"room": home})
	var all: Array = pp._side.find_children("*", "Button", true, false).filter(func(b): return "选上这间" in b.text)
	check(all.size() == 1, "选中一间有人的房间：有“选上这间的几位”")
	if all:
		_click(all[0].get_global_rect().get_center())
	check(pp.chosen.size() == 2 and not "A1" in pp.chosen, "点了就选上这间的人（搬走的那位不在里面）")
	pp.chosen.clear()
	Link.sent.disconnect(rec)
	_key(KEY_ESCAPE)
	office.on_desks(desks(), false)
	await _rest(0.2)

func start_plan_room(id: String) -> void:
	office.start_plan()
	office.hud.plan.choose({"room": id})

func _prompt_text() -> String:
	return " ".join(office.hud._prompt_row.find_children("*", "Label", true, false).map(func(l): return l.text))

## 有哪家没找到程序：人事面板里能“指定位置… / 重新找一遍”，找到了按钮马上能点，不用重开（2026-12-29）。
## 不点“指定位置…”（会弹系统的选文件窗口），直接当玩家选好了文件
func _tool_pick_test() -> void:
	var out: Array[Dictionary] = []
	var rec := func(m): out.append(m)
	Link.sent.connect(rec)
	var hp: HirePanel = office.hud.hire
	var keep: Array = office.deps.values().map(func(d): return d.duplicate(true))
	office.start_hire()
	await _rest(0.2)
	var lack := keep.map(func(d): return d.merged({"available": false, "missing": true, "how": "没找到"}, true) if d["id"] in ["chatgpt", "gemini"] else d)
	Link.departments.emit(lack)
	await _rest(0.1)
	var picks := func(): return hp._tool_row.get_children().filter(func(b): return b is Button and b.has_meta("dep")).map(func(b): return b.get_meta("dep"))
	check(hp._tool_row.visible and picks.call() == ["chatgpt", "gemini"] and hp._groups["department"]["chatgpt"].disabled and "没有安装" in hp._groups["department"]["chatgpt"].text, "没找到的那几家：按钮点不了，下面有“指定位置…”")
	var again: Array = hp._tool_row.get_children().filter(func(b): return b is Button and not b.has_meta("dep"))
	if again:
		_click(again[0].get_global_rect().get_center())
	check(out.any(func(m): return m["type"] == "tools_rescan"), "点“重新找一遍”：请后台再找")
	hp._tool_dep = "chatgpt"
	hp._tool_pick.file_selected.emit("C:/tools/codex.exe")
	check(out.any(func(m): return m["type"] == "tool_path" and m["department"] == "chatgpt" and m["path"] == "C:/tools/codex.exe"), "选好文件：交给后台核对")
	Link.departments.emit(keep.map(func(d): return d.merged({"available": false, "missing": true, "how": "没找到"}, true) if d["id"] == "gemini" else d))
	await _rest(0.1)
	check(not hp._groups["department"]["chatgpt"].disabled and picks.call() == ["gemini"], "后台说找到了：Codex 马上能选，不用重开")
	Link.departments.emit(keep)
	await _rest(0.1)
	check(not hp._tool_row.visible or picks.call().size() == keep.filter(func(d): return d.get("missing", false)).size(), "都找到了：这一行收起来")
	# 在别处（远程电脑）干活：四家都能选（用那边装的，这台电脑没装也行）（2026-12-29：Gemini、OpenCode 也能去远程电脑）
	Link.departments.emit(keep.map(func(d): return d.merged({"available": false, "missing": true, "how": "没找到"}, true) if d["id"] in ["chatgpt", "opencode"] else d))
	hp.set_spots(["my-server"])
	hp.who["place"] = "my-server"
	hp.who["department"] = "opencode"
	hp._refresh()
	var dg: Dictionary = hp._groups["department"]
	check(hp._dep_row.visible and not dg["claude"].disabled and not dg["chatgpt"].disabled and not dg["gemini"].disabled and not dg["opencode"].disabled and hp.who["department"] == "opencode", "远程电脑上 Claude、Codex、Gemini、OpenCode 都能选（这台电脑没装 Codex、OpenCode 也行）")
	hp.who["place"] = ""
	hp._refresh()
	check(dg["chatgpt"].disabled and dg["opencode"].disabled and not dg["claude"].disabled, "换回这台电脑：没装的又点不了")
	# 模拟模式（本机一家都没装）：“在哪里找对话”照样能打开、能加远程电脑，但新人不去那边（2026-12-29）
	hp.mock = true
	hp.show_tab("past")
	check(hp._far_open.visible, "模拟模式里也有“在哪里找对话”，能加远程电脑")
	hp.show_tab("new")
	hp.who["place"] = "my-server"
	hp._refresh()
	check(not hp._spot_row.visible and hp.who["place"] == "", "模拟模式：新人不选在哪干活")
	hp.mock = false
	# 真实模式里的“模拟”这一家（2026-12-29）：总能选；没有文件夹、在哪干活、模型和 effort 这几行
	hp._refresh()
	check(hp._groups["department"].has("demo") and not hp._groups["department"]["demo"].disabled, "人事里有“模拟”这一家，一直能选")
	hp.who["department"] = "demo"
	hp.who["place"] = "my-server"
	hp._refresh()
	check(not hp._home_row.visible and hp._spot_row.visible and not hp._model_row.visible and not hp._effort_row.visible and hp.who["place"] == "", "选了“模拟”：文件夹、模型、effort 藏起来，在哪干活还在（只在这台电脑）")
	hp.who["department"] = "claude"
	hp._refresh()
	check(hp._model_row.visible, "换回 Claude：模型那行回来")
	# 在远程电脑干活（2026-12-29）：看那边装了哪几家，不看这台电脑；从“模拟”点远程电脑换成那边有的一家
	hp.set_far_tools({"my-server": {"claude": false, "codex": true, "gemini": false, "opencode": false}})
	hp._set_dep("demo")
	hp._set_place("my-server")
	var dgs: Dictionary = hp._groups["department"]
	check(hp.who["department"] == "chatgpt" and hp.who["place"] == "my-server", "从“模拟”点远程电脑：换成那边装了的 Codex")
	check(not dgs["chatgpt"].disabled and dgs["claude"].disabled and dgs["gemini"].disabled and "（那边没装）" in dgs["gemini"].text and "my-server" in dgs["gemini"].tooltip_text, "那边没装的点不了，按钮和提示说的是那边")
	check(not dgs["demo"].disabled, "在远程电脑时“模拟”还能点")
	hp._set_dep("demo")
	check(hp.who["place"] == "", "点“模拟”回到这台电脑")
	hp.set_far_tools({})
	hp._set_place("my-server")
	check(not dgs["gemini"].disabled and not "（" in dgs["gemini"].text, "还没问到那边装了什么：几家都能点")
	hp._set_place("")
	hp.who["department"] = "claude"
	hp._refresh()
	# 主按钮（用户 2026-12-29）：新人页“自动安排工位”是橙色、最右、回车；“自己选工位”是普通按钮
	var bar: Node = hp._go.get_parent()
	check(hp._auto.visible and hp._auto.get_index() > hp._go.get_index() and "回车" in hp._auto.text and not "回车" in hp._go.text and hp._auto.get_theme_stylebox("normal").bg_color == Color("#e8703c") and hp._go.get_theme_stylebox("normal").bg_color != Color("#e8703c") and bar == hp._auto.get_parent(), "新人页：自动安排工位是主按钮（橙色、最右、回车）")
	Pad.use(true)
	Pad.use(false)
	check("回车" in hp._auto.text and hp._go.text == Lang.t("自己选工位"), "新人页：换过手柄再换回键盘，按钮字不变（%s / %s）" % [hp._go.text, hp._auto.text])
	hp.show_tab("here")
	check(not hp._auto.visible and hp._go.get_theme_stylebox("normal").bg_color == Color("#e8703c"), "在岗页：没有自动安排，主按钮回到 _go")
	hp.show_tab("new")
	hp.set_spots([])
	Link.departments.emit(keep)
	Link.sent.disconnect(rec)
	office.hud.close()
	await _rest(0.1)

## 招聘 -> 摆工位 -> 走进来 -> 挪工位 -> 离职。后台由这里代答。
func _hire_test() -> void:
	var out: Array[Dictionary] = []
	var rec := func(m): out.append(m)
	Link.sent.connect(rec)
	var hud: Hud = office.hud
	var hp: HirePanel = hud.hire
	var pl: Placer = office.placer
	var ds := desks()
	office.player.global_position = Vector3(1.4, 0, 1.6)
	_aim(Vector3(-0.5, 0, 0.5))
	await _rest(0.2)
	_key(KEY_N)
	check(hp.visible and not office.player.looking, "随时按 N 打开人事面板")
	await _rest(0.2)
	check(hp._name.text != "" and hp._title.text != "" and hp.who["look"] in office.looks and not hp._groups.has("role"), "名字、职位、形象已随机填好，不用选级别")
	var off_deps: Array = hp.deps.values().filter(func(d): return not d["available"]).map(func(d): return d["id"])      # Gemini 接入以后（2026-12-29）不再固定拿它测：哪家没接入、没安装就查哪家
	check(off_deps.all(func(k): return hp._groups["department"][k].disabled) and not hp._groups["department"]["claude"].disabled, "没接入、没安装的点不了（%s）" % ",".join(off_deps))
	var halls: Array = office.layout["rooms"].filter(func(r): return Plan.kinds().get(String(r.get("kind", "")), {}).get("first", false)).map(func(r): return r["id"])
	var others: Array = office.layout["rooms"].filter(func(r): return not r["id"] in halls and r.get("desks", []).any(func(d): return not d.get("big", false))).map(func(r): return r["id"])
	var order: Array = office.seating.rank(false, [], {others[0]: 5} if others else {})
	var order2: Array = office.seating.rank(false, [], {halls[-1]: 2})
	check(halls.size() >= 1 and order.slice(0, halls.size()) == order.filter(func(x): return x in halls) and order2[0] == halls[-1], "没选房间时自动安排：先坐大办公室（别的房间人再多也排后面），大办公室之间人多的先坐（%s）" % [order])
	_click(hp._groups["department"]["chatgpt"].get_global_rect().get_center())
	await _rest(0.1)
	check(hp.who["department"] == "chatgpt" and hp.who["model"] == "sol" and hp._groups["model"].has("astra") and not hp._groups["model"].has("haiku"), "换成 Codex，模型跟着换一排")
	check(hp._effort_row.visible and hp._groups["effort"][""].button_pressed, "招人时也能选 effort，先是默认")
	_click(hp._groups["effort"]["xhigh"].get_global_rect().get_center())
	check(hp.who["effort"] == "xhigh", "选“很高”")
	_click(hp._groups["department"]["claude"].get_global_rect().get_center())
	await _rest(0.1)
	check(hp.who["model"] == "sonnet" and hp._pets.pet.dress == office.deps["claude"]["dress"] and office.deps["claude"]["dress"] != office.deps["chatgpt"]["dress"], "换回来也一样，衣服颜色跟着换")
	_click(hp._groups["department"]["opencode"].get_global_rect().get_center())
	await _rest(0.1)
	check(not hp._effort_row.visible and hp.who["effort"] == "", "不能选 effort 的那家不显示这一排")
	check(hp.who["model"] == "hy4" and "不用登录" in hp._note.text and not hp._side.visible, "OpenCode：默认选官方写明不留存的免费模型，并写清楚")
	out.clear()
	_click(hp._groups["model"]["more"].get_global_rect().get_center())
	await _rest(0.1)
	check(hp._side.visible and out.any(func(x): return x["type"] == "models" and x["department"] == "opencode") and "正在问" in hp._items.get_item_text(0), "点更多：现查名单")
	Link.models.emit(MODELS)
	await _rest(0.1)
	check(hp._items.item_count == 3 and "免费" in hp._items.get_item_text(0) and "按量计费" in hp._items.get_item_text(2), "列出能用的模型，标明收不收费")
	_click(hp._items.global_position + hp._items.get_item_rect(1).get_center())
	await _rest(0.1)
	check(hp.who["model"] == "opencode/big-pickle" and "big-pickle" in hp._groups["model"]["more"].text and hp._groups["model"]["more"].button_pressed, "选名单里的模型")
	_click(hp._groups["department"]["claude"].get_global_rect().get_center())
	await _rest(0.1)
	check(hp.who["model"] == "sonnet" and not hp._side.visible and hp._note.text == "", "换别家就回到那家的模型")
	Link.budgets.emit({"claude": {"fiveHour": 0.17, "sevenDay": 0.4}, "chatgpt": {"fiveHour": 0.02, "sevenDay": null}})
	hud.set_mode("real")
	hud.set_online(true)
	check("Claude 额度已用：5 小时 17% · 本周 40%" in hud._status.text and "Codex 额度已用：5 小时 2%" in hud._status.text, "两家的额度分开显示")
	hud.set_budgets({})
	hud.set_mode("mock")
	hud.set_online(Link.online)
	var used: Array = office.staff.values().map(func(x): return x["name"])
	var given := []
	for i in 40:
		hp.randomize_all()
		given.append(hp._name.text)
	check(not given.any(func(n): return n == "" or n in used), "随机的名字避开在用的")
	_click(hp._blank.get_global_rect().get_center())
	await _rest(0.1)
	check(hp._blank.button_pressed and not hp._name.visible and not hp._job.visible, "不取名：名字和职位都收起来")
	var ghost: Array[Dictionary] = []
	var see := func(w, _a): ghost.append(w)
	hp.confirmed.connect(see)
	hp.submit()
	hp.confirmed.disconnect(see)
	check(ghost.size() == 1 and ghost[0].get("plain") == true and not ghost[0].has("name") and not ghost[0].has("title"), "发给后台的资料里没有名字和职位")
	pl.stop()
	_key(KEY_N)
	await _rest(0.2)
	check(not hp._blank.button_pressed and hp._name.visible and hp._name.text != "", "下次打开还是默认取名")
	office._take_deps([office.deps["claude"].merged({"login": "去登录一次"}), office.deps["chatgpt"].merged({"available": false, "missing": true, "how": "先安装"}, true)])
	hp.open()
	await _rest(0.1)
	check("没有安装" in hp._groups["department"]["chatgpt"].text and hp._groups["department"]["chatgpt"].disabled and "去登录一次" in hp._note.text, "没装的选不了；没登录的说清楚怎么登录")
	office._take_deps([office.deps["claude"].merged({"available": false, "missing": true}, true), office.deps["chatgpt"].merged({"available": true}, true)])
	hp.open()
	check(hp.who["department"] == "chatgpt", "没装 Claude 就默认选装了的那家")
	for x in JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../backend/departments.json")))["departments"]:
		office._take_deps([x])
	hp.open()
	await _rest(0.1)
	hp.show_tab("past")
	hp._pick(PAST[0].merged({"nick": "咖啡历史的论文"}))
	check(hp._name.text == "咖啡历史的论文" and not hp._blank.visible, "请回旧对话：名字从标题里取")
	hp._name.text = "阿土"
	hp._name.text_changed.emit("阿土")
	hp._pick(PAST[1].merged({"nick": "整理实验数据"}))
	check(hp._name.text == "阿土", "自己打的名字不替换")
	office.on_employee(fake(1, "shiba", "idle", {"name": "小猫海报", "title": "", "plain": true}), true)
	check(office.stations["A2"]._plate.text == "小猫海报", "没有职位时名牌只写名字")
	office.on_employee(fake(1, "shiba", "idle"), true)
	hp.open()
	await _rest(0.1)
	_click(hp._groups["model"]["haiku"].get_global_rect().get_center())
	check(hp.who["model"] == "haiku", "能选模型")
	var pet: String = hp.who["look"]
	out.clear()
	_click(hp._go.get_global_rect().get_center())      # 回车现在是自动安排（2026-12-29），自己选要点按钮
	check(pl.active and not hp.visible and office.player.looking and out.is_empty(), "点“自己选工位”进入摆放，不会立刻放下")
	_aim(Vector3(-1.25, 0, -2.4))
	await _rest(0.1)
	_click(_mid())
	check(pl.active and pl.reason != "" and out.is_empty(), "压着别人的工位放不下：" + pl.reason)
	_aim(Vector3(-3.4, 0, -2.4))
	await _rest(0.1)
	check(pl.sit == "A1", "对准空工位就是坐那里")
	_aim(Vector3(-1.25, 0, 0.5))
	await _rest(0.1)
	check(pl.sit == "" and pl.reason == "", "空地可以放" + pl.reason)
	_key(KEY_R)
	_click(_mid(), MOUSE_BUTTON_WHEEL_UP)
	check(is_equal_approx(pl.rot, 180.0), "R 和滚轮都能转方向")
	await _rest(0.1)
	_click(_mid())
	check(not pl.active and out.size() == 1 and out[0]["type"] == "hire" and out[0]["look"] == pet and out[0]["desk"].get("rot") == 180.0, "左键放下，新人资料发给后台")
	if out.is_empty():
		Link.sent.disconnect(rec)
		return
	ds.append({"id": "n1", "x": out[0]["desk"]["x"], "z": out[0]["desk"]["z"], "rot": 180.0, "big": false})
	office.on_desks(ds, false)
	var e := fake(4, pet, "idle", {"desk": "n1", "name": out[0]["name"]})
	office.on_employee(e, false)
	var st: Station = office.stations["n1"]
	check(st.presence == "arriving", "工位出现在选好的位置，新人进门")
	check(_path_ok(office.room.nav.path(office._spawn(), st.side_point())), "新人的路不穿墙、不穿家具")
	await _rest(1.0)
	ds[-1]["x"] += 0.5
	office.on_desks(ds, false)
	check(await _seated("e4", "n1") and st.animal.global_position.distance_to(st.to_global(Station.SEAT)) < 0.02, "半路桌子挪了，也能走到新位置坐下")
	pl.start(false, true, "", 180.0)
	_aim(st.position)
	await _rest(0.1)
	check(pl.reason != "", "新工位也算占地")
	_click(_mid(), MOUSE_BUTTON_RIGHT)
	check(not pl.active, "右键取消摆放")
	await _face(st)
	_key(KEY_M)
	check(pl.active and pl.ignore == "n1", "按 M 挪工位")
	office.player.global_position = Vector3(1.4, 0, 2.6)
	_aim(Vector3(-0.5, 0, 0.75))
	await _rest(0.1)
	check(pl.reason == "", "可以挪到和原位置重叠的地方" + pl.reason)
	_click(_mid())
	check(out[-1]["type"] == "desk_move" and out[-1]["desk"] == "n1", "新位置发给后台")
	ds[-1].merge(out[-1].get("to", {}), true)
	office.on_desks(ds, false)
	check(st.animal.global_position.distance_to(st.to_global(Station.SEAT)) < 0.02 and absf(st.position.x - ds[-1]["x"]) < 0.01, "人跟着工位一起挪")
	# 下班的员工在人事面板里叫回来
	office.on_employee(e.merged({"presence": "away"}, true), false)
	await _wait(func(): return st.occupant == "", 10.0)
	_key(KEY_N)
	await _rest(0.2)
	_click(hp._groups["tab"]["away"].get_global_rect().get_center())
	await _rest(0.2)
	check(hp.tab == "away" and hp.who.get("id") == "e4" and not hp._form.visible, "下班的员工列在人事面板里")
	_key(KEY_ENTER)
	check(out[-1]["type"] == "presence" and out[-1]["value"] == "here" and not hp.visible, "回车把 ta 叫回来")
	office.on_employee(e, false)
	await _seated("e4", "n1")
	# 以前的对话：对着空工位招，直接坐下
	await _face(office.stations["A1"])
	_key(KEY_E)
	check(hp.visible, "对着空工位按 E 找人来坐")
	hp.show_tab("past")
	_key(KEY_ENTER)
	check(hp.visible, "没选对话时回车不起作用")
	hp.set_sync(true)
	check(hp._back.visible and hp._back.text.ends_with("：开"), "以前的对话这一页有“接回原对话”的开关")
	_click(hp._back.get_global_rect().get_center())
	await _rest(0.2)
	check(out[-1]["type"] == "sync_set" and out[-1]["on"] == false and hp._back.text.ends_with("：关"), "点一下就关掉")
	hp.set_sync(true)
	hp._items.select(1)
	hp._pick(PAST[1])
	check(hp.who["model"] == "sonnet" and "费额度" in hp._note.text, "选中对话：长对话提醒额度")
	check(hp._items.get_theme_color("font_hovered_selected_color") != (hp._items.get_theme_stylebox("hovered_selected") as StyleBoxFlat).bg_color and hp._items.get_theme_stylebox("hovered_selected") != ThemeDB.get_default_theme().get_stylebox("hovered_selected", "ItemList"), "选中的那条，鼠标指着时字也看得清")
	_click(hp._groups["auto"][true].get_global_rect().get_center())
	await _rest(0.2)
	check(hp.who["auto"] == true and hp._groups["auto"][true].button_pressed and not hp._groups["auto"][false].button_pressed, "招人时能选“自动”")
	hp._items.select(2)
	hp._pick(PAST[2])
	check(hp.who["department"] == "chatgpt" and hp.who["model"] == "sol" and not hp._dep_row.visible, "Codex 的对话还由 Codex 接着做")
	var asked := []
	var spy := func(m): if m["type"] == "history": asked.append(m)
	Link.sent.connect(spy)
	check(hp._reload.visible, "以前的对话那一页有“刷新”")
	hp._reload.pressed.emit()
	Link.sent.disconnect(spy)
	check(asked.size() == 1 and hp._reload.disabled, "点“刷新”重新要一遍以前的对话")
	hp.set_history(PAST.map(func(x): return x.merged({"taken": ["花卷"]}) if x["id"] == "p2" else x))
	check(not hp._reload.disabled and hp._reload.text == "刷新" and hp._items.get_item_text(1).begins_with("👤 已有员工"), "名单回来了：已经有员工的对话标出来")
	hp._pick(PAST[1].merged({"taken": ["花卷"]}))
	check("已经有员工在用（花卷）" in hp._note.text and "另开分支" in hp._note.text and not hp._go.disabled, "选中时说清楚：再请一位是另一条分支，照样能请")
	hp.set_history(PAST.map(func(x): return x.merged({"open": true}) if x["id"] == "p1" else x))
	check(hp._items.get_item_text(0).begins_with("⚠ 正开着"), "正在别处开着的对话，列表里标出来")
	var texts := func(): return range(hp._items.item_count).map(func(i): return hp._items.get_item_text(i))
	check(texts.call().all(func(t): return "Claude" in t or "Codex" in t) and hp._vendors.visible and hp._vendors.get_child_count() == 3, "每条写着是哪家的，上面能按家分开看：" + str(hp._vendors.get_children().map(func(b): return b.text)))
	hp._vendors.get_child(2).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	check(hp.vendor == "chatgpt" and hp._items.item_count == 1 and "Codex" in hp._items.get_item_text(0), "只看 Codex 的")
	hp._vendors.get_child(0).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	check(hp.vendor == "" and hp._items.item_count == PAST.size(), "回到全部")
	await _far_test(hp)
	hp._pick(PAST[0].merged({"open": true}))
	check("正在别处开着" in hp._note.text and not hp._go.disabled, "选中时写清楚会分成两份，但照样能请：" + hp._note.text.get_slice("\n", hp._note.text.count("\n")))
	hp.set_history(PAST)
	hp._items.select(1)
	hp._pick(PAST[1])
	hp.set_history([PAST[2]] + PAST.slice(0, 2))
	check(hp._items.is_selected(2) and not hp._go.disabled and hp.who["department"] == "claude", "名单补齐时，选好的那条不丢")
	hp.set_history(PAST)
	_key(KEY_ENTER)
	check(not pl.active and out[-1]["type"] == "hire" and out[-1]["resume"] == "p2" and out[-1]["auto"] == true and out[-1]["desk"] == {"id": "A1"}, "请回以前的对话，坐到选好的空工位")
	# 离职要点两下；桌子留着
	await _face(st)
	office.open(st)
	await _rest(0.2)
	_click(hud._fire.get_global_rect().get_center())
	check(out[-1]["type"] != "fire" and hud.is_open(), "离职第一下只是询问")
	_click(hud._fire.get_global_rect().get_center())
	check(out[-1]["type"] == "fire" and not hud.is_open(), "第二下才确认")
	office._on_fired("e4")
	check(st.presence == "leaving", "离职：收拾东西")
	check(await _wait(func(): return st.occupant == "" and not office._free.has("e4"), 40.0) and office.stations.has("n1") and st._plate.text == "", "走出门，桌子留下、名牌空着")
	check(office.room.nav.why_not(2.7, 3.0, 0, false) != "", "挡门的位置放不了")
	await _auto_test(out)
	_key(KEY_P)
	check(hud.is_open(), "按 P 看已给的许可")
	_key(KEY_ESCAPE)
	check(not hud.is_open() and office.player.looking, "Esc 关掉")
	Link.sent.disconnect(rec)

## 自动安排工位、排回默认。out 是发给后台的消息
func _auto_test(out: Array[Dictionary]) -> void:
	var hp: HirePanel = office.hud.hire
	var nav: Nav = office.room.nav
	var se: Seating = office.seating
	var all := []                                 # 默认位置全摆满也要合法、走得通
	for r in office.layout["rooms"]:
		for d in r.get("desks", []):
			all.append({"id": "d%d" % all.size(), "x": d["x"], "z": d["z"], "rot": d["rot"], "big": d.get("big", false)})
	var bad := []
	office.on_desks(all, false)
	for d in all:
		var why := nav.why_not(d["x"], d["z"], d["rot"], d["big"], d["id"])
		if why:
			bad.append("%s,%s %s" % [d["x"], d["z"], why])
	check(all.size() == 19 and bad.is_empty() and not nav.cut_off(office._spawn()), "默认工位 %d 个全摆上，不碰家具、不挡门、都走得到 %s" % [all.size(), bad])
	check(nav.step_out(Vector3(0.9, 0, -2.75)) != Vector3(0.9, 0, -2.75) and nav.step_out(Vector3(3, 0, 2)) == Vector3(3, 0, 2), "桌子挪到老板脚下时，老板让到旁边")
	for e in office.staff.values():               # 只留 A1 一个人，从头来
		if e["id"] != "e0":
			office._on_fired(e["id"])
	var ds: Array = [desks()[0], desks()[2]]
	office.on_desks(ds, false)
	office.on_employee(fake(0, "cat", "idle"), true)
	office.player.global_position = Vector3(1.6, 0, 2.6)
	await _wait(func(): return office.stations["A3"].occupant == "", 20.0)
	var hire := func(dep: String) -> Dictionary:
		out.clear()
		_key(KEY_N)
		await _rest(0.2)
		_click(hp._groups["department"][dep].get_global_rect().get_center())
		await _rest(0.1)
		var was_name: String = hp._name.text
		var was_look: Dictionary = {"look": hp.who["look"], "style": hp.who.get("style", {})}
		_click(hp._auto.get_global_rect().get_center())
		await _rest(0.1)
		# 自动安排后人事页不关（用户 2026-12-30）：名字、样子换一副新的，接着招
		var got: Dictionary = out[-1]["desk"] if out and out[-1]["type"] == "hire" and not office.placer.active and hp.visible and not office.player.looking and hp._name.text != was_name and hp._name.text != "" else {}
		check(got.is_empty() or {"look": hp.who["look"], "style": hp.who.get("style", {})} != was_look, "自动安排后面板不关，样子换了一副")
		hp.cancelled.emit()
		await _rest(0.1)
		return got
	var c0: Dictionary = await hire.call("claude")
	check(c0 == {"id": "A3"}, "自动安排：先坐现成的空工位，人事页不关、换了名字 %s" % c0)
	var c: Dictionary = await hire.call("chatgpt")
	check(c == {"id": "A3"}, "哪家的都一样，混着坐")
	ds = [desks()[0]]
	office.on_desks(ds, false)
	for i in 8:                                   # 一号办公室有 7 个空的默认位置，第 8 个人去二号
		var s := se.find(false, [], "", office.player.global_position, office._spawn())
		check(not s.is_empty() and nav.why_not(s["x"], s["z"], s["rot"], false) == "" and (se.room_at(Vector2(s["x"], s["z"]))["id"] == "main") == (i < 7), "连招第 %d 个：%s" % [i + 1, s])
		if s:
			ds.append({"id": "q%d" % i, "x": s["x"], "z": s["z"], "rot": s["rot"], "big": false})
			office.on_desks(ds, false)
	# 摆放时按 Q
	ds = [desks()[0], desks()[3]]
	office.on_desks(ds, false)
	out.clear()
	_key(KEY_N)
	await _rest(0.2)
	office.hud.hire.submit()                      # 自己选工位（回车现在是自动安排）
	await _rest(0.1)
	check(office.placer.active and "Q 自动安排" in office.hud._toast.text, "自己找的时候，提示能按 Q")
	_key(KEY_Q)
	check(not office.placer.active and out and out[-1]["type"] == "hire" and out[-1]["desk"].get("x") == -1.25, "按 Q 也能自动安排")
	# F4 排回默认
	ds = [{"id": "A1", "x": -3.4, "z": -2.75, "rot": 0, "big": false}, {"id": "z1", "x": 0.25, "z": 0.5, "rot": 270, "big": false}, {"id": "z2", "x": 2.75, "z": -0.5, "rot": 90, "big": false}, {"id": "L1", "x": 6.4, "z": 0.5, "rot": 0, "big": true}]
	office.on_desks(ds, false)
	office.on_employee(fake(1, "shiba", "idle", {"desk": "z2", "department": "chatgpt"}), true)
	out.clear()
	_key(KEY_F4)
	check(out.is_empty(), "F4 第一下只是询问")
	_key(KEY_F4)
	var to: Dictionary = {}
	for d in out[-1].get("desks", []) if out else []:
		to[d["id"]] = d
	check(to.size() == 4 and to["A1"]["x"] == -3.4 and to["z2"]["x"] == -1.25 and to["z1"]["rot"] == 0.0 and to["z1"]["x"] == 0.9 and se.room_at(Vector2(to["L1"]["x"], to["L1"]["z"]))["id"] == "lead1", "第二下排回默认：已在位的不动，大桌回领导办公室")
	for d in ds:
		d.merge(to.get(d["id"], {}), true)
	office.on_desks(ds, false)
	check(office.stations["z2"].animal.global_position.distance_to(office.stations["z2"].to_global(Station.SEAT)) < 0.02 and not nav.cut_off(office._spawn()), "人跟着桌子一起过去")
	_key(KEY_F4)
	_key(KEY_F4)
	check(out[-1]["desks"].any(func(d): return d["id"] == "z1" and d["x"] == 0.25 and d["rot"] == 270.0), "再按两下换回原来的摆法")
	office._before = [{"id": "z1", "x": 0.25, "z": 0.5, "rot": 270.0, "big": false}]
	office._after = office._desk_list()
	office._stale = true
	office.on_rooms(office.rooms.duplicate(true))
	await _rest(0.1)
	check(office._before.is_empty() and office._after.is_empty(), "盖了 / 拆了房间以后不能再换回之前的摆法（原来的位置可能在拆掉的房间里；用户 2026-12-29）")

## 联机截图：先拍空闲，再派活，每隔几秒拍一张办公室里的样子
func _livecam() -> void:
	var who := opt("who", "mochi")
	await _wait(func(): return Link.online and office._at(who) != null, 10.0)
	await _rest(2.0)
	if not _o.has("cam"):
		var st: Station = office._at(who)
		await _face(st)
		office.player.global_position = st.to_global(Vector3(0.55, 0, 1.35))
		_aim(st.to_global(Vector3(0, 0.95, -0.15)))
	for i in int(opt("n", "4")):
		await _save("%s%d.png" % [opt("livecam", ""), i])
		if i == 0 and opt("task", "随便做点什么") != "-":
			Link.send({"type": "assign", "id": who, "text": opt("task", "随便做点什么")})
		if i == int(opt("tidy_at", "-1")):             # 联调：拍到第几张时按两下 F4（所有工位排回默认）
			office._tidy()
			office._tidy()
		await _rest(float(opt("gap", "2.2")))
		if i > 1 and office.staff.has(who) and office.staff[who]["status"] in ["done", "error"]:      # 新公司里没有这位（联调换场景时）
			_o["n_done"] = int(_o.get("n_done", 0)) + 1
			if _o["n_done"] > 2:            # 交付后再拍两张就停
				break
	print("LIVECAM ", office.staff.get(who, {}).get("status", "-"))      # 新公司里没有这位：别在这里出错卡住不退出
	get_tree().quit()

func _tour() -> void:
	var out := opt("tour", "")
	var who := opt("who", "")
	await _wait(func(): return Link.online and office._at(who) != null, 10.0)
	var st: Station = office._at(who)
	await _face(st)
	office.player.global_position = st.to_global(Vector3(0.62, 0, 1.45))
	_aim(st.to_global(Vector3(0, 0.98, -0.15)))
	print("  ", st.works.size(), " 样，图准备好了：", await _wait(func(): return st.showing() >= 0 and Works.ready(st.works[st.showing()], 0, ScreenView.PX), 20.0))
	await _rest(2.0)
	await _save(out + "desk.png")
	office.open(st)
	await _rest(float(opt("gap", "4")))
	await _save(out + "panel.png")
	for i in int(opt("skip", "1")):
		_key(KEY_RIGHT)
	await _rest(float(opt("gap", "4")))
	await _save(out + "panel2.png")
	_click(office.hud._screen.get_global_rect().get_center())
	_key(KEY_DOWN)
	await _rest(4.0)
	await _save(out + "zoom.png")
	for k in office.stations:                      # 名册里的工位在现在的布局里站不站得住
		var d: Station = office.stations[k]
		var no: String = office.room.nav.why_not(d.position.x, d.position.z, d.rotation_degrees.y, d.big, k)
		print("  工位 %s（%.2f, %.2f）：%s" % [k, d.position.x, d.position.z, no if no else "没问题"], "" if office.room.nav.reachable(d.side_point(), Vector3(3.25, 0, 5.0)) else "，走不出来！")
	print("TOUR ", office.hud._info.text)
	get_tree().quit()

## 连模拟后台：派活、举手、升职搬家、同事开工、临时帮手、请离职
func _e2e() -> void:
	check(await _wait(func(): return Link.online and office.stations.size() == 4 and office.staff.size() == 3, 10.0), "连上后台，三个员工就位，领导工位空着")
	var seen := {}
	Link.employee.connect(func(e): if e["id"] == "naitang": seen[e["kind"]] = true)
	Link.send({"type": "assign", "id": "naitang", "text": "看看那个文件夹"})
	check(await _wait(func(): return office.hud.asks.tag.visible, 10.0), "员工举手：右上角出现小条")
	_key(KEY_H)
	check(office.hud.asks.visible, "按 H 打开请示")
	check(office.staff["naitang"]["kind"] == "waiting", "举手时状态是等老板")
	await _rest(0.8)
	_key(KEY_2)
	check(await _wait(func(): return not office.hud.asks.visible and office.hud._grants.size() == 1, 5.0), "按 2：同意并记住")
	Link.send({"type": "revoke", "text": office.hud._grants[0]})
	check(await _wait(func(): return office.hud._grants.is_empty(), 5.0), "许可能收回")
	Link.send({"type": "assign", "id": "mochi", "text": "让大家分头写点东西"})
	check(await _wait(func(): return office.staff["mochi"]["role"] == "lead", 10.0), "带人就升为领导")
	check(await _wait(func(): return office.staff["doubao"]["by"] == "麻薯" and office.staff["doubao"]["status"] == "working", 5.0), "同事接到活，在自己工位开工")
	check(await _seated("mochi", "L1"), "搬到领导工位")
	check(await _wait(func(): return not office.helpers.is_empty(), 60.0), "临时帮手来了")
	var h: String = office.helpers.keys()[0] if office.helpers else ""
	check(await _wait(func(): return office._at(h) and office._at(h).presence == "here", 40.0), "帮手坐下干活")
	check(await _wait(func(): return office.staff["mochi"]["status"] == "done" and office.staff["naitang"]["status"] == "done", 60.0), "都做完了")
	check(await _wait(func(): return office.helpers.is_empty(), 60.0), "帮手回家")
	print("  奶糖依次在做：", seen.keys())
	Link.send({"type": "fire", "id": "doubao"})
	check(await _wait(func(): return office._at("doubao") == null and not office.staff.has("doubao"), 20.0) and office.stations.has("A2"), "离职后桌子留下")
	_finish("联调")

## 公司看板按 E 打开：内容和墙上一样；人多了能往下拖；点一位直接打开 ta 的面板（ta 不走过来），关掉回到看板（用户 2026-12-28）
func _board_panel_test() -> void:
	var hud: Hud = office.hud
	var bp: BoardPanel = hud.board
	check(not office.room.board.spots().is_empty(), "墙上有公司看板")
	var c: Vector3 = office.room.board.spots()[0]
	var front: Vector3 = (office.room.board.screens[0] as MeshInstance3D).global_basis.z * Vector3(1, 0, 1)
	office.player.global_position = Vector3(c.x, 0, c.z) + front.normalized() * 2.5
	await _rest(0.1)
	office.player.cam.look_at(c)
	await _rest(0.1)
	check(office.target == null and office._board_ahead(), "看着看板就认得出")
	# 走到跟前，看着看板下半边：屏幕中心偏出视线中央也要认得出（用户 2026-12-30：离得很近反而按不了 E）
	var scr: MeshInstance3D = office.room.board.screens[0]
	var box: AABB = scr.global_transform * scr.get_aabb()
	office.player.global_position = Vector3(c.x, 0, c.z) + front.normalized() * 0.6
	await _rest(0.1)
	office.player.cam.look_at(c - Vector3(0, box.size.y * 0.4, 0))
	await _rest(0.1)
	check(office._board_ahead(), "走到跟前、看着看板下半边也认得出")
	office.player.cam.look_at(c + front.normalized() * 3.0)
	await _rest(0.1)
	check(not office._board_ahead(), "背对看板不算")
	office.start_board()
	await _rest(0.3)
	check(bp.visible and hud.is_open(), "按 E 打开公司看板")
	for i in 20:                                   # 人多：卡片放不下就往下排
		office.staff["x%d" % i] = {"id": "x%d" % i, "name": "路人%d" % i, "title": "员工", "presence": "here", "kind": "idle", "status": "idle", "task": "", "department": "claude"}
	office.room.board.staff = office.staff
	bp.refresh()
	await _rest(0.2)
	check(bp.room_below() > 100.0, "人多时可以往下拖：还有 %d 像素" % bp.room_below())
	bp.scroll_to(bp.room_below())
	await _rest(0.1)
	for i in 20:
		office.staff.erase("x%d" % i)
	office.room.board.staff = office.staff
	bp.refresh()
	var st: Station = office._at("e0")
	var a: Animal = st.animal
	var was := a.global_position
	bp.click(bp.card_of("e0").get_center())
	await _rest(0.3)
	check(not bp.visible and hud._panel.visible and hud._who.get("id") == "e0", "点一位：直接打开 ta 的面板")
	check(a.global_position.distance_to(was) < 0.05 and not office.caller.has("e0"), "ta 不用走过来")
	hud.close()
	await _rest(0.2)
	check(bp.visible and hud.is_open() and not hud._panel.visible, "关掉面板回到看板")
	hud.close()
	await _rest(0.2)
	check(not bp.visible and not hud.is_open(), "再按 Esc 离开看板")

## 单击右边的对话放大，盖住左边看文件的那块，输入框还在下面；拖着选字、双击选词不放大；按钮退回来（用户 2026-12-28）
func _wide_log_test() -> void:
	var hud: Hud = office.hud
	office.open(office._at("e0"))
	await _rest(0.2)
	var click := func(from: Vector2, to: Vector2, twice := false):
		var p := InputEventMouseButton.new()
		p.button_index = MOUSE_BUTTON_LEFT
		p.pressed = true
		p.position = from
		p.double_click = twice
		hud._on_log_input(p)
		var r := InputEventMouseButton.new()
		r.button_index = MOUSE_BUTTON_LEFT
		r.pressed = false
		r.position = to
		hud._on_log_input(r)
	check(not hud.wide and hud._viewer.visible, "打开面板时是平常的样子")
	click.call(Vector2(40, 40), Vector2(120, 44))
	await _rest(0.5)
	check(not hud.wide, "拖着选字：不放大")
	click.call(Vector2(40, 40), Vector2(40, 40), true)
	await _rest(0.5)
	check(not hud.wide, "双击选词：不放大")
	click.call(Vector2(40, 40), Vector2(41, 40))
	await _rest(0.5)
	check(hud.wide and not hud._viewer.visible and hud._right.get_parent() == hud._left and hud._narrow.visible, "单击对话：放大，盖住看文件的那块")
	check(hud._entry.is_visible_in_tree() and hud._entry.global_position.y > hud._log.global_position.y and hud._log.size.x > hud._entry.size.x * 0.8, "输入框还在下面，对话占满宽度")
	hud._narrow.pressed.emit()
	await _rest(0.2)
	check(not hud.wide and hud._viewer.visible and hud._right.get_parent() == hud._cols, "按“显示文件”退回来")
	click.call(Vector2(40, 40), Vector2(40, 40))
	await _rest(0.5)
	hud.close()
	office.open(office._at("e0"))
	await _rest(0.2)
	check(hud.wide, "几分钟内关掉再打开：还是放大的（用户 2026-12-29）")
	hud.close()
	hud._views["e0"]["at"] = int(hud._views["e0"]["at"]) - Hud.VIEW_KEEP - 1000
	office.open(office._at("e0"))
	await _rest(0.2)
	check(not hud.wide, "过了几分钟再打开：回到平常的样子")
	hud.close()
	await _rest(0.2)
## 来回换场景（2026-12-28，老板试玩时有的小动物悬在空中、叠成重影）：换楼前在玩的、开会的全都清掉，到新楼每人一只、坐在自己的工位上
func _scene_clear_test() -> void:
	var lo: Lounge = office.lounge
	for i in 3:
		office.on_employee(fake(i, office.looks[i], "idle"), true)
	await _rest(0.5)
	lo.send("e1", "game")
	if office.meeting.exists():
		office.meeting.place("e2")
	await _rest(1.0)
	var was_id: String = office.layout_id
	var back: Array = Mats.read_json("res://data/layouts/%s.json" % was_id)["stations"]
	var ship: Array = Mats.read_json("res://data/layouts/starship.json")["stations"]
	var snap := func(layout: String, desks: Array, seat: Dictionary) -> Dictionary:
		var es := []
		for id in office.staff:
			var e: Dictionary = office.staff[id].duplicate()
			e["desk"] = seat.get(id, "")
			es.append(e)
		return {"departments": office.deps.values(), "mode": "mock", "grants": [], "works": {}, "layout": layout, "rooms": [], "desks": desks, "employees": es, "helpers": [], "asks": [], "plan": 99}
	var pets := func() -> Array: return office.get_children().filter(func(n): return n is Animal and not n.is_queued_for_deletion())
	var olds: Dictionary = {}
	for id in office.staff:
		olds[id] = office.staff[id].get("desk", "")
	for round in 2:
		office._on_snapshot(snap.call("starship", ship, {"e0": "A1", "e1": "A2", "e2": "A3"}))
		await _rest(0.6)
		var seated: Array = office.stations.values().filter(func(s): return s.animal != null)
		check(lo._out.is_empty() and office.meeting._in.is_empty(), "换到战舰（第 %d 次）：在玩的、开会的都清掉了" % (round + 1))
		check(pets.call().size() == seated.size() and seated.size() == 3, "每人只有一只，没有留在旧楼的：%d 只小动物，%d 个有人的工位" % [pets.call().size(), seated.size()])
		check(seated.all(func(s): return s.animal.global_position.distance_to(s.to_global(Station.SEAT)) < 0.05 and s.animal.mode == Animal.Mode.SEATED), "都坐在战舰的工位上，没有悬空的")
		var ship_themes: Array = office.themes
		check(Mats.theme_name in ship_themes and ship_themes.size() >= 4 and not "clear_blue" in ship_themes, "战舰上的装潢只列战舰的（%s），用的是 %s" % [", ".join(ship_themes), Mats.theme_name])
		var sb: Dictionary = office.hud.mood._rows.get("scene", {})
		var tb: Dictionary = office.hud.mood._rows.get("theme", {})
		check((not sb.has("ship") or sb["ship"].button_pressed and not sb["office"].button_pressed) and tb.has(Mats.theme_name) and tb[Mats.theme_name].button_pressed, "设置里选中的跟着换到战舰（场景、装潢；用户 2026-12-29）")
		if round == 0:
			Prefs.keep(office._key("theme"), "clear_blue")       # 记成了别的场景的装潢（以前的存档会这样）：下次换过来要退回户型自己的
		office._on_snapshot(snap.call(was_id, back, olds))
		await _rest(0.6)
		check(pets.call().size() == office.stations.values().filter(func(s): return s.animal != null).size(), "换回办公楼（第 %d 次）：也是每人一只" % (round + 1))
		check(Mats.theme_name in office.themes and not "ship_white" in office.themes, "换回办公楼：装潢回到办公楼的（%s）" % Mats.theme_name)
## 挂画不穿墙（2026-12-28 餐厅的画被挪进走廊）：每种能盖的房间在走廊两边挨着盖一排，房间之间会开门、切玻璃；
## 每幅挂在墙上的东西，挪过以后两头都还得在自己那间屋的墙上，也不能压在门窗上
func _wall_props_test() -> void:
	var rm: Room = office.room
	var keep: Array = office.rooms.duplicate(true)
	var kinds: Array = Plan.kinds().keys().filter(func(k): return k != "boss" and Plan.kinds()[k].get("scene", "office") == Plan.scene)
	var bad := []
	var hung := 0
	for side in ["south", "north"]:
		var list: Array = keep.duplicate(true)
		for k in kinds:
			var s: Array = Plan.sites(office.plan, list).filter(func(x): return x["last"] and x["side"] == side)
			if s.is_empty():
				break
			list.append({"id": "w%s%s" % [side, k], "kind": k, "name": Plan.kinds()[k]["name"], "side": side, "x": s[0]["x"]})
		office.on_rooms(list)
		await _rest(0.1)
		for p in office.layout["props"]:
			if not Room.ON_WALL.has(p["prop"]):
				continue
			var q: Dictionary = rm._wall_spot(p)
			if q.is_empty():
				continue
			hung += 1
			var along_x: bool = absf(fmod(absf(float(q.get("rot", 0))), 180.0)) < 1.0
			var home := rm.room_at(Vector2(p["x"], p["z"]))
			var half: float = Room.ON_WALL[p["prop"]]
			for d in [-half, half]:
				var e := Vector2(q["x"] + d, q["z"]) if along_x else Vector2(q["x"], q["z"] + d)
				if not is_same(rm.room_at(e), home):
					bad.append("%s 的 %s 挪到 (%.2f, %.2f) 出了屋" % [home.get("kind", "走廊"), p["prop"], q["x"], q["z"]])
					break
	check(bad.is_empty() and hung > 10, "挂画挪过以后都还在自己那间屋的墙上（%d 幅）%s" % [hung, "" if bad.is_empty() else "：" + "；".join(bad.slice(0, 4))])
	office.on_rooms(keep)
	await _rest(0.1)
## 设置面板展开“高级”以后，最底下一排按钮（好了、存档、退出游戏）还在屏幕里：左边一列放不下就在框里滚（用户 2026-12-28）
func _mood_fit_test() -> void:
	var mp: MoodPanel = office.hud.mood
	office.start_mood()
	await _rest(0.3)
	for b in mp.find_children("*", "Button", true, false):
		if b.text.begins_with("高级") and not b.button_pressed:
			b.button_pressed = true
	await _rest(0.4)
	var h := mp.get_viewport_rect().size.y
	var q: Rect2 = mp._quit.get_global_rect()
	check(mp._quit.is_visible_in_tree() and q.end.y <= h and q.position.y >= 0.0, "展开“高级”后“退出游戏”还在屏幕里：按钮底 %.0f，屏幕高 %.0f" % [q.end.y, h])
	check(mp._left_scroll.get_v_scroll_bar().max_value > mp._left_scroll.size.y or mp._left_box.get_combined_minimum_size().y <= mp._left_scroll.size.y + 1.0, "放不下的设置在左边的框里滚")
	for b in mp.find_children("*", "Button", true, false):
		if b.text.begins_with("高级"):
			b.button_pressed = false
	office.hud.close()
	await _rest(0.2)
## 提醒音（用户 2026-12-28）：举手响 ask，交付 / 出错响 done；回同事的话那一轮不响；拉到 0 不响；1.2 秒里只响一声
func _chime_test() -> void:
	var c: Chime = office.chime
	c.volume = 0.6
	c.rung.clear()
	c._quiet = 0.0
	var look: String = office._at("e0").animal.look_id if office._at("e0") else "cat"
	Link.employee.emit(fake(0, look, "code"))
	Link.employee.emit(fake(0, look, "done"))
	check(c.rung == ["done"], "交付了：响一声 done（%s）" % str(c.rung))
	Link.ask.emit(ASK)
	check(c.rung == ["done"], "刚响过：1.2 秒里不再响")
	await _rest(1.3)
	Link.ask.emit(ASK.merged({"id": "q2"}))
	check(c.rung == ["done", "ask"], "有人举手：响一声 ask")
	await _rest(1.3)
	Link.employee.emit(fake(0, look, "code"))
	Link.employee.emit(fake(0, look, "done", {"chat": true}))
	check(c.rung.size() == 2, "回同事带来的话那一轮交付：不响")
	c.volume = 0.0
	Link.employee.emit(fake(0, look, "code"))
	Link.employee.emit(fake(0, look, "done"))
	check(c.rung.size() == 2, "提醒音拉到 0：不响")
	c.volume = 0.6
	office.hud.asks.clear()
	office.on_employee(fake(0, look, "idle"), true)
	await _rest(0.2)
## 对话里的链接（用户 2026-12-28）：指向文件夹的在资源管理器里打开；指向游戏里显示不了的文件的，打开它所在的文件夹（选中它，不运行）；网络位置不开
func _link_folder_test() -> void:
	var hud: Hud = office.hud
	var tmp := OS.get_temp_dir().replace("\\", "/").path_join("agent_office_test_links")
	DirAccess.make_dir_recursive_absolute(tmp.path_join("out/plots"))
	var f := FileAccess.open(tmp.path_join("out/data.h5"), FileAccess.WRITE)
	f.store_string("x")
	f.close()
	office.on_employee(fake(0, office.looks[0], "idle"), true)
	await _rest(0.3)
	var st0: Station = office._at("e0")
	office.open(st0)
	await _rest(0.2)
	hud._who["dir"] = tmp
	Opener.dry = true
	Opener.did.clear()
	hud._on_link("out/plots/")
	check(Opener.did.size() == 1 and Opener.did[0][0] == "explore" and String(Opener.did[0][1]).ends_with("out/plots"), "点指向文件夹的链接：在资源管理器里打开（%s）" % str(Opener.did))
	hud._on_link(tmp + "/out")
	check(Opener.did.size() == 2 and Opener.did[1][0] == "explore", "完整路径的文件夹也一样")
	hud._on_link("./out/data.h5")
	check(Opener.did.size() == 3 and Opener.did[2][0] == "reveal" and String(Opener.did[2][1]).ends_with("out/data.h5"), "点显示不了的文件：打开它所在的文件夹，选中它")
	hud._on_link("\\\\server\\share\\x")
	check(Opener.did.size() == 3, "网络位置（\\\\主机\\…）不开")
	check(Hud.local_path("/e/x/y", "") == "e:/x/y" and Hud.local_path("a/../b", "C:/w") == "C:/w/b" and Hud.local_path("//h/s", "C:/w") == "", "路径的几种写法都认得：Git Bash、相对路径、网络位置不算")
	check(Md.is_path("results/plots/") and Md.is_path("E:\\data\\run1") and not Md.is_path("https://x.com/a/b") and not Md.is_path("hello"), "行内代码里的文件夹、别的文件做成链接")
	var rtl := RichTextLabel.new()
	Md._plain(rtl, "先编译一下")                                       # _re 按名字缓存：先让它用真的写法编译
	rtl.free()
	var rx := Md._re("plainlink", "")
	check(rx.search_all("结果在 E:\\data\\run1 和 ./build/ 里，图在 output/ 下").size() == 3, "普通文字里的文件夹路径也做成链接")
	check(rx.search_all("这次做 A/B 测试，and/or 都行").is_empty(), "普通句子里的斜杠（A/B 测试、and/or）不做成链接")
	hud._who["place"] = "机房那台"
	hud._who["dir"] = "/home/me/proj"
	Opener.did.clear()
	hud._on_link("results/run1/")
	check(Opener.did.is_empty() and "机房那台" in hud._toast.text, "远程员工的文件夹：说清楚在那台电脑上，这里不开（%s）" % hud._toast.text)
	Opener.dry = testing()      # 测完还回“测试中不真的打开”（以前写 false：一次跑好几段时，后面“双击打开文件”那项会真的打开图片和编辑器，2026-12-29）
	hud.close()
	DirAccess.remove_absolute(tmp.path_join("out/data.h5"))
	await _rest(0.2)