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
## 갤러리: 한 번이라도 만난 동물과 치석 단계 (환생해도 남음)
var seen_animals: Array = []
var seen_stages: Array = []
## 이번 병원에서 캔 치석 양 (동물·치석 해금 기준). 새로 병원 열면 0
var tartar_run: float = 0.0
## 누적 기록 (병원을 새로 열어도 남음): 깬 치석 양, 치료한 환자 수, 진료한 날
var tartar_total: float = 0.0
var patients_total: int = 0
var days_total: int = 0
## 병원 임대 계약: 몇 번째 계약, 이번 계약 첫날, 이번 계약 동안 번 코인, 이번 계약 만료일에 낼 임대료
var lease_no: int = 1
var lease_day0: int = 1
var term_earned: float = 0.0
var rent_due: int = 0
var last_day_earned: float = 0.0
## 엔딩 보스: 이번 병원에서 보스 출현 알림을 봤는지, 지금까지 보스를 이긴 횟수 (누적)
var boss_announced := false
var boss_cleared: int = 0          # 어제(마지막 정산한 날) 번 코인: 계약할 때 임대료 기준
## 설정 (user://settings.json, 저장과 따로)
const SETTINGS_PATH := "user://settings.json"
var settings := {"volume": 0.8, "fullscreen": false}


func _ready() -> void:
	# 언어 선택 메뉴(6-2 다국어)가 생기기 전까지는 한국어로 고정
	TranslationServer.set_locale("ko")
	_load_balance()
	load_game()
	load_settings()


## 이어 하기가 가능한지 (한 번이라도 정산했거나 환생한 적이 있음)
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH) and (day > 1 or run_total > 0.0 or prestige_count > 0)


func mark_seen(animal: String, stage: int) -> void:
	var changed := false
	if not seen_animals.has(animal):
		seen_animals.append(animal)
		changed = true
	if not seen_stages.has(stage):
		seen_stages.append(stage)
		changed = true
	if changed:
		save_game()


func load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.open(SETTINGS_PATH, FileAccess.READ).get_as_text())
		if parsed is Dictionary:
			settings.merge(parsed, true)
	apply_settings()


func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))


func apply_settings() -> void:
	var v := clampf(float(settings.get("volume", 0.8)), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.001)
	if DisplayServer.get_name() != "headless":
		var fs := bool(settings.get("fullscreen", false))
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fs else DisplayServer.WINDOW_MODE_WINDOWED)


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
	if id == "helper":
		return level(id) >= helper_cap()            # 보건사는 입 하나당 2명, 전체 8명까지
	return u.has("max_level") and level(id) >= int(u.max_level)


func can_buy(id: String) -> bool:
	return not is_locked(id) and not is_maxed(id) and coins >= cost(id)


func buy(id: String) -> bool:
	var c := cost(id)
	if not can_buy(id):
		return false
	coins -= c
	levels[id] = level(id) + 1
	save_game()
	return true


## 스케일러 강화(id "power") 하나가 힘과 속도를 같이 올림.
## 깎는 속도 배율: 기본 × (1 + speed)^레벨. 같은 시간에 깎이는 치석 양
func scrape_mult() -> float:
	return float(balance.get("base_scrape_mult", 1.0)) * scrape_speed_at(level("power"))


## 스케일러 강화 레벨 lv 일 때 기본 대비 속도 배율 (업그레이드 창 "×1.52 → ×1.67" 표시용)
func scrape_speed_at(lv: int) -> float:
	return pow(1.0 + float(get_upgrade("power").get("speed", 0.1)), lv)


## 눈에 보이는 빠르기 (1 ~ 3): 부스러기·타격·소리 간격을 이만큼 빠르게. 레벨 0 은 1, 50 레벨에 3
func speed_fx() -> float:
	return minf(3.0, 1.0 + level("power") * 0.04)


## 긁는 동작(손동작, 떨림)의 빠르기: 레벨 0 에서 0.6배, 50 레벨에서 2.5배까지 점점 빨라짐
func scrape_anim_rate() -> float:
	var lv := mini(level("power"), 50)
	return 0.6 * pow(2.5 / 0.6, lv / 50.0)


# --- 치석 갈래: 보석 치석, 중증 환자 의뢰 ---

## 환자 한 면에 보석 치석 덩어리가 생길 확률 (레벨 0 이면 0, 1레벨 20%에서 레벨마다 +6%)
func gem_chance() -> float:
	var lv := level("gem")
	return 0.0 if lv <= 0 else minf(0.92, 0.2 + (lv - 1) * upg_effect("gem"))


