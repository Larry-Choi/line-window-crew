#!/bin/bash
# 스팀 흐름 점검(가짜 스팀): 방 만들기 → 친구 목록에서 참가, 초대 수락 → 나가면 로비 정리. 진짜 스팀 연결은 두 계정으로 직접 확인해야 한다.
. "$(dirname "$0")/env.sh"
L=$OUT/net; mkdir -p "$L"; rm -f "$L"/*; rm -rf "$HOME/.local/share/godot/app_userdata/"*/fakesteam "$HOME"/.local/share/*/fakesteam
timeout 120 "$G" --headless --path . -- --autotest --fake-steam --sid=1000 --net=steamhost > "$L/0.log" 2>&1 &
for i in $(seq 60); do grep -q NET-OPEN "$L/0.log" && break; sleep .3; done
timeout 110 "$G" --headless --path . -- --autotest --fake-steam --sid=1001 --net=steamjoin --slot=1 > "$L/1.log" 2>&1 &
timeout 110 "$G" --headless --path . -- --autotest --fake-steam --sid=1002 --net=steaminvite --slot=2 > "$L/2.log" 2>&1 &
wait
cat "$L"/*.log | grep "NET .*\(통과\|실패\)\|SCRIPT ERROR\|at: .*res://" | sort | uniq -c; grep -h "NET-SUM" "$L"/*.log | sort | uniq -c
