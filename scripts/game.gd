extends Node
## 게임 상태와 경제. 자동 로드(Game)로 어디서든 접근한다.

signal toast(text: String, gold: bool)
signal sector_done(k: int, bonus: float)
signal hub_opened(h: Dictionary)
signal sound(name: String)
signal upgraded(kind: String)          # 곤돌라·카트처럼 놓을 자리가 필요한 것을 처음 샀다
signal found_one(i: int)
signal rode(gate: int)               # 고속철을 타고 도착했다
signal shifted                        # 새 교대+가 시작됐다
signal fired(dev: int, side: int, a: int, b: int)   # 초대형 장비 발사: 서쪽부터 센 열 a~b(b 제외)
signal zone_done(z: int)
signal panel_done(p: int, bonus: float)
signal met_cat(i: int)

# ── 월드 규격 ──
const GOAL := 170.0e6 - 34000.0   # 170 km × 500 m × 벽 두 장의 바깥 면에서 통로 340칸을 뺀 넓이
const LINE_LEN := 170000.0
const X0 := -85000.0           # 서쪽 끝(바다). 기지는 한가운데 x = 0 둘레에 있다
const X1 := 85000.0            # 동쪽 끝
const GONE := -1.0e6           # 포탑·깃발을 거두라는 표시로 쓰는 x
const WALL_H := 500.0
const WALL_GAP := 200.0        # 두 장벽 바깥 면 사이
const WALL_T := 24.0           # 장벽 두께
const FACE_Z := 100.0          # 남쪽 장벽 바깥 면
const SEC := 10.0              # 섹터 한 변
const SROWS := 50
const NC := 40                 # 섹터 한 변의 칸 수
const CELL := 0.25
const CELL_AREA := 0.0625
const SEC_CELLS := 1600
const DONE_AT := 1540          # 이만큼 닦으면 섹터 완료로 친다
const SEC_AREA := 100.0
const COL_AREA := 5000.0       # 열 하나(10 m × 500 m)
const WCOLS := 17000           # 벽 하나의 열 수
const COLS := 34000            # 두 벽. 남쪽 벽을 동쪽으로 갔다가 북쪽 벽을 서쪽으로 돌아온다
const BASE_COLS := 8620        # 본대가 출발하는 열: 기지에서 동쪽 1.2 km. 그 앞은 사람과 작업조 몫
# ── 벽을 뚫은 통로: 1 km마다 섹터 한 칸(10 m × 10 m). 카트로 도시와 건너편 벽을 오간다 ──
const GATE_X := X0 + 235.0     # 서쪽 끝 첫 통로의 가운데
const BASE_GATE := 85          # 기지 앞 통로의 번호(x = 235)
const GATE_EVERY := 1000.0
const GATE_N := 170
const GATE_AREA := 34000.0     # 두 벽의 통로 340칸
const IN_Z := 76.0             # 벽 안쪽 면. 이 사이가 도시다
const STREET_Z := 26.0         # 도시에서 다닐 수 있는 폭의 절반(그 뒤는 건물)
const NORTH_PAY := 1.5         # 북벽은 그늘이라 먼지가 굳어 있어 값이 비싸다

# ── 공구상: 손 도구 ──
const TOOLS := [
	{"name": "극세사 걸레", "r": 0.35, "cap": 25.0, "cost": 0.0, "note": "지름 70 cm. 예산이 여기까지였다"},
	{"name": "35 cm 스퀴지", "r": 0.55, "cap": 50.0, "cost": 40.0, "note": "창닦이의 기본기"},
	{"name": "T바 와이드 스퀴지", "r": 0.9, "cap": 110.0, "cost": 300.0, "note": "한 번에 유리 석 장"},
	{"name": "고압 세척건", "r": 1.5, "cap": 400.0, "cost": 2400.0, "note": "모래가 물줄기에 밀려난다"},
	{"name": "회전 브러시", "r": 2.4, "cap": 2000.0, "cost": 20000.0, "note": "층 하나를 통째로 문지른다"},
	{"name": "파사드 세척 붐", "r": 4.0, "cap": 12000.0, "cost": 160000.0, "note": "팔 길이만 8 m"},
]
# ── 정비소: 곤돌라 ──
const GONDOLA_COST := 120.0
const CABLE := [15.0, 40.0, 100.0, 220.0, 500.0]          # 올라갈 수 있는 높이
const CABLE_COST := [600.0, 6000.0, 60000.0, 600000.0]
const WINCH_COST := [200.0, 3000.0, 50000.0]              # 레벨마다 승강·주행 +50%
# ── 정비소: 카트와 장비 ──
const CART := [
	{"name": "전동 카트", "cost": 400.0, "note": "지상을 시속 72 km로 달린다. C로 부르고 E로 탄다"},
	{"name": "물탱크 짐칸", "cost": 1600.0, "note": "통 용량 +50%"},
	{"name": "터보 모터", "cost": 8000.0, "note": "카트 최고 속도 시속 160 km"},
	{"name": "측면 롤러", "cost": 40000.0, "note": "벽 옆을 달리며 왼쪽 버튼을 누르면 높이 5 m까지 닦는다"},
]
const CAPS_COST := 1500.0     # 정산 캡슐: Q로 통을 던지면 트럭이 받는다
const CAPS_CD := 8.0
const CAPS_RANGE := 260.0
const GLIDE_COST := 4000.0    # 활공 날개: 곤돌라·벽에서 Space로 뛰어내린다
# ── 유리 공방: 정산한 모래를 유리로 구워 한 번 더 번다 ──
const FURN_COST := 1500.0
const FURN_COST_G := 4.6
const FURN_RATE := 1.5        # 1단계가 초당 굽는 모래(m²분). 단계마다 3배
const FURN_RATE_G := 3.0
const FURN_MAX := 14
const KILN_COST := 120000.0
# ── 감독 사무소: 훈장으로 배우는 특성 ──
const PERKS := [
	{"id": "r", "name": "긴 팔", "max": 3, "cost": 2, "note": "닦는 반경 +8%"},
	{"id": "combo", "name": "리듬 감각", "max": 2, "cost": 3, "note": "콤보 최대치 +0.5"},
	{"id": "gold", "name": "매의 눈", "max": 3, "cost": 2, "note": "황금 얼룩이 25% 더 자주 나온다"},
	{"id": "rush", "name": "긴 러시", "max": 3, "cost": 2, "note": "러시 시간 +5초"},
	{"id": "pay", "name": "협상가", "max": 5, "cost": 4, "note": "단가 +10%"},
	{"id": "l", "name": "원격 관제", "max": 3, "cost": 5, "note": "로봇 속도 +25%"},
]
# ── 분실물: 찾을 때마다 단가 +4% ──
const FINDS := [
	{"name": "주인 없는 안전모", "x": 96.0, "y": 0.0, "z": 42.0, "line": "안쪽에 '돌려주지 마세요'라고 적혀 있다"},
	{"name": "삶은 달걀 한 판", "x": -22.0, "y": 0.0, "z": 26.0, "line": "모래 위에서 저절로 삶아졌다"},
	{"name": "오아시스행 버스표", "x": 330.0, "y": 0.0, "z": 48.0, "line": "정류장이 아직 없다"},
	{"name": "낙타 무늬 목베개", "x": 760.0, "y": 0.0, "z": 30.0, "line": "낙타가 쓰던 것 같다"},
	{"name": "공사 완료 현수막", "x": 1500.0, "y": 0.0, "z": 22.0, "line": "날짜 칸이 비어 있다"},
	{"name": "반쯤 남은 선크림", "x": 2600.0, "y": 0.0, "z": 40.0, "line": "SPF 숫자가 지워질 만큼 썼다"},
	{"name": "170 km짜리 줄자", "x": 4200.0, "y": 0.0, "z": 26.0, "line": "끝은 아무도 못 봤다"},
	{"name": "창틀에 낀 셔틀콕", "x": 88.0, "y": 12.0, "z": 0.7, "line": "누가 여기까지 쳤다"},
	{"name": "비둘기 월세 계약서", "x": 28.0, "y": 34.0, "z": 0.7, "line": "보증금은 나뭇가지 세 개"},
	{"name": "붙었다 떨어진 전단지", "x": 172.0, "y": 78.0, "z": 0.7, "line": "창문 닦아 드립니다, 연락 주세요"},
	{"name": "고도 표시 풍선", "x": 60.0, "y": 185.0, "z": 0.7, "line": "내려오는 방법을 잊었다"},
	{"name": "옥상 물탱크 열쇠", "x": 240.0, "y": 430.0, "z": 0.7, "line": "물탱크는 북쪽 장벽에 있다"},
	{"name": "북쪽 표지판", "x": 14.0, "y": 0.0, "z": 34.0, "side": -1, "line": "'여기도 우리 구역'"},
	{"name": "옥상 물탱크", "x": 150.0, "y": 0.0, "z": 46.0, "side": -1, "line": "열쇠가 안 맞는다"},
	{"name": "그늘에서 자란 선인장", "x": 420.0, "y": 0.0, "z": 28.0, "side": -1, "line": "햇빛을 한 번도 못 봤다"},
	{"name": "북벽 등반대 깃발", "x": 96.0, "y": 72.0, "z": 0.7, "side": -1, "line": "엘리베이터로 올라왔다고 적혀 있다"},
	{"name": "맥주잔 받침 도면", "x": 22.0, "y": 0.0, "z": -91.0, "line": "더 라인 최초 설계도로 추정된다"},
	{"name": "입주 신청서 1번", "x": 212.0, "y": 0.0, "z": -88.0, "side": -1, "line": "대기 순번 9,000,001번"},
	{"name": "노선도 초안", "x": 1160.0, "y": 0.0, "z": -91.0, "line": "직선 하나가 그려져 있다"},
	{"name": "엘리베이터 고장 안내문", "x": 5120.0, "y": 0.0, "z": -88.0, "side": -1, "line": "'계단을 이용해 주세요' 500층"},
]
const FIND_PAY := 0.04
# ── 부츠 연구실(창문 안) ──
const BOOTS_COST := 40000.0
# ── 로봇 공방 / 관제실 ──
const ROBOTS := [
	{"name": "로봇 청소기 Mk1", "cost": 700.0, "rate": 1.0, "ctrl": false, "note": "사람 곁의 유리를 혼자 돌며 닦는다"},
	{"name": "로봇 청소기 Mk2", "cost": 8000.0, "rate": 7.0, "ctrl": false, "note": "더 넓게, 더 오래"},
	{"name": "창닦이 로봇", "cost": 1.0e5, "rate": 50.0, "ctrl": false, "note": "흡착판 여섯 개로 기어 다닌다"},
	{"name": "세척 드론 편대", "cost": 1.6e6, "rate": 400.0, "ctrl": false, "note": "공중에서 뿌리고 트럭에서 물을 받아 온다"},
	{"name": "자동 세척 레일", "cost": 1.8e7, "rate": 3500.0, "ctrl": true, "note": "벽에 깔린 상설 세척선"},
	{"name": "살수 비행선", "cost": 1.6e8, "rate": 30000.0, "ctrl": true, "note": "벽을 따라 떠다니며 비를 뿌린다"},
	{"name": "자가세정 코팅반", "cost": 9.0e8, "rate": 300000.0, "ctrl": true, "note": "닦을 필요가 없는 유리로 바꿔 버린다"},
]
const ROBOT_GROWTH := 1.18
const ROBOT_PAY := 0.5         # 로봇이 닦은 모래는 물기가 많아 반값이다
const ROBOT_MILES := [25, 50, 100]
# 작업조: 사람 가까이에서 눈에 보이게 닦는 로봇. [최대 몇 대, 한 대가 초당 닦는 최대 면적, 닦는 폭]
const CREW := [[4, 3.5, 0.75], [3, 5.5, 1.15], [2, 13.0, 1.7], [3, 26.0, 2.2], [1, 85.0, 0.0], [1, 70.0, 0.0], [1, 70.0, 0.0]]
# ── 살수 포탑: 땅에 세우면 앞쪽 유리를 알아서 닦는다. Y로 설치·회수 ──
const TURRET_MAX := 8
const TURRET_COST := 1000.0
const TURRET_COST_G := 2.4
const TURRET_RATE := 3.0       # 한 대가 초당 닦는 면적
const PRESS_COST := 4000.0     # 수압: 단계마다 속도 1.6배, 닿는 높이 +4 m
const PRESS_COST_G := 4.0
const PRESS_MAX := 8
# ── 물결포: Z를 눌러 모았다가 놓으면 물결이 유리를 타고 오른다 ──
const WAVE_COST := 2500.0
const WAVE_CD := 14.0
# ── 도시의 특수 상점. 통로마다 서쪽에 같은 상점가가 있다. dx는 통로에서의 거리 ──
const CITY_SHOPS := [
	{"id": "pub", "short": "맥줏집", "name": "두 벽 사이 호프", "dx": -175.0, "z": -23.5, "r": 8.0},
	{"id": "hats", "short": "모자 가게", "name": "모자 사막", "dx": -130.0, "z": 23.5, "r": 7.0},
	{"id": "stall", "short": "노점", "name": "낙타네 샤와르마", "dx": -92.0, "z": 9.6, "r": 4.6},
	{"id": "train", "short": "고속철", "name": "고속철역", "dx": -52.0, "z": -9.8, "r": 6.0},
]
# 맥주: 마시면 한 단계씩 취한다. 손값이 오르지만 시야가 흔들리고 카트 시동이 안 걸린다
const DRUNK_MAX := 5
const DRUNK_PAY := 0.12        # 단계마다 손으로 닦은 값 +12%
const DRUNK_SEC := 75.0        # 한 단계가 깨는 시간
# 케그 납품: 맥줏집에서 카트에 싣고 벽 바깥 휴게소에 판다. [이름, 사는 값, 파는 값, 양조 단계를 여는 값]
const BREW := [
	["생맥주", 40.0, 110.0, 0.0],
	["밀맥주", 220.0, 620.0, 4000.0],
	["흑맥주", 1500.0, 4200.0, 40000.0],
	["대추야자 에일", 12000.0, 34000.0, 500000.0],
	["장벽 스타우트", 120000.0, 340000.0, 8.0e6],
]
const KEG_CAP := [0, 4, 6, 8, 12]   # 카트 단계별로 싣는 통 수
# 휴게소: 통로에서 dx만큼 동쪽, 벽 바깥. m = 값 배율(멀수록 비싸다)
const STANDS := [
	{"dx": 60.0, "side": 1, "m": 1.0}, {"dx": 130.0, "side": -1, "m": 1.25},
	{"dx": 480.0, "side": 1, "m": 1.6}, {"dx": 620.0, "side": -1, "m": 1.9},
]
# 모자: 산 것은 모두가 쓸 수 있고, 효과는 쓰고 있는 사람만 받는다. 0번은 맨머리
const HATS := [
	{"name": "맨머리", "cost": 0.0, "note": "바람이 잘 통한다"},
	{"name": "안전모", "cost": 500.0, "note": "통 용량 +20%"},
	{"name": "맥주 모자", "cost": 4000.0, "note": "취기가 두 배 오래 간다. 빨대는 장식"},
	{"name": "카우보이모자", "cost": 20000.0, "note": "카트 속도 +20%"},
	{"name": "선인장 모자", "cost": 120000.0, "note": "콤보가 두 배 오래 버틴다"},
	{"name": "어항", "cost": 900000.0, "note": "물결포를 40% 빨리 다시 쏜다. 금붕어는 플라스틱"},
	{"name": "왕관", "cost": 1.2e7, "note": "손으로 닦은 값 +15%"},
]
# ── 낭비 광장: 성능에는 아무 도움이 안 되는 것들. 낭비한 돈은 `wasted`에 쌓이고 칭호만 오른다 ──
const WASTE_POS := Vector3(-86.0, 0.0, 121.0)   # 기지 서쪽
const RADIO := [
	{"name": "고물 라디오", "cost": 800.0, "note": "광장에 놓이고, 휴대용도 하나씩 받는다. 지직거린다"},
	{"name": "하이파이 스피커", "cost": 40000.0, "note": "지직거리지 않는다. 스피커 벽이 생긴다"},
	{"name": "금박 스피커", "cost": 5.0e6, "note": "소리는 똑같다. 하지만 금이다"},
]
const STATION_COST := [0.0, 2500.0, 30000.0, 400000.0, 6.0e6]   # 주파수를 하나씩 연다. 첫 방송은 라디오에 딸려 온다
const DANCER_MAX := 8
const STATUE_H := [2.2, 4.0, 7.0, 12.0, 20.0, 35.0, 60.0, 100.0, 170.0, 280.0, 420.0, 600.0]   # 마지막은 벽보다 높다
const HORNS := [["삑", 0.0], ["뿡", 300.0], ["음매", 3000.0], ["냐옹", 9999.0], ["뱃고동", 80000.0], ["팡파르", 1.5e6]]
const FW := [   # 불꽃놀이 [이름, 값, 발수, 시간(초), 설명]
	["불꽃 한 봉지", 1000.0, 7, 6.0, "일곱 발"], ["불꽃 대회", 60000.0, 45, 24.0, "마흔다섯 발. 하트와 고양이도 있다"], ["170 km 불꽃놀이", 8.0e6, 170, 50.0, "벽을 따라 끝에서 끝까지"],
]
const FIGS := [["카트", 10], ["곤돌라", 10], ["로봇 청소기", 10], ["드론", 10], ["살수 포탑", 8], ["야자수", 10], ["케그", 10], ["정산 캡슐", 10], ["분실물 상자", 8], ["제트팩", 6],
	["맥주 모자", 8], ["선인장 모자", 8], ["왕관", 4], ["치즈 고양이", 6], ["삼색 고양이", 6], ["까만 고양이", 6], ["샴 고양이", 4], ["더 라인", 5], ["작업자", 4], ["금색 오리", 2]]