## 보석 칸 하나가 주는 코인 = 그 칸 치석 값의 몇 배 (1레벨 6배에서 레벨마다 +1배)
func gem_mult() -> float:
	return 6.0 + maxi(0, level("gem") - 1) * 1.0


## 가장 높은 치석 단계가 나올 확률: 기본은 열린 단계들이 같은 비율(1/단계 수), 중증 환자 의뢰 레벨마다 +6%
func top_stage_chance() -> float:
	var top := max_stage()
	return minf(0.9, 1.0 / maxf(1.0, top) + level("referral") * upg_effect("referral"))


# --- 번개 (스케일러 갈래): 긁는 동안 가끔 번개가 튀어 근처 치석을 깸 ---

## 1초에 튀는 번개 수 (번개 스케일러 레벨 0 이면 0)
func bolt_rate() -> float:
	var lv := level("lightning")
	if lv <= 0:
		return 0.0
	var L: Dictionary = balance.get("lightning", {})
	return float(L.get("base_rate", 0.5)) + float(L.get("rate_step", 0.25)) * (lv - 1)


## 번개 하나가 깨는 반지름(px): 번개 위력 레벨마다 +0.3
func bolt_radius() -> float:
	return float(balance.get("lightning", {}).get("radius", 4.0)) + level("bolt_power") * 0.3


## 번개 하나가 깨는 양 = 스케일러로 몇 초 긁은 만큼인지 (번개 위력 레벨마다 +50%)
func bolt_seconds() -> float:
	return float(balance.get("lightning", {}).get("dmg_sec", 0.6)) * (1.0 + level("bolt_power") * upg_effect("bolt_power"))


## 번개가 첫 치석에서 더 튀는 횟수 (연쇄 번개)
func bolt_chain() -> int:
	return level("bolt_chain")


## 긁는 힘: 깎을 수 있는 치석 단계를 정함 (기본 + 스케일러 강화 레벨 × 0.25 + 도구 단계 × 2.5)
func power() -> float:
	return float(balance.get("base_power", 1.0)) + level("power") * float(get_upgrade("power").get("effect", 0.25)) \
			+ tool_tier() * float(balance.get("tool_power", 2.5))


## 긁는 범위(반지름 px): 처음엔 아주 좁게
func scrape_radius() -> float:
	return float(balance.get("base_radius", 3.0)) + level("range") * float(get_upgrade("range").get("effect", 0.6)) \
			+ tool_tier() * float(balance.get("tool_radius", 1.5))


## 긁는 힘은 "깎을 수 있는 조건": 힘이 단단함 이상이면 제 속도(1), 모자라면 weak_eff × (힘/단단함)² 로 거의 안 깎임.
## 넘은 뒤 추가 보너스는 없음 (빨리 깎는 건 긁는 속도 몫). pw 를 안 주면 원장님 힘
func hardness_eff(stage: int, pw := -1.0) -> float:
	var p := power() if pw < 0.0 else pw
	var h := stage_hardness(stage)
	if p >= h - 0.0001:
		return 1.0
	return float(balance.get("weak_eff", 0.3)) * pow(p / maxf(0.1, h), 2.0)


## 치석 단계의 단단함
func stage_hardness(stage: int) -> float:
	return float(stage_info(stage).get("hardness", 1.0))


## 지금 힘으로 제 속도로 깎을 수 있는 가장 높은 치석 단계 (없으면 0)
func max_clean_stage(pw := -1.0) -> int:
	var p := power() if pw < 0.0 else pw
	var best := 0
	for st in balance.get("tartar_stages", []):
		if p >= stage_hardness(int(st.id)) - 0.0001:
			best = maxi(best, int(st.id))
	return best


func upg_effect(id: String) -> float:
	return float(get_upgrade(id).get("effect", 0.0))


# --- 동물보건사 장비 (원장님 장비와 따로) ---

func helper_power() -> float:
	return float(balance.get("base_power", 1.0)) + level("helper_power") * upg_effect("helper_power") \
			+ helper_tool_tier() * float(balance.get("tool_power", 2.5))


func helper_radius() -> float:
	return float(balance.get("base_radius", 3.0)) + level("helper_range") * upg_effect("helper_range") \
			+ helper_tool_tier() * float(balance.get("tool_radius", 1.5))


# --- 치석 갈래 ---

