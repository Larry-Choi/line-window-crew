#!/bin/bash
# 함께하기 점검: 닦는 중에 들어오기, 정원 초과, 방장이 닫기.
. "$(dirname "$0")/env.sh"
L=$OUT/net; mkdir -p "$L"; rm -f "$L"/*
timeout 200 "$G" --headless --path . -- --autotest --net=busyhost > "$L/0.log" 2>&1 &
for i in $(seq 60); do grep -q NET-OPEN "$L/0.log" && break; sleep .3; done
for s in 1 2 3 4; do timeout 180 "$G" --headless --path . -- --autotest --net=late --slot=$s --name=친구$s > "$L/$s.log" 2>&1 & done
wait
cat "$L"/*.log | grep "NET .*실패\|SCRIPT ERROR\|at: .*res://" | sort | uniq -c | head -20
grep -h "NET .*통과" "$L"/*.log; grep -h "NET-SUM" "$L"/*.log | sort | uniq -c
