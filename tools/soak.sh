#!/bin/bash
# 규칙 점검: 상점·의뢰·저장·북벽·로봇·포탑·새 교대. 실패가 0이어야 한다.
. "$(dirname "$0")/env.sh"
timeout 420 "$G" --headless --path . -- --autotest --soak --fresh > "$OUT/soak.log" 2>&1
grep "SOAK 실패\|SCRIPT ERROR" -A1 "$OUT/soak.log" | grep -v "SOAK 통과\|^--" | awk '!s[$0]++' | head -60
echo "통과 $(grep -c 'SOAK 통과' "$OUT/soak.log") · 실패 $(grep -c 'SOAK 실패' "$OUT/soak.log")"