## 치석 양 배율 (얇은 치석)
func tartar_work_mult() -> float:
	return maxf(0.3, 1.0 - level("thin") * upg_effect("thin"))


# --- 돈 갈래 ---

func coin_mult() -> float:
	return 1.0 + level("coin_value") * upg_effect("coin_value")


func lucky_coin_chance() -> float:
	return level("lucky_coin") * upg_effect("lucky_coin")


func tooth_bonus_mult() -> float:
	return 1.0 + level("tooth_bonus") * upg_effect("tooth_bonus")


func finish_bonus_mult() -> float:
	return 1.0 + level("finish_bonus") * upg_effect("finish_bonus")


func pickup_radius() -> float:
	return float(balance.get("pickup_radius", 10)) + level("magnet") * upg_effect("magnet")


## 떨어진 코인이 저절로 날아가기까지 걸리는 시간 (자동 수집 없으면 -1)
func auto_collect_delay() -> float:
	if level("auto_collect") <= 0:
		return -1.0
	return maxf(0.2, 3.2 - level("auto_collect") * upg_effect("auto_collect"))


## 앞 단계 업그레이드를 올려야 열림 (balance.json "requires": {"id", "level"})
func is_locked(id: String) -> bool:
	var req: Variant = get_upgrade(id).get("requires", null)
	return req is Dictionary and level(String(req.id)) < int(req.level)


## 도구 단계 (0부터 5): 도구 교체 업그레이드 대신 긁는 힘 레벨이 tool_power_levels 를 넘을 때마다 저절로 바뀜
func tool_tier() -> int:
	return tool_tier_at(level("power"))


## 동물보건사 도구 단계: 보건사 긁는 힘 레벨로 같은 방식
func helper_tool_tier() -> int:
	return tool_tier_at(level("helper_power"))


func tool_tier_at(power_level: int) -> int:
	var t := 0
	var needs: Array = balance.get("tool_power_levels", [0])
	for i in needs.size():
		if power_level >= int(needs[i]):
			t = i
	return t


## 다음 도구가 생기는 긁는 힘 레벨 (마지막 도구면 -1)
func next_tool_level(power_level: int) -> int:
	var needs: Array = balance.get("tool_power_levels", [0])
	var t := tool_tier_at(power_level)
	return int(needs[t + 1]) if t + 1 < needs.size() else -1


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
	return perm_level("lucky") * float(get_perm("lucky").get("effect", 0.01))


func helper_count() -> int:
	return level("helper")


## 입(진료 의자) 하나에 일하는 보건사 수 상한, 전체 상한
const HELPERS_PER_MOUTH := 2
const HELPERS_MAX := 8

## 지금 병원에 둘 수 있는 보건사 수: 입 하나당 2명, 전체 8명까지
func helper_cap() -> int:
	return mini(HELPERS_MAX, HELPERS_PER_MOUTH * unit_count())


## 본 진료 의자에서 일하는 보건사 (앞에서부터 2명)
func helpers_main() -> int:
	return mini(HELPERS_PER_MOUTH, helper_count())


## 옆 유닛 i(0부터)에서 일하는 보건사 수: 본 의자 2명 다음부터 유닛마다 2명씩 배치
func helpers_at_unit(i: int) -> int:
	return clampi(helper_count() - HELPERS_PER_MOUTH * (i + 1), 0, HELPERS_PER_MOUTH)


## 동물보건사 한 명이 긁는 속도 (사람 손 기준 1.0). 보건사 속도 업그레이드로 +25%씩 (도구 단계는 속도와 무관: 힘·범위만)
func helper_speed() -> float:
	return float(balance.get("helper_speed", 0.3)) * (1.0 + level("training") * float(get_upgrade("training").get("effect", 0.25)))


## 동물보건사 이동 속도 (px/초)
func helper_move() -> float:
	return float(balance.get("helper_move", 40.0)) * (1.0 + level("training") * float(get_upgrade("training").get("effect", 0.25)))


## 동물보건사가 치석을 바로 찾아갈 확률 (나머지는 엉뚱한 이빨을 헤맴)
func helper_focus() -> float:
	return minf(1.0, 0.3 + level("focus") * float(get_upgrade("focus").get("effect", 0.12)))


func settle_day(earned: int) -> void:
	days_total += 1
	term_earned += earned
	last_day_earned = earned
	coins += earned
	run_total += earned
	lifetime_total += earned
	save_game()


# --- 콘텐츠 해금: 치석 단계, 동물, 병원 -------------------------------------------

