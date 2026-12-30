#!/usr/bin/env bash
# 离线自检：几段同时跑，只列出失败和出错的。   tools/selftest.sh [段名...]
cd "$(dirname "$0")/.."; T="$(mktemp -d)"; [ $# -gt 0 ] || set -- desk fun meet team hire look plan mood rest call pad
# 老板的游戏开着时一次最多跑 2 段，免得抢 CPU 和显卡让游戏掉帧；关着时全部一起跑
most=99; netstat -ano 2>/dev/null | grep -q ':8761 .*LISTEN' && most=2
n=0; for p in "$@"; do (timeout 75 bash tools/godot_test.sh logic --selftest=$p > "$T/$p.txt" 2>&1) & n=$((n+1)); [ $((n % most)) -eq 0 ] && wait; done; wait
bad=0; for p in "$@"; do
	grep -E "失败  |SCRIPT ERROR|Parse Error|脚本有错" -A2 -m 12 "$T/$p.txt" && bad=1
	echo "$p：$(grep -c "通过  " "$T/$p.txt") 项通过，$(grep "^自检" "$T/$p.txt" || { bad=1; echo 没有跑完; })"
done; echo "详细输出 $T"; exit $bad