const WISHES := ["아무 일도 일어나지 않았습니다", "물이 조금 튀었습니다", "동전이 가라앉았습니다. 보기 좋습니다", "분수가 반짝인 것 같습니다. 기분 탓입니다", "소원이 접수되었습니다. 처리에 170년이 걸립니다", "던지는 자세가 좋았습니다", "물고기는 없습니다. 고양이가 확인했습니다", "앞사람 소원이 아직 처리 중입니다"]
const WISH_DUCK := 30         # 동전을 이만큼 던지면 오리가 떠오른다
const WASTE_RANK := [[0.0, "알뜰한 작업자"], [1000.0, "기분파"], [20000.0, "큰손"], [3.0e5, "통 큰 사장님"], [5.0e6, "지름신"], [8.0e7, "걸어 다니는 경기 부양책"], [1.0e9, "사막의 전설"]]
signal fw_shot(size: int, seed_v: int)
signal got_fig(i: int, fresh: bool)
signal wished(n: int)
var radio_lv := 0
var ch_n := 0                 # 연 주파수 수
var radio_ch := 0             # 광장 라디오가 틀고 있는 방송(-1 꺼짐). 모두에게 같다
var dancers := 0
var statue := 0
var horns := 1                # 산 경적(비트)
var figs: Array = []          # 뽑은 모형 수
var pulls := 0
var wishes := 0
var wasted := 0.0
var fw_t := 0.0               # 불꽃놀이가 끝날 때까지
# 나만의 것(설정에 저장)
var horn := 0
var my_radio := false         # 휴대용 라디오를 켰다
var my_ch := 0
var vol_radio := 0.8

static func num(x: float) -> String:   # 7.0 → "7", 2.2 → "2.2"
	return str(x).trim_suffix(".0")

func waste_rank() -> int:
	var r := 0
	for i in WASTE_RANK.size():
		if wasted >= WASTE_RANK[i][0]:
			r = i
	return r

func waste(c: float) -> bool:   # 돈을 버린다
	var r := waste_rank()
	if not spend(c):
		return false
	wasted += c
	if waste_rank() > r:
		Net.say("지금까지 %s 리얄 낭비. 칭호: %s" % [fmt(floor(wasted)), WASTE_RANK[waste_rank()][1]], true, "job")
	return true

func station_cost() -> float:
	return STATION_COST[mini(ch_n, STATION_COST.size() - 1)]

func dancer_cost() -> float:
	return ceil(700.0 * pow(1.7, dancers))

func statue_cost() -> float:
	return 2000.0 * pow(3.0, statue)

func gacha_cost() -> float:
	return ceil(300.0 * pow(1.05, pulls))

func wish_cost() -> float:
	return maxf(10.0, floor(money * 0.01))

func fig_kinds() -> int:
	var n := 0
	for q in figs:
		n += 1 if q > 0 else 0
	return n

func _no_waste() -> void:
	radio_lv = 0; ch_n = 0; radio_ch = 0; dancers = 0; statue = 0; horns = 1; pulls = 0; wishes = 0; wasted = 0.0; fw_t = 0.0
	figs = []
	figs.resize(FIGS.size())
	figs.fill(0)

# 노점: 3분 동안 가는 음식 하나
const FOODS := [
	{"name": "없음", "note": ""},
	{"name": "샤와르마", "note": "이동 속도 +25%"},
	{"name": "민트차", "note": "콤보가 떨어지지 않는다"},
	{"name": "팔라펠 도시락", "note": "통 용량 +50%"},
]
const FOOD_SEC := 180.0
# ── 철도: 통로마다(1 km) 역이 있고 벽 바깥에도 입구가 있다. 번호 0~169는 통로, 170은 기지 앞 역 ──
const BASE_ST := 170
const BASE_ST_X := -40.0
const FARE_0 := 20.0
const FARE_KM := 6.0
const PASS_COST := 60000.0     # 정기권: 그 뒤로 공짜

# ── 구역: 벽마다 10 km씩 17곳(0~16 남벽, 17~33 북벽, 모두 서쪽부터). 다 닦으면 보너스가 두 벽 전체에 걸린다 ──
const ZN := 34
const ZONE_SECS := 50000       # 구역 하나의 섹터 수
const ZONE_AREA := 5.0e6 - 1000.0   # 구역 하나의 유리(통로 열 칸은 뺀다)
const PANELS := 17000          # 판: 100 m × 100 m. (벽*1700 + 서쪽부터 100 m 번호)*5 + 높이
const ZONE_KIND := {
	"pay": ["단가", 0.05], "robot": ["로봇 속도", 0.12], "brush": ["닦는 폭", 0.03], "mega": ["초대형 장비 재장전", 0.05], "speed": ["이동 속도", 0.05], "gold": ["황금 얼룩", 0.20],
}
const ZONES := [
	["홍해 어귀", "mega"], ["소금 바람 언덕", "robot"], ["산호빛 절벽", "pay"], ["낙타 쉼터", "speed"], ["갈매기 회항지", "robot"], ["수직 정원", "brush"], ["거울 골짜기", "pay"], ["신기루 구간", "gold"], ["기지 앞마당", "pay"],
	["모래폭풍 길목", "robot"], ["대추야자 창고", "pay"], ["직선 연습장", "speed"], ["메아리 벽", "robot"], ["별 보는 자리", "gold"], ["붉은 협곡", "pay"], ["마지막 주유소", "mega"], ["동쪽 끝 마을", "brush"],
	["그늘진 항구", "robot"], ["이끼 낀 유리", "pay"], ["북풍 정류장", "speed"], ["고드름 전설", "gold"], ["잠자는 드론 묘지", "robot"], ["달빛 산책로", "pay"], ["그림자 시장", "pay"], ["선인장 군락", "robot"], ["뒷마당", "pay"],
	["식은 커피 구간", "mega"], ["비둘기 연합 본부", "brush"], ["잃어버린 렌치", "robot"], ["안개 창고", "pay"], ["서늘한 전망대", "gold"], ["얼룩 박물관", "mega"], ["끝에서 두 번째", "brush"], ["북동 모서리", "robot"],
]
const PANEL_BONUS := 0.15      # 100 m 판을 손으로 끝내면 판 값의 15%를 더 준다

# ── 초대형 장비: 지도에서 자리를 골라 쏜다. len = 한 번에 닦는 길이(m), 높이는 500 m 전부 ──
const MEGA_NEED := 4000.0
const MEGA_PAY := 0.5
const MEGA_MAX := 5
const MEGA_G := 2.2            # 단계마다 값 2.2배, 길이 1.5배, 재장전 -5%
const MEGA := [
	{"id": "rain", "name": "인공 강우", "cost": 1.2e6, "len": 400.0, "cd": 60.0, "sec": 7.0, "both": false, "note": "구름을 끌어와 벽에 쏟는다"},
	{"id": "train", "name": "세척 열차", "cost": 7.0e6, "len": 2500.0, "cd": 75.0, "sec": 9.0, "both": false, "note": "벽 높이만 한 솔을 세우고 달린다"},
	{"id": "sat", "name": "궤도 물대포", "cost": 3.6e7, "len": 10000.0, "cd": 90.0, "sec": 9.0, "both": false, "note": "위성이 물기둥으로 구역 하나를 훑는다"},
	{"id": "tide", "name": "홍해 해일", "cost": 1.1e8, "len": 30000.0, "cd": 150.0, "sec": 14.0, "both": true, "note": "바다를 통째로 빌려 온다. 두 벽을 한꺼번에"},
]

