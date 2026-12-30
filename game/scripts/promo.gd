extends RefCounted
## 宣传截图用（2026-12-29，你和另外两个）：只在拍照（--shot）时由 dev.gd 调用，平常不起作用。
##   --crowd=样子:活[:哪家],…   按房间的默认工位位置多摆几张桌子、多坐几位假员工（编号接着 e4、e5…，--lounge、--treat 照样按编号用）
##   --online[=mock]            左上角显示已经连上（真实模式带一点额度），不显示“后台没有连上”
##   --pdf=第1页.png,第2页.png   活写成 paper 的员工交了一份假论文 PDF（拍好的页直接给上，屏幕上两页摊开）
##   --addrooms=种类,种类…      按顺序往第一块能盖的空地上加盖房间（星舰的指挥官舱、工作舱也行）；户型里没有领导的大桌（L1）就按默认位置补一张
##   --noprompt                 不显示屏幕下方“E 细看 / F 逗一逗”这类按键提示（画面干净些）
##   --wide                     面板打开以后把对话放大（配 --ui=mdlog 拍对话记录）
##   --nostatus                 不显示左上角的连接状态（拍面板时不被面板压住半截）
##   --film=镜头名 [--shape=v]   宣传片的一个镜头（film.gd；v 是竖屏），--crowd 里写 later 的人桌子先摆好、等片子里进门
##   --lang=en 时：假员工的名字、职位、活、屏幕上的字换成英文

const NAMES := [      ## 假员工的名字和职位（假数据，不进翻译表；英文界面用下面的 EN 换）
	["可可", "设计师"], ["布丁", "测试"], ["芝麻", "数据员"], ["汤圆", "助理"], ["栗子", "插画师"], ["糯米", "工程师"], ["花卷", "研究员"], ["年糕", "编辑"], ["团子", "设计师"], ["青团", "工程师"], ["饭团", "研究员"], ["蛋挞", "测试"]]
const DEPS := {"claude": ["haiku", "sonnet", "opus"], "chatgpt": ["luna", "sol", "astra"], "gemini": ["flash", "pro"], "opencode": ["deepseek", "hy4"]}
const CYCLE := ["chatgpt", "claude", "gemini", "claude", "opencode", "chatgpt", "claude", "gemini"]
const CODE_EN := "import numpy as np\n\ndef scan(kmax):\n    # one pass per k\n    out = []\n    for k in range(kmax):\n        out.append((k, k ** 2))\n    return out\n\nfor row in scan(8):\n    print(*row)"
const EN := {
	"麻薯": "Mochi", "豆包": "Bun", "奶糖": "Toffee", "枫糖": "Maple", "可可": "Cocoa", "布丁": "Pudding", "芝麻": "Sesame", "汤圆": "Dumpling", "栗子": "Chestnut", "糯米": "Biscuit", "花卷": "Muffin", "年糕": "Noodle", "团子": "Dango", "青团": "Matcha", "饭团": "Onigiri", "蛋挞": "Custard",
	"研究员": "Researcher", "工程师": "Engineer", "编辑": "Editor", "策划": "Planner", "设计师": "Designer", "测试": "Tester", "数据员": "Data analyst", "助理": "Assistant", "插画师": "Illustrator",
	"写一个参数扫描脚本": "Write a parameter sweep script", "在写 scan.py": "Writing scan.py",
	"读三篇关于咖啡历史的论文": "Read three papers on the history of coffee", "在读 literature_2.pdf": "Reading literature_2.pdf",
	"整理本周的工作小结": "Write up this week's summary", "在写 report.md": "Writing report.md",
	"跑一遍大样本计算": "Run the large-sample calculation", "跑参数扫描": "Running the parameter sweep",
	"画一只小猫": "Draw a kitten", "在画 小猫.svg": "Drawing kitten.svg", "画好了。": "Here's the kitten.",
	"清理旧的输出文件": "Clean up old output files", "想运行一条命令，等你点头": "Wants to run a command, waiting for your OK",
	"交付了": "Delivered", "找相关的文献": "Find related papers", "在搜 tensor spectrum": "Searching: tensor spectrum",
	"分头调研三个方向": "Explore three directions in parallel", "派了 3 个 subagent": "Sent out 3 subagents",
	"查文献": "Find papers", "跑小例子": "Run a small example", "写摘要": "Write the abstract",
	"准备组会": "Prepare the group meeting", "在列计划": "Making a plan",
	"画一只喝可乐的小熊": "Draw a bear drinking cola", "在忙": "Busy",
	"我会画成一张约 40 行的 SVG，用明快的配色表现小熊坐在电脑前，用吸管喝可乐。": "I'll make it a ~40-line SVG in bright colors: a bear at the computer, sipping cola through a straw.",
	"跑完整套测试": "Run the full test suite", "在等结果：跑测试（一共 2 件）": "Waiting for results: tests (2 jobs)",
	"跑测试：pytest tests/ -x\n等训练：train.py --epochs 40": "Tests: pytest tests/ -x\nTraining: train.py --epochs 40",
	"# 本周小结\n把扫描脚本改成了并行，速度快了三倍。\n新的数据和上周的趋势一致，只有最小的那个尺寸偏离。\n下周先查清楚这一点，再决定要不要补算更大的尺寸。": "# Weekly summary\nThe sweep script now runs in parallel, three times faster.\nNew data matches last week's trend, except the smallest size.\nNext week: find out why, then decide whether to run larger sizes.",
	"写一首诗": "Write a poem", "写好了。": "Done.",
	"写一份咖啡研究报告": "Write a report on coffee and focus", "写好了，一共两页。": "Done, two pages.",
}

