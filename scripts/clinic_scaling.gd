class_name ClinicScaling
extends ScalingMinigame
## 본편 스케일링 미니게임을 인크리멘탈용으로 바꾼 진료 화면.
##   - 손맛(입 그림, 칸 치석, 진동, 물 분사, 면 뒤집기)은 그대로. 비버테일 팁은 처음엔 없음
##   - 제한 시간, 점수, 등급, 감점(잇몸 염증, 이빨 손상)은 없음
##   - 위쪽 시간 막대 = 하루 남은 시간. 시간이 끝나면 day_finished
##   - 깎은 치석 양만큼 코인, 이빨 하나 끝나면 보너스, 환자 한 마리 끝나면 보너스
##   - 환자가 끝나면 걸어 나가고, 대기 의자의 다음 환자가 바로 올라옴
##   - 동물보건사는 남은 치석을 자동으로 깎음 (작은 스케일러로 보임)
## 원본은 scripts/original/scaling_minigame.gd (고치지 않고 그대로 둠).

signal coins_earned(amount: int)
signal patient_finished
signal day_finished
signal tier_unlocked(t: int)            # 캔 치석이 해금 목표를 넘음 (clinic.gd 가 해금 창을 띄움)
signal boss_unlocked                    # 6단계가 다 열린 뒤 캔 치석이 보스 목표를 넘음
signal boss_finished(won: bool)         # 보스 진료가 끝남: 다 깼으면 true, 시간이 다 되면 false

const SPECIES := ["puppy", "cat", "husky", "senior", "wolf", "panda", "mammoth", "sabertooth", "dino", "boss"]
const SPECIES_NAMES := {"puppy": "강아지", "cat": "고양이", "husky": "허스키", "senior": "노령견", "wolf": "늑대", "panda": "판다", "mammoth": "매머드", "sabertooth": "검치호랑이", "dino": "공룡", "boss": "화산 공룡왕"}
## 아직 그림이 없는 동물은 비슷한 동물 그림을 임시로 씀
const SPRITE_FALLBACK := {"mammoth": "panda", "sabertooth": "wolf"}
const STRIP_Y := 346.0                 # 아래 대기실 바닥선
const BENCH_POS := Vector2(80, 338)    # 대기 의자 가운데 아래
const WALK_SPEED := 70.0
const DOOR_X := 152.0                  # 진료실 문 가운데 (대기 의자 오른쪽)
var _entering := {}                    # 대기실에서 진료실 문으로 걸어가는 다음 환자 {sp, x, t, speed}
var _bubble_t := 0.0                   # "들어오세요~" 말풍선 남은 시간
const WALK_FRAMES := 8
## 도구 단계별 그림과 끝(치석에 닿는 점) 위치. 긁는 힘 레벨이 balance.json tool_power_levels 를 넘을 때마다 다음 도구로 바뀜
##   manual     1 수동: 전원도 물도 없음. 앞뒤로 긁는 손동작, 긁는 소리
##   sonic      2 소닉(압축 공기식): 느리고 둥글게(타원) 떨림, 낮게 웅웅거리는 소리, 물 조금, 뒤쪽에서 공기 새는 김
##   ultrasonic 3 초음파(전기식): 앞뒤 직선으로 아주 빠르게 떨림, 치석에 닿으면 탁탁 반동 + 링, 물 많이
##   fossil     4 화석 발굴기(치과용 미니 착암기): 앞뒤로 쿵쿵 찍음, 돌가루, 낮게 덜덜거리는 소리, 물 없음
##   laser      5 레이저: 떨림 없음, 끝에서 분홍 빛줄기와 불티, 높은 소리, 물 없음
##   nanobot    6 나노봇 분사기: 치석에서 조금 떨어진 곳에서 작은 로봇이 하나씩 스르륵 날아가 치석을 깨고 돌아옴, 윙윙 작동음, 사각사각 깨지는 소리, 물 없음
const TOOLS := ["manual", "sonic", "ultrasonic", "fossil", "laser", "nanobot"]
const TOOL_TIPS := {"manual": Vector2(0, 8), "sonic": Vector2(0, 11), "ultrasonic": Vector2(0, 9), "fossil": Vector2(0, 9), "laser": Vector2(0, 9), "nanobot": Vector2(0, 4)}
const TOOL_PITCH := {"sonic": 0.55, "ultrasonic": 1.0, "fossil": 0.32, "laser": 1.0, "nanobot": 1.0}
## 작동음: 소닉은 본편 진동음을 낮게, 초음파와 레이저는 귀가 편한 낮은 소리 (tools/make_tool_sounds.py)
const TOOL_LOOPS := {"ultrasonic": "res://assets/audio/tool_ultra_loop.wav", "laser": "res://assets/audio/tool_laser_loop.wav",
		"nanobot": "res://assets/audio/tool_nanobot_loop.wav"}
const TOOL_WATER := {"sonic": 0.5, "ultrasonic": 1.4}
const COL_LASER := Color("ff6fa8")

var day_length := 180.0
var today_earned := 0
var patients_today := 0
## 오늘 기록 (하루 정산 화면): 깬 치석 양, 치석 단계별 {count, coins}, 치료한 동물 순서대로 (옆 진료 포함)
var today_tartar := 0.0
var today_stages := {}
var today_species: Array[String] = []
var patient := "puppy"

var _queue: Array[String] = []
## 치트: 고른 동물/치석 단계 (빈 값/0 = 평소처럼 무작위·기본)
var cheat_species := ""
var cheat_tartar := 0
var patient_stage := 1                 # 지금 환자의 치석 단계 (data/balance.json tartar_stages)
var _stage_colors: Array = []
## 치과 유닛 추가: 옆 유닛 환자들 (동물보건사가 자동 치료). {sp, stage, work, done, pop}
var units: Array = []
const UNIT_BOX := Vector2(44, 26)
const UNIT_POS := Vector2(210, 306)    # 아래 줄 첫 미니 창 왼쪽 위
const UNIT_HELPER_EFF := 1.0           # 옆 유닛: 그 자리 보건사(최대 2명)가 화면 안 보건사와 같은 효율로 일한다고 간단히 계산
## 동물보건사 한 명 = 화면에 계속 보이는 보조 스케일러 하나. {pos(입 그림 좌표), target, has_target, wander_t}
var helpers: Array = []
var _walkers: Array = []               # 치료 끝나고 걸어 나가는 동물 {sp, x, t}
const WALLET_POS := Vector2(600, 316)  # 코인이 날아가 닿는 곳 (오른쪽 아래 "오늘 +N")
const COIN_POP_TIME := 0.3             # 튀어 오르는 시간
const COIN_FLY_TIME := 0.45            # 지갑까지 날아가는 시간
const COIN_MAX := 40                   # 화면에 동시에 날 수 있는 코인 수

var shown_today := 0                   # 지갑에 닿은 코인만 더한 "오늘" 숫자
var _coin_fx: Array = []               # {pos, vel, age, value, start}
var _today_pop := 1.0
var _coin_sfx_t := 0.0
var _hint_alpha := 0.0
var _hint_done := false
var _scrape_sfx_t := 0.0
var _last_scrape := 0
var _buzz_streams := {}                # 도구별 작동음
var _buzz_tool := ""
var _tool_anim := 0.0                  # 도구 떨림 시계: 긁는 속도 레벨만큼 빨리 감 (GameState.scrape_anim_rate)
var _manual_t := 0.0                   # 수동: 누른 순간부터 잰 시간 (긁기 박자)
var _was_pressing := false
var _stroke_sounded := false          # 수동: 이번 당기기에 긁는 소리를 냈는지
var _helper_scraping := false                  # 방금 쓴 긁는 소리 번호 (같은 소리 연속 방지)
var _buzz_var_t := 0.0                 # 진동음 무작위 변화 간격
var _buzz_var := 1.0                   # 지금 높낮이 배율 (목표)
var _buzz_var_now := 1.0
var _buzz_db := 0.0
var _hit_t := 0.0                      # 초음파 타격 간격
var _kick := 0.0                       # 초음파 반동 (1 → 0)
var _puffs: Array = []                 # 소닉 공기 김 {pos, age}
var _bots: Array = []                  # 나노봇 {from, to, t, state(0 나감, 1 깨기, 2 돌아옴), col, trail}
var _bot_launch_t := 0.0
var _nozzle := Vector2.ZERO             # 지금 나노봇 분사구(그림 끝) 화면 위치
var _puff_t := 0.0
var time_frozen := false              # 치트: 하루 시간 멈춤
var _coin_acc := 0.0
var unlocked_today: Array[String] = []  # 오늘 해금된 것 (정산 화면에 다시 보여 줌)
var _banner := ""                       # 해금 알림 띠
var _banner_t := 0.0
var _patient_coins := 0.0              # 지금 환자에게 번 코인 (의료 보험 계산용)
var _next_delay := -1.0
var _auto_cell := Vector2i(-1, -1)


func _ready() -> void:
	super._ready()
	for sp in SPECIES:
		var src := sprite_for(sp)
		_tex["sit_" + sp] = load("res://assets/sprites/%s_pose_sit.png" % src)
		for i in WALK_FRAMES:
			_try_load("walk_%s_%d" % [sp, i + 1], "res://assets/sprites/%s_walk_side_%d.png" % [src, i + 1])
	_try_load("bench", "res://assets/props/waiting_bench.png")
	_try_load("golden_tooth", "res://assets/ui/golden_tooth.png")
	for i in 4:
		_try_load("coin_%d" % (i + 1), "res://assets/ui/coin_%d.png" % (i + 1))
	for t in TOOLS:
		_try_load("tool_" + t, "res://assets/scaling/tool_%s.png" % t)
	_try_load("tool_nanobot_rot", "res://assets/scaling/tool_nanobot_rot.png")   # 게임 각도로 미리 돌린 그림 (도트가 덜 깨짐)
	_buzz_streams["sonic"] = _buzz.stream
	_buzz_streams["fossil"] = _buzz.stream     # 본편 진동음을 아주 낮게 = 덜덜덜
	for t in TOOL_LOOPS:
		var wav := load(TOOL_LOOPS[t]) as AudioStreamWAV
		if wav != null:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
			_buzz_streams[t] = wav