# ── 고양이: 만나서 쓰다듬으면 도감에 오르고 손값이 오른다 ──
const CAT_PAY := [0.010, 0.015, 0.020, 0.025]   # 한 마리당 손으로 닦은 값. 쉼터 단계별
const CAT_HOME := [["고양이 상자", 800.0, 6], ["캣타워", 30000.0, 14], ["고양이 호텔", 1.5e6, 24]]   # [이름, 값, 자리 수]
const CAT_HOME_POS := Vector3(-13.0, 0.0, 121.0)
const CAT_BUFF := 90.0         # 골골송: 콤보가 안 떨어지고 손값 +10%
const CAT_PAL_NEED := 5        # 이만큼 만나면 한 마리를 데리고 다닐 수 있다
const CATS := [   # 무늬: 0 치즈 1 턱시도 2 삼색 3 까망 4 하양 5 고등어 6 샴 7 회색. 자세: sit loaf sleep stand
	{"name": "반장", "coat": 0, "pose": "sit", "x": 18.0, "y": 0.0, "z": 9.0, "line": "작업 지시를 내리지만 아무도 못 알아듣는다"},
	{"name": "걸레", "coat": 7, "pose": "loaf", "x": 40.5, "y": 0.0, "z": 20.8, "line": "공구상 앞에 놓인 줄 알았는데 고양이였다"},
	{"name": "콘센트", "coat": 1, "pose": "sleep", "x": 86.0, "y": 0.0, "z": 23.4, "line": "정비소에서 제일 따뜻한 자리를 안다"},
	{"name": "결재", "coat": 6, "pose": "sit", "x": 120.6, "y": 0.0, "z": 23.6, "line": "서류 위에 앉으면 승인이다"},
	{"name": "모루", "coat": 3, "pose": "loaf", "x": 196.5, "y": 0.0, "z": 23.6, "line": "용해로 옆에서 털이 그을렸다고 우긴다"},
	{"name": "윈치", "coat": 5, "pose": "stand", "x": 147.0, "y": 0.0, "z": 22.4, "line": "로봇을 타고 다닌다는 소문이 있다"},
	{"name": "날개", "coat": 4, "pose": "sit", "x": 343.0, "y": 0.0, "z": 21.0, "line": "비행선에 먼저 탄다. 내리지는 않는다"},
	{"name": "보리", "coat": 0, "pose": "loaf", "x": 290.6, "y": 1.24, "z": 23.4, "line": "휴게소 카운터의 정식 직원"},
	{"name": "창턱", "coat": 2, "pose": "loaf", "x": 30.0, "y": 12.0, "z": 0.35, "line": "12 m 높이가 딱 좋다고 한다"},
	{"name": "현기증", "coat": 1, "pose": "sit", "x": 104.0, "y": 47.5, "z": 0.35, "line": "아래를 보지 않는다"},
	{"name": "구름이", "coat": 4, "pose": "sleep", "x": 178.0, "y": 122.5, "z": 0.35, "line": "여기까지 어떻게 왔는지 본인도 모른다"},
	{"name": "꼭대기", "coat": 3, "pose": "sit", "x": 66.0, "y": 320.0, "z": 0.35, "line": "170 km를 다 내려다본다"},
	{"name": "생맥", "coat": 5, "pose": "sit", "x": 52.0, "y": 0.0, "z": -118.6, "line": "맥줏집 앞에서 안주만 노린다"},
	{"name": "모델", "coat": 6, "pose": "stand", "x": 112.0, "y": 0.0, "z": -81.4, "line": "모자를 씌우면 화낸다"},
	{"name": "샤와르마", "coat": 0, "pose": "sit", "x": 146.5, "y": 0.0, "z": -88.2, "line": "꼬챙이가 도는 것을 네 시간째 보고 있다"},
	{"name": "막차", "coat": 7, "pose": "sleep", "x": 190.0, "y": 0.0, "z": -108.6, "line": "내릴 역을 지나쳤다"},
	{"name": "그늘", "coat": 3, "pose": "loaf", "x": 46.0, "y": 0.0, "z": 20.6, "side": -1, "line": "북벽에서만 산다. 이유는 묻지 말 것"},
	{"name": "이끼", "coat": 2, "pose": "sleep", "x": 168.0, "y": 0.0, "z": 40.0, "side": -1, "line": "물탱크 그늘을 전세 냈다"},
	{"name": "고드름", "coat": 4, "pose": "sit", "x": 90.0, "y": 32.5, "z": 0.35, "side": -1, "line": "추워서 붙어 있는 게 아니라고 한다"},
	{"name": "파도", "coat": 7, "pose": "sit", "x": -85034.0, "y": 0.0, "z": -70.0, "line": "서쪽 끝에서 생선을 기다린다"},
	{"name": "동틀녘", "coat": 0, "pose": "stand", "x": 85030.0, "y": 0.0, "z": -86.0, "line": "해가 뜨는 쪽 끝에 산다. 아침형 고양이"},
	{"name": "사십이", "coat": 5, "pose": "loaf", "x": -42750.0, "y": 0.0, "z": 20.0, "line": "42 km 지점에서 마라톤을 포기했다"},
	{"name": "환승", "coat": 1, "pose": "sit", "x": 40215.0, "y": 0.0, "z": 21.5, "side": -1, "line": "반대 방향 열차를 탔다"},
	{"name": "세제", "coat": 6, "pose": "sleep", "x": 1262.0, "y": 0.0, "z": 26.0, "line": "거품이 묻은 줄 알았는데 원래 이런 색이다"},
]
# ── 매트릭스 연구실(창문 안) ──
const MX_COST := [400.0, 6000.0, 1.0e5, 2.5e6]
const MATRIX := [
	{"id": "c", "name": "통", "nodes": [["압축 통 I", "통 용량 +30%"], ["압축 통 II", "통 용량 +30%"], ["압축 통 III", "통 용량 +30%"], ["호스 릴", "통 없이 어디서든 닦는 즉시 정산"]]},
	{"id": "w", "name": "세정", "nodes": [["넓은 헤드 I", "닦는 반경 +10%"], ["넓은 헤드 II", "닦는 반경 +10%"], ["넓은 헤드 III", "닦는 반경 +10%"], ["서지 헤드", "닦는 반경 +20%"]]},
	{"id": "s", "name": "슈트", "nodes": [["서보 보행 I", "이동·승강 +10%"], ["서보 보행 II", "이동·승강 +10%"], ["서보 보행 III", "이동·승강 +10%"], ["엑소 프레임", "이동·승강 +25%"]]},
	{"id": "l", "name": "로봇", "nodes": [["급속 충전 I", "로봇 속도 +20%"], ["급속 충전 II", "로봇 속도 +20%"], ["급속 충전 III", "로봇 속도 +20%"], ["상시 가동", "로봇 ×1.5"]]},
	{"id": "e", "name": "경제", "nodes": [["시장 계약 I", "단가 +10%"], ["시장 계약 II", "단가 +10%"], ["시장 계약 III", "단가 +10%"], ["리얄 거래소", "단가 +25%, 섹터 보너스 2배"]]},
]
# 지표면 건물. need = 누적으로 닦아야 문을 여는 면적(m²)
const HUBS := [
	{"id": "tools", "short": "공구상", "name": "공구상", "x": 34.0, "need": 0.0},
	{"id": "garage", "short": "정비소", "name": "장비 정비소", "x": 78.0, "need": 60.0},
	{"id": "office", "short": "사무소", "name": "감독 사무소", "x": 114.0, "need": 150.0},
	{"id": "glass", "short": "유리", "name": "유리 공방", "x": 188.0, "need": 400.0},
	{"id": "robots", "short": "로봇", "name": "로봇 공방", "x": 150.0, "need": 1500.0},
	{"id": "hangar", "short": "격납고", "name": "비행 격납고", "x": 350.0, "need": 3000.0},
	{"id": "n_tools", "shop": "tools", "short": "북 공구상", "name": "북벽 공구상", "x": 40.0, "need": 0.0, "side": -1},
	{"id": "n_garage", "shop": "garage", "short": "북 정비소", "name": "북벽 정비소", "x": 84.0, "need": 60.0, "side": -1},
	{"id": "n_robots", "shop": "robots", "short": "북 로봇", "name": "북벽 로봇 공방", "x": 128.0, "need": 1500.0, "side": -1},
]
# 벽에 뚫린 창문. 곤돌라나 부츠로 올라가 E로 들어간다
const WINDOWS := [
	{"id": "matrix", "name": "매트릭스 연구실", "x": 55.0, "y": 22.0},
	{"id": "boots", "name": "부츠 연구실", "x": 125.0, "y": 62.0},
	{"id": "ctrl", "name": "관제실", "x": 215.0, "y": 140.0},
]

# ── 비행 격납고 ──
const JET := [   # 제트팩: 단계마다 [이름, 값, 연료(초)]
	["제트팩", 120000.0, 20.0], ["보조 연료통", 500000.0, 38.0], ["대형 연료통", 2.5e6, 75.0], ["수소 전지", 2.5e7, 150.0],
]
const SHIP := [
	{"name": "비행선", "cost": 4.0e6, "note": "K로 부르고 E로 탄다. 지붕을 넘어 건너편 벽으로도 간다"},
	{"name": "세척 붐", "cost": 1.0e7, "note": "벽 옆에서 왼쪽 버튼을 누르고 날면 높이 10 m 띠를 닦는다"},
	{"name": "쌍발 엔진", "cost": 2.5e7, "note": "비행선 속도 1.8배, 상승도 빨라진다"},
	{"name": "대형 세척 붐", "cost": 6.0e7, "note": "한 번에 닦는 띠가 높이 10 m → 20 m"},
]
const SHIP_HOME := Vector3(320.0, 0.6, 127.0)   # 격납고 옆 계류장
const SHIP_R := 6.5           # 기구가 벽에 닿지 않는 거리
const SHIP_REACH := 26.0      # 붐이 닿는 거리(유리에서 비행선까지)

# 하루: 시간대마다 하나씩 좋은 점이 있다
const DAY_HOUR := 36.0         # 낮 한 시간이 실제 몇 초인가. 밤은 1.5배 빨리 간다
const PHASES := [
	{"name": "아침", "note": "이슬이 맺혀 닦는 폭 +10%"},
	{"name": "낮", "note": "태양열로 용해로 속도 +30%"},
	{"name": "저녁", "note": "노을빛에 황금 얼룩이 두 배 자주 보인다"},
	{"name": "밤", "note": "야간 수당: 손으로 닦은 값 +25%, 로봇 속도 +30%"},
]
# ── 저장되는 상태 ──
var tod := 8.0               # 게임 속 시각(0~24시)
var money := 0.0
var earned := 0.0
var cleaned := 0.0           # 내가 닦은 누적 면적(자동 포함)
var hand_cleaned := 0.0      # 손으로 닦은 누적 면적(건물 개방 기준)
var carried := 0.0           # 통에 든, 아직 정산 안 한 면적
var carried_v := 0.0         # 같은 모래의 값(높이·콤보·러시 배율을 곱한 면적)
var jet_lv := 0              # 제트팩 단계(0 없음)
var fuel := 1.0              # 남은 연료 비율(나만, 저장하지 않는다)
var ship_lv := 0             # 비행선 단계(0 없음)
var ship_pos := SHIP_HOME    # 내 비행선 선실 바닥
var ship_yaw := PI * 0.5
var flying := 0.0            # 던져서 날아가는 캡슐에 든 면적
var flying_v := 0.0
var cart_lv := 0
var has_caps := false
var has_glide := false
var furn := 0                # 용해로 단계
var kiln := false
var stock := 0.0             # 용해로에 쌓인 모래
var medals := 0
var perks := {"r": 0, "combo": 0, "gold": 0, "rush": 0, "pay": 0, "l": 0}
var found: Array = []        # 찾은 분실물 번호
var contracts_done := 0
var cart_pos := Vector2(70.0, 113.0)
var cart_yaw := 0.0
var tool := 0
var has_gondola := false
var cable := 0
var winch := 0
var has_boots := false
var ctrl_visited := false
var robots: Array = [0, 0, 0, 0, 0, 0, 0]
var mx := {"c": 0, "w": 0, "s": 0, "l": 0, "e": 0}   # 갈래별 넣은 기금
var front_0 := BASE_COLS      # 로봇 본대가 출발한 열
var front_n := 0             # 본대가 끝낸 열 수(front_0부터 이어진다)
var turret_n := 0            # 가진 포탑 수
var turrets: Array = []      # 세워 둔 포탑 [{x, z}]
var press := 0               # 수압 단계
var has_wave := false
var flag := {}               # 작업 깃발 {x, y, side}. 비어 있으면 작업조가 사람을 따라다닌다
var shift := 0               # 새 교대+ 횟수
var hats := 1                # 산 모자(비트)
var brew := 0                # 양조 단계
var stations: Array = [8]    # 열차로 가 본 구역(서쪽부터 0~16)
var rail_pass := false
var mega_lv: Array = [0, 0, 0, 0]
var mega_cd: Array = [0.0, 0.0, 0.0, 0.0]   # 남은 재장전 시간(저장하지 않는다)
var zones: Array = []        # 다 닦은 구역 번호
var cats: Array = []         # 만난 고양이 번호
var cat_home := 0            # 쉼터 단계
var cat_t := 0.0             # 골골송 남은 시간(나만)
var cdone := PackedByteArray()   # 초대형 장비가 통째로 닦은 열(본대 구간 바깥)
var cdone_n := 0
var panel_n := PackedByteArray()   # 판마다 끝난 섹터 수(0~100)
var zone_n := PackedInt32Array()   # 구역마다 끝난 섹터 수(0~50000)
var tot_n := 0                     # 끝난 섹터 수 합
var _zb := {}                      # 구역 보너스 합
var _counting := false
var keg_n := 0               # 내 카트에 실은 케그
var keg_v := 0.0             # 그 케그들의 기본 판매가 합
var col_prog := 0.0          # 현재 열에서 로봇이 닦은 면적
var hand := {}               # 전선보다 앞에서 끝낸 섹터 k → true
var partial := {}            # 닦는 중인 섹터 k → PackedByteArray(1600)
var partial_n := {}          # k → 닦인 칸 수
var hand_n := {}             # k → 그중 사람이 닦은 칸 수(섹터 보너스 몫)
var gondola_x := 20.0
var gondola_y := 0.0
var gondola_side := 1        # 1 남쪽 벽, -1 북쪽 벽
var truck_x := 12.0
var truck_side := 1
var secs_done := 0
var _hubs_seen := {}
var play_sec := 0.0
var won := false

# ── 설정(진행 저장과 따로 보관) ──
var cursor_mode := true      # 커서로 조준하고 방향키·오른쪽 버튼으로 시점을 돌린다(원격 접속에서도 됨)
var quality := 1             # 1 높음, 0 가볍게
var fov := 72.0
var sound_on := true
var music_on := true
var vol_music := 0.7
var vol_fx := 1.0
var nick := ""
var suit := 0
var last_ip := ""
var hat := 0                 # 지금 쓴 모자
var pal := -1                # 데리고 다니는 고양이(-1 없음)
var slot := 0                # 마지막에 연 저장 칸
# 화면·소리·조작 설정(settings.gd의 창에서 바꾼다)
var opt := {"window": 0, "scale": 1.0, "vsync": true, "fps": 0, "ui": 1.0, "shake": true, "sens": 1.0, "pad_sens": 1.0, "inv_y": false, "pad_inv": false, "rumble": true, "master": 1.0, "mute_bg": false, "hold": true, "cut": true, "compass": true}

func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("ui", "cursor_mode", cursor_mode)
	c.set_value("ui", "quality", quality)
	c.set_value("ui", "fov", fov)
	c.set_value("ui", "sound", sound_on)
	c.set_value("ui", "music", music_on)
	c.set_value("ui", "vol_music", vol_music)
	c.set_value("ui", "vol_fx", vol_fx)
	c.set_value("me", "nick", nick)
	c.set_value("me", "suit", suit)
	c.set_value("me", "hat", hat)
	c.set_value("me", "last_ip", last_ip)
	c.set_value("me", "pal", pal)
	c.set_value("me", "horn", horn)
	c.set_value("me", "my_radio", my_radio)
	c.set_value("me", "my_ch", my_ch)
	c.set_value("ui", "vol_radio", vol_radio)
	c.set_value("me", "slot", slot)
	for k in opt:
		c.set_value("opt", k, opt[k])
	Keys.store(c)
	c.save("user://settings.cfg")

