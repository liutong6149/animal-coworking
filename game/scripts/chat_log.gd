class_name ChatLog
extends RefCounted
## 把一段对话记录画进文字框：你说的、ta 说的、交付和举手照常显示（Markdown、表格、公式排好）；中间的过程平时折成一行灰字。
## 员工面板和"看远程电脑上的记录"都用它。
const TALK := ["task", "text", "done", "error", "waiting", "answer"]

## 几点说的；不是今天的带上日期
static func clock(t: float) -> String:
	var tz: int = Time.get_time_zone_from_system()["bias"] * 60
	var at := int(t / 1000.0) + tz
	var hm := Time.get_time_string_from_unix_time(at).left(5)
	if at / 86400 == (int(Time.get_unix_time_from_system()) + tz) / 86400:
		return hm
	var d := Time.get_datetime_dict_from_unix_time(at)
	return Lang.t("%d月%d日 %s") % [d["month"], d["day"], hm]

## all_steps：过程也一条条列出来。画完留在原来看的地方；原来就在最底下的，跟到新的最底下
static func draw(rtl: RichTextLabel, log: Array, all_steps: bool) -> void:
	Stall.at(Lang.t("排对话记录"))
	var bar := rtl.get_v_scroll_bar()
	var keep := bar.value
	var bottom := keep >= bar.max_value - bar.page - 4.0
	rtl.clear()
	var steps := {}
	var said := ""
	var first := true
	for l: Dictionary in log:
		var k: String = l["kind"]
		var label: String = String(l["label"]).left(20000)
		if not all_steps and not k in TALK:
			steps[k] = steps.get(k, 0) + 1
			continue
		_steps_line(rtl, steps)
		steps = {}
		if not first and k in ["task", "text", "done", "error"]:
			rtl.add_text("\n")
		first = false
		match k:
			"task":
				rtl.push_color(Color("#f2b38a"))
				rtl.push_bold()
				rtl.add_text(Lang.t("你　"))
				rtl.pop()
				rtl.push_color(Md.DIM)
				rtl.add_text(clock(l["t"]) + "\n")
				rtl.pop()
				rtl.pop()
				Md.render(rtl, label, Color.WHITE)
			"text":
				Md.render(rtl, label)
				said = label.strip_edges()
			"done":
				rtl.push_color(Color("#5CCB7A"))
				rtl.add_text(Lang.t("✓ 交付了　") + clock(l["t"]) + "\n")
				rtl.pop()
				if label.strip_edges() != said and label.strip_edges() != "":     # 最后那段话就是交付的内容，不再重复
					Md.render(rtl, label)
			"error":
				rtl.push_color(Color("#F0665E"))
				rtl.add_text(Lang.t("出错了　") + clock(l["t"]) + "\n")
				rtl.pop()
				Md.render(rtl, label, Color("#f6b3ae"))
			"waiting":
				rtl.push_color(Color("#FFB224"))
				rtl.add_text(Lang.t("✋ 举手：") + label + "\n")
				rtl.pop()
				if all_steps and l["detail"]:
					rtl.push_color(Md.DIM)
					rtl.add_text(String(l["detail"]).left(1500) + "\n")
					rtl.pop()
			"answer":
				rtl.push_color(Md.DIM)
				rtl.add_text(label + "\n")
				rtl.pop()
			_:
				rtl.push_color(Color(ScreenView.TINT.get(k, "#9fb0cf")))
				rtl.add_text("%s  %s\n" % [clock(l["t"]), label.left(1500)])
				rtl.pop()
				if l["detail"]:
					rtl.push_color(Md.DIM)
					rtl.add_text(String(l["detail"]).left(1500) + "\n")
					rtl.pop()
	_steps_line(rtl, steps)
	if not bottom:                                  # 正往上翻着看，重画后留在原处
		rtl.scroll_following = false
		await rtl.get_tree().process_frame
		rtl.get_v_scroll_bar().value = keep
		rtl.scroll_following = true

## 折起来的过程：一行灰字说做了几件什么事
static func _steps_line(rtl: RichTextLabel, steps: Dictionary) -> void:
	if steps.is_empty():
		return
	var n := func(ks: Array) -> int: return ks.reduce(func(a, k): return a + int(steps.get(k, 0)), 0)
	var parts := []
	for p in [[["read", "search"], Lang.t("看了 %d 处")], [["code", "write", "draw"], Lang.t("写了 %d 次文件")], [["run"], Lang.t("运行了 %d 条命令")], [["delegate"], Lang.t("派了 %d 次活")], [["fail"], Lang.t("%d 次没成功")]]:
		if n.call(p[0]):
			parts.append(p[1] % n.call(p[0]))
	rtl.push_color(Color("#6b7a99"))
	rtl.push_font_size(14)
	rtl.add_text(Lang.t("（%s）\n") % (Lang.t("，").join(parts) if parts else Lang.t("想了一会儿")))
	rtl.pop()
	rtl.pop()