## 엔딩 보스 진료: 보스 한 마리만, 제한 시간 = balance boss.time_sec
var boss_mode := false


func start_boss_day() -> void:
	boss_mode = true
	start_day()


## 하루 시작: 첫 환자는 3-2-1 카운트다운과 함께
func start_day() -> void:
	day_length = float(GameState.boss_info().get("time_sec", 75)) if boss_mode else GameState.day_length()
	level_id = String(GameState.balance.get("level", "easy"))
	today_earned = 0
	shown_today = 0
	_coin_fx.clear()
	_hint_done = GameState.day > 1
	patients_today = 0
	today_tartar = 0.0
	today_stages.clear()
	today_species.clear()
	unlocked_today.clear()
	_coin_acc = 0.0
	_walkers.clear()
	_queue.clear()
	for i in 3:
		_queue.append(_random_animal())
	_setup_units()
	visible = true
	_prev_mouse_mode = Input.MOUSE_MODE_VISIBLE
	_time_left = day_length
	_next_patient(true)
	if boss_mode:
		_queue.clear()                     # 보스 날은 대기실이 비어 있음
		show_banner("엔딩 보스: %s!  %d초 안에 치석을 다 깨세요" % [SPECIES_NAMES.get(patient, ""), int(day_length)])


## 동물별 입 그림이 있으면 그걸 쓰고, 아직 없으면 개 입을 씀
static func sprite_for(animal: String) -> String:
	if ResourceLoader.exists("res://assets/sprites/%s_pose_sit.png" % animal):
		return animal
	return String(SPRITE_FALLBACK.get(animal, "puppy"))


static func mouth_for(animal: String) -> String:
	for a in [animal, String(SPRITE_FALLBACK.get(animal, "dog"))]:
		if ResourceLoader.exists("res://assets/scaling/mouth_%s_base.png" % a):
			return a
	return "dog"


func _next_patient(first := false) -> void:
	patient = _queue.pop_front()
	if cheat_species != "":
		patient = cheat_species
	_queue.append(_random_animal())
	_entering = {}
	patient_stage = cheat_tartar if cheat_tartar > 0 else _random_stage()
	if boss_mode:
		patient = String(GameState.boss_info().get("animal", "boss"))
		patient_stage = int(GameState.boss_info().get("stage", 7))
	GameState.mark_seen(patient, patient_stage)
	_stage_colors = []
	for shades in GameState.stage_info(patient_stage).get("colors", []):
		var row: Array = []
		for h in shades:
			row.append(Color(String(h)))
		_stage_colors.append(row)
	species = mouth_for(patient)
	var keep_time := _time_left
	_load_mouth()
	_setup_round()
	_time_left = keep_time
	if not first:
		_counting = 0.0
	_auto_cell = Vector2i(-1, -1)
	_next_delay = -1.0
	_patient_coins = 0.0


## 치석은 원본 _setup_round 안에서 만들어지므로, 만들기 직전에 동물·치석 단계에 맞춰 양과 단단함을 정함
func _generate_tartar(s: int, rng: RandomNumberGenerator) -> void:
	var a := GameState.animal_info(patient)
	_level = _level.duplicate()
	_level["teeth"] = int(a.get("teeth", 5))
	_level["work"] = float(GameState.stage_info(patient_stage).get("work", 1.0)) * float(a.get("work", 1.0)) * GameState.tartar_work_mult()
	super._generate_tartar(s, rng)


func _scrape_radius(tip: Dictionary) -> float:
	if _bolt_radius > 0.0:
		return _bolt_radius
	return GameState.helper_radius() if _helper_scraping else GameState.scrape_radius()


func _kind_colors() -> Array:
	return _stage_colors if _stage_colors.size() == 3 else KIND_COLORS


## 치석 단계마다 색만이 아니라 무늬도 다르게 그림 (data/balance.json tartar_stages 의 colors 가 단단함별 3색)
##   1 말랑한 플라크: 반투명하고 매끈, 밝은 점만   2 노란 치석: 오톨도톨 구멍 난 딱지
##   3 갈색 착색 치석: 물결 줄무늬 얼룩            4 잇몸 아래 치석: 어두운 얼룩 + 빨간 피 점
##   5 빙하기 얼음 치석: 대각선 결정면과 금        6 화석 치석: 모래 돌 + 암모나이트 화석 무늬
func _paint_cell(img: Image, c: Vector2i, kind: int, strength: float, rng: RandomNumberGenerator = null) -> void:
	if strength <= 0.0 or _stage_colors.size() != 3:
		super._paint_cell(img, c, kind, strength, rng)
		return
	var cols: Array = _stage_colors[kind]
	for y in CELL:
		for x in CELL:
			var p := c * CELL + Vector2i(x, y)
			if p.x >= _mw or p.y >= _mh:
				continue
			var col := tartar_pixel(patient_stage, p, cols)
			col.a = (0.55 + 0.3 * strength) if patient_stage == 1 else (0.78 + 0.22 * strength)
			img.set_pixel(p.x, p.y, col)


func sit_texture(animal: String) -> Texture2D:
	return _tex.get("sit_" + animal)


func tool_texture(id: String) -> Texture2D:
	return _tex.get("tool_" + id)