func load_settings() -> void:
	var c := ConfigFile.new()
	if not OS.get_cmdline_user_args().has("--fresh") and c.load("user://settings.cfg") == OK:
		cursor_mode = bool(c.get_value("ui", "cursor_mode", true))
		quality = int(c.get_value("ui", "quality", 1))
		fov = clampf(float(c.get_value("ui", "fov", 72.0)), 50.0, 95.0)
		sound_on = bool(c.get_value("ui", "sound", true))
		music_on = bool(c.get_value("ui", "music", true))
		vol_music = clampf(float(c.get_value("ui", "vol_music", 0.7)), 0.0, 1.0)
		vol_fx = clampf(float(c.get_value("ui", "vol_fx", 1.0)), 0.0, 1.0)
		nick = str(c.get_value("me", "nick", "")).left(12)
		suit = clampi(int(c.get_value("me", "suit", 0)), 0, 3)
		hat = clampi(int(c.get_value("me", "hat", 0)), 0, HATS.size() - 1)
		last_ip = str(c.get_value("me", "last_ip", ""))
		pal = clampi(int(c.get_value("me", "pal", -1)), -1, CATS.size() - 1)
		slot = clampi(int(c.get_value("me", "slot", 0)), 0, 2)
		horn = clampi(int(c.get_value("me", "horn", 0)), 0, HORNS.size() - 1)
		my_radio = bool(c.get_value("me", "my_radio", false))
		my_ch = maxi(0, int(c.get_value("me", "my_ch", 0)))
		vol_radio = clampf(float(c.get_value("ui", "vol_radio", 0.8)), 0.0, 1.0)
		for k in opt:
			var v = c.get_value("opt", k, opt[k])
			if typeof(v) == typeof(opt[k]) or (typeof(v) in [TYPE_INT, TYPE_FLOAT] and typeof(opt[k]) in [TYPE_INT, TYPE_FLOAT]):
				opt[k] = v
		Keys.restore(c)

# ── 파생 값 ──
var rate_ema := 0.0
var income_ema := 0.0        # 초당 수입
var _frame_m2 := 0.0
var _earned_prev := 0.0
# 손맛 배율(저장하지 않는다)
var combo := 1.0
var _combo_idle := 0.0
var rush := 0.0              # 남은 러시 시간
var storm := 0.0             # 남은 모래폭풍 시간
var caps_cd := 0.0
var wave_cd := 0.0
var crew_rate := 0.0         # 작업조가 실제로 닦는 속도
var turret_rate := 0.0
var drunk := 0               # 취한 단계(나만)
var drunk_t := 0.0           # 한 단계가 깰 때까지
var food := 0                # 먹은 음식(나만)
var food_t := 0.0
var _sold := {}              # 휴게소별로 방금 판 양. 많이 팔면 값이 내려갔다가 돌아온다
var team := false            # 15 m 안에서 동료가 함께 닦고 있다
var furn_flow := 0.0         # 지금 굽는 속도

func _ready() -> void:
	_no_waste()
	load_settings()
	_clear_glass()
	load_game()

# ── 하루 ──
func phase() -> int:
	if tod >= 5.5 and tod < 10.0:
		return 0
	if tod >= 10.0 and tod < 16.5:
		return 1
	if tod >= 16.5 and tod < 19.5:
		return 2
	return 3

func _advance_day(dt: float) -> void:
	tod = fposmod(tod + dt / DAY_HOUR * (1.5 if phase() == 3 else 1.0), 24.0)

# ── 경제 계산 ──
func mx_level(id: String) -> int:
	var f: float = mx[id]
	var l := 0
	var acc := 0.0
	while l < 4 and f >= acc + MX_COST[l]:
		acc += MX_COST[l]
		l += 1
	return l

func mx_need(id: String) -> float:   # 다음 칸까지 남은 기금. 다 열렸으면 0
	var f: float = mx[id]
	var acc := 0.0
	for l in 4:
		if f < acc + MX_COST[l]:
			return acc + MX_COST[l] - f
		acc += MX_COST[l]
	return 0.0

func brush_r() -> float:
	var l := mx_level("w")
	return TOOLS[tool]["r"] * (1.0 + 0.1 * mini(3, l)) * (1.2 if l >= 4 else 1.0) * (1.0 + 0.08 * perks["r"]) * (1.25 if rush > 0.0 else 1.0) * (1.1 if phase() == 0 else 1.0) * (1.0 + zb("brush"))

func cap() -> float:
	return TOOLS[tool]["cap"] * pow(1.3, mini(3, mx_level("c"))) * (1.5 if cart_lv >= 2 else 1.0) * (1.2 if hat_on(1) else 1.0) * (1.5 if food == 3 else 1.0)

func auto_settle() -> bool:
	return mx_level("c") >= 4

func speed_mult() -> float:
	var l := mx_level("s")
	return (1.0 + 0.1 * mini(3, l)) * (1.25 if l >= 4 else 1.0) * (1.25 if food == 1 else 1.0) * (1.0 + zb("speed"))

func hat_on(i: int) -> bool:   # 이 모자를 갖고 있고 쓰고 있다
	return hat == i and hats & (1 << i) != 0

func winch_mult() -> float:
	return pow(1.5, winch) * speed_mult()

func pay() -> float:
	var l := mx_level("e")
	return 1.5 * (1.0 + 0.5 * shift) * (1.0 + 0.1 * mini(3, l)) * (1.25 if l >= 4 else 1.0) * (1.0 + 0.1 * perks["pay"]) * (1.0 + FIND_PAY * found.size()) * (1.0 + zb("pay"))

# 높은 유리일수록 값이 비싸다: 200 m마다 +100%
func height_mult(y: float) -> float:
	return 1.0 + max(0.0, y) / 200.0

func combo_max() -> float:
	return 2.0 + 0.5 * perks["combo"]

func hand_mult(y: float, side := 1) -> float:
	return height_mult(y) * (NORTH_PAY if side < 0 else 1.0) * combo * (3.0 if rush > 0.0 else 1.0) * (2.0 if storm > 0.0 else 1.0) * (1.25 if phase() == 3 else 1.0) * (1.2 if team else 1.0) * (1.0 + DRUNK_PAY * drunk) * (1.15 if hat_on(6) else 1.0) * (1.0 + cat_bonus()) * (1.1 if cat_t > 0.0 else 1.0)

func keep_combo(dt: float, wiping: bool, hold := false) -> void:
	if wiping:
		_combo_idle = 0.0
		combo = min(combo_max(), combo + dt * 0.13)
	elif not hold and food != 2 and cat_t <= 0.0:
		_combo_idle += dt
		if _combo_idle > (5.0 if hat_on(4) else 2.5):
			combo = max(1.0, combo - dt * 0.35)

func start_rush() -> void:
	rush = 12.0 + 5.0 * perks["rush"]

# ── 유리 공방 ──
func furn_rate() -> float:
	return FURN_RATE * pow(FURN_RATE_G, furn - 1) if furn > 0 else 0.0

func furn_speed() -> float:   # 지금 실제로 굽는 속도
	return furn_rate() * (1.3 if phase() == 1 else 1.0)

func furn_cost() -> float:
	return ceil(FURN_COST * pow(FURN_COST_G, furn))

func furn_cap() -> float:
	return furn_rate() * 240.0

func glass_mult() -> float:   # 모래로 팔 때 대비 유리 값
	return 5.0 if kiln else 2.5

func _to_furnace(v: float) -> void:
	if furn > 0 and not Net.client:
		stock = min(furn_cap(), stock + v)

func gain(m: float) -> void:
	if Net.client:   # 돈은 방장이 계산한다
		return
	if not is_finite(m):   # 무한대나 NaN이 한 번 섞이면 저장까지 망가진다
		return
	money += m
	earned += m

# ── 특성 ──
func perk_cost(p: Dictionary) -> int:
	return int(p["cost"]) + int(perks[p["id"]])

func buy_perk(p: Dictionary) -> void:
	var c := perk_cost(p)
	if medals >= c and perks[p["id"]] < p["max"]:
		medals -= c
		perks[p["id"]] += 1

func contract_reward() -> float:
	return ceil(40.0 + income_ema * 50.0 + earned * 0.015)

# ── 다음 목표: 가장 싼 살 것 하나와 다음에 문 여는 건물 ──
func next_goals() -> Array:
	var c: Array = []
	if tool < TOOLS.size() - 1:
		c.append([TOOLS[tool + 1]["name"], TOOLS[tool + 1]["cost"]])
	if hub_open("garage"):
		if not has_gondola:
			c.append(["곤돌라", GONDOLA_COST])
		elif cable < CABLE.size() - 1:
			c.append(["케이블 %d m" % int(CABLE[cable + 1]), CABLE_COST[cable]])
		if cart_lv < CART.size():
			c.append([CART[cart_lv]["name"], CART[cart_lv]["cost"]])
		if not has_caps:
			c.append(["정산 캡슐", CAPS_COST])
		if not has_glide:
			c.append(["활공 날개", GLIDE_COST])
	if hub_open("glass") and furn < 2:
		c.append(["용해로 Lv.%d" % (furn + 1), furn_cost()])
	if hub_open("robots") and robots[0] == 0:
		c.append([ROBOTS[0]["name"], ROBOTS[0]["cost"]])
	if hub_open("garage") and turret_n < 2:
		c.append(["살수 포탑", turret_cost()])
	if hub_open("hangar"):
		if jet_lv < JET.size():
			c.append([JET[jet_lv][0], JET[jet_lv][1]])
		if ship_lv < SHIP.size():
			c.append([SHIP[ship_lv]["name"], SHIP[ship_lv]["cost"]])
	if tool >= 2 and not has_wave:
		c.append(["물결포", WAVE_COST])
	if cable >= 2 and not has_boots:
		c.append(["흡착 부츠", BOOTS_COST])
	if mega_open():
		for i in MEGA.size():
			if mega_lv[i] == 0:
				c.append([MEGA[i]["name"] + "(Tab 지도)", mega_cost(i)])
				break
	c.sort_custom(func(a, b): return a[1] < b[1])
	var out: Array = []
	if not c.is_empty():
		out.append({"name": c[0][0], "have": money, "need": c[0][1], "unit": "리얄"})
	for h in HUBS:
		if hand_cleaned < h["need"]:
			out.append({"name": h["name"] + " 개점", "have": hand_cleaned, "need": h["need"], "unit": "m²"})
			break
	if out.size() < 2 and hand_cleaned < MEGA_NEED:
		out.append({"name": "초대형 장비 개통", "have": hand_cleaned, "need": MEGA_NEED, "unit": "m²"})
	return out

func turret_cost() -> float:
	return ceil(TURRET_COST * pow(TURRET_COST_G, turret_n))

func turret_each() -> float:
	return TURRET_RATE * pow(1.6, press)

func turret_top() -> float:
	return 14.0 + 4.0 * press

func press_cost() -> float:
	return ceil(PRESS_COST * pow(PRESS_COST_G, press))

# ── 도시 상점 ──
func beer_cost() -> float:
	return ceil(12.0 + income_ema * 12.0)

func soup_cost() -> float:
	return ceil(8.0 + income_ema * 5.0)

func food_cost() -> float:
	return ceil(20.0 + income_ema * 10.0)

func st_x(k: int) -> float:       # 역의 x
	return BASE_ST_X if k == BASE_ST else gate_x(clampi(k, 0, GATE_N - 1)) - 16.0

func st_name(k: int) -> String:
	return "기지 앞 역" if k == BASE_ST else "%d km역" % k

func fare(k: int, from: int) -> float:
	return 0.0 if rail_pass else ceil(FARE_0 + FARE_KM * absf(st_x(k) - st_x(from)) / 1000.0)

# ── 초대형 장비 ──
func mega_open() -> bool:
	return hand_cleaned >= MEGA_NEED

func mega_cost(i: int) -> float:
	return MEGA[i]["cost"] * pow(MEGA_G, mega_lv[i])

func mega_len(i: int, lv := -1) -> float:   # 한 번에 닦는 길이(m), 10 m 단위
	var l: int = mega_lv[i] if lv < 0 else lv
	return snappedf(MEGA[i]["len"] * pow(1.5, maxi(0, l - 1)), 10.0)

func mega_wait(i: int) -> float:
	return MEGA[i]["cd"] * pow(0.95, maxi(0, mega_lv[i] - 1)) / (1.0 + zb("mega"))

func mega_cols(i: int, xi: int) -> Vector2i:   # 가운데 열(서쪽부터) → 닦을 범위
	var n := mini(WCOLS, int(mega_len(i) / SEC))
	var a := clampi(xi - n / 2, 0, WCOLS - n)
	return Vector2i(a, a + n)

# ── 고양이 ──
func cat_bonus() -> float:
	return cats.size() * CAT_PAY[cat_home]

func keg_cap() -> int:
	return KEG_CAP[cart_lv]

func stand_price(gate: int, i: int) -> float:   # 휴게소가 케그 값에 곱해 주는 배율
	var wave_v := sin(tod / 24.0 * TAU * 2.0 + gate * 1.7 + i * 2.3) * 0.18
	return STANDS[i]["m"] * (1.0 + wave_v) * (1.3 if phase() == 3 else 1.0) * (1.0 - minf(0.55, _sold.get(gate * 4 + i, 0.0)))

func sell_kegs(gate: int, i: int) -> float:
	if keg_n < 1:
		return 0.0
	var v: float = floor(keg_v * stand_price(gate, i))
	_sold[gate * 4 + i] = _sold.get(gate * 4 + i, 0.0) + 0.04 * keg_n
	keg_n = 0
	keg_v = 0.0
	if Net.client:
		Net.cash(v)
	else:
		gain(v)
	return v

