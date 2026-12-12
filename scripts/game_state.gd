extends Node
## 게임 전체 상태: 코인, 일차, 업그레이드 레벨, 저장과 불러오기.
## 수치는 data/balance.json 에서 읽으므로 코드를 고치지 않고 밸런스를 조정할 수 있다.

const SAVE_PATH := "user://save.json"
const BALANCE_PATH := "res://data/balance.json"

var balance: Dictionary = {}
var coins: int = 0
var day: int = 1
var levels: Dictionary = {}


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
	return float(balance.get("base_scrape_mult", 1.0)) * (1.0 + level("scaler") * float(get_upgrade("scaler").get("effect", 0.2)))


## 하루 진료 시간(초): 기본 + 진료 시간 연장 레벨 × 10초
func day_length() -> float:
	return float(balance.get("day_length_sec", 60)) + level("hours") * float(get_upgrade("hours").get("effect", 0))


## 정밀 팁: 이빨 하나를 다 깎았을 때 보너스가 2배가 될 확률
func crit_chance() -> float:
	return level("tip") * float(get_upgrade("tip").get("effect", 0.0))


func helper_count() -> int:
	return level("helper")


## 동물보건사가 깎는 속도 (사람 손 유니버설 팁 = 1.0 기준)
func helper_speed() -> float:
	return helper_count() * float(balance.get("helper_speed", 0.25))


func settle_day(earned: int) -> void:
	coins += earned
	save_game()


func start_next_day() -> void:
	day += 1
	save_game()


func save_game() -> void:
	var data := {"coins": coins, "day": day, "levels": levels}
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


func reset_save() -> void:
	coins = 0
	day = 1
	for id in levels:
		levels[id] = 0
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