## 多摆的桌子：房间默认工位里还空着的位置（不和现有的桌子挤在一起）
static func desks(dev, have: Array) -> Array:
	_rooms(dev)
	var out := have.duplicate()
	if dev._o.has("addrooms") and not have.any(func(d): return d["id"] == "L1"):
		var big: Array = dev.office.seating.slots(true)
		for r in dev.office.layout["rooms"]:            # 有指挥官舱、领导办公室就坐那里
			if r.get("kind", "") in ["ship_lead", "leader"] and not dev.office.seating.slots(true, r["id"]).is_empty():
				big = dev.office.seating.slots(true, r["id"])
				break
		if not big.is_empty():
			out.append({"id": "L1", "x": big[0]["x"], "z": big[0]["z"], "rot": big[0]["rot"], "big": true})
	var list := _crowd(dev)
	if list.is_empty():
		return out
	var used := have.map(func(d): return Vector2(d["x"], d["z"]))
	var free: Array = dev.office.seating.slots(false).filter(func(s): return used.all(func(u): return u.distance_to(Vector2(s["x"], s["z"])) > 0.8))
	for i in mini(list.size(), free.size()):
		out.append({"id": "C%d" % i, "x": free[i]["x"], "z": free[i]["z"], "rot": free[i]["rot"], "big": false})
	return out

## --crowd 里第 i 位假员工（编号 e(4+i)，坐 C(i)）；kind 不给就照 --crowd 写的（写 later 的按 idle 算）
static func person(dev, i: int, kind := "") -> Dictionary:
	var p: PackedStringArray = _crowd(dev)[i].split(":")
	if kind == "":
		kind = p[1] if p.size() > 1 and p[1] != "later" else "idle"
	var dep: String = p[2] if p.size() > 2 else CYCLE[i % CYCLE.size()]
	var n: Array = NAMES[i % NAMES.size()]
	return dev.fake(4 + i, p[0], kind, {"name": n[0], "title": n[1], "desk": "C%d" % i, "department": dep, "model": DEPS[dep][i % DEPS[dep].size()]})

static func _rooms(dev) -> void:
	if not dev._o.has("addrooms"):
		return
	var office = dev.office
	var list: Array = office.rooms.duplicate(true)
	for k in dev.opt("addrooms", "").split(",", false):
		var ok: Array = Plan.sites(office.plan, list).filter(func(s): return Plan.why_not(list, k, s) == "")
		if ok.is_empty():
			continue
		list.append({"id": "p%d" % list.size(), "kind": k, "name": Plan.kinds()[k]["name"], "side": ok[0]["side"], "x": Plan.start(ok[0], k)})
	office.on_rooms(list)
	for r in office.layout["rooms"]:                    # 找机位用：盖好的房间在哪
		print("PROMO ROOM %s x=%s z=%s w=%s d=%s" % [r.get("kind", ""), r.get("x", ""), r.get("z", ""), r.get("w", ""), r.get("d", "")])

static func _crowd(dev) -> Array:
	return Array(dev.opt("crowd", "").split(",", false)) if dev._o.has("crowd") else []