# 방장이 돈을 치른 뒤, 주문한 사람에게만 생기는 일
func grant(kind: String, i: int) -> void:
	match kind:
		"beer":
			drunk = mini(DRUNK_MAX, drunk + 1)
			drunk_t = DRUNK_SEC * (2.0 if hat_on(2) else 1.0)
			sound.emit("glug")
			toast.emit(["", "첫 잔. 손이 가벼워졌습니다", "두 잔. 유리가 조금 휘어 보입니다", "세 잔. 벽이 두 장으로… 원래 두 장이었습니다", "네 잔. 170 km가 짧게 느껴집니다", "만취. 유리가 나를 닦습니다"][drunk] + " (손값 +%d%%)" % int(DRUNK_PAY * 100.0 * drunk), true)
		"soup":
			drunk = 0
			drunk_t = 0.0
			toast.emit("해장국 한 그릇. 술이 깼습니다", false)
		"food":
			food = clampi(i, 1, FOODS.size() - 1)
			food_t = FOOD_SEC
			sound.emit("pop")
			toast.emit("%s: 3분 동안 %s" % [FOODS[food]["name"], FOODS[food]["note"]], false)
		"keg":
			if keg_n >= keg_cap():   # 응답이 오기 전에 더 눌렀다: 값을 돌려받는다
				if Net.client:
					Net.cash(BREW[brew][1])
				else:
					money += BREW[brew][1]
				return
			keg_n += 1
			keg_v += BREW[brew][2]
			sound.emit("thud")
		"hat":
			hat = i
			save_settings()
		"train":
			rode.emit(i)
		"horn":
			horn = clampi(i, 0, HORNS.size() - 1)
			save_settings()
			sound.emit("honk%d" % horn)
		"fig":
			got_fig.emit(i % 100, i >= 100)
		"wish":
			wished.emit(i)

func _personal(dt: float) -> void:   # 취기, 음식, 휴게소 시세
	fw_t = maxf(0.0, fw_t - dt)
	if drunk > 0:
		drunk_t -= dt
		if drunk_t <= 0.0:
			drunk -= 1
			drunk_t = DRUNK_SEC * (2.0 if hat_on(2) else 1.0)
			if drunk == 0:
				toast.emit("술이 깼습니다", false)
	if food > 0:
		food_t -= dt
		if food_t <= 0.0:
			food = 0
	for k in _sold.keys():
		_sold[k] -= dt * 0.008
		if _sold[k] <= 0.0:
			_sold.erase(k)

func sector_bonus() -> float:
	return SEC_AREA * pay() * 0.15 * (2.0 if mx_level("e") >= 4 else 1.0)

func robot_mult(n: int) -> float:
	var m := 1.0
	for k in ROBOT_MILES:
		if n >= k:
			m *= 2.0
	return m

func robot_cost(i: int) -> float:
	return ceil(ROBOTS[i]["cost"] * pow(ROBOT_GROWTH, robots[i]))

func auto_mult() -> float:
	var l := mx_level("l")
	return (1.0 + 0.2 * mini(3, l)) * (1.5 if l >= 4 else 1.0) * (1.0 + 0.25 * perks["l"]) * (1.0 + zb("robot"))

func add_mega(m2: float) -> float:   # 초대형 장비가 닦은 면적(방장만). 번 돈을 돌려준다
	cleaned += m2
	_frame_m2 += m2
	var v := m2 * pay() * MEGA_PAY
	gain(v)
	_to_furnace(m2 * MEGA_PAY)
	return v

func robot_each(i: int) -> float:
	return ROBOTS[i]["rate"] * robot_mult(robots[i]) * auto_mult()

func robot_weather() -> float:   # 폭풍이면 절반, 밤이면 +30%
	return (0.5 if storm > 0.0 else 1.0) * (1.3 if phase() == 3 else 1.0)

func auto_rate() -> float:
	var r := 0.0
	for i in ROBOTS.size():
		r += robots[i] * robot_each(i)
	return r

func hub_open(id: String) -> bool:
	for h in HUBS:
		if h["id"] == id:
			return hand_cleaned >= h["need"]
	return false

func jet_sec() -> float:      # 가득 채웠을 때 떠 있는 시간
	return JET[jet_lv - 1][2] if jet_lv > 0 else 1.0

func boom_h() -> float:       # 세척 붐이 닦는 높이의 절반
	return 10.0 if ship_lv >= 4 else 5.0

# 비행선이 있을 수 있는 자리로 맞춘다: 두 벽과 그 사이 도시는 지붕(500 m) 위로만 넘는다
func ship_fit(p: Vector3, old: Vector3) -> Vector3:
	p.x = clampf(p.x, X0 - 260.0, X1 + 260.0)
	p.y = clampf(p.y, 0.6, 620.0)
	p.z = clampf(p.z, -(FACE_Z + 170.0), FACE_Z + 170.0)
	var roof := WALL_H + 4.0
	if end_dist(p.x) > -18.0 and absf(p.z) < FACE_Z + SHIP_R and p.y < roof:
		if old.y >= roof - 0.01:
			p.y = roof
		elif absf(old.z) >= FACE_Z + SHIP_R - 0.01:
			p.z = signf(old.z) * (FACE_Z + SHIP_R)
		else:
			p.x = X0 - 18.0 if p.x < 0.0 else X1 + 18.0
	for h in HUBS:   # 지상 건물은 위로 넘는다
		if h.get("side", 1) * p.z > 0.0 and absf(p.x - h["x"]) < 15.0 and absf(absf(p.z) - FACE_Z - 30.0) < 12.0:
			p.y = maxf(p.y, 13.0)
	return p

func max_height() -> float:
	return CABLE[cable]

# ── 진행도 ──
func sec_key(x: float, y: float, side := 1) -> int:
	return col_of(x, side) * SROWS + clampi(int(floor(y / SEC)), 0, SROWS - 1)

func col_of(x: float, side: int) -> int:   # 벽 끝 바깥이면 끝 열로 친다
	var i := clampi(int(floor((x - X0) / SEC)), 0, WCOLS - 1)
	return i if side > 0 else COLS - 1 - i

func col_x(c: int) -> float:      # 열의 서쪽 끝 x
	return X0 + (c if c < WCOLS else COLS - 1 - c) * SEC

func col_side(c: int) -> int:
	return 1 if c < WCOLS else -1

func gate_at(x: float) -> int:    # 가장 가까운 통로의 번호
	return clampi(roundi((x - GATE_X) / GATE_EVERY), 0, GATE_N - 1)

func km(x: float) -> float:       # 서쪽 끝에서 몇 km인가
	return (x - X0) / 1000.0

func end_dist(x: float) -> float:  # 가까운 벽 끝에서 안쪽으로 들어온 거리. 0보다 작으면 벽 바깥이다
	return minf(x - X0, X1 - x)

func gate_x(i: int) -> float:
	return GATE_X + GATE_EVERY * i

func is_gate(k: int) -> bool:
	return k % SROWS == 0 and posmod(roundi(col_x(k / SROWS) + 5.0 - GATE_X), 1000) == 0

# ── 판과 구역 집계 ──
func _clear_glass() -> void:
	hand.clear(); partial.clear(); partial_n.clear(); hand_n.clear()
	cdone.resize(COLS); cdone.fill(0); cdone_n = 0
	zones = []
	recount()

func recount() -> void:   # 섹터를 처음부터 다시 센다(불러온 뒤, 전선이 한꺼번에 뛴 뒤)
	panel_n.resize(PANELS); panel_n.fill(0)
	zone_n.resize(ZN); zone_n.fill(0)
	tot_n = 0
	_counting = true
	_add_gates()
	for k in hand.keys():
		if in_front(k / SROWS):
			hand.erase(k)
		else:
			_tally(k / SROWS, k % SROWS)
	for c in COLS:
		if in_front(c):
			var q := _west(c)
			for i in 5:
				panel_n[q * 5 + i] += 10
			zone_n[q / 100] += SROWS
			tot_n += SROWS
	_counting = false
	zones = []
	for z in ZN:
		if zone_n[z] >= ZONE_SECS:
			zones.append(z)
	_sum_zones()

func _west(c: int) -> int:    # 열 → 벽*1700 + 서쪽부터 100 m 번호
	return c / 10 if c < WCOLS else 1700 + (COLS - 1 - c) / 10

func _tally(c: int, row: int) -> int:   # 섹터 하나가 끝났다. 그 판의 번호를 돌려준다
	var q := _west(c)
	var p := q * 5 + row / 10
	panel_n[p] += 1
	zone_n[q / 100] += 1
	tot_n += 1
	if zone_n[q / 100] == ZONE_SECS and not _counting:
		_zone_full(q / 100)
	return p

func _zone_full(z: int) -> void:
	if zones.has(z):
		return
	zones.append(z)
	_sum_zones()
	zone_done.emit(z)
	if not Net.client:
		medals += 2
		var kd: Array = ZONE_KIND[ZONES[z][1]]
		Net.say("구역 완료: %s %s! %s +%d%%가 두 벽 전체에 걸립니다. 훈장 +2" % ["남벽" if z < 17 else "북벽", ZONES[z][0], kd[0], int(round(kd[1] * 100.0))], true, "rush")

func _sum_zones() -> void:
	_zb = {}
	for z in zones:
		var k: String = ZONES[z][1]
		_zb[k] = _zb.get(k, 0.0) + ZONE_KIND[k][1]

func zb(kind: String) -> float:
	return _zb.get(kind, 0.0)

func zone_of(x: float, side: int) -> int:
	return clampi(int((x - X0) / 10000.0), 0, 16) + (0 if side > 0 else 17)

func panel_of(x: float, y: float, side: int) -> int:
	return (clampi(int((x - X0) / 100.0), 0, 1699) + (0 if side > 0 else 1700)) * 5 + clampi(int(y / 100.0), 0, 4)

func partial_in(z: int) -> float:   # 구역에서 닦는 중인 섹터들의 면적
	var a := 0.0
	for k in partial_n:
		if _west(k / SROWS) / 100 == z:
			a += partial_n[k] * CELL_AREA
	return a

# 열 하나를 통째로 닦는다(초대형 장비). 새로 닦인 면적을 돌려준다
func wash_col(c: int) -> float:
	if in_front(c):
		return 0.0
	var a := _col_dirty(c)
	if c == (front_0 + front_n) % COLS:
		a = maxf(0.0, a - col_prog)
	for row in SROWS:
		var k := c * SROWS + row
		if not hand.has(k):
			_tally(c, row)
		hand.erase(k)
		hand_n.erase(k)
		partial.erase(k)
		partial_n.erase(k)
	cdone[c] = 1
	cdone_n += 1
	column_passed.emit(c)
	return a

# 통로 자리는 유리가 없으니 처음부터 닦인 칸으로 친다(목표와 진행도에서는 뺀다)
func _add_gates() -> void:
	for i in GATE_N:
		for sd in [1, -1]:
			var k := sec_key(gate_x(i), 5.0, sd)
			partial.erase(k)
			partial_n.erase(k)
			if not in_front(k / SROWS) and not hand.has(k):
				hand[k] = true

# 땅에서 (x, z)에 반지름 r인 것이 설 수 있는가: 벽 바깥, 양쪽 끝, 도시 거리, 통로
func free_at(x: float, z: float, r: float) -> bool:
	var a := absf(z)
	if a >= FACE_Z + r or x < X0 - 1.7 - r or x > X1 + 1.7 + r:
		return true
	var g := absf(x - gate_x(gate_at(x)))
	return a <= STREET_Z - r or (g <= 5.0 - r) or (a < IN_Z and g <= 8.0 - r)

func in_front(c: int) -> bool:    # 통째로 닦인 열인가(본대가 지나갔거나 초대형 장비가 닦았다)
	return posmod(c - front_0, COLS) < front_n or cdone[c] != 0

func is_clean(k: int) -> bool:
	return in_front(k / SROWS) or hand.has(k)

func area_done() -> float:
	var a := tot_n * SEC_AREA + (col_prog if front_n < COLS and cdone[(front_0 + front_n) % COLS] == 0 else 0.0) - GATE_AREA
	for k in partial_n:
		a += partial_n[k] * CELL_AREA
	return clampf(a, 0.0, GOAL)

func front_at() -> Array:         # 본대가 지금 있는 곳 [x, 벽]
	var c := (front_0 + mini(front_n, COLS - 1)) % COLS
	var f := clampf(col_prog / COL_AREA, 0.0, 1.0) * SEC
	return [col_x(c) + (f if c < WCOLS else SEC - f), col_side(c)]

# 본대가 닦은 구간을 벽별 x 범위로: [남쪽 벽, 남쪽 벽(한 바퀴 돌아온 몫), 북쪽 벽]
func front_ranges() -> Array:
	var f := clampf(col_prog / COL_AREA, 0.0, 1.0)
	var e := front_0 + front_n + f
	var a := Vector2(X0 + front_0 * SEC, X0 + minf(e, WCOLS) * SEC)
	var n := Vector2.ZERO
	if e > WCOLS:
		n = Vector2(X0 + (COLS - minf(e, COLS)) * SEC, X1)
	var b := Vector2.ZERO
	if e > COLS:
		b = Vector2(X0, X0 + (e - COLS) * SEC)
	return [a, b, n]

func side_done(side: int) -> float:   # 벽 하나의 진행도 0~1
	var a := -GATE_AREA * 0.5
	for z in range(0, 17) if side > 0 else range(17, 34):
		a += zone_n[z] * SEC_AREA
	for k in partial_n:
		if (k / SROWS < WCOLS) == (side > 0):
			a += partial_n[k] * CELL_AREA
	return clampf(a / (GOAL * 0.5), 0.0, 1.0)

func zone_area(z: int) -> float:      # 구역에서 닦인 넓이
	return zone_n[z] * SEC_AREA - 1000.0 + partial_in(z)

func panel_k(p: int, part := 0.0) -> float:   # 판의 진행도 0~1. part = 닦는 중인 면적. 통로 칸은 유리가 없으니 뺀다
	var g: int = 1 if p % 5 == 0 and (p / 5) % 10 == 2 else 0
	return clampf(((panel_n[p] - g) * SEC_AREA + part) / ((100 - g) * SEC_AREA), 0.0, 1.0)

