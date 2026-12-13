extends Node
## 게임 전체 상태: 코인, 일차, 업그레이드 레벨, 저장과 불러오기.
## 수치는 data/balance.json 에서 읽으므로 코드를 고치지 않고 밸런스를 조정할 수 있다.

const SAVE_PATH := "user://save.json"
const BALANCE_PATH := "res://data/balance.json"

var balance: Dictionary = {}
var coins: int = 0
var day: int = 1
var levels: Dictionary = {}
## 이번 병원에서 번 누적 코인 (치석·동물 해금, 환생 보상 기준). 환생하면 0
var run_total: float = 0.0
var lifetime_total: float = 0.0
## 환생(새로 병원 열기): 황금 이빨, 영구 업그레이드, 몇 번째 병원인지
var golden: int = 0
var perm_levels: Dictionary = {}
var prestige_count: int = 0


func _ready() -> void:
	# 언어 선택 메뉴(6-2 다국어)가 생기기 전까지는 한국어로 고정
	TranslationServer.set_locale("ko")
	_load_balance()
	load_game()


func _load_balance() -> void:
	var f := FileAccess.open(BALANCE_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	balance = parsed if parsed is Dictionary else {}
	for u in balance.get("upgrades", []):
		levels[u.id] = 0
	for u in balance.get("perm_upgrades", []):
		perm_levels[u.id] = 0


func get_upgrade(id: String) -> Dictionary:
	for u in balance.get("upgrades", []):
		if u.id == id:
			return u
	return {}


func upgrade_ids() -> Array[String]:
	var ids: Array[String] = []
	for u in balance.get("upgrades", []):
		ids.append(String(u.id))
	return ids


func level(id: String) -> int:
	return int(levels.get(id, 0))


## 비용 = 첫 비용 × 증가율^(이미 산 횟수)
func cost(id: String) -> int:
	var u := get_upgrade(id)
	return int(floor(float(u.base_cost) * pow(float(u.growth), level(id))))


## 최대 레벨이 있는 업그레이드(진료 시간 연장)는 끝까지 사면 더 못 삼
func is_maxed(id: String) -> bool:
	var u := get_upgrade(id)
	if id == "unit":
		return level(id) >= level("hospital")       # 유닛은 병원 자리 수까지만
	return u.has("max_level") and level(id) >= int(u.max_level)


func can_buy(id: String) -> bool:
	return not is_maxed(id) and coins >= cost(id)


func buy(id: String) -> bool:
	var c := cost(id)
	if is_maxed(id) or coins < c:
		return false
	coins -= c
	levels[id] = level(id) + 1
	save_game()
	return true


## 스케일러 강화: 깎는 속도 배율 (1 + 레벨 × 0.2)
func scrape_mult() -> float:
	return float(balance.get("base_scrape_mult", 1.0)) * (1.0 + level("scaler") * float(get_upgrade("scaler").get("effect", 0.2))) \
			* pow(float(get_upgrade("tool").get("effect", 2)), level("tool"))


## 도구 교체 단계: 0 수동 → 1 소닉 → 2 초음파 → 3 레이저
func tool_tier() -> int:
	return level("tool")


## 다음 환자가 올라올 때까지 기다리는 시간 (대기실 정리로 줄어듦)
func patient_delay() -> float:
	var base := float(balance.get("next_patient_delay_sec", 1.2))
	var step := float(get_upgrade("waiting").get("effect", 0.1))
	return maxf(float(balance.get("min_patient_delay_sec", 0.2)), base - level("waiting") * step)


## 의료 보험: 환자가 가고 나서 그 환자에게 번 코인의 몇 %를 더 받는지
func insurance_rate() -> float:
	return level("insurance") * float(get_upgrade("insurance").get("effect", 0.05))


## 하루 진료 시간(초): 기본 + 진료 시간 연장 레벨 × 10초
func day_length() -> float:
	return float(balance.get("day_length_sec", 60)) + level("hours") * float(get_upgrade("hours").get("effect", 0)) \
			+ perm_level("longday") * float(get_perm("longday").get("effect", 20))


## 정밀 팁: 이빨 하나를 다 깎았을 때 보너스가 2배가 될 확률
func crit_chance() -> float:
	return level("tip") * float(get_upgrade("tip").get("effect", 0.0)) + perm_level("lucky") * float(get_perm("lucky").get("effect", 0.01))


func helper_count() -> int:
	return level("helper")


## 동물보건사가 깎는 속도 (사람 손 유니버설 팁 = 1.0 기준)
func helper_speed() -> float:
	var training := 1.0 + level("training") * float(get_upgrade("training").get("effect", 0.25))
	return helper_count() * float(balance.get("helper_speed", 0.25)) * training


func settle_day(earned: int) -> void:
	coins += earned
	run_total += earned
	lifetime_total += earned
	save_game()


# --- 콘텐츠 해금: 치석 단계, 동물, 병원 -------------------------------------------

## 해금 목표 배율 (입소문 영구 업그레이드로 줄어듦)
func unlock_scale() -> float:
	return maxf(0.3, 1.0 - perm_level("mouth") * float(get_perm("mouth").get("effect", 0.1)))


func tartar_stages() -> Array:
	return balance.get("tartar_stages", [])


## 지금 열린 가장 높은 치석 단계 (1부터)
func max_stage() -> int:
	var best := 1
	for st in tartar_stages():
		if run_total >= float(st.unlock) * unlock_scale():
			best = maxi(best, int(st.id))
	return best


func stage_info(id: int) -> Dictionary:
	for st in tartar_stages():
		if int(st.id) == id:
			return st
	return {}


func animal_info(id: String) -> Dictionary:
	for a in balance.get("animals", []):
		if a.id == id:
			return a
	return {}


func unlocked_animals() -> Array[String]:
	var out: Array[String] = []
	for a in balance.get("animals", []):
		if run_total >= float(a.unlock) * unlock_scale():
			out.append(String(a.id))
	return out


## 다음에 열릴 것 (정산 화면 안내용): {"kind", "name", "need"} 또는 빈 값
func next_unlock() -> Dictionary:
	var best := {}
	for st in tartar_stages():
		var need := float(st.unlock) * unlock_scale()
		if run_total < need and (best.is_empty() or need < float(best.need)):
			best = {"kind": "치석", "name": String(st.name), "need": need}
	for a in balance.get("animals", []):
		var need := float(a.unlock) * unlock_scale()
		if run_total < need and (best.is_empty() or need < float(best.need)):
			best = {"kind": "동물", "name": String(a.id), "need": need}
	return best


func hospital_stage() -> int:
	return level("hospital")


func hospital_info() -> Dictionary:
	var hs: Array = balance.get("hospitals", [])
	return hs[clampi(hospital_stage(), 0, hs.size() - 1)] if not hs.is_empty() else {}


func unit_count() -> int:
	return 1 + level("unit")


## 모든 코인에 곱하는 배율: 병원 단계 × 원장 경력
func income_mult() -> float:
	return float(hospital_info().get("mult", 1.0)) * (1.0 + perm_level("career") * float(get_perm("career").get("effect", 0.1)))


# --- 새로 병원 열기 (환생) ------------------------------------------------------

func get_perm(id: String) -> Dictionary:
	for u in balance.get("perm_upgrades", []):
		if u.id == id:
			return u
	return {}


func perm_ids() -> Array[String]:
	var ids: Array[String] = []
	for u in balance.get("perm_upgrades", []):
		ids.append(String(u.id))
	return ids


func perm_level(id: String) -> int:
	return int(perm_levels.get(id, 0))


func perm_cost(id: String) -> int:
	var u := get_perm(id)
	return int(ceil(float(u.base_cost) * pow(float(u.growth), perm_level(id))))


func perm_maxed(id: String) -> bool:
	var u := get_perm(id)
	return u.has("max_level") and perm_level(id) >= int(u.max_level)


func buy_perm(id: String) -> bool:
	var c := perm_cost(id)
	if perm_maxed(id) or golden < c:
		return false
	golden -= c
	perm_levels[id] = perm_level(id) + 1
	save_game()
	return true


func can_prestige() -> bool:
	return run_total >= float(balance.get("prestige", {}).get("min_total", 1e6))


## 받을 황금 이빨 = √(이번 병원 누적 수익 / 나눔수)
func prestige_reward() -> int:
	return int(floor(sqrt(run_total / float(balance.get("prestige", {}).get("divisor", 20000)))))


func island_name(n: int = -1) -> String:
	var names: Array = balance.get("prestige", {}).get("islands", ["새 동네"])
	var i := prestige_count if n < 0 else n
	return String(names[i % names.size()]) + ("" if i < names.size() else " %d" % (i / names.size() + 1))


## 새로 병원 열기: 코인, 업그레이드, 병원·치석 단계는 처음으로. 황금 이빨과 영구 업그레이드는 남음
func do_prestige() -> int:
	var got := prestige_reward()
	golden += got
	prestige_count += 1
	reset_run()
	return got


## 이번 병원만 처음으로 (영구 업그레이드 시작 보너스 적용)
func reset_run() -> void:
	coins = perm_level("seed") * int(get_perm("seed").get("effect", 500))
	day = 1
	run_total = 0.0
	for id in levels:
		levels[id] = 0
	levels["tool"] = mini(perm_level("handy"), int(get_upgrade("tool").get("max_level", 3)))
	levels["helper"] = perm_level("loyal")
	save_game()


func start_next_day() -> void:
	day += 1
	save_game()


func save_game() -> void:
	var data := {"coins": coins, "day": day, "levels": levels, "run_total": run_total, "lifetime_total": lifetime_total,
			"golden": golden, "perm_levels": perm_levels, "prestige_count": prestige_count}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary:
		return
	coins = int(parsed.get("coins", 0))
	day = int(parsed.get("day", 1))
	var saved_levels: Dictionary = parsed.get("levels", {})
	for id in saved_levels:
		levels[id] = int(saved_levels[id])
	run_total = float(parsed.get("run_total", 0.0))
	lifetime_total = float(parsed.get("lifetime_total", 0.0))
	golden = int(parsed.get("golden", 0))
	prestige_count = int(parsed.get("prestige_count", 0))
	var saved_perm: Dictionary = parsed.get("perm_levels", {})
	for id in saved_perm:
		perm_levels[id] = int(saved_perm[id])


## 저장 완전 초기화 (황금 이빨, 영구 업그레이드까지)
func reset_save() -> void:
	coins = 0
	day = 1
	run_total = 0.0
	lifetime_total = 0.0
	golden = 0
	prestige_count = 0
	for id in levels:
		levels[id] = 0
	for id in perm_levels:
		perm_levels[id] = 0
	save_game()


## 한국어는 만/억/조, 그 밖의 언어는 K/M/B/T 로 줄여 보여 준다.
func format_number(n: float) -> String:
	if TranslationServer.get_locale().begins_with("ko"):
		if n >= 1e12:
			return "%.1f조" % (n / 1e12)
		if n >= 1e8:
			return "%.1f억" % (n / 1e8)
		if n >= 1e4:
			return "%.1f만" % (n / 1e4)
		return str(int(n))
	if n >= 1e12:
		return "%.1fT" % (n / 1e12)
	if n >= 1e9:
		return "%.1fB" % (n / 1e9)
	if n >= 1e6:
		return "%.1fM" % (n / 1e6)
	if n >= 1e3:
		return "%.1fK" % (n / 1e3)
	return str(int(n))
