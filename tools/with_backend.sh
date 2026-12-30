#!/usr/bin/env bash
# 起一个临时后台（临时名册、临时工作目录、独立端口），跑一次 live 测试，再关掉自己起的后台。
#   tools/with_backend.sh mock --e2e            模拟模式
#   tools/with_backend.sh real --livecam=E:/x --who=mochi --task=画一只小猫   真实模式（花额度）
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; mode="$1"; shift
TMP_D="$(cygpath -m "$(mktemp -d)")"; export OFFICE_PORT=$((20000 + RANDOM % 20000)) OFFICE_STATE="$TMP_D/state.json" OFFICE_WORKSPACE="$TMP_D/ws" MOCK_MS="${MOCK_MS:-1200}" OFFICE_LAYOUT="${OFFICE_LAYOUT:-studio}"
[ -n "$OFFICE_SEED" ] && export OFFICE_NOSYNC=1 && cp "$OFFICE_SEED" "$TMP_D/state.json"      # 用现成名册的副本
cd "$ROOT/backend"; node server.js $([ "$mode" = mock ] && echo --mock) > "$TMP_D/log.txt" 2>&1 & B=$!
for i in $(seq 60); do grep -q 已启动 "$TMP_D/log.txt" && break; sleep 0.25; done      # 等它报到，忙的时候要好几秒
bash "$ROOT/tools/godot_test.sh" live "$@"; code=$?
taskkill //T //F //PID "$(cat /proc/$B/winpid)" >/dev/null 2>&1; wait $B 2>/dev/null;      # 连同员工进程一起关
 cat "$TMP_D/log.txt"; ls -R "$TMP_D/ws" 2>/dev/null; echo "临时目录 $TMP_D"; exit $code