# 열 c에서 아직 안 닦인 면적
func _col_dirty(c: int) -> float:
	var a := COL_AREA
	for r in SROWS:
		var k := c * SROWS + r
		if hand.has(k):
			a -= SEC_AREA
		elif partial_n.has(k):
			a -= partial_n[k] * CELL_AREA
	return a

signal column_passed(c: int)

const START := Vector3(-4.0, 0.1, 107.5)   # 새 작업자가 처음 서는 자리
var idle := false               # 시작 화면이 떠 있다: 하루만 흐른다

func _process(dt: float) -> void:
	_advance_day(dt)
	if idle:
		return
	play_sec += dt
	rush = max(0.0, rush - dt)
	storm = max(0.0, storm - dt)
	caps_cd = max(0.0, caps_cd - dt)
	cat_t = maxf(0.0, cat_t - dt)
	for i in MEGA.size():
		mega_cd[i] = maxf(0.0, mega_cd[i] - dt)
	wave_cd = max(0.0, wave_cd - dt)
	_personal(dt)
	team = Net.active and Net.teamwork()
	for h in HUBS:
		if not _hubs_seen.has(h["id"]) and hand_cleaned >= h["need"]:
			_hubs_seen[h["id"]] = true
			if play_sec > 1.0:
				hub_opened.emit(h)
	if Net.client:   # 나머지는 방장이 계산해 보내 준다
		_frame_m2 = 0.0
		return
	# 로봇 본대: 작업조(robots.gd가 유리 위에서 실제로 움직이며 닦는다)가 맡고 남은 몫을 먼 곳에서 열 단위로 닦는다
	var rate := maxf(0.0, auto_rate() * robot_weather() - crew_rate)
	if rate > 0.0 and area_done() < GOAL:
		var budget := rate * dt
		var got := budget
		var guard := 0
		while budget > 0.0 and guard < 4000 and front_n < COLS:
			guard += 1
			var fc := (front_0 + front_n) % COLS
			var need := _col_dirty(fc) - col_prog if cdone[fc] == 0 else 0.0
			if budget >= need:
				budget -= max(need, 0.0)
				_pass_column(fc)
				front_n += 1
				col_prog = 0.0
			else:
				col_prog += budget
				budget = 0.0
		got -= budget
		cleaned += got
		gain(got * pay() * ROBOT_PAY)
		_to_furnace(got * ROBOT_PAY)
		_frame_m2 += got
	# 용해로: 정산한 모래를 유리로 구워 차액을 번다
	furn_flow = 0.0
	if stock > 0.0 and dt > 0.0:
		var use: float = min(stock, furn_speed() * dt)
		stock -= use
		furn_flow = use / dt
		gain(use * pay() * (glass_mult() - 1.0))
	if income_ema == 0.0 and _earned_prev == 0.0:
		_earned_prev = earned
	income_ema += ((earned - _earned_prev) / max(dt, 0.001) - income_ema) * min(1.0, dt * 0.05)
	_earned_prev = earned
	rate_ema += (_frame_m2 / max(dt, 0.001) - rate_ema) * min(1.0, dt * 1.6)
	_frame_m2 = 0.0
	if not won and area_done() >= GOAL - 1.0:
		won = true
		toast.emit("170 km 두 장벽, 전부 닦았습니다. 작업 시간 %s. 감독 사무소에서 새 교대+를 시작할 수 있습니다" % clock(play_sec), true)

func _pass_column(c: int) -> void:
	if cdone[c] != 0:   # 초대형 장비가 이미 닦았다
		cdone[c] = 0
		cdone_n -= 1
		return
	for r in SROWS:
		var k := c * SROWS + r
		if not hand.has(k):
			_tally(c, r)
		hand.erase(k)
		hand_n.erase(k)
		partial.erase(k)
		partial_n.erase(k)
	column_passed.emit(c)

# 손으로 닦은 면적을 반영한다(월드가 호출). y는 닦은 높이
func add_manual(m2: float, y := 0.0, side := 1) -> void:
	if m2 <= 0.0:
		return
	cleaned += m2
	hand_cleaned += m2
	_frame_m2 += m2
	var v := m2 * hand_mult(y, side)
	if auto_settle():
		sell(v)
	else:
		carried += m2
		carried_v += v

# 물결포: 통을 거치지 않고 바로 정산한다. 번 돈을 돌려준다
func add_wave(m2: float, y: float, side: int) -> float:
	if m2 <= 0.0:
		return 0.0
	cleaned += m2
	hand_cleaned += m2
	_frame_m2 += m2
	return sell(m2 * hand_mult(y, side))

# 작업조·포탑이 닦은 면적(방장만)
func add_robot(m2: float, mult: float) -> void:
	cleaned += m2
	_frame_m2 += m2
	gain(m2 * pay() * mult)
	_to_furnace(m2 * mult)

# 트럭에 붓는다. 번 돈을 돌려준다
func settle(amount: float) -> float:
	var t: float = min(carried, amount)
	if t <= 0.0:
		return 0.0
	var v: float = carried_v * t / carried
	carried -= t
	carried_v -= v
	if carried < 1e-6:
		carried = 0.0
		carried_v = 0.0
	return sell(v)

func sell(v: float) -> float:
	if Net.client:
		Net.sell(v)
	else:
		gain(v * pay())
		_to_furnace(v)
	return v * pay()

# 동료와 겹쳐 닦은 만큼을 바로잡는다. diff = 방장이 센 면적 - 내 화면의 면적
func adjust(diff: float) -> void:
	if carried > 0.0:
		var c := maxf(0.0, carried + diff)
		carried_v *= c / carried
		carried = c

# 동료가 닦은 면적(방장만)
func add_remote(m2: float) -> void:
	cleaned += m2
	hand_cleaned += m2
	_frame_m2 += m2

func complete_sector(k: int, by_robot := false) -> void:
	if not hand.has(k):
		var pn := _tally(k / SROWS, k % SROWS)
		if panel_n[pn] == 100:
			var pb := 0.0
			if not by_robot:
				pb = floor(10000.0 * pay() * PANEL_BONUS * height_mult((pn % 5) * 100.0 + 50.0) * (NORTH_PAY if pn >= PANELS / 2 else 1.0))
				gain(pb)
			panel_done.emit(pn, pb)
	hand[k] = true
	partial.erase(k)
	partial_n.erase(k)
	if by_robot:   # 로봇이 마무리해도 사람이 닦은 몫만큼은 보너스를 준다
		var part: float = float(hand_n.get(k, 0)) / SEC_CELLS
		hand_n.erase(k)
		var hb := 0.0
		if part > 0.02:
			hb = sector_bonus() * part * height_mult((k % SROWS) * SEC) * (NORTH_PAY if k / SROWS >= WCOLS else 1.0)
			gain(hb)
		sector_done.emit(k, hb)
		return
	secs_done += 1
	hand_n.erase(k)
	var b := sector_bonus() * height_mult((k % SROWS) * SEC) * (NORTH_PAY if k / SROWS >= WCOLS else 1.0)
	gain(b)
	sector_done.emit(k, b)

# ── 사기: 참가자는 방장에게 주문을 넣고, 방장이 돈을 치른다 ──
func order(kind: String, i := 0) -> void:
	if Net.client:
		Net.order(kind, i)
	else:
		do_order(kind, i, Net.my_name())

func _hand_over(by: int, kind: String, i: int) -> void:
	if by == Net.my_id():
		grant(kind, i)
	else:
		Net.grant(by, kind, i)

func do_order(kind: String, i: int, who: String, by := 1) -> void:
	var what := ""
	match kind:
		"tool":
			if i > tool and i < TOOLS.size() and spend(TOOLS[i]["cost"]):
				tool = i
				what = TOOLS[i]["name"]
		"gondola":
			if hub_open("garage") and not has_gondola and spend(GONDOLA_COST):
				has_gondola = true
				what = "곤돌라"
				upgraded.emit("gondola")
		"cable":
			if has_gondola and cable < CABLE.size() - 1 and spend(CABLE_COST[cable]):
				cable += 1
				what = "케이블 %d m" % int(CABLE[cable])
		"winch":
			if has_gondola and winch < 3 and spend(WINCH_COST[winch]):
				winch += 1
				what = "윈치 모터 Lv.%d" % winch
		"cart":
			if cart_lv < CART.size() and spend(CART[cart_lv]["cost"]):
				cart_lv += 1
				what = CART[cart_lv - 1]["name"]
				if cart_lv == 1:
					upgraded.emit("cart")
		"caps":
			if not has_caps and spend(CAPS_COST):
				has_caps = true
				what = "정산 캡슐"
		"glide":
			if not has_glide and spend(GLIDE_COST):
				has_glide = true
				what = "활공 날개"
		"boots":
			if not has_boots and spend(BOOTS_COST):
				has_boots = true
				what = "흡착 부츠"
		"furn":
			if furn < FURN_MAX and spend(furn_cost()):
				furn += 1
				what = "용해로 Lv.%d" % furn
		"kiln":
			if furn > 0 and not kiln and spend(KILN_COST):
				kiln = true
				what = "공예 유리 가마"
		"perk":
			if i >= 0 and i < PERKS.size():
				var before: int = perks[PERKS[i]["id"]]
				buy_perk(PERKS[i])
				if perks[PERKS[i]["id"]] > before:
					what = "특성 " + PERKS[i]["name"]
		"turret":
			if hub_open("garage") and turret_n < TURRET_MAX and spend(turret_cost()):
				turret_n += 1
				what = "살수 포탑 %d호" % turret_n
		"press":
			if turret_n > 0 and press < PRESS_MAX and spend(press_cost()):
				press += 1
				what = "수압 Lv.%d" % press
		"jet":
			if hub_open("hangar") and jet_lv < JET.size() and spend(JET[jet_lv][1]):
				jet_lv += 1
				fuel = 1.0
				what = JET[jet_lv - 1][0]
		"ship":
			if hub_open("hangar") and ship_lv < SHIP.size() and spend(SHIP[ship_lv]["cost"]):
				ship_lv += 1
				what = SHIP[ship_lv - 1]["name"]
				if ship_lv == 1:
					upgraded.emit("ship")
		"wave":
			if tool >= 2 and not has_wave and spend(WAVE_COST):
				has_wave = true
				what = "물결포"
		"beer":
			if spend(beer_cost()):
				_hand_over(by, "beer", 0)
		"soup":
			if spend(soup_cost()):
				_hand_over(by, "soup", 0)
		"food":
			if i >= 1 and i < FOODS.size() and spend(food_cost()):
				_hand_over(by, "food", i)
		"keg":
			if cart_lv > 0 and spend(BREW[brew][1]):
				_hand_over(by, "keg", 0)
		"brew":
			if brew < BREW.size() - 1 and spend(BREW[brew + 1][3]):
				brew += 1
				what = "양조 설비: %s" % BREW[brew][0]
		"hat":
			if i > 0 and i < HATS.size() and hats & (1 << i) == 0 and spend(HATS[i]["cost"]):
				hats |= 1 << i
				what = HATS[i]["name"]
				_hand_over(by, "hat", i)
		"train":   # i = 도착역 × 1000 + 출발역
			var to := i / 1000
			var from := i % 1000
			if to <= BASE_ST and from <= BASE_ST and to != from and spend(fare(to, from)):
				var zo := clampi(int((st_x(to) - X0) / 10000.0), 0, 16)
				if not stations.has(zo):
					stations.append(zo)
					medals += 1
					Net.say("%s에 처음 도착했습니다. 훈장 +1 (구역 %d/17)" % [st_name(to), stations.size()], true, "find")
				_hand_over(by, "train", to)
		"pass":
			if not rail_pass and spend(PASS_COST):
				rail_pass = true
				what = "철도 정기권"
		"radio":
			if radio_lv < RADIO.size() and waste(RADIO[radio_lv]["cost"]):
				radio_lv += 1
				if ch_n == 0:
					ch_n = 1
					radio_ch = 0
				what = RADIO[radio_lv - 1]["name"]
		"station":
			if radio_lv > 0 and ch_n < Net.world.radio.st.size() and waste(station_cost()):
				ch_n += 1
				radio_ch = ch_n - 1
				what = "주파수 %s" % Net.world.radio.st[ch_n - 1]["name"]
		"tune":   # 광장 라디오: 한 사람이 돌리면 모두에게 바뀐다
			if radio_lv > 0 and i >= -1 and i < ch_n:
				radio_ch = i
		"dancer":
			if dancers < DANCER_MAX and waste(dancer_cost()):
				dancers += 1
				what = "바람 인형"
		"statue":
			if statue < STATUE_H.size() and waste(statue_cost()):
				statue += 1
				Net.say("동상이 %s m가 되었습니다%s" % [num(STATUE_H[statue - 1]), ". 벽보다 높습니다" if STATUE_H[statue - 1] > 500.0 else ""], true, "job")
		"horn":
			if i > 0 and i < HORNS.size() and horns & (1 << i) == 0 and waste(HORNS[i][1]):
				horns |= 1 << i
				what = "경적 '%s'" % HORNS[i][0]
				_hand_over(by, "horn", i)
		"fw":
			if i >= 0 and i < FW.size() and fw_t <= 0.0 and waste(FW[i][1]):
				fw_t = FW[i][3]
				var sd2 := randi() % 1000000
				Net.event("fw", [i, sd2])
				fw_shot.emit(i, sd2)
				what = FW[i][0]
		"gacha":
			if waste(gacha_cost()):
				pulls += 1
				var tot := 0
				for q in FIGS:
					tot += q[1]
				var rr := randi() % tot
				var fi := 0
				while rr >= FIGS[fi][1]:
					rr -= FIGS[fi][1]
					fi += 1
				figs[fi] += 1
				_hand_over(by, "fig", fi + (100 if figs[fi] == 1 else 0))
				if figs[fi] == 1 and fig_kinds() == FIGS.size():
					medals += 3
					Net.say("모형 %d종을 다 모았습니다. 훈장 +3" % FIGS.size(), true, "find")
		"wish":
			if waste(wish_cost()):
				wishes += 1
				_hand_over(by, "wish", wishes)
		"mega":
			if i >= 0 and i < MEGA.size() and mega_open() and mega_lv[i] < MEGA_MAX and spend(mega_cost(i)):
				mega_lv[i] += 1
				what = "%s%s" % [MEGA[i]["name"], " %d단계" % mega_lv[i] if mega_lv[i] > 1 else ""]
		"fire":   # i = 장비 + 10 × (북벽이면 1) + 100 × 가운데 열
			var dev := i % 10
			var sd := -1 if (i / 10) % 10 == 1 else 1
			if dev < MEGA.size() and mega_lv[dev] > 0 and mega_cd[dev] <= 0.0:
				mega_cd[dev] = mega_wait(dev)
				var rg := mega_cols(dev, i / 100)
				Net.event("fire", [dev, sd, rg.x, rg.y])
				fired.emit(dev, sd, rg.x, rg.y)
				if Net.active and Net.peers.size() > 1:
					Net.say("%s 님이 %s 발사" % [who, MEGA[dev]["name"]], true)
		"cathome":
			if cat_home < CAT_HOME.size() and spend(CAT_HOME[cat_home][1]):
				cat_home += 1
				what = CAT_HOME[cat_home - 1][0]
		"cat":
			if i >= 0 and i < CATS.size() and not cats.has(i):
				cats.append(i)
				met_cat.emit(i)
				Net.say("고양이 %d/%d · %s: %s" % [cats.size(), CATS.size(), CATS[i]["name"], CATS[i]["line"]], true, "find")
				if cats.size() % 6 == 0:
					medals += 1
					Net.say("고양이 %d마리와 인사했습니다. 훈장 +1" % cats.size(), true, "find")
		"shift":
			if won:
				new_shift()
				return
		"robot":
			if i >= 0 and i < ROBOTS.size() and spend(robot_cost(i)):
				robots[i] += 1
		"mx":
			if i >= 0 and i < MATRIX.size():
				var id: String = MATRIX[i]["id"]
				var lv := mx_level(id)
				var a: float = min(money, mx_need(id))
				money -= a
				mx[id] += a
				if mx_level(id) > lv:
					what = "%s: %s" % [MATRIX[i]["name"], MATRIX[i]["nodes"][lv][0]]
		"find":
			if i >= 0 and i < FINDS.size() and not found.has(i):
				found.append(i)
				found_one.emit(i)
				Net.say("분실물 %d/%d · %s: %s. 단가 +4%%" % [found.size(), FINDS.size(), FINDS[i]["name"], FINDS[i]["line"]], true, "find")
	if what != "" and Net.active and Net.peers.size() > 1:
		Net.say("%s 님이 %s 구매" % [who, what], false)