## 해금 목표 배율 (입소문 영구 업그레이드로 줄어듦)
func unlock_scale() -> float:
	return maxf(0.2, (1.0 - perm_level("mouth") * float(get_perm("mouth").get("effect", 0.1))) * (1.0 - level("research") * upg_effect("research")))


func tartar_stages() -> Array:
	return balance.get("tartar_stages", [])


## 지금 열린 가장 높은 치석 단계 (1부터)
func max_stage() -> int:
	var best := 1
	var t := tier()
	for st in tartar_stages():
		if int(st.get("tier", st.id)) <= t:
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
	var t := tier()
	for a in balance.get("animals", []):
		if int(a.get("tier", 1)) <= t:
			out.append(String(a.id))
	return out


## 해금 단계: 캔 치석 양이 unlock_tiers 를 넘을 때마다 1씩 올라감 (동물과 치석이 같이 열림)
func tier() -> int:
	var t := 1
	var needs: Array = balance.get("unlock_tiers", [0])
	for i in needs.size():
		if tartar_run >= tier_need(i + 1):
			t = i + 1
	return t


func tier_need(t: int) -> float:
	var needs: Array = balance.get("unlock_tiers", [0])
	if t < 1 or t > needs.size():
		return INF
	return float(needs[t - 1]) * unlock_scale()


## 깎은 작업량을 치석 양으로 더함 (얇은 치석 같은 업그레이드로 작업량이 줄어도 캔 양은 그대로 셈)
func add_tartar(work: float) -> float:
	var amount := work / maxf(0.01, tartar_work_mult()) * float(balance.get("tartar_unit", 10))
	tartar_run += amount
	tartar_total += amount
	return amount


func add_patient() -> void:
	patients_total += 1


## 이 단계에서 새로 열리는 것: {"animals": [...], "stages": [...]}
func tier_contents(t: int) -> Dictionary:
	var an: Array[String] = []
	var st: Array[int] = []
	for a in balance.get("animals", []):
		if int(a.get("tier", 1)) == t:
			an.append(String(a.id))
	for s in tartar_stages():
		if int(s.get("tier", s.id)) == t:
			st.append(int(s.id))
	return {"animals": an, "stages": st}


## 다음에 열릴 것 (정산 화면 안내용): {"kind", "name", "need"} 또는 빈 값
func next_unlock() -> Dictionary:
	var t := tier() + 1
	var need := tier_need(t)
	if need == INF:
		return {}
	var c := tier_contents(t)
	return {"tier": t, "animals": c.animals, "stages": c.stages, "need": need}


func hospital_stage() -> int:
	return level("hospital")


func hospital_info() -> Dictionary:
	var hs: Array = balance.get("hospitals", [])
	return hs[clampi(hospital_stage(), 0, hs.size() - 1)] if not hs.is_empty() else {}


func unit_count() -> int:
	return 1 + level("unit")


## 모든 코인에 곱하는 배율: 병원 단계 × 원장 경력 × 치석 값
func income_mult() -> float:
	return float(hospital_info().get("mult", 1.0)) * (1.0 + perm_level("career") * float(get_perm("career").get("effect", 0.1))) * coin_mult()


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


## 스스로 이사(새로 병원 열기)는 황금 이빨을 하나라도 받을 수 있으면 언제든
func can_prestige() -> bool:
	return prestige_reward() >= 1


## 받을 황금 이빨 = √(이번 병원 누적 수익 / 나눔수), 적어도 (해금 단계 - 1)개
func prestige_reward() -> int:
	var by_money := int(floor(sqrt(run_total / float(balance.get("prestige", {}).get("divisor", 20000)))))
	return maxi(by_money, tier() - 1)


# --- 임대 계약: 정해진 날마다 임대료를 내고 연장하거나, 못 내면 이사 ------------------------

func lease_days() -> int:
	return int(balance.get("lease", {}).get("days", 7))


## 오늘을 포함해 계약이 며칠 남았는지 (만료일 = 1)
func lease_days_left() -> int:
	return lease_day0 + lease_days() - day


func is_lease_end() -> bool:
	return lease_days_left() <= 1


func can_pay_rent() -> bool:
	return coins >= rent_due


## 다음 계약 임대료 = 계약하는 날 하루 번 코인 × 계약 차례별 배수 (1.5배에서 2배까지 올라감. 첫 계약은 개원 기념 무료)
func next_rent() -> int:
	var rates: Array = balance.get("lease", {}).get("rates", [0])
	var r := float(rates[mini(lease_no, rates.size() - 1)])
	return int(ceil(last_day_earned * r))


