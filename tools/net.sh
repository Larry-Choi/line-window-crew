#!/bin/bash
# 함께하기 점검: tools/net.sh 4 → 한 컴퓨터에서 4명이 접속해 유리 상태(NET-SUM)가 같은지 본다.
. "$(dirname "$0")/env.sh"
N=${1:-2}; L=$OUT/net; mkdir -p "$L"; rm -f "$L"/*
timeout 230 "$G" --headless --path . -- --autotest --net=host --n=$N > "$L/0.log" 2>&1 &
for i in $(seq 60); do grep -q NET-OPEN "$L/0.log" && break; sleep .5; done
for s in $(seq 1 $((N-1))); do timeout 220 "$G" --headless --path . -- --autotest --net=join --ip=127.0.0.1 --name=친구$s --slot=$s > "$L/$s.log" 2>&1 & done
wait
cat "$L"/*.log | grep "NET .*실패\|SCRIPT ERROR\|at: .*res://\|ERROR:.*[Rr][Pp][Cc]" | sort | uniq -c | head -30
echo "통과 $(cat "$L"/*.log | grep -c 'NET .*통과')"; grep -h "NET-SUM" "$L"/*.log | sort | uniq -c