## 해금 창에 보여 줄 치석 조각 그림 (게임과 같은 무늬, 둥근 덩어리)
static func tartar_swatch(stage: int) -> Texture2D:
	var cols: Array = []
	var rows: Array = GameState.stage_info(stage).get("colors", [])
	if rows.size() >= 2:
		for h in rows[1]:
			cols.append(Color(String(h)))
	if cols.size() < 3:
		cols = [Color("d8b07a"), Color("a07a4a"), Color("f0d8a8")]
	var w := 26
	var h := 16
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var d := Vector2((x - w / 2.0 + 0.5) / (w / 2.0), (y - h / 2.0 + 0.5) / (h / 2.0))
			var edge := 1.0 + 0.12 * sin(x * 1.3) + 0.1 * cos(y * 1.7)
			if d.length() <= edge * 0.95:
				var col := tartar_pixel(stage, Vector2i(x, y), cols)
				if d.length() > edge * 0.8:
					col = col.darkened(0.25)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _hash01(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


static func tartar_pixel(stage: int, p: Vector2i, cols: Array) -> Color:
	var base: Color = cols[0]
	var dark: Color = cols[1]
	var light: Color = cols[2]
	var r := _hash01(p.x, p.y)
	match stage:
		1:
			return light if r < 0.1 else base
		2:
			var g := Vector2i(p.x / 4, p.y / 4)
			var lp := p - g * 4
			var rg := _hash01(g.x, g.y)
			if rg < 0.55 and lp == Vector2i(1 + int(rg * 4.0) % 2, 2):
				return dark.darkened(0.35)
			if lp.x == 0 and lp.y == 0:
				return light
			return dark if r < 0.15 else base
		3:
			var band := posmod(p.y + int(round(1.5 * sin(p.x * 0.45))), 4)
			if band == 0:
				return dark
			if r < 0.05:
				return dark.darkened(0.3)
			return light if band == 2 and r < 0.3 else base
		4:
			if r < 0.06:
				return Color("c8323c")
			var m := _hash01(p.x / 3, p.y / 3)
			return dark if m < 0.4 else (light if m > 0.85 else base)
		5:
			if posmod(p.x + p.y, 6) == 0:
				return light
			if posmod(p.x - 2 * p.y, 11) == 0:
				return dark.darkened(0.35)
			return dark if posmod(p.x + p.y, 6) >= 4 else base
		6:
			var g6 := Vector2i(p.x / 7, p.y / 7)
			if _hash01(g6.x + 31, g6.y + 17) < 0.3:
				var d := Vector2(p - g6 * 7) - Vector2(3, 3)
				var dist := d.length()
				var ang := atan2(d.y, d.x)
				var spiral := posmod(int(round(dist * 1.6 + ang * 0.9)), 3)
				if dist <= 3.3:
					return dark.darkened(0.3) if spiral == 0 else light
			return dark if r < 0.2 else (light if r > 0.92 else base)
		7:
			# 용암 흑요석: 검보라 바탕에 주황 용암 금이 지그재그로 갈라짐
			var crack := posmod(p.x + int(round(2.0 * sin(p.y * 0.7))) + int(_hash01(p.x / 5, p.y / 5) * 3.0), 7)
			if crack == 0:
				return light
			if crack == 1 and r < 0.5:
				return light.darkened(0.35)
			return dark if r < 0.3 else base
	return base


## 해금된 동물 중 무작위
func _random_animal() -> String:
	# weight 가 있으면 그만큼 자주/드물게 옴 (기본 1)
	var list := GameState.unlocked_animals()
	if list.is_empty():
		return "puppy"
	var total := 0.0
	for id in list:
		total += float(GameState.animal_info(id).get("weight", 1.0))
	var r := randf() * total
	for id in list:
		r -= float(GameState.animal_info(id).get("weight", 1.0))
		if r <= 0.0:
			return id
	return list[-1]


## 열린 가장 높은 치석이 60%, 나머지는 아래 단계에서 고르게
## 열린 치석 단계는 모두 같은 비율로 나옴. 중증 환자 의뢰 업그레이드가 가장 높은 단계 확률을 올림 (GameState.top_stage_chance)
func _random_stage() -> int:
	var top := GameState.max_stage()
	if top <= 1 or randf() < GameState.top_stage_chance():
		return top
	return randi_range(1, top - 1)


## 긁는 힘 ÷ 치석 단단함 으로 정해지는 깎이는 효율 (GameState.hardness_eff)
func stage_penalty(stage: int) -> float:
	return GameState.hardness_eff(stage)


## 이 환자에게서 나오는 모든 코인에 곱하는 배율: 치석 단계 × 동물 × 병원·원장 경력
func patient_mult(sp: String, stage: int) -> float:
	return float(GameState.stage_info(stage).get("reward", 1.0)) * float(GameState.animal_info(sp).get("reward", 1.0)) \
			* GameState.income_mult()


func _setup_round() -> void:
	super._setup_round()
	_level = _level.duplicate()
	_level["time"] = day_length            # 시간 막대 = 하루 길이

	_tooth_limit = INF                     # 이빨 손상 없음
	_margin_limit = INF                    # 치은 경계 염증 없음
	_place_gems()


# --- 감점 없음 ----------------------------------------------------------------

func _hit_gum(_lp: Vector2) -> void:
	pass


func _damage(_lp: Vector2) -> void:
	pass


func _mistake(_penalty: int) -> void:
	pass


# --- 코인 ---------------------------------------------------------------------

func _scrape(lp: Vector2, delta: float) -> void:
	if _bolt_radius > 0.0:
		_scrape_bolt(lp, delta)
		return
	# 수동: 당기는 동안(박자의 앞 70%)에만 깎임 → 손동작, 소리, 깎이는 순간이 맞음. 총 속도는 같게 1/0.7 배
	if current_tool() == "manual" and not _helper_scraping and _vibrating:
		if _manual_phase() >= 0.7:
			return
		delta /= 0.7
	var before := _removed_work
	var spd := GameState.helper_speed() if _helper_scraping else GameState.scrape_mult()
	var eff := GameState.hardness_eff(patient_stage, GameState.helper_power()) if _helper_scraping else stage_penalty(patient_stage)
	super._scrape(lp, delta * spd * eff)
	_add_coins((_removed_work - before) * float(GameState.balance.get("coin_per_work", 2.0)), _screen(lp, _side))
	note_tartar(_removed_work - before)
	_check_gems()


## 캔 치석 양을 더하고, 해금 단계가 오르면 알림
func note_tartar(work: float) -> void:
	if work <= 0.0:
		return
	var t0 := GameState.tier()
	today_tartar += GameState.add_tartar(work)
	for t in range(t0 + 1, GameState.tier() + 1):
		var line := tier_text(t)
		unlocked_today.append(line)
		tier_unlocked.emit(t)
	if not GameState.boss_announced and GameState.boss_ready():
		GameState.boss_announced = true
		unlocked_today.append("엔딩 보스 %s 출현!" % SPECIES_NAMES.get("boss", ""))
		boss_unlocked.emit()


## "새 손님 허스키 · 새 치석 2단계 (누런 치석)"
static func tier_text(t: int) -> String:
	var c := GameState.tier_contents(t)
	var parts: Array[String] = []
	for a in c.animals:
		parts.append("새 손님 " + String(SPECIES_NAMES.get(a, a)))
	for st in c.stages:
		parts.append("새 치석 %d단계 (%s)" % [st, GameState.stage_info(st).get("name", "")])
	return " · ".join(parts)


func show_banner(text: String) -> void:
	_banner = text
	_banner_t = 3.5
	Sfx.play("done")


func _blob_cleared(blob: int) -> void:
	super._blob_cleared(blob)
	var bonus := float(GameState.balance.get("tooth_bonus", 2)) * GameState.tooth_bonus_mult()
	var info: Dictionary = _blob_info[_side][blob]
	var pos := _screen(_tooth_centers.get(int(info["tooth"]), info["pos"]), _side)
	if randf() < GameState.crit_chance():
		bonus *= float(GameState.balance.get("crit_multiplier", 2))
		_popup(pos + Vector2(0, -30), "", "×2!", COL_YELLOW)
	_add_coins(bonus, pos)


## 점수제 제거(A안): 판정 글자(PERFECT/GREAT/GOOD)와 점수 "+N" 팝업은 띄우지 않음
func _popup(pos: Vector2, tex: String, text: String, color: Color, drift := -1.0) -> void:
	if tex.begins_with("word_") or text.begins_with("+") or text.begins_with("GREAT"):
		return
	super._popup(pos, tex, text, color, drift)


func removal_points() -> int:
	return 0


## from: 코인이 떨어질 화면 위치. 없으면 지갑 숫자에 바로 더함 (옆 유닛, 보험금)
## 떨어진 코인은 마우스를 가까이 대야 주움 (코인 자석으로 범위 넓어짐, 자동 수집이면 저절로 날아감).
## 줍기 전까지는 "오늘" 수입에 안 들어가고, 오래 두면(8초) 사라짐. 하루가 끝나면 남은 코인도 사라짐
func _add_coins(amount: float, from := Vector2.INF, raw := false) -> void:
	if not raw:
		amount *= patient_mult(patient, patient_stage)
	_patient_coins += amount
	_coin_acc += amount
	if _coin_acc < 1.0:
		return
	var whole := int(floor(_coin_acc))
	_coin_acc -= whole
	if from == Vector2.INF:
		_collect_value(whole)
		shown_today += whole
	else:
		_drop_coins(whole, from)


func _collect_value(v: int) -> void:
	today_earned += v
	coins_earned.emit(v)


## 코인이 통 튀어 올랐다가 근처 바닥에 떨어져 머묾. 큰 금액은 여러 개로 나눔 (최대 5개). 행운의 코인이면 두 배
func _drop_coins(value: int, from: Vector2) -> void:
	if _coin_fx.size() >= COIN_MAX:
		_collect_value(value)                  # 화면에 너무 많으면 바로 넣음
		shown_today += value
		return
	if randf() < GameState.lucky_coin_chance():
		value *= 2
		_popup(from + Vector2(0, -16), "", "코인 ×2!", COL_YELLOW)
	var n := clampi(value, 1, 5)
	for i in n:
		var part := value / n + (1 if i < value % n else 0)
		_coin_fx.append({"pos": from, "vel": Vector2(randf_range(-40, 40), randf_range(-90, -50)), "age": 0.0,
				"value": part, "start": from, "ground": from.y + randf_range(4.0, 12.0), "state": "drop", "fly": 0.0})


## 떨어진 코인 전부 줍기 (치트, 테스트)
func collect_all_coins() -> void:
	for c in _coin_fx:
		if c.state == "drop":
			_pick_coin(c)


func _pick_coin(c: Dictionary) -> void:
	c.state = "fly"
	c.start = c.pos
	c.fly = 0.0
	_collect_value(int(c.value))


func _update_coins(delta: float) -> void:
	_today_pop += delta
	_coin_sfx_t -= delta
	var mouse := get_viewport().get_mouse_position()
	var reach := GameState.pickup_radius()
	var auto := GameState.auto_collect_delay()
	var expire := float(GameState.balance.get("coin_expire_sec", 8))
	for c in _coin_fx:
		c.age += delta
		if c.state == "drop":
			if c.pos.y < c.ground or c.vel.y < 0.0:
				c.vel.y += 420.0 * delta
				c.pos += c.vel * delta
				if c.pos.y >= c.ground and c.vel.y > 0.0:
					c.pos.y = c.ground
					c.vel = Vector2(c.vel.x * 0.4, -c.vel.y * 0.3) if c.vel.y > 40.0 else Vector2.ZERO
			if c.age > 0.15 and ((c.pos as Vector2).distance_to(mouse) <= reach or (auto >= 0.0 and c.age >= auto)):
				_pick_coin(c)
				if _coin_sfx_t <= 0.0:
					Sfx.play("menu_move", -10.0)
					_coin_sfx_t = 0.05
			elif auto < 0.0 and c.age > expire:
				c.value = 0                    # 너무 오래 두어 사라짐
		else:
			c.fly += delta
			var t := clampf(c.fly / COIN_FLY_TIME, 0.0, 1.0)
			c.pos = (c.start as Vector2).lerp(WALLET_POS, t * t)
			if t >= 1.0:
				shown_today += int(c.value)
				c.value = 0
				_today_pop = 0.0
	_coin_fx = _coin_fx.filter(func(c): return int(c.value) > 0)
	if _coin_fx.is_empty():
		shown_today = today_earned


## 환자 끝(두 면 모두 깨끗) 또는 하루 끝(시간 0)
func _end_round() -> void:
	_vibrating = false
	_buzz.stop()
	if boss_mode:
		# 보스: 다 깼으면 승리, 시간이 다 되어 끝났으면 실패. 어느 쪽이든 오늘 진료는 여기서 끝
		var won := _time_left > 0.0
		if won:
			_add_fx("sparkle", 5, Vector2(320, 170), 0.8, 3.0)
			_record_patient(patient, patient_stage, _patient_coins)
		_running = false
		boss_mode = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Sfx.play("done")
		boss_finished.emit(won)
		return
	if _time_left <= 0.0:
		_running = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		day_finished.emit()
		return
	_running = false
	patients_today += 1
	var pb := float(GameState.balance.get("patient_bonus", 5)) * GameState.finish_bonus_mult()
	_add_coins(pb, Vector2(320, 180))
	_popup(Vector2(320, 180), "", "치료 완료!  +%s" % GameState.format_number(pb * patient_mult(patient, patient_stage)), COL_MINT)
	var insured := floorf(_patient_coins * GameState.insurance_rate())
	if insured >= 1.0:
		_add_coins(insured, Vector2.INF, true)
		_popup(Vector2(320, 198), "", "보험금  +%s" % GameState.format_number(insured), COL_YELLOW)
	_add_fx("sparkle", 5, Vector2(320, 170), 0.6, 2.0)
	Sfx.play("done")
	_record_patient(patient, patient_stage, _patient_coins)
	_walkers.append({"sp": patient, "x": 320.0, "t": 0.0})
	_next_delay = GameState.patient_delay()
	# 다음 환자를 부름: 말풍선 + 의자에서 문까지 걸어감 (대기 시간 안에 도착하게)
	_bubble_t = 1.3
	if not _queue.is_empty():
		var from := BENCH_POS.x - 26.0
		_entering = {"sp": _queue[0], "x": from, "t": 0.0, "speed": maxf(WALK_SPEED, (DOOR_X - from) / maxf(0.2, _next_delay))}
	patient_finished.emit()


func _process(delta: float) -> void:
	var keep_time := _time_left
	super._process(delta)
	if time_frozen and _running:
		_time_left = keep_time
	if not visible:
		return
	# 환자 사이에도 하루 시간은 흐름
	if _next_delay >= 0.0:
		if not time_frozen:
			_time_left -= delta
		_next_delay -= delta
		if _time_left <= 0.0:
			_time_left = 0.0
			_next_delay = -1.0
			_end_round()
		elif _next_delay < 0.0:
			_next_patient()
	_update_helpers(delta)
	_update_units(delta)
	_update_coins(delta)
	_update_hint(delta)
	_update_tool_sound(delta)
	_bubble_t = maxf(0.0, _bubble_t - delta)
	_banner_t = maxf(0.0, _banner_t - delta)
	if not _entering.is_empty():
		_entering.t += delta
		_entering.x = minf(DOOR_X, float(_entering.x) + float(_entering.speed) * delta)
	for w in _walkers:
		w.t += delta
		w.x += WALK_SPEED * delta
	_walkers = _walkers.filter(func(w): return w.x < 700.0)


# --- 치과 유닛 추가: 옆 유닛 (임시 표시: 아래 줄 작은 창, 동물보건사가 자동 치료) -------------

func _setup_units() -> void:
	units.clear()
	for i in GameState.unit_count() - 1:
		units.append(_new_unit_patient())


## 치료 끝난 환자를 오늘 기록과 누적 기록에 남김
func _record_patient(sp: String, stage: int, coins: float) -> void:
	var row: Dictionary = today_stages.get(stage, {"count": 0, "coins": 0.0})
	row.count = int(row.count) + 1
	row.coins = float(row.coins) + coins
	today_stages[stage] = row
	today_species.append(sp)
	GameState.add_patient()


func _new_unit_patient() -> Dictionary:
	var sp := _random_animal()
	var st := _random_stage()
	var a := GameState.animal_info(sp)
	var work := 2.0 * float(a.get("teeth", 5)) * float(GameState.stage_info(st).get("work", 1.0)) * float(a.get("work", 1.0)) * GameState.tartar_work_mult()
	return {"sp": sp, "stage": st, "work": work, "done": 0.0, "pop": 9.0}


## 한 마리 다 치료하면 본 유닛과 같은 계산으로 코인 (깎은 양 + 이빨 보너스 + 치료 완료 보너스)
func unit_reward(u: Dictionary) -> float:
	var teeth := 2.0 * float(GameState.animal_info(u.sp).get("teeth", 5))
	var raw := float(u.work) * float(GameState.balance.get("coin_per_work", 2.0)) \
			+ teeth * float(GameState.balance.get("tooth_bonus", 2)) * GameState.tooth_bonus_mult() \
			+ float(GameState.balance.get("patient_bonus", 5)) * GameState.finish_bonus_mult()
	return raw * patient_mult(u.sp, int(u.stage)) * (1.0 + GameState.insurance_rate())


func _update_units(delta: float) -> void:
	if units.size() != GameState.unit_count() - 1:
		while units.size() < GameState.unit_count() - 1:
			units.append(_new_unit_patient())
		units.resize(GameState.unit_count() - 1)
	# 유닛마다 그 자리에 배치된 보건사(최대 2명)만 일함 (GameState.helpers_at_unit)
	var one := GameState.helper_speed() * UNIT_HELPER_EFF * (0.5 + 0.5 * GameState.helper_focus())
	for i in units.size():
		var u: Dictionary = units[i]
		var speed := one * GameState.helpers_at_unit(i)
		u.pop += delta
		if not _running and _next_delay < 0.0:
			continue
		if speed <= 0.0:
			continue
		u.done += speed * GameState.hardness_eff(int(u.stage), GameState.helper_power()) * minf(2.0, pow(GameState.helper_radius() / 6.0, 2.0)) * delta
		if u.done >= u.work:
			note_tartar(float(u.work))
			var c := unit_reward(u)
			var box := _unit_rect(i)
			_add_coins(c, Vector2.INF, true)
			_record_patient(String(u.sp), int(u.stage), c)
			_popup(box.position + Vector2(UNIT_BOX.x / 2, -6), "", "+%s" % GameState.format_number(c), COL_MINT)
			units[i] = _new_unit_patient()
			units[i].pop = 0.0


func _unit_rect(i: int) -> Rect2:
	return Rect2(UNIT_POS + Vector2(i * (UNIT_BOX.x + 4), 0), UNIT_BOX)


func _draw_units() -> void:
	for i in units.size():
		var u: Dictionary = units[i]
		var r := _unit_rect(i)
		_canvas.draw_rect(r, Color("2c3350"))
		_canvas.draw_rect(r, Color("7cc4f0") if u.pop > 0.3 else COL_YELLOW, false, 1.0)
		var key := "sit_" + String(u.sp)
		var tex: Texture2D = _tex.get(key)
		if tex != null:
			var sc := minf(1.0, 20.0 / tex.get_height())
			_canvas.draw_texture_rect(tex, Rect2(r.position + Vector2(2, 2), tex.get_size() * sc), false)
		_text(r.position + Vector2(24, 10), "%d단계" % int(u.stage), 7, COL_SUB)
		var f := clampf(float(u.done) / maxf(0.001, float(u.work)), 0.0, 1.0)
		_canvas.draw_rect(Rect2(r.position + Vector2(24, 15), Vector2(17, 4)), COL_NAVY)
		_canvas.draw_rect(Rect2(r.position + Vector2(24, 15), Vector2(17 * f, 4)), COL_MINT)
		var n := GameState.helpers_at_unit(i)
		if n == 0:
			_text(r.position + Vector2(2, 24), "보건사 필요", 7, COL_YELLOW)
		else:
			_text(r.position + Vector2(2, 24), "보건사 %d명" % n, 7, COL_MINT)


## 동물보건사: 한 명마다 보조 스케일러 하나가 입 안을 돌아다니며 치석을 긁음 (항상 화면에 보임).
## 꼼꼼함이 낮으면 엉뚱한 이빨로 가서 잠깐 헤매다 다시 찾음. 속도 업그레이드로 긁기·이동이 빨라짐
func _update_helpers(delta: float) -> void:
	# 본 진료 의자 입 안에는 2명까지만 (나머지는 옆 유닛에서 일함)
	while helpers.size() < GameState.helpers_main():
		var start := Vector2(_mw * (0.3 + 0.4 * randf()), _mh * 0.5) if _mw > 0 else Vector2.ZERO
		helpers.append({"pos": start, "target": start, "has_target": false, "wander_t": 0.0, "scraping": false})
	if helpers.size() > GameState.helpers_main():
		helpers.resize(GameState.helpers_main())
	var active := _running and _counting <= 0.0 and _flip_t < 0.0
	for h in helpers:
		h.scraping = false
		if not active:
			continue
		var cells: Dictionary = _cells[_side]
		if cells.is_empty():
			continue
		var cell := Vector2i((Vector2(h.target) / CELL).floor())
		var target_ok: bool = h.has_target and (cells.has(cell) or float(h.wander_t) > 0.0)
		if not target_ok:
			_pick_helper_target(h, cells)
		var to: Vector2 = Vector2(h.target) - Vector2(h.pos)
		var step := GameState.helper_move() * delta
		if to.length() > step:
			h.pos = Vector2(h.pos) + to.normalized() * step
			continue
		h.pos = h.target
		if float(h.wander_t) > 0.0:
			h.wander_t = float(h.wander_t) - delta          # 헤매는 중: 치석 없는 곳에서 잠깐 머뭇
			if float(h.wander_t) <= 0.0:
				h.has_target = false
			continue
		h.scraping = true
		_helper_scraping = true
		_scrape(h.pos, delta)
		_helper_scraping = false


func _pick_helper_target(h: Dictionary, cells: Dictionary) -> void:
	h.has_target = true
	h.wander_t = 0.0
	if randf() < GameState.helper_focus():
		# 가장 가까운 치석 칸
		var best := Vector2.ZERO
		var best_d := INF
		for c in cells:
			var p := Vector2(c * CELL) + Vector2(1.5, 1.5)
			var d := p.distance_squared_to(h.pos)
			if d < best_d:
				best_d = d
				best = p
		h.target = best
	elif not _tooth_cells.is_empty() and randf() < 0.6:
		# 엉뚱한 이빨로 가서 잠깐 헤맴
		var t: Array = _tooth_cells[_tooth_cells.keys().pick_random()]
		h.target = Vector2(t.pick_random() * CELL) + Vector2(1.5, 1.5)
		h.wander_t = randf_range(0.4, 0.9)
	else:
		# 아무 치석 칸 (멀 수도 있음)
		h.target = Vector2(cells.keys().pick_random() * CELL) + Vector2(1.5, 1.5)


# --- 화면 ---------------------------------------------------------------------

func _draw_game() -> void:
	super._draw_game()
	if _mw == 0:
		return
	_draw_gems()
	# 위쪽 바 왼쪽 제목 자리를 "N일차 진료 · 환자 이름" 으로
	# 맨 왼쪽 칸(17x17)은 설정 버튼 자리 (clinic.gd GearButton), 제목은 그 오른쪽
	var title_rect := Rect2(BAR_POS + Vector2(28, 5), Vector2(166, 17))
	_canvas.draw_rect(title_rect, COL_NAVY)
	_text(BAR_POS + Vector2(31, 17), "%s · %s · %s" % [tr("HUD_TITLE") % GameState.day, SPECIES_NAMES.get(patient, ""),
			GameState.stage_info(patient_stage).get("name", "")], 9, COL_TEXT, 160.0, HORIZONTAL_ALIGNMENT_CENTER)
	if stage_penalty(patient_stage) < 1.0 and _running:
		_text(Vector2(170, 76), "치석이 너무 단단해서 거의 안 깎여요. 스케일러 강화 필요 (힘 %s / %s)" % [_fmt1(GameState.power()), _fmt1(GameState.stage_hardness(patient_stage))],
				9, COL_YELLOW, 300.0, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_hud() -> void:
	# 원본의 점수/콤보/치아 시간 대신: 아래 대기실 줄 + 코인
	_canvas.draw_rect(Rect2(0, 300, 640, 60), Color(0.05, 0.06, 0.11, 1.0))
	_canvas.draw_rect(Rect2(0, STRIP_Y, 640, 1), Color("2c3350"))
	_text(Vector2(8, 326), tr("HUD_WAITING"), 9, COL_SUB)
	_blit("bench", BENCH_POS - Vector2(0, 19))
	_draw_door()
	var skip := 1 if not _entering.is_empty() else 0       # 문으로 걸어가는 중인 환자는 의자에서 뺌
	for i in range(skip, mini(_queue.size(), 3)):
		var key := "sit_" + _queue[i]
		var tex: Texture2D = _tex.get(key)
		if tex != null:
			var bottom := BENCH_POS + Vector2(-26 + (i - skip) * 26, -14)
			_blit(key, bottom - Vector2(0, tex.get_height() / 2.0))
	if not _entering.is_empty() and float(_entering.x) < DOOR_X - 1.0:
		var ek := "walk_%s_%d" % [_entering.sp, int(float(_entering.t) * 16.0) % WALK_FRAMES + 1]
		var et: Texture2D = _tex.get(ek)
		if et != null:
			_blit(ek, Vector2(float(_entering.x), STRIP_Y - et.get_height() / 2.0), Vector2(-1, 1))
	if _bubble_t > 0.0:
		_draw_bubble(Vector2(DOOR_X, 302), "들어오세요~", minf(1.0, _bubble_t * 4.0))
	for w in _walkers:
		var frame := int(w.t * 16.0) % WALK_FRAMES + 1
		var key := "walk_%s_%d" % [w.sp, frame]
		var tex: Texture2D = _tex.get(key)
		if tex != null:
			# 옆모습은 왼쪽을 보므로 오른쪽으로 걸을 때 좌우 반전
			_blit(key, Vector2(w.x, STRIP_Y - tex.get_height() / 2.0), Vector2(-1, 1))
	var right := 622.0
	var bump := int(round(3.0 * exp(-_today_pop * 10.0)))
	var today_text := tr("HUD_TODAY") % GameState.format_number(shown_today)
	_text(Vector2(right - 200, 322), today_text, 13 + bump, COL_YELLOW, 200.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var tw := ThemeDB.fallback_font.get_string_size(today_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13 + bump).x
	_draw_coin(Vector2(right - tw - 9, 317))
	var wallet := tr("HUD_WALLET") % GameState.format_number(GameState.coins)
	_text(Vector2(right - 200, 340), wallet, 10, COL_SUB, 200.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# 황금 이빨 (병원을 새로 열 때 받는 영구 화폐): 보유 코인 왼쪽
	var gold_text := "%d" % GameState.golden
	var ww := ThemeDB.fallback_font.get_string_size(wallet, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var gx := right - ww - 14.0
	_text(Vector2(gx - 60, 340), gold_text, 10, COL_YELLOW, 60.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var gw := ThemeDB.fallback_font.get_string_size(gold_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_blit("golden_tooth", Vector2(gx - gw - 9, 336))
	if GameState.helper_count() > 0:
		_text(Vector2(right - 380, 340), tr("HUD_HELPERS") % GameState.helper_count(), 10, COL_MINT, 160.0, HORIZONTAL_ALIGNMENT_RIGHT)
		_draw_helper_tool()
	_draw_units()
	_draw_hint()
	for c in _coin_fx:
		_draw_coin(c.pos, float(c.age))
	# 코인 줍는 범위 (자석 업그레이드 확인용, 떨어진 코인이 있을 때만 흐리게)
	if _coin_fx.any(func(c): return c.state == "drop"):
		_canvas.draw_arc(get_viewport().get_mouse_position(), GameState.pickup_radius(), 0, TAU, 24, Color(COL_YELLOW, 0.25), 1.0)
	_draw_banner()
	_draw_last_seconds()


## 하루 진료 5초 남았을 때부터 화면 가운데에 남은 초를 크고 반투명하게 (초가 바뀔 때마다 살짝 커졌다 작아짐)
const LAST_SECONDS := 5.0
func _draw_last_seconds() -> void:
	if not _running or _counting > 0.0 or _time_left <= 0.0 or _time_left > LAST_SECONDS:
		return
	var n := int(ceil(_time_left))
	var frac: float = float(_time_left) - floor(float(_time_left))            # 1 → 0 으로 줄어듦 (막 바뀐 순간 1)
	var pop := 1.0 + 0.25 * pow(maxf(0.0, frac - 0.75) / 0.25, 2.0)
	var size := int(round(96.0 * pop))
	var col := Color(1.0, 0.45, 0.4, 0.55) if n <= 3 else Color(1, 1, 1, 0.5)
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var pos := Vector2(320.0 - w.x / 2.0, 180.0 + size * 0.35)
	_canvas.draw_string_outline(font, pos, str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8, Color(COL_NAVY, col.a * 0.6))
	_canvas.draw_string(font, pos, str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## 해금 알림 띠 (화면 위쪽 가운데, 3.5초)
func _draw_banner() -> void:
	if _banner_t <= 0.0 or _banner == "":
		return
	var a := minf(1.0, _banner_t * 3.0) * minf(1.0, (3.5 - _banner_t) * 6.0 + 0.2)
	var w := ThemeDB.fallback_font.get_string_size(_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 24.0
	var r := Rect2(320.0 - w / 2.0, 84.0, w, 22.0)
	_canvas.draw_rect(r, Color(0.08, 0.09, 0.16, 0.92 * a))
	_canvas.draw_rect(r, Color(COL_YELLOW, a), false, 1.0)
	_text(r.position + Vector2(0, 15), _banner, 11, Color(COL_YELLOW, a), w, HORIZONTAL_ALIGNMENT_CENTER)


## 진료실 문 (임시 그림): 다음 환자가 지나갈 때 열림
func _draw_door() -> void:
	var r := Rect2(DOOR_X - 10, 312, 20, STRIP_Y - 312)
	_canvas.draw_rect(r.grow(2), Color("2c3350"))
	var open := not _entering.is_empty() or _bubble_t > 0.0
	if open:
		_canvas.draw_rect(r, Color("0b0d16"))
		_canvas.draw_rect(Rect2(r.position + Vector2(r.size.x - 5, 0), Vector2(5, r.size.y)), Color("7cc4f0"))   # 젖혀진 문짝
	else:
		_canvas.draw_rect(r, Color("7cc4f0"))
		_canvas.draw_rect(Rect2(r.position + Vector2(3, 4), Vector2(14, 8)), Color("c9e6f8"))           # 작은 창
		_canvas.draw_circle(r.position + Vector2(15, 20), 1.2, Color("1f2233"))                        # 손잡이
	_text(Vector2(DOOR_X - 14, 309), "진료실", 7, COL_SUB, 28.0, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_bubble(tip: Vector2, text: String, alpha: float) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10
	var box := Rect2(tip + Vector2(-w / 2.0, -26), Vector2(w, 16)).abs()
	box.position = box.position.round()
	_canvas.draw_rect(box, Color(1, 1, 1, 0.95 * alpha))
	_canvas.draw_colored_polygon(PackedVector2Array([tip + Vector2(-3, -10), tip + Vector2(3, -10), tip + Vector2(0, -5)]), Color(1, 1, 1, 0.95 * alpha))
	_canvas.draw_string(font, box.position + Vector2(5, 12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(COL_NAVY, alpha))


## 발바닥 코인 (assets/ui/coin_1~4, 돌면서 날아감). 그림이 없으면 임시 동전
func _draw_coin(p: Vector2, age := 0.0) -> void:
	p = p.round()
	var key := "coin_%d" % (int(age * 12.0) % 4 + 1)
	if _tex.has(key):
		_blit(key, p)
		return
	_canvas.draw_circle(p, 4.5, Color("7a4a12"))
	_canvas.draw_circle(p, 3.5, Color("f2c94c"))
	_canvas.draw_rect(Rect2(p + Vector2(-1, -2), Vector2(2, 3)), Color("fff8e0"))
	_canvas.draw_rect(Rect2(p + Vector2(-2, -2), Vector2(1, 1)), Color("fff8e0"))
	_canvas.draw_rect(Rect2(p + Vector2(1, -2), Vector2(1, 1)), Color("fff8e0"))


## 1일차 첫 환자: 조작 안내. 치석을 조금 깎으면 사라짐
func _update_hint(delta: float) -> void:
	if not _hint_done and _removed_work > 0.6:
		_hint_done = true
	var want := not _hint_done and _running and _counting <= 0.0
	_hint_alpha = move_toward(_hint_alpha, 1.0 if want else 0.0, delta * 3.0)


func _draw_hint() -> void:
	if _hint_alpha <= 0.0:
		return
	var blink := 0.75 + 0.25 * sin(_anim * 6.0)
	var rect := Rect2(170, 72, 300, 38)
	_canvas.draw_rect(rect, Color(COL_NAVY, 0.85 * _hint_alpha))
	_canvas.draw_rect(rect, Color(COL_MINT, 0.9 * _hint_alpha), false, 1.0)
	_text(rect.position + Vector2(0, 16), tr("HINT_SCRUB"), 11, Color(COL_TEXT, _hint_alpha * blink), rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text(rect.position + Vector2(0, 31), tr("HINT_FLIP"), 9, Color(COL_SUB, _hint_alpha), rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## 동물보건사가 깎고 있는 자리에 작은 스케일러 (반투명)
func _draw_helper_tool() -> void:
	if _mw == 0:
		return
	var tool := String(TOOLS[clampi(GameState.helper_tool_tier(), 0, TOOLS.size() - 1)])
	var tex: Texture2D = _tex.get("tool_" + tool)
	for i in helpers.size():
		var h: Dictionary = helpers[i]
		var p := _screen(h.pos, _side)
		if h.scraping:
			p += Vector2(sin(_anim * 40.0 + i) * 0.6, 0)        # 긁는 중: 살짝 떨림
		var tint := Color(0.85, 0.95, 1.0, 0.9)
		if tex != null:
			# 동물보건사 도구 (작게, 원장님 도구와 같은 그림)
			_canvas.draw_set_transform(p, SCALER_ANGLE, Vector2(0.65, 0.65))
			_canvas.draw_texture(tex, -TOOL_TIPS.get(tool, Vector2.ZERO), tint)
			_canvas.draw_set_transform(Vector2.ZERO)
		else:
			_blit("scaler_1", p + Vector2(30, -12) * 0.6, Vector2(0.6, 0.6), tint, SCALER_ANGLE)


## 비버테일 팁은 처음엔 없음 (나중에 아이템으로 넣을 수 있게 원본 코드는 그대로 둠). 팁 버튼도 숨김
func _toggle_tip() -> void:
	pass


func _tip_button_rect() -> Rect2:
	return Rect2(-100, -100, 0, 0)


## 원본의 Esc(포기) 대신 아무것도 안 함. 나머지 입력(면 뒤집기, 팁 바꾸기)은 그대로
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)


# --- 치트 (F2 창에서 부름) ------------------------------------------------------

## 지금 환자의 치석을 두 면 모두 한 번에 깎음 (코인도 깎은 만큼 들어옴)
func cheat_clear_patient() -> void:
	if not _running:
		return
	_counting = 0.0
	for s in 2:
		_side = s
		var guard := 0
		while not (_cells[s] as Dictionary).is_empty() and guard < 5000:
			var c: Vector2i = (_cells[s] as Dictionary).keys()[0]
			_scrape(Vector2(c * CELL) + Vector2(1.5, 1.5), 50.0)
			guard += 1
	collect_all_coins()


## 고른 동물·치석으로 지금 환자를 바로 바꿈 (환자 사이 대기 중이면 바로 다음 환자를 부름)
func cheat_restart_patient() -> void:
	if not visible or (not _running and _next_delay < 0.0):
		return                                 # 정산 중: 다음 날 첫 환자부터 적용
	_queue.push_front(cheat_species if cheat_species != "" else patient)
	var keep_counting := _counting
	_next_patient()
	_counting = keep_counting


func cheat_end_day() -> void:
	if not visible or (not _running and _next_delay < 0.0):
		return
	_next_delay = -1.0
	_time_left = 0.0
	_end_round()


func current_tool() -> String:
	return String(TOOLS[clampi(GameState.tool_tier(), 0, TOOLS.size() - 1)])


## 도구마다 소리: 수동은 진동음 없이 치석에 닿을 때 긁는 소리, 나머지는 높낮이만 다름
func _update_tool_sound(delta: float) -> void:
	var tool := current_tool()
	if _vibrating:
		_tool_anim += delta * GameState.scrape_anim_rate()
	_scrape_sfx_t -= delta
	# 원본은 누르고 있는 동안 매 프레임 진동음을 켜므로, 수동일 때는 아예 소리를 꺼 둠 (짧게 새는 소리 방지)
	# 진동음도 단조롭지 않게: 0.15~0.4초마다 높낮이(±5%)와 크기(±2dB)를 무작위로 바꾸고 부드럽게 따라감
	_buzz_var_t -= delta
	if _buzz_var_t <= 0.0:
		_buzz_var = randf_range(0.95, 1.05)
		_buzz_db = randf_range(-2.0, 1.0)
		_buzz_var_t = randf_range(0.15, 0.4)
	_buzz_var_now = lerpf(_buzz_var_now, _buzz_var, minf(1.0, delta * 10.0))
	_buzz.volume_db = -80.0 if tool == "manual" else (-12.0 if TOOL_LOOPS.has(tool) else -14.0 + _buzz_db)
	if tool != _buzz_tool and _buzz_streams.has(tool):
		var was := _buzz.playing
		_buzz.stream = _buzz_streams[tool]
		_buzz_tool = tool
		if was:
			_buzz.play()
	if tool == "manual":
		if _buzz.playing:
			_buzz.stop()
		# 긁기 박자: 누른 순간 0 에서 시작, 한 번 당길 때(박자가 0 으로 돌아올 때)마다 소리와 부스러기
		var pressing := _vibrating and _running
		var before_ph := _manual_phase()
		if pressing and not _was_pressing:
			_manual_t = 0.0
			before_ph = 1.0
		if pressing:
			_manual_t += delta * GameState.scrape_anim_rate()
		var stroke_start := pressing and (_manual_phase() < before_ph)
		_was_pressing = pressing
		if stroke_start:
			_stroke_sounded = false
		# 당기는 동안(앞 70%) 처음 치석에 닿는 순간 한 번 소리 (박자 시작에 치석 밖이었어도 빠지지 않게)
		if pressing and not _stroke_sounded and _manual_phase() < 0.7 and _tip_on_tartar():
			_stroke_sounded = true
			var pick := randi_range(1, 5)
			if pick >= _last_scrape:
				pick += 1                              # 1~6 중 방금 것만 빼고 무작위
			_last_scrape = pick
			Sfx.play("scrape_%d" % pick, -6.0 + randf_range(-1.5, 1.0))
			for i in 2 + int(GameState.speed_fx() - 0.5):
				_spawn_bit(_tip, randi_range(0, 2))
	elif _buzz.playing:
		# 긁는 속도가 오를수록 진동음도 조금 높아짐 (최대 +16%)
		var pitch := float(TOOL_PITCH.get(tool, 1.0)) * (1.04 if _on_tartar else 1.0) * (1.0 + 0.08 * (GameState.speed_fx() - 1.0))
		if tool == "sonic":
			pitch *= 1.0 + 0.06 * sin(_anim * 9.0)       # 웅웅 (느리게 출렁)
		if TOOL_LOOPS.has(tool):
			# 초음파·레이저는 녹음한 소리를 원본 그대로 들려줌 (높낮이 변화 없음)
			_buzz.pitch_scale = 1.0
		else:
			_buzz.pitch_scale = pitch * _buzz_var_now
	_update_tool_fx(delta, tool)


## 도구별 손맛 효과
func _update_tool_fx(delta: float, tool: String) -> void:
	_kick = maxf(0.0, _kick - delta * 9.0)
	_hit_t -= delta
	_puff_t -= delta
	for pf in _puffs:
		pf.age += delta
		pf.pos += Vector2(randf_range(-6, 6), -14.0) * delta
	_puffs = _puffs.filter(func(pf): return float(pf.age) < 0.5)
	_update_bots(delta, tool == "nanobot" and _vibrating and _running)
	for bt in _bolts:
		bt.age += delta
	_bolts = _bolts.filter(func(bt): return float(bt.age) < BOLT_LIFE)
	if not _vibrating or not _running:
		return
	_update_lightning(delta)
	var axis := Vector2.RIGHT.rotated(SCALER_ANGLE)
	# 긁는 속도가 눈에 보이게: 타격·부스러기 간격을 speed_fx 만큼 줄이고, 치석에 닿아 있으면 하얀 속도 불꽃이 튐
	var fx := GameState.speed_fx()
	_emit_speed_sparks(delta, fx)
	match tool:
		"sonic":
			# 뒤쪽(손잡이 끝)에서 공기가 새는 김, 치석은 가끔 조금씩 떨어짐
			if _puff_t <= 0.0:
				_puffs.append({"pos": _tip + axis * 62.0 + Vector2(randf_range(-2, 2), -2), "age": 0.0})
				_puff_t = 0.18
			if _on_tartar and _hit_t <= 0.0:
				_spawn_bit(_tip, 0)
				_hit_t = 0.3 / fx
		"ultrasonic":
			# 치석에 닿아 있으면 탁탁 끊어 치는 반동, 링, 부스러기 (화면 흔들림은 피곤해서 뺌)
			if _on_tartar and _hit_t <= 0.0:
				_kick = 1.0
				_add_fx("ring_mint", 8, _tip, 0.22, 0.45)
				Sfx.play("hit_ultra_%d" % randi_range(1, 3), -9.0 + randf_range(-1.5, 0.5))
				_spawn_bit(_tip, randi_range(0, 2))
				if randf() < 0.5:
					_spawn_bit(_tip, randi_range(0, 2))
				_hit_t = 0.09 / fx
		"fossil":
			# 착암기: 치석에 닿아 있으면 쿵쿵 찍을 때마다 반동, 돌가루, 낮은 타격음
			if _on_tartar and _hit_t <= 0.0:
				_kick = 1.0
				Sfx.play("hit_ultra_%d" % randi_range(1, 3), -7.0 + randf_range(-1.5, 0.5))
				for i in 2:
					_spawn_bit(_tip, randi_range(1, 2))
				_hit_t = 0.07 / fx
		"laser":
			# 빔이 치석을 부술 때마다 '퐁' 하고 터짐
			if _on_tartar and _hit_t <= 0.0:
				Sfx.play("hit_laser_%d" % randi_range(1, 3), -10.0 + randf_range(-1.5, 0.5))
				_add_fx("sparkle", 5, _tip, 0.2, 0.5)
				_hit_t = 0.12 / fx


## --- 보석 치석: 환자마다 정해진 확률로 치석 한 덩어리가 반짝이는 보석 치석이 됨. 그 칸을 깨면 코인 여러 배 ---
const COL_GEM := Color("7ff6ff")
var _gems := [{}, {}]                  # 면마다 {칸: 보너스 코인}
var _gem_flash := 0.0


func _place_gems() -> void:
	_gems = [{}, {}]
	var chance := GameState.gem_chance()
	if chance <= 0.0:
		return
	var mult := GameState.gem_mult() * float(GameState.balance.get("coin_per_work", 2.0))
	for s in 2:
		if randf() >= chance or _cells[s].is_empty():
			continue
		var keys: Array = _cells[s].keys()
		var center: Vector2i = keys[randi() % keys.size()]
		for c in keys:
			if Vector2(c - center).length() <= 1.6:       # 가운데 칸과 바로 둘레 (보통 5~9칸)
				var data: Array = _cells[s][c]
				_gems[s][c] = float(data[5]) * mult


## 보석 칸이 다 깨졌으면 보너스 코인 (팝업 + 반짝임 + 소리)
func _check_gems() -> void:
	var g: Dictionary = _gems[_side]
	if g.is_empty():
		return
	var cells: Dictionary = _cells[_side]
	var gained := 0.0
	var at := Vector2.ZERO
	for c in g.keys():
		if not cells.has(c):
			gained += float(g[c])
			at = _screen(Vector2(c * CELL) + Vector2(1.5, 1.5), _side)
			g.erase(c)
	if gained <= 0.0:
		return
	_add_coins(gained, at)
	_add_fx("sparkle", 5, at, 0.35, 1.2)
	_popup(at + Vector2(0, -10), "", "보석!", COL_GEM)
	Sfx.play("hit_laser_%d" % randi_range(1, 3), -6.0)
	_gem_flash = 1.0


func _draw_gems() -> void:
	var g: Dictionary = _gems[_side]
	if g.is_empty():
		return
	var sum := Vector2.ZERO
	for c in g:
		var p := _screen(Vector2(c * CELL) + Vector2(1.5, 1.5), _side)
		sum += p
		_canvas.draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(COL_GEM, 0.85))
	# 덩어리 가운데: 반짝이는 보석 (마름모 + 빛 + 가끔 십자 반짝)
	var ctr := (sum / g.size()).round()
	var tw := 0.5 + 0.5 * sin(_anim * 5.0)
	_canvas.draw_circle(ctr, 7.0 + 2.0 * tw, Color(COL_GEM, 0.18 + 0.12 * tw))
	var dia := PackedVector2Array([ctr + Vector2(0, -5), ctr + Vector2(4, 0), ctr + Vector2(0, 5), ctr + Vector2(-4, 0)])
	_canvas.draw_colored_polygon(dia, COL_GEM)
	_canvas.draw_polyline(dia + PackedVector2Array([dia[0]]), Color(1, 1, 1, 0.9), 1.0)
	if tw > 0.8:
		var r := 4.0 + 6.0 * (tw - 0.8) / 0.2
		_canvas.draw_line(ctr + Vector2(-r, -6), ctr + Vector2(r, -6), Color(1, 1, 1, 0.8))
		_canvas.draw_line(ctr + Vector2(0, -6 - r), ctr + Vector2(0, -6 + r), Color(1, 1, 1, 0.8))


## --- 번개 스케일러: 치석을 긁는 동안 가끔 번개가 팁에서 근처 치석으로 튀어 깸. 연쇄 번개면 거기서 또 튐 ---
const BOLT_LIFE := 0.26
const COL_BOLT := Color("fff27a")
var _bolts: Array = []                 # {pts: PackedVector2Array, age}
var _bolt_t := 0.0
var _bolt_radius := -1.0               # 번개가 깨는 중일 때만 0보다 큼 (_scrape_radius 가 이 값을 씀)


func _update_lightning(delta: float) -> void:
	var rate := GameState.bolt_rate()
	if rate <= 0.0 or not _on_tartar:
		return
	_bolt_t -= delta
	if _bolt_t > 0.0:
		return
	_bolt_t = randf_range(0.5, 1.5) / rate          # 일정하지 않게 '가끔' 튐
	fire_bolt()


## 번개 하나: 팁에서 가까운 치석으로, 연쇄 레벨만큼 다음 치석으로 이어서 튐
func fire_bolt() -> int:
	var from := _tip
	var hits := 0
	var jump := float(GameState.balance.get("lightning", {}).get("jump", 40.0))
	for n in 1 + GameState.bolt_chain():
		var to := _bolt_target(from, jump)
		if to.x < 0.0:
			break
		_bolts.append({"pts": _bolt_path(from, to), "age": 0.0})
		_bolt_radius = GameState.bolt_radius()
		_scrape(_local(to), GameState.bolt_seconds())
		_bolt_radius = -1.0
		_add_fx("sparkle", 5, to, 0.25, 0.8)
		for i in 2:
			_spawn_bit(to, randi_range(0, 2))
		hits += 1
		from = to
	if hits > 0:
		Sfx.play("zap_%d" % randi_range(1, 3), -8.0 + randf_range(-1.5, 0.5))
	return hits


## 지금 면에서 from 근처(jump 안)의 치석 칸 하나를 무작위로 (너무 가까운 곳은 피함). 없으면 (-1, -1)
func _bolt_target(from: Vector2, jump: float) -> Vector2:
	var cells: Dictionary = _cells[_side]
	var near: Array = []
	for c in cells:
		var sp := _screen(Vector2(c * CELL) + Vector2(1.5, 1.5), _side)
		var d := sp.distance_to(from)
		if d > 6.0 and d < jump:
			near.append(sp)
	if near.is_empty():
		return Vector2(-1, -1)
	return near[randi() % near.size()]


## 지그재그 번개 모양: 두 점 사이를 6~8 마디로 나누고 옆으로 흔듦
func _bolt_path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array([a])
	var n := randi_range(6, 8)
	var side := (b - a).orthogonal().normalized()
	for i in range(1, n):
		pts.append(a.lerp(b, float(i) / n) + side * randf_range(-4.0, 4.0))
	pts.append(b)
	return pts


## 번개가 깨는 치석도 코인과 기록은 평소처럼 (원장님 속도·힘 그대로)
func _scrape_bolt(lp: Vector2, sec: float) -> void:
	var before := _removed_work
	super._scrape(lp, sec * GameState.scrape_mult() * stage_penalty(patient_stage))
	_add_coins((_removed_work - before) * float(GameState.balance.get("coin_per_work", 2.0)), _screen(lp, _side))
	note_tartar(_removed_work - before)
	_check_gems()


func _draw_bolts() -> void:
	for bt in _bolts:
		var a := 1.0 - float(bt.age) / BOLT_LIFE
		var pts: PackedVector2Array = bt.pts
		_canvas.draw_polyline(pts, Color(COL_BOLT, 0.35 * a), 6.0)       # 바깥 빛
		_canvas.draw_polyline(pts, Color(COL_BOLT, a), 3.0)
		_canvas.draw_polyline(pts, Color(1, 1, 1, a), 1.0)               # 가운데 흰 줄
		_canvas.draw_circle(pts[pts.size() - 1], 3.0 + 2.0 * a, Color(COL_BOLT, 0.5 * a))


## 긁는 속도 레벨 표시: 치석에 닿아 있는 동안 팁에서 짧은 하얀·노란 불꽃이 튐. 레벨이 오를수록 많고 멀리 (0레벨은 없음)
var _spark_acc := 0.0
func _emit_speed_sparks(delta: float, fx: float) -> void:
	if not _on_tartar or fx <= 1.01:
		_spark_acc = 0.0
		return
	_spark_acc += delta * 14.0 * (fx - 1.0)
	while _spark_acc >= 1.0:
		_spark_acc -= 1.0
		_drops.append({"pos": _tip, "vel": Vector2.from_angle(randf_range(-PI, 0.0)) * randf_range(40.0, 50.0 + 30.0 * fx),
				"age": 0.0, "life": randf_range(0.1, 0.2), "col": Color.WHITE if randf() < 0.6 else COL_YELLOW})


func _fmt1(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


## 물: 수동과 레이저는 물이 없음 (레이저는 대신 분홍 불티), 소닉은 물이 적음
func _emit_water(delta: float, on_tooth: bool) -> void:
	match current_tool():
		"manual", "nanobot":
			pass
		"fossil":
			# 물 대신 돌가루 (회색 점이 흩날림)
			_drop_acc += delta * 25.0
			while _drop_acc >= 1.0:
				_drop_acc -= 1.0
				if on_tooth:
					_drops.append({"pos": _tip, "vel": Vector2(randf_range(-40, 40), randf_range(-60, -10)),
							"age": 0.0, "life": randf_range(0.2, 0.4), "col": Color("b4b4b0") if randf() < 0.7 else Color("8a8a88")})
		"laser":
			_drop_acc += delta * 30.0 * GameState.speed_fx()
			while _drop_acc >= 1.0:
				_drop_acc -= 1.0
				if on_tooth and randf() < 0.15:
					_spawn_bit(_tip, randi_range(0, 2))     # 빔에 부서져 튀는 치석 조각
				if on_tooth:
					_drops.append({"pos": _tip, "vel": Vector2.from_angle(randf() * TAU) * randf_range(30.0, 70.0),
							"age": 0.0, "life": randf_range(0.12, 0.25), "col": COL_LASER if randf() < 0.6 else COL_YELLOW})
		_:
			super._emit_water(delta * float(TOOL_WATER.get(current_tool(), 1.0)), on_tooth)


## 도구 그림 + 도구마다 다른 움직임
##   수동: 갈고리 끝은 치석에 대고, 손잡이를 젖혔다 당기며 긁어냄 (1초에 약 3번)
##   레이저: 치석에서 조금 떨어진 곳에서 빔을 쏴 부숨 (빔이 닿는 곳 = 커서)
const MANUAL_STROKES := 3.0
const LASER_GAP := 20.0
const NANO_GAP := 18.0
const NANO_MAX := 9                     # 한 번에 날아다니는 나노봇 수
const NANO_TIP := Vector2(0, 4)         # 똑바른 그림의 끝
const NANO_ROT_TIP := Vector2(0.6, 50.5) # 미리 돌린 그림의 끝 (tools/cut_nanobot.py 출력)
const NANO_LEDS := [[Vector2(59.5, 4.5), Color("ff4fa3")], [Vector2(62.5, 4.5), Color("4ef2e0")], [Vector2(64.5, 4.5), Color("ffe14d")]]
const NANO_COLS := [Color("4ef2e0"), Color("ff7ad9"), Color("ffe14d")]
const LASER_DIR := Vector2(-5, 3)       # 레이저 팁이 꺾인 방향 (그림 좌표): 빔도 이 방향으로 나감


## 나노봇: 분사구에서 하나씩 스르륵 날아가(감속), 치석 위에서 갉아 깨고, 다시 분사구로 돌아옴
func _update_bots(delta: float, active: bool) -> void:
	if active:
		_bot_launch_t -= delta * GameState.scrape_anim_rate()
		var out := 0
		for b in _bots:
			if int(b.state) < 2:
				out += 1
		if _bot_launch_t <= 0.0 and out < NANO_MAX:
			var r := maxf(3.0, GameState.scrape_radius())
			var to := _tip + Vector2.from_angle(randf() * TAU) * randf_range(0.0, r)
			_bots.append({"from": _nozzle, "to": to, "t": 0.0, "state": 0, "col": NANO_COLS[randi() % NANO_COLS.size()],
					"bend": randf_range(-10.0, 10.0), "trail": []})
			_bot_launch_t = 0.07
	for b in _bots:
		b.t = float(b.t) + delta
		var p := _bot_pos(b)
		var tr: Array = b.trail
		tr.push_front(p)
		if tr.size() > 4:
			tr.pop_back()
		match int(b.state):
			0:
				if float(b.t) >= 0.22:
					b.state = 1
					b.t = 0.0
					# 내려앉아 깨기: 치석이면 사각 소리 + 조각 + 반짝
					if active and _on_tartar:
						if _hit_t <= 0.0:
							Sfx.play("hit_nano_%d" % randi_range(1, 3), -11.0 + randf_range(-1.5, 0.5))
							_hit_t = 0.12
						_spawn_bit(b.to, randi_range(0, 2))
						if randf() < 0.35:
							_add_fx("sparkle", 3, b.to, 0.12, 0.3)
			1:
				if float(b.t) >= 0.32 or not active:
					b.state = 2
					b.t = 0.0
					b.from = b.to
			2:
				pass
	_bots = _bots.filter(func(b): return not (int(b.state) == 2 and float(b.t) >= 0.2))


func _bot_pos(b: Dictionary) -> Vector2:
	match int(b.state):
		0:
			# 나감: 처음엔 빠르고 끝에서 천천히 내려앉음 + 살짝 휘는 길
			var f := clampf(float(b.t) / 0.22, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - f, 3.0)
			var from: Vector2 = b.from
			var to: Vector2 = b.to
			var side := (to - from).orthogonal().normalized()
			return from.lerp(to, e) + side * float(b.bend) * sin(e * PI)
		1:
			# 깨기: 제자리에서 오물오물
			var t := float(b.t)
			return (b.to as Vector2) + Vector2(sin(t * 60.0) * 0.8, absf(sin(t * 45.0)) * -0.8)
		_:
			# 돌아옴: 분사구로 빨려 들어감
			var f := clampf(float(b.t) / 0.2, 0.0, 1.0)
			return (b.from as Vector2).lerp(_nozzle, f * f)


func _draw_bots() -> void:
	var outline := Color("1a1530")
	for b in _bots:
		var col: Color = b.col
		var tr: Array = b.trail
		if int(b.state) != 1:
			for i in range(1, tr.size()):
				_canvas.draw_rect(Rect2((tr[i] as Vector2).round(), Vector2(1, 1)), Color(col, 0.55 - i * 0.12))
		var p := (_bot_pos(b)).round()
		var blink := int(_anim * 8.0 + p.x) % 2 == 0
		_canvas.draw_circle(p + Vector2(0.5, 0.5), 3.5, Color(col, 0.22))
		# 작은 로봇 (5x4): 안테나 불빛, 외곽선, 흰 몸, 민트 눈
		_canvas.draw_rect(Rect2(p + Vector2(0, -2), Vector2(1, 1)), col if blink else Color.WHITE)
		_canvas.draw_rect(Rect2(p + Vector2(-1, -1), Vector2(3, 1)), outline)
		_canvas.draw_rect(Rect2(p + Vector2(-2, 0), Vector2(5, 1)), outline)
		_canvas.draw_rect(Rect2(p + Vector2(-1, 0), Vector2(1, 1)), Color("f4f6fb"))
		_canvas.draw_rect(Rect2(p + Vector2(0, 0), Vector2(2, 1)), Color("4ef2e0"))
		_canvas.draw_rect(Rect2(p + Vector2(-1, 1), Vector2(3, 1)), outline)
		if int(b.state) == 1:
			_canvas.draw_rect(Rect2(p + Vector2(-2, 1), Vector2(1, 1)), outline if blink else Color(0, 0, 0, 0))
			_canvas.draw_rect(Rect2(p + Vector2(2, 1), Vector2(1, 1)), Color(0, 0, 0, 0) if blink else outline)


## 나노봇 분사기 위의 빛: LED 깜빡임, 끝 구슬 빛, 가끔 몸통에 반짝
func _draw_nano_glow(pos: Vector2) -> void:
	var on := _vibrating and _running
	var tip_glow := 0.35 + (0.35 + 0.2 * sin(_anim * 20.0) if on else 0.1 * sin(_anim * 3.0))
	_canvas.draw_circle(pos, 3.5 if on else 2.5, Color(0.31, 0.95, 0.88, tip_glow * 0.5))
	for i in NANO_LEDS.size():
		var led: Array = NANO_LEDS[i]
		var lit := int(_anim * (9.0 if on else 2.0)) % 3 == i
		if lit:
			var lp := pos + ((led[0] as Vector2) - NANO_TIP).rotated(SCALER_ANGLE)
			_canvas.draw_circle(lp, 2.0, Color(led[1] as Color, 0.45))
	if on:
		var gl := fposmod(_anim * 1.5, 1.0)          # 몸통을 훑고 지나가는 빛
		var gp := pos + (Vector2(8 + gl * 50.0, 2) - NANO_TIP).rotated(SCALER_ANGLE)
		_canvas.draw_circle(gp, 1.5, Color(1, 1, 1, 0.55 * sin(gl * PI)))


func _manual_phase() -> float:
	return fposmod(_manual_t * MANUAL_STROKES, 1.0)


func _draw_scaler() -> void:
	var tool := current_tool()
	var tex: Texture2D = _tex.get("tool_" + tool)
	if tex == null:
		super._draw_scaler()
		return
	var axis := Vector2.RIGHT.rotated(SCALER_ANGLE)     # 끝 → 손잡이 방향
	var fwd := -axis
	var pos := _tip
	var rot := 0.0
	match tool:
		"manual":
			if _vibrating:
				# 긁기: 70% 동안 손잡이를 젖히며 끝을 당김, 30% 동안 제자리로
				var ph := _manual_phase()
				var pull := ph / 0.7 if ph < 0.7 else (1.0 - ph) / 0.3
				pull = pull * pull * (3.0 - 2.0 * pull)
				rot = -0.22 * pull
				pos += axis * (pull * 4.0) + Vector2(0, -pull * 1.0)
		"sonic":
			# 공기로 돌아가는 링: 끝이 느리게 타원을 그림 (눈에 보이는 웅웅 떨림)
			if _vibrating:
				var e := Vector2(cos(_tool_anim * 30.0) * 1.8, sin(_tool_anim * 30.0) * 1.0)
				pos += e.rotated(SCALER_ANGLE)
				rot = 0.025 * sin(_tool_anim * 30.0)
		"ultrasonic":
			# 전기 진동: 앞뒤 직선으로 아주 빠르게 + 치석을 칠 때마다 손잡이 쪽으로 툭 튕겼다 돌아옴
			if _vibrating:
				pos += axis * ((0.8 if int(_tool_anim * 90.0) % 2 == 0 else -0.8) + _kick * 2.5)
		"fossil":
			# 착암기: 앞뒤로 쿵쿵 (손잡이 쪽으로 튀었다 찍음)
			if _vibrating:
				pos += axis * (absf(sin(_tool_anim * 45.0)) * 2.5 + _kick * 2.0)
		"laser":
			# 레이저는 치석에 대지 않음: 꺾인 팁이 커서를 바라보게 떨어져 있고, 쏠 때 살짝 반동
			var beam := -LASER_DIR.normalized().rotated(SCALER_ANGLE)   # 커서 → 팁 방향
			pos += beam * LASER_GAP
			if _vibrating:
				pos += beam * (0.6 + 0.6 * sin(_tool_anim * 50.0))
		"nanobot":
			# 분사기는 치석에 대지 않음: 커서보다 손잡이 쪽으로 떨어져 있음
			pos += axis * NANO_GAP
			_nozzle = pos
	if tool == "laser" and _vibrating:
		_draw_laser_beam(pos, _tip)
	for pf in _puffs:
		var a := 1.0 - float(pf.age) / 0.5
		_canvas.draw_circle((pf.pos as Vector2).round(), 1.5 + float(pf.age) * 4.0, Color(0.96, 0.97, 1.0, 0.45 * a))
	var rot_tex: Texture2D = _tex.get("tool_nanobot_rot") if tool == "nanobot" else null
	if rot_tex != null:
		_canvas.draw_texture(rot_tex, (pos - NANO_ROT_TIP).round())
		_draw_nano_glow(pos)
	else:
		_canvas.draw_set_transform(pos, SCALER_ANGLE + rot, Vector2.ONE)
		_canvas.draw_texture(tex, -TOOL_TIPS.get(tool, Vector2.ZERO))
		_canvas.draw_set_transform(Vector2.ZERO)
	if not _bots.is_empty():
		_draw_bots()
	if not _bolts.is_empty():
		_draw_bolts()
	if _vibrating and (tool == "sonic" or tool == "ultrasonic"):
		_blit("spray_%d" % (1 + int(_anim * 12.0) % 4), _tip + fwd * 8.0, Vector2(0.7, 0.7), Color(1, 1, 1, 0.7), fwd.angle() + PI)


## 레이저 빔: 바깥 분홍 빛 + 가운데 흰 줄 + 닿는 곳에 번쩍이는 원
func _draw_laser_beam(from: Vector2, to: Vector2) -> void:
	var flick := 0.75 + 0.25 * sin(_anim * 60.0)
	_canvas.draw_line(from, to, Color(COL_LASER, 0.25 * flick), 5.0)
	_canvas.draw_line(from, to, Color(COL_LASER, 0.8 * flick), 2.0)
	_canvas.draw_line(from, to, Color(1, 0.95, 0.98, flick), 1.0)
	var r := 3.0 + (1.5 * flick if _on_tartar else 0.0)
	_canvas.draw_circle(to, r + 2.0, Color(COL_LASER, 0.3 * flick))
	_canvas.draw_circle(to, r, Color(1, 0.85, 0.92, 0.85 * flick))


## 지금 팁 자리에 (지금 면의) 치석이 있는지: 수동 긁기 소리를 낼지 정할 때 씀
func _tip_on_tartar() -> bool:
	if _on_tartar:
		return true
	var lp := _local(_tip)
	var cell := Vector2i((lp / CELL).floor())
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if (_cells[_side] as Dictionary).has(cell + Vector2i(dx, dy)):
				return true
	return false
