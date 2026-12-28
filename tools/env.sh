# 다른 스크립트가 불러 쓴다. Godot 위치는 GODOT 환경 변수로 바꾼다.
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
G=${GODOT:-$(command -v godot || command -v godot4 || true)}
[ -x "$G" ] || { echo "Godot 4.4 이상 실행 파일을 GODOT 환경 변수로 알려 주세요"; exit 1; }
OUT=$ROOT/tools/out; mkdir -p "$OUT"
cd "$ROOT"
