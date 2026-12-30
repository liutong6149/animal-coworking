class_name Keys
extends RefCounted
## 键盘在 Mac 上的写法和替代键（老板 2026-12-30 在 Mac 上试）：Mac 键盘上 F 那一排要按 fn，F11 还被系统拿去显示桌面。
## 所以 Mac 上 ⌘1–⌘5 等于 F1–F5（换装潢、换昼夜、换装、排工位、换天气），⌃⌘F 是全屏（系统标准的全屏键）；F 键照样能用。
## Windows 不变，另外 Alt+Enter 也能全屏。屏幕上写键名的地方都经过 Pad.key → name()，Mac 上自动写成 ⌘ 键。
static var pretend := -1           ## 测试用：1 = 当成 Mac，0 = 当成 Windows，-1 = 看真的系统
const MAC_F := {KEY_F1: KEY_1, KEY_F2: KEY_2, KEY_F3: KEY_3, KEY_F4: KEY_4, KEY_F5: KEY_5}
const MAC_NAMES := {"F1": "⌘1", "F2": "⌘2", "F3": "⌘3", "F4": "⌘4", "F5": "⌘5", "F11": "⌃⌘F"}

static func mac() -> bool:
	return Host.mac() if pretend < 0 else pretend == 1

## 这一下按的是哪个键：Mac 上 ⌘ 加数字 1–5 当成 F1–F5，别的照原样
static func code(ev: InputEventKey) -> Key:
	if mac() and ev.meta_pressed and not ev.ctrl_pressed and not ev.alt_pressed:
		for f in MAC_F:
			if ev.physical_keycode == MAC_F[f]:
				return f
	return ev.physical_keycode

## 是不是“切换全屏”：F11（两边都认）；Windows 再加 Alt+Enter；Mac 再加 ⌃⌘F
static func fullscreen(ev: InputEventKey) -> bool:
	if not ev.pressed or ev.echo:
		return false
	if ev.physical_keycode == KEY_F11 and not ev.ctrl_pressed and not ev.meta_pressed and not ev.alt_pressed:
		return true
	if mac():
		return ev.physical_keycode == KEY_F and ev.ctrl_pressed and ev.meta_pressed
	return ev.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] and ev.alt_pressed and not ev.ctrl_pressed

## 屏幕上写的键名：Mac 上 F1–F5、F11 换成 ⌘ 键，“Ctrl+”换成“⌘”
static func name(k: String) -> String:
	if not mac():
		return k
	if k in MAC_NAMES:
		return MAC_NAMES[k]
	return k.replace("Ctrl+", "⌘")

## 一整句提示里的“Ctrl+”在 Mac 上换成“⌘”
static func text(s: String) -> String:
	return s.replace("Ctrl+", "⌘") if mac() else s
