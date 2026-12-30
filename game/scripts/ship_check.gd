extends Node
## 星际战舰的界面检查（测试用，不进游戏流程）：把游戏主场景装进来，打开 B 平面图，点一处空位，截图。
## 运行：OFFICE_PORT=1 python tools/hidden_run.py godot --audio-driver Dummy --path .test_shell res://scenes/ship_check.tscn -- --layout=starship --theme=ship_white --out=目录
var out := ""
## link.gd 在测试时看主场景有没有 dev、hud；这里转给装进来的那份游戏
var dev: Object
var hud: Object

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var office: Node = load("res://scenes/main.tscn").instantiate()
	add_child(office)
	dev = office.get("dev")
	hud = office.get("hud")
	_run(office)

func _run(office: Node) -> void:
	for i in 90:
		await get_tree().process_frame
	var plan: PlanPanel = office.hud.plan
	if office.rest.on:                               # 开门先是休息页：和按任意键一样回到办公室
		office.rest.stop()
		office._wake()
		for i in 20:
			await get_tree().process_frame
	office.start_plan()                              # 和按 B 一样
	for i in 20:
		await get_tree().process_frame
	_save("plan_map.png")
	var sites: Array = Plan.sites(office.plan, office.rooms)
	print("SHIPCHECK sites ", sites.size(), " ", sites.map(func(s): return "%s%s(%s)" % [s["side"], s["x"], s["room"]]))
	if sites:
		plan.choose({"site": sites[0]})
		for i in 20:
			await get_tree().process_frame
		_save("plan_kinds.png")
		var names := []
		for k in Plan.kinds():
			if not Plan.kinds()[k].get("fixed", false):
				names.append("%s:%s" % [Plan.kinds()[k]["name"], Plan.why_not(office.rooms, k, sites[0])])
		print("SHIPCHECK kinds ", names)
	get_tree().quit()

func _save(name: String) -> void:
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		get_viewport().get_texture().get_image().save_png(out.path_join(name))
		print("SHIPCHECK saved ", name)
