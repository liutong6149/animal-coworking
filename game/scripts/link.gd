extends Node
## 和本地后台通信。断线自动重连；游戏其余部分只听信号。
signal snapshot(msg: Dictionary)
signal employee(e: Dictionary)
signal fired(id: String)
signal desks(list: Array)
signal rooms(list: Array)
signal helper(h: Dictionary)
signal promoted(m: Dictionary)
signal ask(a: Dictionary)
signal ask_done(id: String)
signal grants(list: Array)
signal history(items: Array)
signal remotes(m: Dictionary)       ## 远程电脑：连了哪几台、各自怎样
signal remote_added(name_: String)  ## 远程电脑加好了
signal remote_log(m: Dictionary)    ## 远程电脑上一段对话的记录
signal models(m: Dictionary)
signal sent(m: Dictionary)          ## 测试用：看看发了什么
signal budgets(b: Dictionary)
signal detail(d: Dictionary)
signal works(id: String, list: Array)
signal works_fresh(m: Dictionary)     ## 刷新做过的东西：换新了几样、点的文件找到没有
signal stats(m: Dictionary)           ## 工作统计（设置里的统计页要的）：{on, today, days}
signal phone(m: Dictionary)           ## 手机遥控：开没开、地址、钥匙
signal logs_exported(file: String)    ## 日志打好包了：zip 在哪
signal saves(m: Dictionary)           ## 存档列表（存好、删掉、导入以后也发）
signal save_switch(m: Dictionary)     ## 后台换好了存档、要退出了：游戏换设置、重开
signal preview(m: Dictionary)
signal math(m: Dictionary)            ## 公式排好的图
signal problem(text: String)
signal news(lines: Array)          ## 接回原对话的结果
signal sync(on: bool)
signal online_changed(online: bool)

var online := false
var enabled := true
signal departments(list: Array)
signal clipfiles(files: Array)      ## 剪贴板里复制的文件

var url := _url()
func _url() -> String:
	Host.boot()
	return "ws://127.0.0.1:%s/?key=%s" % [OS.get_environment("OFFICE_PORT") if OS.has_environment("OFFICE_PORT") else "8761", OS.get_environment("OFFICE_KEY")]
var _ws: WebSocketPeer
var _bad := 0                      ## 收到的坏消息条数（测试和排查用）
var _retry := 0.0

func _ready() -> void:
	if Host.twice:
		if OS.get_cmdline_user_args().is_empty():
			OS.alert(Lang.t("动物工友会已经开着了。"), Lang.t("动物工友会"))
		else:
			print("已经开着一个了")
		get_tree().quit()
		return
	get_tree().auto_accept_quit = not Host.mine
	if not OS.get_cmdline_user_args().is_empty():      # 测试时：脚本有语法错就马上退出，别等到超时
		get_tree().create_timer(0.5).timeout.connect(func():
			var m := get_tree().current_scene
			if m == null or m.get("dev") == null or m.get("hud") == null:
				printerr("脚本有错，游戏没能启动")
				get_tree().quit(3))

func _process(dt: float) -> void:
	if not enabled:
		return
	if _ws == null:
		_retry -= dt
		if _retry <= 0.0:
			_ws = WebSocketPeer.new()
			_ws.inbound_buffer_size = 4 << 20
			_ws.outbound_buffer_size = 96 << 20      # 带的图片和文件（一个最大 50 MB）也走这里；默认只有 64 KB，大一点的整条就丢了
			if _ws.connect_to_url(url) != OK:
				_drop()
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not online:
				online = true
				online_changed.emit(true)
			while _ws.get_available_packet_count() > 0:
				var pkt := _ws.get_packet()
				if pkt.has(0):                  # 坏掉的消息（里面有 NUL）：不解析，免得每条都往日志里写一行错误
					_bad += 1
					continue
				_handle(pkt.get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:
			_drop()

## 关游戏。后台是游戏自己开的，就请它收尾：停下手里的活，把新说的话接回原来的对话，然后自己退出
func close() -> void:
	if Host.mine and online:
		Host.mine = false
		send({"type": "bye"})
		for i in 6:
			await get_tree().process_frame
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not get_tree().auto_accept_quit:
		close()

func _drop() -> void:
	Host.tend()
	_ws = null
	_retry = 2.0
	if online:
		online = false
		online_changed.emit(false)

func _handle(text: String) -> void:
	var m = JSON.parse_string(text)
	if not m is Dictionary:
		return
	Stall.mark(Lang.t("收到 %s（%d 字节）") % [m.get("type"), text.length()])
	match m.get("type"):
		"snapshot":
			snapshot.emit(m)
			budgets.emit(m.get("budgets", {}))
			sync.emit(m.get("sync", true))
			if online:
				send({"type": "hello"})
				send({"type": "prefs", "prefs": Prefs.all()})      # 自动存档时把这里的设置一起存
			Reload.restore.call_deferred()                  # 重新载入前没发出去的话放回去
		"employee": employee.emit(m["employee"])
		"budgets": budgets.emit(m["budgets"])
		"departments": departments.emit(m["departments"])
		"fired": fired.emit(m["id"])
		"desks": desks.emit(m["desks"])
		"rooms": rooms.emit(m["rooms"] if m["rooms"] else [])
		"helper": helper.emit(m["helper"])
		"promoted": promoted.emit(m)
		"ask": ask.emit(m["ask"])
		"ask_done": ask_done.emit(m["id"])
		"grants": grants.emit(m["grants"])
		"history": history.emit(m["items"])
		"remotes": remotes.emit(m)
		"remote_added": remote_added.emit(m["name"])
		"remote_log": remote_log.emit(m)
		"models": models.emit(m)
		"detail": detail.emit(m)
		"works": works.emit(m["id"], m["works"])
		"works_fresh": works_fresh.emit(m)
		"stats": stats.emit(m)
		"phone": phone.emit(m)
		"logs_exported": logs_exported.emit(String(m.get("file", "")))
		"saves": saves.emit(m)
		"save_switch": save_switch.emit(m)
		"preview": preview.emit(m)
		"math": math.emit(m)
		"clipfiles": clipfiles.emit(m.get("files", []))
		"problem": problem.emit(m["text"])
		"reload":                                     # 测试用：重新载入
			if m.has("now"):
				Reload.now(m["now"])
			else:
				Reload.waiting = m.get("wait", false)
				if String(m.get("text", "")) != "":
					problem.emit(m["text"])
		"unsent":                                     # 后台没收下这句话：放回输入框
			var h = Reload._hud()
			if h:
				h.unsend(m.get("id", ""), String(m.get("text", "")), m.get("files", []) if m.get("files") is Array else [])
		"news": news.emit(m["lines"])
		"sync": sync.emit(m["on"])

## 发不出去返回 false（后台没连上，或者内容太大），并说一声
func send(m: Dictionary) -> bool:
	Stall.mark(Lang.t("发出 %s") % m.get("type"))
	sent.emit(m)
	if not online:
		problem.emit(Lang.t("后台没有连上"))
		return false
	if _ws.send_text(JSON.stringify(m)) != OK:
		problem.emit(Lang.t("没发出去：内容太大了。带的文件一个不要超过 50 MB"))
		return false
	return true
