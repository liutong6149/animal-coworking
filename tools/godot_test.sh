#!/usr/bin/env bash
# 测试时不弹窗、不抢焦点、不出声。
#   tools/godot_test.sh import                导入改过的模型/脚本
#   tools/godot_test.sh logic --selftest      无窗口逻辑测试
#   tools/godot_test.sh shot --shot=E:/x.png  截图（在隐藏桌面上渲染，见 hidden_run.py）
#   tools/godot_test.sh live --e2e            按真实时间跑，连后台联调
#   tools/godot_test.sh check dev             只查一个脚本写得对不对（走壳项目，不碰老板游戏的日志和设置）
# 老板的游戏开着时（8761 在听），无窗口的测试用“低于正常”的优先级跑，少和游戏抢。
# .test_shell 是壳项目：目录都是指向 game 的联接，只多一个 override.cfg。
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; REAL="$ROOT/game"; SH="$ROOT/.test_shell"
GODOT="${GODOT:-E:/Godot/Godot_v4.7.2-stable_win64_console.exe}"
HID="$(cygpath -m "$ROOT/tools/hidden_run.py")"; SHW="$(cygpath -m "$SH")"
mode="$1"; shift || true
mkdir -p "$SH"
for d in assets scripts scenes shaders data .godot; do
	[ -e "$SH/$d" ] || powershell -NoProfile -Command "New-Item -ItemType Junction -Path '$(cygpath -w "$SH/$d")' -Target '$(cygpath -w "$REAL/$d")' | Out-Null"
done
cmp -s "$REAL/project.godot" "$SH/project.godot" || cp "$REAL/project.godot" "$SH/project.godot"
[ -f "$SH/override.cfg" ] || printf '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="AnimalOffice-test"\n\n[display]\nwindow/size/no_focus=true\nwindow/size/initial_position_type=0\nwindow/size/initial_position=Vector2i(-32000, -32000)\n' > "$SH/override.cfg"
case "$mode" in
	import) exec "$GODOT" --headless --import --path "$SH" ;;      # 也走壳项目：直接 --path game 会把日志写进老板游戏的日志目录
	logic)
		"$GODOT" --headless --fixed-fps 30 --path "$SH" -- "$@" & pid=$!
		if netstat -ano 2>/dev/null | grep -q ':8761 .*LISTEN'; then powershell -NoProfile -Command "try { (Get-Process -Id $(cat /proc/$pid/winpid 2>/dev/null || echo 0) -ErrorAction Stop).PriorityClass = 'BelowNormal' } catch {}" >/dev/null 2>&1; fi
		wait $pid ;;
	check) exec "$GODOT" --headless --path "$SH" --check-only --script "res://scripts/${1%.gd}.gd" ;;
	shot) exec python "$HID" $HID_OPT "$GODOT" --audio-driver Dummy $GODOT_OPT --fixed-fps 30 --disable-vsync --path "$SHW" -- "$@" ;;
	live) exec python "$HID" $HID_OPT "$GODOT" $([ -n "$GODOT_SOUND" ] || echo --audio-driver Dummy) $GODOT_OPT --path "$SHW" -- "$@" ;;
	*) echo "用法见文件开头" >&2; exit 2 ;;
esac
