#!/bin/bash
# 장면 스크린샷(리눅스, xvfb 필요): ONLY=crew1,guns tools/shots.sh 1280 720 → tools/out/shots/
# 장면 이름은 scripts/dev_autotest.gd의 목록. 뒤에 Godot 인자를 더 줄 수 있다(--rendering-method gl_compatibility 등).
. "$(dirname "$0")/env.sh"
U=~/.local/share/godot/app_userdata/"더 라인 유리창 닦이"/shots
rm -rf "$U"; W=${1:-1280}; H=${2:-720}
timeout ${T:-560} xvfb-run -a -s "-screen 0 ${W}x${H}x24" "$G" --path . --resolution ${W}x${H} "${@:3}" -- --autotest --fresh $EXTRA ${ONLY:+--only=$ONLY} > "$OUT/shots.log" 2>&1
grep "SCRIPT ERROR\|SHADER" -A2 "$OUT/shots.log" | head
mkdir -p "$OUT/shots"; cp "$U"/*.png "$OUT/shots/" && ls "$OUT/shots"
