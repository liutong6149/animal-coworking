class_name Entry
extends TextEdit
## 和小动物说话的输入框：回车发送，Shift+回车换行。字多了自己长高，最多 MAX_LINES 行，再多就在框里滚动。
signal sent(text: String)
signal pasted(what: String)        ## Ctrl+V 粘的不是字：image 剪贴板里有图；files 可能是资源管理器里复制的文件
var can_send_empty := func() -> bool: return false     ## 带着附件时，不写字也能发
const MAX_LINES := 6
## 撤销 / 重做自己记（用户 2026-12-28：Ctrl+Z 没用；输入法打的字 TextEdit 自己的撤销不一定记得住）。
## 连着打字（相隔不到 GAP 秒）算一步；粘贴、删一大段各算一步。换人、发出去（程序改 text）就从头记
const GAP := 0.8
const KEEP := 200
var _past: Array = []              ## 以前的样子 [字, 行, 列]，最近的在最后
var _future: Array = []            ## 撤销掉的，重做用
var _now: Array = ["", 0, 0]
var _typed_at := -1.0
var _quiet := false

func _init() -> void:
	wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	autowrap_mode = TextServer.AUTOWRAP_ARBITRARY       # 中文没有空格，按字折行
	caret_blink = true
	text_changed.connect(_fit)
	text_set.connect(_fit)                              # 直接改 text、clear() 时只发这个
	resized.connect(_fit)
	text_changed.connect(_remember)
	text_set.connect(_restart)

## 打了字：和上一次隔得久、或者一下变了好几个字（粘贴、删一段），就记一步
func _remember() -> void:
	if _quiet:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var cur: String = _now[0]
	if text != cur and (t - _typed_at > GAP or absi(text.length() - cur.length()) > 1 or _past.is_empty()):
		_past.append(_now)
		if _past.size() > KEEP:
			_past.pop_front()
	_typed_at = t
	_now = [text, get_caret_line(), get_caret_column()]
	_future.clear()

## 程序换了整段字（换了说话的人、发出去清空、放回草稿）：从这里重新记
func _restart() -> void:
	if _quiet:
		return
	_past.clear()
	_future.clear()
	_now = [text, get_caret_line(), get_caret_column()]
	_typed_at = -1.0

func undo_step() -> bool:
	if text != _now[0] and not _quiet:                  # text_changed 要到这一帧末尾才发：刚改的先记上
		_past.append(_now)
		_now = [text, get_caret_line(), get_caret_column()]
	if _past.is_empty():
		return false
	_future.append([text, get_caret_line(), get_caret_column()])
	_put(_past.pop_back())
	return true

func redo_step() -> bool:
	if _future.is_empty():
		return false
	_past.append([text, get_caret_line(), get_caret_column()])
	_put(_future.pop_back())
	return true

func _put(s: Array) -> void:
	_quiet = true
	text = s[0]
	set_caret_line(mini(s[1], get_line_count() - 1))
	set_caret_column(mini(s[2], get_line(get_caret_line()).length()))
	_quiet = false
	_now = s.duplicate()
	_typed_at = -1.0                                    # 撤销后再打字另起一步
	_fit()

func _ready() -> void:
	_fit.call_deferred()

func _gui_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed) or has_ime_text():   # 输入法还在选字时，回车交给输入法
		return
	if ev.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		accept_event()
		if ev.shift_pressed:
			insert_text_at_caret("\n")
		elif text.strip_edges() != "" or can_send_empty.call():
			sent.emit(text)
	elif (ev.keycode == KEY_Z and not ev.shift_pressed) and (ev.ctrl_pressed or ev.meta_pressed):
		accept_event()
		undo_step()
	elif (ev.keycode == KEY_Y or (ev.keycode == KEY_Z and ev.shift_pressed)) and (ev.ctrl_pressed or ev.meta_pressed):
		accept_event()
		redo_step()
	elif ev.keycode == KEY_V and (ev.ctrl_pressed or ev.meta_pressed) and not ev.shift_pressed:
		if DisplayServer.clipboard_has_image():
			accept_event()
			pasted.emit("image")
		elif DisplayServer.clipboard_get() == "":
			accept_event()
			pasted.emit("files")
	elif ev.keycode == KEY_TAB:                           # 和单行框一样，Tab 跳到下一个按钮，不输入制表符
		accept_event()
		var n := find_next_valid_focus()
		if n:
			n.grab_focus()

func _fit() -> void:
	var n := 0
	for i in get_line_count():
		n += get_line_wrap_count(i) + 1
	var box := get_theme_stylebox("normal")
	var h := get_line_height() * clampi(n, 1, MAX_LINES) + (box.get_minimum_size().y if box else 8.0) + 2.0
	if absf(custom_minimum_size.y - h) > 0.5:
		custom_minimum_size.y = h
	if n <= MAX_LINES:
		scroll_vertical = 0