## 임대료를 내고 계약 연장 (만료일 정산 뒤에 부름)
func renew_lease() -> bool:
	if not can_pay_rent():
		return false
	coins -= rent_due
	rent_due = next_rent()
	lease_no += 1
	lease_day0 = day + 1
	term_earned = 0.0
	save_game()
	return true


func island_name(n: int = -1) -> String:
	var names: Array = balance.get("prestige", {}).get("islands", ["새 동네"])
	var i := prestige_count if n < 0 else n
	return String(names[i % names.size()]) + ("" if i < names.size() else " %d" % (i / names.size() + 1))


## 새로 병원 열기: 코인, 업그레이드, 병원·치석 단계는 처음으로. 황금 이빨과 영구 업그레이드는 남음
# --- 엔딩 보스: 6단계가 다 열린 뒤 치석을 더 캐면 나타남. 제한 시간 안에 다 깨면 엔딩, 못 깨면 다시 개원 ---

func boss_info() -> Dictionary:
	return balance.get("boss", {})


## 보스가 나타나는 캔 치석 양 (다음 치석 연구로 줄어듦)
func boss_need() -> float:
	return float(boss_info().get("tartar_goal", 3000000)) * unlock_scale()


func boss_ready() -> bool:
	return not boss_info().is_empty() and tier() >= int(balance.get("unlock_tiers", []).size()) and tartar_run >= boss_need()


## 보스를 이기면: 이사할 때 받는 황금 이빨 + 보스 보너스, 이긴 횟수 +1, 새 마을에서 다시 시작
func boss_win_reward() -> int:
	return prestige_reward() + int(boss_info().get("golden_bonus", 30))


func do_boss_win() -> int:
	var got := boss_win_reward()
	golden += got
	boss_cleared += 1
	prestige_count += 1
	reset_run()
	return got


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
	tartar_run = 0.0
	for id in levels:
		levels[id] = 0
	# 손에 익은 도구: 긁는 힘이 두 번째 도구 레벨에서 시작
	levels["power"] = int(balance.get("tool_power_levels", [0, 0])[1]) * mini(perm_level("handy"), 1)
	levels["helper"] = perm_level("loyal")
	boss_announced = false
	_reset_lease()
	save_game()


func _reset_lease() -> void:
	lease_no = 1
	lease_day0 = 1
	term_earned = 0.0
	rent_due = 0
	last_day_earned = 0.0


func start_next_day() -> void:
	day += 1
	save_game()


func save_game() -> void:
	var data := {"coins": coins, "day": day, "levels": levels, "run_total": run_total, "lifetime_total": lifetime_total,
			"golden": golden, "perm_levels": perm_levels, "prestige_count": prestige_count,
			"seen_animals": seen_animals, "seen_stages": seen_stages, "tartar_run": tartar_run,
			"tartar_total": tartar_total, "patients_total": patients_total, "days_total": days_total,
			"lease_no": lease_no, "lease_day0": lease_day0, "term_earned": term_earned, "rent_due": rent_due, "last_day_earned": last_day_earned,
			"boss_announced": boss_announced, "boss_cleared": boss_cleared}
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
	seen_animals = parsed.get("seen_animals", [])
	tartar_run = float(parsed.get("tartar_run", 0.0))
	tartar_total = float(parsed.get("tartar_total", tartar_run))
	patients_total = int(parsed.get("patients_total", 0))
	days_total = int(parsed.get("days_total", maxi(0, day - 1)))
	lease_no = int(parsed.get("lease_no", 1))
	lease_day0 = int(parsed.get("lease_day0", 1))
	term_earned = float(parsed.get("term_earned", 0.0))
	rent_due = int(parsed.get("rent_due", 0))
	last_day_earned = float(parsed.get("last_day_earned", 0.0))
	boss_announced = bool(parsed.get("boss_announced", false))
	boss_cleared = int(parsed.get("boss_cleared", 0))
	seen_stages = []
	for st in parsed.get("seen_stages", []):
		seen_stages.append(int(st))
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
	tartar_run = 0.0
	tartar_total = 0.0
	patients_total = 0
	days_total = 0
	boss_cleared = 0
	boss_announced = false
	_reset_lease()
	# 갤러리(만난 동물·치석)는 새 게임을 해도 남김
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