## 前 4 位招好以后：多坐几位、交论文、左上角显示连上了
static func setup(dev) -> void:
	var office = dev.office
	var ks: PackedStringArray = dev.opt("kinds", "code,draw,done,delegate").split(",")
	for i in ks.size():
		if ks[i] == "paper" and office.staff.has("e%d" % i):
			office.on_works("e%d" % i, [paper(dev)])
	var list := _crowd(dev)
	for i in list.size():
		if not office.stations.has("C%d" % i):
			break
		var kind: String = list[i].get_slice(":", 1) if ":" in list[i] else "idle"
		if kind == "later":                            # 桌子摆好，人等宣传片里再进门（film.gd 用 person() 招来）
			continue
		var id := "e%d" % (4 + i)
		office.on_employee(person(dev, i), true)
		match kind:
			"done": office.on_works(id, [dev.cat("画一只小猫")])
			"paper": office.on_works(id, [paper(dev)])
			"many": office.on_works(id, dev.many())
	if Lang.english():                                   # 离线时 dev.gd 直接读的后台 departments.json 是中文（真的游戏里后台按语言发来）：模型档次、“模拟”按后台的英文表换掉
		var back = JSON.parse_string(FileAccess.get_file_as_string("res://data/i18n/en/backend.json"))
		if back is Dictionary:
			for k in office.deps.keys():
				office.deps[k] = _swap(office.deps[k], back)
			office.hud.hire.deps = office.deps
	if dev._o.has("noprompt"):
		office.hud._prompt.modulate.a = 0.0
		office.hud._buddy.modulate.a = 0.0
	if dev._o.has("nostatus"):
		office.hud._status.modulate.a = 0.0
	if dev._o.has("wide"):                              # --ui 在第 20 帧才打开面板，等它开了再放大
		dev.get_tree().create_timer(2.0).timeout.connect(func(): office.hud.set_wide(true))
	if dev._o.has("online"):
		var mock: bool = dev.opt("online", "") == "mock"
		office.hud.set_mode("mock" if mock else "real")
		if not mock:
			office.hud.set_budgets({"claude": {"fiveHour": 0.18, "sevenDay": 0.34}})
		office.hud.set_online(true)
	if dev._o.has("film"):                              # 宣传片的一个镜头（film.gd）：按时间轴走镜头、点界面，配 --write-movie 逐帧渲染
		var f: Node = preload("res://scripts/film.gd").new(dev)
		office.add_child(f)
		f.start(dev.opt("film", ""))

## 假论文：屏幕要的“拍好的页”直接放进缓存，不用后台
static func paper(dev) -> Dictionary:
	var w: Dictionary
	w = dev.work("coffee_study.pdf" if Lang.english() else "咖啡研究.pdf", "%PDF-1.4", "pdf", "写一份咖啡研究报告", {"shot": true})      # 假数据，不进翻译表
	var pages := {}
	for f in dev.opt("pdf", "").split(",", false):
		pages[pages.size()] = f
	Works._shots[Works.key(w)] = {"total": pages.size(), "pages": pages, "asked": {}}
	return en(w) if Lang.english() else w

## dev.fake() 做好的假员工最后过一遍：paper 是交了论文的；英文界面把字换成英文
static func dress(e: Dictionary) -> Dictionary:
	if e.get("kind") == "paper":
		e.merge({"kind": "done", "status": "done", "task": "写一份咖啡研究报告", "label": "交付了", "result": "写好了，一共两页。"}, true)
	return en(e) if Lang.english() else e

static func _swap(v: Variant, table: Dictionary) -> Variant:
	if v is String:
		return table.get(v, v) if table.get(v, "") is String and table.get(v, "") != "" else v
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _swap(v[k], table)
		return out
	if v is Array:
		return v.map(func(x): return _swap(x, table))
	return v

static func en(v: Variant) -> Variant:
	if v is String:
		return CODE_EN if v.begins_with("import numpy") else EN.get(v, v)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = v[k] if k in ["id", "file", "look", "department", "model", "desk", "role", "kind", "status", "presence"] else en(v[k])
		return out
	if v is Array:
		return v.map(func(x): return en(x))
	return v

const MD_EN := "## Conclusion\nThe energy levels are $E_n = \\hbar\\omega\\left(n + \\tfrac{1}{2}\\right)$, so the **ground state** is not zero.\n\n$$\\frac{\\partial^2 \\psi}{\\partial x^2} + \\frac{2m}{\\hbar^2}\\left(E - V\\right)\\psi = 0$$\n\n| Size | Value | Error |\n|---|---|---|\n| 8 | 0.31 | 0.02 |\n| 16 | 0.44 | $\\pm 0.01$ |\n\n- Step 1: sweep with `scan.py`\n- Step 2: *then* check the boundary\n\n```python\nfor k in range(8):\n    print(k ** 2)\n```"
## 英文界面的对话记录（和 dev.md_log() 一样的几步，字换成英文）
static func md_log_en() -> Dictionary:
	return {"id": "e0", "task": "Explain the harmonic oscillator", "result": "", "log": [
		{"t": 1798300000000.0, "kind": "task", "label": "Explain the energy levels of the harmonic oscillator, with a table", "detail": ""},
		{"t": 1798300001000.0, "kind": "think", "label": "Thinking", "detail": ""},
		{"t": 1798300002000.0, "kind": "read", "label": "Reading notes.md", "detail": ""},
		{"t": 1798300003000.0, "kind": "result", "label": "import numpy as np\nprint(1)", "detail": ""},
		{"t": 1798300004000.0, "kind": "run", "label": "Running the parameter sweep", "detail": "python scan.py --n 8"},
		{"t": 1798300005000.0, "kind": "text", "label": MD_EN, "detail": ""},
		{"t": 1798300006000.0, "kind": "done", "label": MD_EN, "detail": ""}]}