# ── 함께하기: 주고받는 상태 ──
func upgrades() -> Dictionary:
	return {"tool": tool, "has_gondola": has_gondola, "cable": cable, "winch": winch, "cart_lv": cart_lv, "has_caps": has_caps, "has_glide": has_glide, "has_boots": has_boots,
		"furn": furn, "kiln": kiln, "medals": medals, "contracts_done": contracts_done, "perks": perks.duplicate(), "robots": robots.duplicate(), "mx": mx.duplicate(), "found": found.duplicate(),
		"turret_n": turret_n, "turrets": turrets.duplicate(true), "press": press, "has_wave": has_wave, "flag": flag.duplicate(), "shift": shift, "front_0": front_0, "won": won,
		"hats": hats, "brew": brew, "stations": stations.duplicate(), "jet_lv": jet_lv, "ship_lv": ship_lv, "rail_pass": rail_pass, "mega_lv": mega_lv.duplicate(), "mega_cd": mega_cd.duplicate(), "zones": zones.duplicate(), "cat_home": cat_home, "cats": cats.duplicate(),
		"radio_lv": radio_lv, "ch_n": ch_n, "radio_ch": radio_ch, "dancers": dancers, "statue": statue, "horns": horns, "figs": figs.duplicate(), "pulls": pulls, "wishes": wishes, "wasted": wasted}

func apply_upgrades(u: Dictionary) -> void:
	var g0 := has_gondola
	var c0 := cart_lv
	var s0 := ship_lv
	var j0 := jet_lv
	for k in ["tool", "has_gondola", "cable", "winch", "cart_lv", "has_caps", "has_glide", "has_boots", "furn", "kiln", "medals", "contracts_done", "perks", "robots", "mx", "turret_n", "turrets", "press", "has_wave", "flag", "shift", "front_0", "won", "hats", "brew", "stations", "jet_lv", "ship_lv", "rail_pass", "mega_lv", "cat_home", "radio_lv", "ch_n", "radio_ch", "dancers", "statue", "horns", "figs", "pulls", "wishes", "wasted"]:
		if u.has(k):
			set(k, u[k])
	for i in u.get("found", []):
		if not found.has(i):
			found.append(i)
			found_one.emit(i)
	for i in u.get("cats", []):
		if not cats.has(i):
			cats.append(i)
			met_cat.emit(i)
	var mc: Array = u.get("mega_cd", [])
	for i in mini(mc.size(), mega_cd.size()):
		if absf(mega_cd[i] - mc[i]) > 1.5:
			mega_cd[i] = mc[i]
	if u.has("zones") and u["zones"].size() != zones.size():
		zones = u["zones"].duplicate()
		_sum_zones()
	if has_gondola and not g0:
		upgraded.emit("gondola")
	if cart_lv > 0 and c0 == 0:
		upgraded.emit("cart")
	if ship_lv > 0 and s0 == 0:
		upgraded.emit("ship")
	if jet_lv > j0:
		fuel = 1.0

func net_vals() -> PackedFloat64Array:
	return PackedFloat64Array([money, earned, cleaned, hand_cleaned, stock, front_n, col_prog, storm, tod, income_ema, rate_ema, secs_done, furn_flow, truck_x, play_sec, truck_side, crew_rate, turret_rate])

func apply_vals(v: PackedFloat64Array) -> int:   # 쓴 칸 수를 돌려준다
	money = v[0]; earned = v[1]; cleaned = v[2]; hand_cleaned = v[3]; stock = v[4]
	var fc := int(v[5])
	if fc - front_n > 400:   # 한참 앞서 갔으면 열마다 훑지 않고 한 번에 지운다
		front_n = fc
		for d in [hand, partial, partial_n]:
			for k in d.keys():
				if in_front(k / SROWS):
					d.erase(k)
		recount()
		column_passed.emit(-1)
	while front_n < fc:
		_pass_column((front_0 + front_n) % COLS)
		front_n += 1
	col_prog = v[6]; storm = v[7]; income_ema = v[9]; rate_ema = v[10]; secs_done = int(v[11]); furn_flow = v[12]; truck_x = v[13]; play_sec = v[14]; truck_side = int(v[15]); crew_rate = v[16]; turret_rate = v[17]
	var dt := wrapf(v[8] - tod, -12.0, 12.0)
	tod = fposmod(tod + (dt if abs(dt) > 0.2 else dt * 0.1), 24.0)
	return 18

func mark_hubs_seen() -> void:
	for h in HUBS:
		if hand_cleaned >= h["need"]:
			_hubs_seen[h["id"]] = true

func spend(c: float) -> bool:
	if money + 1e-6 < c:
		return false
	money = max(0.0, money - c)
	return true

# ── 표기 ──
func fmt(n: float) -> String:
	var a: float = abs(n)
	if a < 1.0e4:
		if a < 100.0 and fmod(a, 1.0) > 0.0001:
			return ("%.2f" % n) if a < 10.0 else ("%.1f" % n)
		return _commas(int(round(n)))
	for u in [[1.0e16, "경"], [1.0e12, "조"], [1.0e8, "억"], [1.0e4, "만"]]:
		if a >= u[0]:
			var x: float = n / u[0]
			if x >= 100.0:
				return _commas(int(round(x))) + u[1]
			return (("%.1f" % x) if x >= 10.0 else ("%.2f" % x)) + u[1]
	return str(n)

func _commas(v: int) -> String:
	var s := str(abs(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out

func clock(s: float) -> String:
	var h := int(s / 3600.0)
	var m := int(fmod(s, 3600.0) / 60.0)
	var x := int(fmod(s, 60.0))
	return ("%d:%02d:%02d" % [h, m, x]) if h > 0 else ("%d:%02d" % [m, x])

func dur(s: float) -> String:
	if s <= 0.0 or is_inf(s) or is_nan(s):
		return ""
	var y := s / 31557600.0
	if y >= 1.0:
		return fmt(round(y)) + "년"
	if s >= 86400.0:
		return "%d일 %d시간" % [int(s / 86400.0), int(fmod(s, 86400.0) / 3600.0)]
	if s >= 3600.0:
		return "%d시간 %d분" % [int(s / 3600.0), int(fmod(s, 3600.0) / 60.0)]
	if s >= 60.0:
		return "%d분 %d초" % [int(s / 60.0), int(fmod(s, 60.0))]
	return "%d초" % int(ceil(s))

# ── 저장 ──
var SAVE_PATH := ("user://dev_save%d.json" % OS.get_process_id()) if OS.get_cmdline_user_args().has("--autotest") or OS.get_cmdline_user_args().has("--probe") else "user://save.json"
var _dev_save := SAVE_PATH.contains("dev_save")

func slot_path(i: int) -> String:
	return "user://save.json" if i == 0 else "user://save%d.json" % (i + 1)

func slot_info(i: int) -> Dictionary:   # 저장 칸의 요약. 비었으면 {}
	if not FileAccess.file_exists(slot_path(i)):
		return {}
	var f := FileAccess.open(slot_path(i), FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f else null
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	return {"cleaned": float(d.get("cleaned", 0.0)), "money": float(d.get("money", 0.0)), "play": float(d.get("play_sec", 0.0)), "shift": int(d.get("shift", 0)), "at": float(d.get("saved_at", 0.0))}

func use_slot(i: int) -> void:
	slot = clampi(i, 0, 2)
	if not _dev_save:
		SAVE_PATH = slot_path(slot)
	save_settings()

func _pack_ints(a: Array) -> Dictionary:
	var raw := PackedInt32Array(a).to_byte_array()
	return {"n": raw.size(), "z": Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_ZSTD)) if raw.size() > 0 else ""}

func _unpack_ints(d) -> PackedInt32Array:
	if typeof(d) != TYPE_DICTIONARY or int(d.get("n", 0)) <= 0:
		return PackedInt32Array()
	var raw := Marshalls.base64_to_raw(str(d["z"])).decompress(clampi(int(d["n"]), 4, 1 << 26), FileAccess.COMPRESSION_ZSTD)
	return raw.to_int32_array()

func state_dict() -> Dictionary:
	var p := {}
	for k in partial:
		p[str(k)] = Marshalls.raw_to_base64(partial[k])
	return {
		"v": 2, "money": money, "earned": earned, "cleaned": cleaned, "hand_cleaned": hand_cleaned, "carried": carried + flying, "carried_v": carried_v + flying_v,
		"cart_lv": cart_lv, "has_caps": has_caps, "has_glide": has_glide, "furn": furn, "kiln": kiln, "stock": stock,
		"medals": medals, "perks": perks, "found": found, "contracts_done": contracts_done, "cart_x": cart_pos.x, "cart_z": cart_pos.y, "cart_yaw": cart_yaw,
		"tool": tool, "has_gondola": has_gondola, "cable": cable, "winch": winch, "has_boots": has_boots, "ctrl_visited": ctrl_visited,
		"robots": robots, "mx": mx, "front_0": front_0, "front_n": front_n, "col_prog": col_prog, "hand_z": _pack_ints(hand.keys()), "partial": p,
		"turret_n": turret_n, "turrets": turrets, "press": press, "has_wave": has_wave, "flag": flag, "shift": shift, "gondola_side": gondola_side, "truck_side": truck_side,
		"hats": hats, "brew": brew, "stations": stations, "rail_pass": rail_pass, "mega_lv": mega_lv, "cats": cats, "cat_home": cat_home, "radio_lv": radio_lv, "ch_n": ch_n, "radio_ch": radio_ch, "dancers": dancers, "statue": statue, "horns": horns, "figs": figs, "pulls": pulls, "wishes": wishes, "wasted": wasted, "cdone": _pack_cols(), "keg_n": keg_n, "keg_v": keg_v, "jet_lv": jet_lv, "ship_lv": ship_lv, "ship": [ship_pos.x, ship_pos.y, ship_pos.z, ship_yaw],
		"gondola_x": gondola_x, "gondola_y": gondola_y, "truck_x": truck_x, "secs_done": secs_done, "play_sec": play_sec, "won": won, "tod": tod,
		"saved_at": Time.get_unix_time_from_system(),
	}

func save_game() -> void:
	if Net.client:   # 남의 방에서는 내 저장을 건드리지 않는다
		return
	if idle and cleaned <= 0.0 and earned <= 0.0:   # 시작 화면만 보고 껐다: 빈 저장을 만들지 않는다
		return
	var d := state_dict()
	var f := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)   # 쓰다가 꺼져도 앞 저장이 남게 새 파일에 쓰고 바꿔 넣는다
	if f:
		f.store_string(JSON.stringify(d, "", true, true))
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp"), ProjectSettings.globalize_path(SAVE_PATH))

func load_game() -> void:
	if not _dev_save:
		SAVE_PATH = slot_path(slot)
	if OS.get_cmdline_user_args().has("--fresh") or not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) == TYPE_DICTIONARY:
		apply_state(d)

var away_note := ""            # 자리를 비운 동안의 일. 게임 화면이 뜬 다음에 알린다
func tell_away() -> void:
	if away_note != "":
		toast.emit(away_note, true)
		away_note = ""

