#!/bin/bash
# 스크립트·셰이더 오류 확인. 아무것도 안 나오면 정상("16 resources still in use at exit"는 무해).
. "$(dirname "$0")/env.sh"
[ -d .godot ] || timeout 300 "$G" --headless --path . --import > "$OUT/import.log" 2>&1
timeout 90 "$G" --headless --path . --quit-after 90 -- --fresh > "$OUT/check.log" 2>&1
grep "SCRIPT ERROR\|Parse Error\|SHADER\|ERROR:" -A2 "$OUT/check.log" | grep -v "RID alloc\|PagedAlloc\|leaked\|^--" | awk '!s[$0]++' | head -${1:-24}