func apply_state(d: Dictionary) -> void:
	away_note = ""
	money = float(d.get("money", 0.0)); earned = float(d.get("earned", 0.0)); cleaned = float(d.get("cleaned", 0.0))
	hand_cleaned = float(d.get("hand_cleaned", 0.0)); carried = float(d.get("carried", 0.0))
	carried_v = float(d.get("carried_v", carried))
	cart_lv = clampi(int(d.get("cart_lv", 0)), 0, CART.size()); has_caps = bool(d.get("has_caps", false)); has_glide = bool(d.get("has_glide", false))
	furn = clampi(int(d.get("furn", 0)), 0, FURN_MAX); kiln = bool(d.get("kiln", false)); stock = float(d.get("stock", 0.0))
	medals = int(d.get("medals", 0)); contracts_done = int(d.get("contracts_done", 0))
	var pk = d.get("perks", {})
	for p2 in PERKS:
		perks[p2["id"]] = clampi(int(pk.get(p2["id"], 0)), 0, p2["max"])
	found.clear()
	for i in d.get("found", []):
		if int(i) >= 0 and int(i) < FINDS.size() and not found.has(int(i)):
			found.append(int(i))
	cart_pos = Vector2(float(d.get("cart_x", 70.0)), float(d.get("cart_z", 113.0))); cart_yaw = float(d.get("cart_yaw", 0.0))
	tool = clampi(int(d.get("tool", 0)), 0, TOOLS.size() - 1)
	has_gondola = bool(d.get("has_gondola", false)); cable = clampi(int(d.get("cable", 0)), 0, CABLE.size() - 1); winch = clampi(int(d.get("winch", 0)), 0, 3)
	has_boots = bool(d.get("has_boots", false)); ctrl_visited = bool(d.get("ctrl_visited", false))
	var rb = d.get("robots", [])
	for i in ROBOTS.size():
		robots[i] = int(rb[i]) if i < rb.size() else 0
	var m = d.get("mx", {})
	for id in mx:
		mx[id] = float(m.get(id, 0.0))
	col_prog = float(d.get("col_prog", 0.0))
	if d.has("front_n"):
		front_0 = clampi(int(d["front_0"]), 0, COLS - 1); front_n = clampi(int(d["front_n"]), 0, COLS)
	else:   # 이전 판: 본대가 서쪽 끝에서 출발했다
		front_n = int(d.get("front_col", 0)); front_0 = 0 if front_n > 0 or col_prog > 0.0 else BASE_COLS
	turret_n = clampi(int(d.get("turret_n", 0)), 0, TURRET_MAX); press = clampi(int(d.get("press", 0)), 0, PRESS_MAX)
	has_wave = bool(d.get("has_wave", false)); shift = int(d.get("shift", 0))
	turrets = []
	for q in d.get("turrets", []):
		if turrets.size() < turret_n:
			turrets.append({"x": float(q["x"]), "z": float(q["z"])})
	flag = {}
	var fl = d.get("flag", {})
	if typeof(fl) == TYPE_DICTIONARY and fl.has("x"):
		flag = {"x": float(fl["x"]), "y": float(fl["y"]), "side": int(fl["side"])}
	gondola_side = -1 if int(d.get("gondola_side", 1)) < 0 else 1; truck_side = -1 if int(d.get("truck_side", 1)) < 0 else 1
	hats = int(d.get("hats", 1)) | 1; brew = clampi(int(d.get("brew", 0)), 0, BREW.size() - 1)
	keg_n = clampi(int(d.get("keg_n", 0)), 0, 12); keg_v = maxf(0.0, float(d.get("keg_v", 0.0)))
	jet_lv = clampi(int(d.get("jet_lv", 0)), 0, JET.size()); ship_lv = clampi(int(d.get("ship_lv", 0)), 0, SHIP.size()); fuel = 1.0
	ship_pos = SHIP_HOME; ship_yaw = PI * 0.5
	var sh = d.get("ship", [])
	if ship_lv > 0 and typeof(sh) == TYPE_ARRAY and sh.size() == 4:
		ship_pos = Vector3(float(sh[0]), float(sh[1]), float(sh[2])); ship_yaw = float(sh[3])
	var old: bool = int(d.get("v", 1)) < 2   # 기지가 서쪽 끝에 있던 판: x를 벽 한가운데로 옮긴다
	stations = [8]
	for q in d.get("stations", []) if not old else []:
		if int(q) >= 0 and int(q) < 17 and not stations.has(int(q)):
			stations.append(int(q))
	rail_pass = bool(d.get("rail_pass", false)); cat_home = clampi(int(d.get("cat_home", 0)), 0, CAT_HOME.size())
	var ml = d.get("mega_lv", [])
	for i in MEGA.size():
		mega_lv[i] = clampi(int(ml[i]), 0, MEGA_MAX) if i < ml.size() else 0
	radio_lv = clampi(int(d.get("radio_lv", 0)), 0, RADIO.size()); ch_n = maxi(0, int(d.get("ch_n", 0))); radio_ch = maxi(-1, int(d.get("radio_ch", 0)))
	dancers = clampi(int(d.get("dancers", 0)), 0, DANCER_MAX); statue = clampi(int(d.get("statue", 0)), 0, STATUE_H.size()); horns = int(d.get("horns", 1)) | 1
	pulls = maxi(0, int(d.get("pulls", 0))); wishes = maxi(0, int(d.get("wishes", 0))); wasted = maxf(0.0, float(d.get("wasted", 0.0)))
	var fg = d.get("figs", [])
	for i in FIGS.size():
		figs[i] = maxi(0, int(fg[i])) if i < fg.size() else 0
	cats = []
	for q in d.get("cats", []):
		if int(q) >= 0 and int(q) < CATS.size() and not cats.has(int(q)):
			cats.append(int(q))
	hand.clear(); partial.clear(); partial_n.clear(); hand_n.clear()
	_unpack_cols(d.get("cdone", {}))
	for k in d.get("hand", []):
		hand[_moved(int(k)) if old else int(k)] = true
	for k in _unpack_ints(d.get("hand_z", {})):
		hand[_moved(k) if old else k] = true
	var p = d.get("partial", {})
	for ks in p:
		var bits: PackedByteArray = Marshalls.base64_to_raw(p[ks])
		if bits.size() == SEC_CELLS:
			var n := 0
			for b in bits:
				n += 1 if b != 0 else 0
			var kk := _moved(int(ks)) if old else int(ks)
			partial[kk] = bits
			partial_n[kk] = n
	gondola_x = float(d.get("gondola_x", 20.0)); gondola_y = float(d.get("gondola_y", 0.0)); truck_x = float(d.get("truck_x", 12.0))
	secs_done = int(d.get("secs_done", 0)); play_sec = float(d.get("play_sec", 0.0)); won = bool(d.get("won", false)); tod = fposmod(float(d.get("tod", 8.0)), 24.0)
	if old:
		front_0 = (front_0 + WCOLS / 2) % COLS
		cart_pos.x = _moved_x(cart_pos.x); gondola_x = _moved_x(gondola_x); truck_x = _moved_x(truck_x); ship_pos.x = _moved_x(ship_pos.x)
		for q in turrets:
			q["x"] = _moved_x(q["x"])
		if not flag.is_empty():
			flag["x"] = _moved_x(flag["x"])
	recount()
	# 자리 비운 동안의 로봇 작업(최대 3시간, 60%)
	var away: float = min(Time.get_unix_time_from_system() - float(d.get("saved_at", 0.0)), 3.0 * 3600.0)
	if away > 60.0 and auto_rate() > 0.0:
		var m2 := auto_rate() * 0.6 * away
		var cols := int(m2 / COL_AREA)
		for i in mini(cols, COLS - front_n):
			_pass_column((front_0 + front_n) % COLS)
			front_n += 1
		cleaned += m2
		var g: float = m2 * pay() * ROBOT_PAY + min(m2 * ROBOT_PAY, furn_rate() * away) * pay() * (glass_mult() - 1.0)
		gain(g)
		away_note = "자리를 비운 %s 동안 로봇이 %s m²를 닦았습니다 (+%s 리얄)" % [dur(away), fmt(m2), fmt(g)]
	mark_hubs_seen()   # 이미 열려 있던 건물이 또 문을 열었다고 하지 않게

# 옛 저장(x 0~170 km, 기지가 서쪽 끝)의 자리를 지금 좌표로. 기지 둘레가 그대로 기지 둘레가 되도록 벽을 반 바퀴 돌려 읽는다
func _moved_x(x: float) -> float:
	return x if x < X1 else x - LINE_LEN

func _moved(k: int) -> int:
	var c := k / SROWS
	var xi := c if c < WCOLS else COLS - 1 - c
	xi = (xi + WCOLS / 2) % WCOLS
	return (xi if c < WCOLS else COLS - 1 - xi) * SROWS + k % SROWS

func _pack_cols() -> Dictionary:
	if cdone_n == 0:
		return {}
	return {"n": COLS, "z": Marshalls.raw_to_base64(cdone.compress(FileAccess.COMPRESSION_DEFLATE))}

func _unpack_cols(d) -> void:
	cdone.fill(0)
	cdone_n = 0
	if typeof(d) == TYPE_DICTIONARY and d.has("z"):
		var b := Marshalls.base64_to_raw(str(d["z"])).decompress(COLS, FileAccess.COMPRESSION_DEFLATE)
		if b.size() == COLS:
			for i in COLS:
				if b[i] != 0:
					cdone[i] = 1
					cdone_n += 1

func reset_vars() -> void:
	money = 0.0; earned = 0.0; cleaned = 0.0; hand_cleaned = 0.0; carried = 0.0; carried_v = 0.0; flying = 0.0; flying_v = 0.0; tool = 0
	has_gondola = false; cable = 0; winch = 0; has_boots = false; ctrl_visited = false
	cart_lv = 0; has_caps = false; has_glide = false; furn = 0; kiln = false; stock = 0.0; medals = 0; contracts_done = 0
	perks = {"r": 0, "combo": 0, "gold": 0, "rush": 0, "pay": 0, "l": 0}; found = []; _hubs_seen = {}
	combo = 1.0; rush = 0.0; storm = 0.0; caps_cd = 0.0; rate_ema = 0.0; income_ema = 0.0; _earned_prev = 0.0
	cart_pos = Vector2(70.0, 113.0); cart_yaw = 0.0
	robots = [0, 0, 0, 0, 0, 0, 0]; mx = {"c": 0, "w": 0, "s": 0, "l": 0, "e": 0}
	front_0 = BASE_COLS; front_n = 0; turret_n = 0; turrets = []; press = 0; has_wave = false; flag = {}; shift = 0; gondola_side = 1; truck_side = 1
	wave_cd = 0.0; crew_rate = 0.0; turret_rate = 0.0
	jet_lv = 0; fuel = 1.0; ship_lv = 0; ship_pos = SHIP_HOME; ship_yaw = PI * 0.5
	_no_waste()
	rail_pass = false; mega_lv = [0, 0, 0, 0]; mega_cd = [0.0, 0.0, 0.0, 0.0]; cats = []; cat_home = 0; cat_t = 0.0
	hats = 1; brew = 0; stations = [8]; keg_n = 0; keg_v = 0.0; drunk = 0; drunk_t = 0.0; food = 0; food_t = 0.0; _sold = {}
	col_prog = 0.0; _clear_glass()
	gondola_x = 20.0; gondola_y = 0.0; truck_x = 12.0; secs_done = 0; play_sec = 0.0; won = false; tod = 8.0

# 포탑 세우기(x, 0, z) / 거두기(GONE, 번호, 0). 깃발 꽂기(x, 높이, 벽) / 뽑기(GONE, 0, 0)
func place_turret(v: Vector3) -> void:
	if Net.client:
		Net.act("turret", v)
	else:
		do_turret(v)

func do_turret(v: Vector3) -> void:
	if v.x < X0 - 1000.0:
		if int(v.y) >= 0 and int(v.y) < turrets.size():
			turrets.remove_at(int(v.y))
			sound.emit("click")
	elif turrets.size() < turret_n and absf(v.x) < X1 and absf(v.z) > 102.0 and absf(v.z) < 112.0:
		turrets.append({"x": v.x, "z": v.z})
		sound.emit("thud")

func set_flag(v: Vector3) -> void:
	if Net.client:
		Net.act("flag", v)
	else:
		do_flag(v)

func do_flag(v: Vector3) -> void:
	if v.x < X0 - 1000.0:
		flag = {}
		toast.emit("작업 깃발을 거뒀습니다. 로봇이 사람 곁으로 돌아옵니다", false)
	else:
		flag = {"x": clampf(v.x, X0 + 1.0, X1 - 1.0), "y": clampf(v.y, 0.0, WALL_H), "side": 1 if v.z >= 0.0 else -1}
		toast.emit("작업 깃발을 꽂았습니다. 로봇이 이 둘레부터 닦습니다", false)
	sound.emit("click")

# 새 교대+: 유리가 다시 더러워진다. 도구·장비·특성은 그대로, 돈·로봇·용해로는 처음부터, 단가는 교대마다 +50%
func new_shift() -> void:
	if Net.client or not won:
		return
	shift += 1
	money = 0.0; earned = 0.0; hand_cleaned = 0.0; cleaned = 0.0; carried = 0.0; carried_v = 0.0; stock = 0.0; furn = 0; kiln = false
	robots = [0, 0, 0, 0, 0, 0, 0]; front_0 = BASE_COLS; front_n = 0; col_prog = 0.0; _clear_glass(); mega_cd = [0.0, 0.0, 0.0, 0.0]
	secs_done = 0; play_sec = 2.0; won = false; flag = {}; _hubs_seen = {}; income_ema = 0.0; _earned_prev = 0.0
	shifted.emit()

func reset_game() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	reset_vars()
	get_tree().reload_current_scene()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if Net.world and not Net.client:
			Net.world.mega.flush()
		save_game()
