class_name ScalingMinigame
extends CanvasLayer
## 스케일링 미니게임 (치과 처치 "스케일링").
##   마우스로 초음파 스케일러를 움직이고, 왼쪽 클릭 / E / Space 를 누르고 있는 동안 진동하며 치석을 깎는다 (팁 앞쪽으로 물 분사).
##   - 치석을 빨리, 실수 없이 다 깎을수록 점수가 높다 (남은 시간이 보너스 점수로 바뀜)
##   - 한 이빨에 15초 넘게 대고 있으면 이빨 겉면 손상 (감점)
##   - 진동하는 스케일러가 잇몸(분홍)에 닿으면 염증 (감점)
##   - 실수 없이 치석 덩어리를 연속으로 없애면 콤보 (점수 추가)
##   - 왼쪽 면을 다 끝내면 입이 돌아가서 오른쪽 면. 입술 밑으로 들어가면 입술이 반투명해짐
## UI(위쪽 바, 선택창, 결과 배너, 판정 글자, 카운트다운)는 CPR 게임 그림(assets/cpr)을 같이 씀.
## 입 그림/판정 지도는 tools/build_scaling.py 가 만듦 (assets/scaling).

## 난이도: 치석 덩어리 수, 단단한 치석 비율(무름/중간/단단), 잘 안 떨어지는 정도(hp 배율), 제한 시간(양쪽 합), 합격 제거율
##   teeth = 면마다 치석이 붙는 이빨 수 (고정, 어느 이빨인지만 랜덤)
##   work  = 이빨 하나의 치석을 유니버설 팁으로 깎는 데 걸리는 시간(초). 모든 이빨이 같음:
##           큰 이빨은 넓게 얇게(무른 치석), 작은 이빨은 좁게 두껍게(단단한 치석) 붙어서 걸리는 시간이 비슷함
##   tooth_limit = 한 이빨에 대고 있을 수 있는 시간 / margin_limit = 치은 경계에 대고 있을 수 있는 시간 / margin_px = 치은 경계 너비
##   recover = 안 대고 있을 때 치아 시간 회복 속도 (1.0 = 1초에 1초)
const LEVELS := {
	"easy": {"label": "쉬움   (이빨 5개씩, 75초)", "teeth": 5, "work": 1.0, "time": 75.0, "pass": 0.70, "pass_ratio": 0.48,
			"tooth_limit": 15.0, "margin_limit": 3.0, "margin_px": 4, "recover": 1.0},
	"medium": {"label": "보통   (이빨 8개씩, 95초)", "teeth": 8, "work": 1.5, "time": 95.0, "pass": 0.80, "pass_ratio": 0.50,
			"tooth_limit": 15.0, "margin_limit": 3.0, "margin_px": 4, "recover": 1.0},
	"hard": {"label": "어려움 (이빨 10개씩, 105초)", "teeth": 10, "work": 2.0, "time": 105.0, "pass": 0.85, "pass_ratio": 0.54,
			"tooth_limit": 15.0, "margin_limit": 3.0, "margin_px": 4, "recover": 1.0},
}
const KIND_HP := [0.09, 0.2, 0.42]            # 치석 한 칸을 스케일러로 계속 대고 있을 때 떨어지는 데 걸리는 시간(초)
const KIND_COLORS := [
	[Color("e8d27a"), Color("d9bf5f"), Color("f2e39a")],
	[Color("c9a05a"), Color("a8834a"), Color("dbb877")],
	[Color("7a5a3a"), Color("5e4430"), Color("8f6c48")],
]
const CELL := 3                                 # 치석 한 칸 크기(px)
## 스케일러 팁 2종 (R / 마우스 휠 / 헤더 가운데 버튼으로 바꿈)
##   universal = 가늘고 정밀한 기본 팁. 치석을 남김없이 깎음
##   beaver    = 비버테일 팁(굵고 납작함). 치석이 2배 넘게 빨리, 넓게 깎이지만 자잘한 잔치석(30% 칸)이 남고,
##               이빨 시간이 2배 빨리 참 -> 큰 덩어리는 비버테일로, 마무리는 유니버설로
const TIPS := {
	"universal": {"label": "유니버설 팁", "desc": "가늘고 정밀 · 잔치석까지 제거", "power": 1.0, "radius": 6.0, "tooth_rate": 1.0, "residue": false},
	"beaver": {"label": "비버테일 팁", "desc": "빠르고 넓게 · 잔치석 남음 · 이빨 시간 2배", "power": 2.4, "radius": 8.5, "tooth_rate": 2.0, "residue": true},
}
const RESIDUE_CHANCE := 0.3                     # 비버테일로는 다 안 떨어지는 칸 비율
const RESIDUE_LEFT := 0.3                       # 그 칸은 원래 단단함의 30% 가 남음
const TIP_RADIUS := 6.0                         # 스케일러 끝이 치석을 깎는 반경(px)
const MAX_FOLLOW_SPEED := 900.0                 # 마우스를 따라가는 최대 속도(px/초) - 순간이동 방지
const TOOTH_LIMIT := 15.0                       # 한 이빨에 이 시간 넘게 대면 손상
const TOOTH_WARN := 10.0                        # 이 시간부터 경고 표시
const TOOTH_RECOVER := 1.0                      # (난이도 recover 가 없을 때) 안 대고 있으면 1초에 이만큼 회복
const GUM_COOLDOWN := 0.8
const TOOTH_GRACE := 2                          # 스케일러 끝 주변 이 거리(px) 안에 이빨이 있으면 이빨에 댄 것으로 봄 (가장자리 후하게)
const MARGIN_PX := 5                            # 이빨에서 이 거리 안의 잇몸 = 치은 경계 (바로 감점하지 않음)
const MARGIN_LIMIT := 3.0                       # 치은 경계에 이만큼 대고 있으면 염증
const FLIP_TIME := 0.7
const SCALER_ANGLE := -0.55                     # 손잡이가 오른쪽 위로 가게 기울임
const SCALER_TIP := Vector2(0, 10)              # scaler_*.png 안에서 끝 위치 (build_scaling.py 출력과 같음)
## 팁별 스케일러 그림(scaler_<팁>_1~4.png, 96x18) 안의 끝 위치 (build_scaling.py "tip points" 출력)
const TIP_POINTS := {"universal": Vector2(0, 11), "beaver": Vector2(5, 10)}

## 점수 (합격은 점수로: LEVELS 의 pass_score)
##   제거량: 이빨당 깎은 비율만큼 최대 100 / 완성: 이빨이 깨끗해지면 150 / 콤보: 실수 없이 이어진 이빨마다 +10씩(최대 +100)
##   시간: 전부 제거했을 때 남은 1초당 15 / 감점: 잇몸 상처 -80, 치아 손상 -150 (둘 다 콤보 끊김)
const SCORE_REMOVE := 100
const SCORE_TOOTH := 150
## 콤보 배율 (모든 미니게임 공통 규칙): 실수 없이 이어서 깨끗하게 한 이빨 수에 따라 완성 점수에 곱함
##   1~2개 x1.0 / 3개부터 x1.3 / 6개부터 x1.6 / 10개부터 x2.0
const COMBO_TIERS := [[10, 2.0], [6, 1.6], [3, 1.3], [0, 1.0]]
## 이빨 완성 판정 (모든 미니게임 공통: PERFECT / GREAT / GOOD / MISS): 그 이빨에 진동하며 대고 있던 시간 ÷ 그 이빨의 예상 시간
##   예상 시간 = 작업량 + 옮겨 대는 횟수(칸 수 / 12 - 1) x 0.35초 + 치석이 흩어진 거리(px) / 200  -> 큰 이빨·흩어진 치석은 기준이 길어짐
##   1.5배 이내 PERFECT(완성 점수 100%) / 1.9배 이내 GREAT(80%) / 그 이상 GOOD(50%). 실수(잇몸·손상)는 MISS 처럼 감점 + 콤보 끊김
const JUDGE_LIMITS := [["perfect", 1.5, 1.0], ["great", 1.9, 0.8], ["good", 999.0, 0.5]]
## 등급: 소계(시간 보너스 뺀 최대 점수) 대비
const GRADES := [["S", 0.88], ["A", 0.75], ["B", 0.62]]
const PENALTY_GUM := 80
const PENALTY_DAMAGE := 150
const TIME_BONUS := 15                          # 남은 1초당 (전부 제거했을 때만)

const COL_NAVY := Color("1f2233")
const COL_TEXT := Color("f4f6fb")
const COL_SUB := Color("c9d3e6")
const COL_MINT := Color("a9dcc9")
const COL_RED := Color("e05a5a")
const COL_YELLOW := Color("f2d16b")
const BAR_POS := Vector2(16, 4)

signal finished(success: bool)
signal _menu_picked(id: String)

## "dog" 또는 "cat" (처치대가 올린 동물에 맞춰 정함)
var species := "dog"
var level_id := "medium"

var _canvas: Control
var _tex := {}
var _menu_box: StyleBoxTexture
var _frame_box: StyleBoxTexture
var _buzz: AudioStreamPlayer

# 입 그림 / 판정 지도
var _map: Image
var _lips_img: Image
var _mw := 0
var _mh := 0
var _mouth_pos := Vector2.ZERO
var _cand: Array[Vector2i] = []                 # 잇몸선 근처 이빨 칸 (치석이 생길 수 있는 곳)
var _tooth_centers := {}                        # 이빨 번호 -> 중심(입 그림 좌표)
var _bounds := Rect2()                          # 스케일러가 움직일 수 있는 범위 (입 그림 좌표, 이빨/잇몸이 있는 곳)

# 판 진행
var _level: Dictionary
var _running := false
var _counting := 0.0                            # 시작 전 카운트다운 남은 시간
var _time_left := 0.0
var _side := 0                                  # 0 = 왼쪽 면, 1 = 오른쪽 면(좌우 반전)
var _flip_t := -1.0                             # 면 바꾸는 중이면 0..FLIP_TIME
var _cells: Array = [{}, {}]                    # 면마다 Vector2i -> [hp, hp_max, blob, kind]
var _blob_left: Array = [{}, {}]                # 면마다 blob -> 남은 칸 수
var _blob_info: Array = [{}, {}]                # 면마다 blob -> {tooth, pos}
var _tooth_blobs: Array = [{}, {}]              # 면마다 이빨 -> 남은 덩어리 수
var _overlay_img: Array = [null, null]
var _wear_img: Array = [null, null]             # 면마다 법랑질 손상(금/깨짐) 그림
var _wear_tex: Array = [null, null]
var _wear_dirty := [false, false]
var _cracks: Array = []                         # 퍼져 나가는 중인 손상 {side, px: Array, col: Array, shown, age}
var _overlay_tex: Array = [null, null]
var _dirty := [false, false]
var _marks: Array = []                          # {side, pos, kind:"inflam"/"damage"} 남는 흔적
var _tooth_time := {}                           # side*100+이빨 -> 대고 있던 시간
var _damaged := {}                              # side*100+이빨 -> 손상된 적 있음
var _total_work := 0.0                          # 전체 치석 양 (깎는 데 걸리는 시간 합)
var _removed_work := 0.0
var _side_work := [0.0, 0.0]
var _tooth_cells := {}                          # 이빨 번호 -> 치석이 붙을 수 있는 칸들 (잇몸선에서 12px 안)
var _score := 0                                 # 완성 + 콤보 + 시간 - 감점 (제거량 점수는 removal_points() 로 실시간 계산)
var _tooth_points := 0
var _progress_steps := {}                      # side*100+이빨 -> 진행 반짝임을 몇 번 보여줬나 (0~2)
var _tooth_work := {}                           # side*100+이빨 -> 그 이빨에 진동하며 대고 있던 시간 (판정용)
var _judge_counts := {"perfect": 0, "great": 0, "good": 0}
var _combo_points := 0
var _penalty_points := 0
var _teeth_done := 0
var _teeth_total := 0
var _removal_popup_t := 0.0
var _result_t := 0.0                            # 결과가 뜬 뒤 시간 (등급 배지 연출)
var _removal_shown := 0
var _combo := 0
var _max_combo := 0
var _gum_count := 0
var _damage_count := 0
var _gum_cd := 0.0
var _margin_time := 0.0
var tip_id := "universal"
var _tip_pop := 99.0                            # 팁 바꾼 직후 연출
var _combo_show := 0.0                          # 스케일러 옆 콤보 표시 남은 시간
var _score_pop := 99.0
var _tooth_limit := 15.0                        # 난이도별 (LEVELS)
var _tooth_warn := 10.0
var _margin_limit := 3.0
var _margin_px := 5
var _recover := 1.0                         # 치은 경계에 대고 있던 시간 (떼면 천천히 줄어듦)
var _side_total := [0, 0]                       # 면마다 처음 치석 칸 수
var _flip_from := 0
var _flip_to := 1
var _result := ""
var _bonus := 0

# 스케일러
var bot_tip := Vector2(-1, -1)                    # 자동 시험용: 0 이상이면 마우스 대신 씀
var _tip := Vector2.ZERO                         # 화면 좌표
var _vibrating := false
var _on_tartar := false
var _lip_alpha := 1.0
var _cur_tooth := 0
var _anim := 0.0
var _prev_mouse_mode := Input.MOUSE_MODE_VISIBLE

# 연출
var _drops: Array = []                           # 물방울 {pos, vel, age, life}
var _drop_acc := 0.0
var _fx: Array = []                              # {name, frames, pos, age, life, scale}
var _bits: Array = []                            # 치석 부스러기 {pos, vel, age, tex}
var _popups: Array = []                          # {pos, tex, text, color, age}
var _shake := 0.0
var _shake_off := Vector2.ZERO
var _red_flash := 0.0
var _combo_pop := 99.0

# 선택창
var _menu_active := false
var _menu_title := ""
var _menu_items: Array = []
var _menu_index := 0


func _ready() -> void:
	layer = 20
	visible = false
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_game)
	add_child(_canvas)
	for n in ["bar", "banner_win", "banner_lose", "word_perfect", "word_great", "word_good", "word_miss", "word_combo", "menu_frame", "menu_row",
			"menu_row_sel", "badge_easy", "badge_medium", "badge_hard", "icon_retry", "icon_change", "icon_quit",
			"count_3", "count_2", "count_1", "count_go", "menu_cursor_1", "menu_cursor_2", "menu_cursor_3", "menu_cursor_4"]:
		_try_load(n, "res://assets/cpr/%s.png" % n)
	for kind in ["perfect", "good", "miss"]:
		for i in 7:
			_try_load("fx_%s_%d" % [kind, i + 1], "res://assets/cpr/fx_%s_%d.png" % [kind, i + 1])
	var names := ["scaler_1", "scaler_2", "scaler_3", "scaler_4",
			"scaler_universal_1", "scaler_universal_2", "scaler_universal_3", "scaler_universal_4",
			"scaler_beaver_1", "scaler_beaver_2", "scaler_beaver_3", "scaler_beaver_4", "spray_1", "spray_2", "spray_3", "spray_4", "unit", "icon",
			"warn_time", "warn_tooth", "warn_gum"]
	for i in 9:
		names.append("tartar_%d" % (i + 1))
	for i in 5:
		names.append("crumble_%d" % (i + 1))
		names.append("sparkle_%d" % (i + 1))
	for tl in range(1, 4):
		for fi in range(1, 7):
			_try_load("tierfx_%d_%d" % [tl, fi], "res://assets/cpr/tierfx_%d_%d.png" % [tl, fi])
	names.append_array(["score_bar_frame", "grade_s", "grade_a", "grade_b", "grade_c", "grade_f"])
	names.append_array(["timer_panel", "timer_cell_empty", "timer_cell_mint", "timer_cell_yellow", "timer_cell_red", "timer_cell_white",
			"tooth_clean", "tooth_warn", "tooth_cracked"])
	for i in 8:
		for c in ["mint", "yellow", "red"]:
			names.append("ring_%s_%d" % [c, i + 1])
	for i in 4:
		names.append("inflam_%d" % (i + 1))
		names.append("damage_%d" % (i + 1))
	for n in names:
		_try_load(n, "res://assets/scaling/%s.png" % n)
	if _tex.has("menu_frame"):
		_menu_box = _nine(_tex["menu_frame"])
		_frame_box = _nine(_tex["menu_frame"])
	_buzz = AudioStreamPlayer.new()
	var wav := load("res://assets/audio/scaler_loop.wav") as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
		_buzz.stream = wav
		_buzz.volume_db = -14.0
	add_child(_buzz)


func _try_load(key: String, path: String) -> void:
	if ResourceLoader.exists(path):
		_tex[key] = load(path)


func _nine(tex: Texture2D) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.texture_margin_left = 10.0
	box.texture_margin_right = 10.0
	box.texture_margin_top = 30.0
	box.texture_margin_bottom = 10.0
	return box


func _load_mouth() -> void:
	var base := "res://assets/scaling/mouth_%s" % species
	_tex["mouth_base"] = load(base + "_base.png")
	_tex["mouth_lips"] = load(base + "_lips.png")
	_map = (load(base + "_map.png") as Texture2D).get_image()
	_lips_img = (_tex["mouth_lips"] as Texture2D).get_image()
	if _map.is_compressed():
		_map.decompress()
	if _lips_img.is_compressed():
		_lips_img.decompress()
	_mw = _map.get_width()
	_mh = _map.get_height()
	_mouth_pos = Vector2(round(320.0 - _mw / 2.0), 68.0)
	# 치석이 생길 수 있는 칸 = 칸 가운데가 이빨이고 잇몸선에서 7px 이내
	_cand.clear()
	_tooth_centers.clear()
	_tooth_cells.clear()
	var sums := {}
	var lo := Vector2(_mw, _mh)
	var hi := Vector2.ZERO
	for cy in int(_mh / CELL):
		for cx in int(_mw / CELL):
			var px := Vector2i(cx * CELL + 1, cy * CELL + 1)
			var info := _map_at(px)
			if info.x != 0:
				lo = lo.min(Vector2(px))
				hi = hi.max(Vector2(px))
			if info.x != 1:
				continue
			var t: int = info.y
			if not sums.has(t):
				sums[t] = [Vector2.ZERO, 0]
			sums[t][0] += Vector2(px)
			sums[t][1] += 1
			if info.z <= 7:
				_cand.append(Vector2i(cx, cy))
			if info.z <= 12:
				if not _tooth_cells.has(t):
					_tooth_cells[t] = []
				_tooth_cells[t].append(Vector2i(cx, cy))
	for t in sums:
		_tooth_centers[t] = sums[t][0] / float(sums[t][1])
	_bounds = Rect2(lo, hi - lo).grow(4.0)


func _map_at(p: Vector2i) -> Vector3i:
	## (종류, 이빨 번호, 잇몸선까지 거리px)   종류 0 = 입안/밖, 1 = 이빨, 2 = 잇몸
	if p.x < 0 or p.y < 0 or p.x >= _mw or p.y >= _mh:
		return Vector3i(0, 0, 99)
	var c := _map.get_pixel(p.x, p.y)
	var kind := int(round(c.r * 255.0 / 85.0))
	return Vector3i(kind, int(round(c.g * 255.0 / 8.0)), int(round(c.b * 255.0 / 8.0)))


# --- 진행 -----------------------------------------------------------------

func play() -> bool:
	## 난이도 선택 -> 한 판 -> 결과(다시 / 난이도 변경 / 그만하기) 반복. 한 번이라도 합격했으면 true
	await get_tree().process_frame
	await get_tree().process_frame
	Events.ui_open = true
	visible = true
	_load_mouth()
	_prev_mouse_mode = Input.mouse_mode
	var won := false
	var pick := true
	while true:
		if pick:
			_result = ""
			_running = false
			var id: String = await _pick_level()
			if id.is_empty():
				break
			level_id = id
		_setup_round()
		var ok: bool = await finished
		won = won or ok
		var choice: String = await _pick_result(ok)
		if choice == "retry":
			pick = false
		elif choice == "change":
			pick = true
		else:
			break
	_buzz.stop()
	Input.mouse_mode = _prev_mouse_mode
	visible = false
	await get_tree().process_frame
	Events.ui_open = false
	return won


func _setup_round() -> void:
	_level = LEVELS[level_id]
	_tooth_limit = float(_level.get("tooth_limit", TOOTH_LIMIT))
	_tooth_warn = _tooth_limit * 2.0 / 3.0
	_margin_limit = float(_level.get("margin_limit", MARGIN_LIMIT))
	_margin_px = int(_level.get("margin_px", MARGIN_PX))
	_recover = float(_level.get("recover", TOOTH_RECOVER))
	_score = 0
	_tooth_points = 0
	_tooth_work.clear()
	_progress_steps.clear()
	_judge_counts = {"perfect": 0, "great": 0, "good": 0}
	_last_tier = 0
	_tier_fx_t = 99.0
	_combo_points = 0
	_penalty_points = 0
	_teeth_done = 0
	_teeth_total = 0
	_removal_popup_t = 0.0
	_removal_shown = 0
	_combo = 0
	_max_combo = 0
	_gum_count = 0
	_damage_count = 0
	_bonus = 0
	_result = ""
	_marks.clear()
	_tooth_time.clear()
	_damaged.clear()
	_fx.clear()
	_bits.clear()
	_popups.clear()
	_side = 0
	_flip_t = -1.0
	_margin_time = 0.0
	_time_left = float(_level["time"])
	_counting = 2.4
	_total_work = 0.0
	_removed_work = 0.0
	_side_work = [0.0, 0.0]
	_tip = _mouth_pos + _bounds.get_center()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_cracks.clear()
	for s in 2:
		_generate_tartar(s, rng)
		_wear_img[s] = Image.create(_mw, _mh, false, Image.FORMAT_RGBA8)
		_wear_tex[s] = ImageTexture.create_from_image(_wear_img[s])
		_wear_dirty[s] = false
	_running = true


func _generate_tartar(s: int, rng: RandomNumberGenerator) -> void:
	## 면마다 정해진 수(teeth)의 이빨을 골라, 이빨마다 같은 작업량(work)의 치석을 붙임.
	## 칸 수는 이빨 크기의 40% (6~70칸): 큰 이빨은 여러 군데 넓게, 작은 이빨은 한 군데 좁게.
	## 칸 하나의 단단함 = work / (칸 수 / 12)  (스케일러가 한 번에 약 12칸을 깎으므로) -> 작은 이빨일수록 단단한(진한) 치석
	var cells := {}
	var blob_left := {}
	var blob_info := {}
	var img := Image.create(_mw, _mh, false, Image.FORMAT_RGBA8)
	var work := float(_level["work"])
	var teeth: Array = []
	for t in _tooth_cells:
		if (_tooth_cells[t] as Array).size() >= 6:
			teeth.append(t)
	# 섞기
	for i in range(teeth.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = teeth[i]
		teeth[i] = teeth[j]
		teeth[j] = tmp
	var count := mini(int(_level["teeth"]), teeth.size())
	var side_work := 0.0
	for k in count:
		var t: int = teeth[k]
		var area: Array = _tooth_cells[t]
		var in_area := {}
		for c in area:
			in_area[c] = true
		var n_target := mini(clampi(int(area.size() * 0.4), 6, 70), area.size())
		var patches := clampi(n_target / 18 + 1, 1, 4)
		var chosen := {}
		var frontier: Array = []
		for p in patches:
			frontier.append(area[rng.randi_range(0, area.size() - 1)])
		while chosen.size() < n_target and not frontier.is_empty():
			var idx := rng.randi_range(0, frontier.size() - 1)
			var c: Vector2i = frontier[idx]
			frontier.remove_at(idx)
			if chosen.has(c):
				continue
			chosen[c] = true
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var nb: Vector2i = c + d
				if in_area.has(nb) and not chosen.has(nb):
					frontier.append(nb)
		var n := chosen.size()
		if n == 0:
			continue
		var hp := work / maxf(1.0, n / 12.0)
		var kind := 0 if hp < 0.5 else (1 if hp < 1.4 else 2)
		# 잔치석 칸: 이빨마다 정확히 30% (최소 2칸). 작은 이빨도 비버테일만으로는 안 끝나게
		var keys: Array = chosen.keys()
		for i in range(keys.size() - 1, 0, -1):
			var j2 := rng.randi_range(0, i)
			var tmp2 = keys[i]
			keys[i] = keys[j2]
			keys[j2] = tmp2
		var residue := {}
		for i in mini(keys.size(), maxi(2, int(round(n * RESIDUE_CHANCE)))):
			residue[keys[i]] = true
		var center := Vector2.ZERO
		for c in chosen:
			cells[c] = [hp, hp, t, kind, residue.has(c), work / float(n)]   # 마지막 = 제거율 계산용 몫 (이빨마다 합이 같음)
			center += Vector2(c * CELL) + Vector2(1.5, 1.5)
			_paint_cell(img, c, kind, 1.0, rng)
		blob_left[t] = n
		# 판정용 예상 시간: 작업량 + 옮겨 대는 시간 + 흩어진 거리
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for c in chosen:
			lo = lo.min(Vector2(c * CELL))
			hi = hi.max(Vector2(c * CELL))
		var expect := work + 0.35 * maxf(0.0, n / 12.0 - 1.0) + (hi - lo).length() / 200.0
		blob_info[t] = {"tooth": t, "pos": center / float(n), "expect": expect, "share": work / float(n)}
		side_work += work
	_cells[s] = cells
	_side_total[s] = cells.size()
	_side_work[s] = side_work
	_total_work += side_work
	_blob_left[s] = blob_left
	_blob_info[s] = blob_info
	_teeth_total += blob_left.size()
	_overlay_img[s] = img
	_overlay_tex[s] = ImageTexture.create_from_image(img)
	_dirty[s] = false


## 치석 색 (인크리멘탈판에서 치석 단계마다 바꿈)
func _kind_colors() -> Array:
	return KIND_COLORS


func _paint_cell(img: Image, c: Vector2i, kind: int, strength: float, rng: RandomNumberGenerator = null) -> void:
	## 치석 한 칸을 그림. strength 0 이면 지움, 0~1 이면 깎인 만큼 옅어짐
	for y in CELL:
		for x in CELL:
			var p := c * CELL + Vector2i(x, y)
			if p.x >= _mw or p.y >= _mh:
				continue
			if strength <= 0.0:
				img.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
				continue
			var cols: Array = _kind_colors()[kind]
			var pick := (p.x * 7 + p.y * 13) % 5
			var col: Color = cols[0] if pick < 3 else (cols[1] if pick == 3 else cols[2])
			if rng != null and rng.randf() < 0.12:
				col = cols[1]
			col.a = 0.75 + 0.25 * strength          # 거의 다 깎여도 잘 보이게
			img.set_pixel(p.x, p.y, col)


func _local(screen: Vector2) -> Vector2:
	## 화면 좌표 -> 지금 면의 입 그림 좌표 (오른쪽 면은 좌우 반전)
	var l := screen - _mouth_pos
	if _side == 1:
		l.x = _mw - 1 - l.x
	return l


func _screen(local: Vector2, side: int) -> Vector2:
	var x := local.x if side == 0 else _mw - 1 - local.x
	return _mouth_pos + Vector2(x, local.y)


func _process(delta: float) -> void:
	_anim += delta
	if not visible:
		return
	_shake = maxf(0.0, _shake - delta * 18.0)
	_shake_off = Vector2(randf_range(-1, 1), randf_range(-1, 1)).round() * _shake if _shake > 0.5 else Vector2.ZERO
	_red_flash = maxf(0.0, _red_flash - delta * 2.5)
	_combo_pop += delta
	_tip_pop += delta
	_score_pop += delta
	_combo_show = maxf(0.0, _combo_show - delta)
	_tier_fx_t += delta
	_result_t += delta
	if _running and not _level.is_empty():
		_removal_popup_t -= delta
		if _removal_popup_t <= 0.0:
			_removal_popup_t = 0.5
			var now_pts := removal_points()
			if now_pts > _removal_shown:
				_popup(_tip + Vector2(-14, -10), "", "+%d" % (now_pts - _removal_shown), Color("f2e39a"))
				_removal_shown = now_pts
				_score_pop = minf(_score_pop, 0.12)
	_update_effects(delta)
	if _running:
		_update_game(delta)
	elif _buzz.playing:
		_buzz.stop()
	for s in 2:
		if _wear_dirty[s] and _wear_tex[s] != null:
			(_wear_tex[s] as ImageTexture).update(_wear_img[s])
			_wear_dirty[s] = false
		if _dirty[s] and _overlay_tex[s] != null:
			(_overlay_tex[s] as ImageTexture).update(_overlay_img[s])
			_dirty[s] = false
	_canvas.queue_redraw()


func _update_game(delta: float) -> void:
	if _counting > 0.0:
		_counting -= delta
		return
	if _flip_t >= 0.0:
		_flip_t += delta
		if _flip_t >= FLIP_TIME * 0.5:
			_side = _flip_to
		if _flip_t >= FLIP_TIME:
			_flip_t = -1.0
		_vibrating = false
		_buzz.stop()
		return
	_time_left -= delta
	if _time_left <= 0.0:
		_time_left = 0.0
		_end_round()
		return
	# 이동: 마우스 위치를 따라감 (게임 중에는 마우스 커서 숨김)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	var mouse := _canvas.get_local_mouse_position()
	if bot_tip.x >= 0.0:
		mouse = bot_tip                            # 자동 시험용 (tests/_boss_bot.gd): 마우스 대신 이 자리
	_tip = mouse                                   # 마우스 위치 그대로 (늦게 따라오지 않게)
	# 범위는 왼쪽 면 기준이라 오른쪽 면(좌우 반전)에서는 x 를 뒤집어서 적용
	var bx0 := _bounds.position.x if _side == 0 else _mw - 1 - _bounds.end.x
	_tip.x = clampf(_tip.x, _mouth_pos.x + maxf(2.0, bx0), _mouth_pos.x + minf(_mw - 3.0, bx0 + _bounds.size.x))
	_tip.y = clampf(_tip.y, _mouth_pos.y + maxf(2.0, _bounds.position.y), _mouth_pos.y + minf(_mh - 3.0, _bounds.end.y))
	var lp := _local(_tip)
	var lpi := Vector2i(int(lp.x), int(lp.y))
	var info := _contact(lpi)
	# 입술 밑이면 입술 반투명
	var under_lip := _lips_img.get_pixel(clampi(lpi.x, 0, _mw - 1), clampi(lpi.y, 0, _mh - 1)).a > 0.5
	_lip_alpha = move_toward(_lip_alpha, 0.45 if under_lip else 1.0, delta * 5.0)
	_cur_tooth = info.y if info.x == 1 else 0
	_vibrating = Input.is_action_pressed(&"interact") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _vibrating:
		_emit_water(delta, info.x == 1)
	_gum_cd = maxf(0.0, _gum_cd - delta)
	_on_tartar = false
	# 치아 시간 회복: 지금 진동하며 대고 있는 이빨이 아니면 모두 천천히 회복
	var active_key := _side * 100 + info.y if (_vibrating and info.x == 1) else -1
	for key in _tooth_time.keys():
		if key != active_key:
			var left := float(_tooth_time[key]) - _recover * delta
			if left <= 0.0:
				_tooth_time.erase(key)
			else:
				_tooth_time[key] = left
	var in_margin := false
	if _vibrating:
		if not _buzz.playing and _buzz.stream != null:
			_buzz.play()
		if info.x == 3:
			_hit_gum(lp)
		elif info.x == 2:
			# 치은 경계: 치석은 깎이지만, 3초 넘게 대면 염증
			in_margin = true
			_scrape(lp, delta)
			_margin_time += delta
			if _margin_time >= _margin_limit:
				_margin_time = 0.0
				_gum_cd = 0.0
				_hit_gum(lp)
		elif info.x == 1:
			_scrape(lp, delta)
			var key := _side * 100 + info.y
			_tooth_work[key] = float(_tooth_work.get(key, 0.0)) + delta
			var before := float(_tooth_time.get(key, 0.0))
			var now := before + delta * float(TIPS[tip_id]["tooth_rate"])
			_tooth_time[key] = now
			if now >= _tooth_limit:
				_tooth_time[key] = _tooth_limit * 0.66   # 계속 대고 있으면 남은 1/3 시간마다 또 손상
				_damage(lp)
		_buzz.pitch_scale = 1.18 if _on_tartar else 1.0
	elif _buzz.playing:
		_buzz.stop()
	if not in_margin:
		_margin_time = maxf(0.0, _margin_time - delta * 0.7)
	if (_cells[_side] as Dictionary).is_empty():
		if not (_cells[1 - _side] as Dictionary).is_empty():
			_popup(_tip + Vector2(0, -20), "", "반대쪽!", COL_TEXT)
			_request_flip()
		else:
			_end_round()


func _contact(p: Vector2i) -> Vector3i:
	## 스케일러 끝이 어디에 닿았는지: (종류, 이빨 번호, 거리)
	## 종류 0 = 없음, 1 = 이빨, 2 = 치은 경계(이빨 가까운 잇몸), 3 = 잇몸 깊은 곳
	var info := _map_at(p)
	if info.x == 1:
		return info
	# 이빨 가장자리 근처면 이빨로 봄 (송곳니처럼 가는 이빨의 테두리 판정이 잇몸으로 잡히지 않게)
	for dy in range(-TOOTH_GRACE, TOOTH_GRACE + 1):
		for dx in range(-TOOTH_GRACE, TOOTH_GRACE + 1):
			var q := _map_at(p + Vector2i(dx, dy))
			if q.x == 1:
				return q
	if info.x == 2:
		return Vector3i(2 if info.z <= _margin_px else 3, 0, info.z)
	return Vector3i(0, 0, 99)


func _request_flip() -> void:
	## 반대쪽 면으로 (덜 끝났어도 언제든). 반대쪽에 치석이 없으면 무시
	if not _running or _counting > 0.0 or _flip_t >= 0.0:
		return
	if (_cells[1 - _side] as Dictionary).is_empty():
		_popup(_tip + Vector2(0, -20), "", "반대쪽은 이미 깨끗해요", COL_SUB)
		return
	_flip_from = _side
	_flip_to = 1 - _side
	_flip_t = 0.0
	_margin_time = 0.0
	Sfx.play("place")


func side_left(s: int) -> float:
	## 면의 남은 치석 비율 (0~1, 남은 작업량 기준)
	var left := 0.0
	for c in _cells[s]:
		var d: Array = _cells[s][c]
		left += float(d[0]) / float(d[1]) * float(d[5])
	return left / maxf(0.001, float(_side_work[s]))


## 긁는 범위 (인크리멘탈판에서 업그레이드로 바꿈)
func _scrape_radius(tip: Dictionary) -> float:
	return float(tip["radius"])


func _scrape(lp: Vector2, delta: float) -> void:
	var tip: Dictionary = TIPS[tip_id]
	var radius := _scrape_radius(tip)
	var power := float(tip["power"])
	var leaves_residue: bool = tip["residue"]
	var cells: Dictionary = _cells[_side]
	var img: Image = _overlay_img[_side]
	var touched := {}                           # 이번에 깎인 이빨들 (거의 다 깎였으면 자동 마무리)
	var r := int(ceil(radius / CELL)) + 1
	var center := Vector2i(floori(lp.x / CELL), floori(lp.y / CELL))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := center + Vector2i(dx, dy)
			if not cells.has(c):
				continue
			var cpos := Vector2(c * CELL) + Vector2(1.5, 1.5)
			if cpos.distance_to(lp) > radius:
				continue
			var data: Array = cells[c]
			var floor_hp := float(data[1]) * RESIDUE_LEFT
			var residue_cell := leaves_residue and data.size() > 4 and bool(data[4])
			if residue_cell and float(data[0]) <= floor_hp + 0.0001:
				continue                       # 비버테일로는 더 안 떨어지는 잔치석
			_on_tartar = true
			var before := float(data[0])
			data[0] = before - delta * power
			_removed_work += (before - maxf(float(data[0]), floor_hp if residue_cell else 0.0)) / float(data[1]) * float(data[5])
			if residue_cell and float(data[0]) <= floor_hp:
				data[0] = floor_hp
				if data.size() < 7:
					data.append(true)         # 7번째 값 = 잔치석(점)으로 바뀐 칸
				_paint_speck(img, c, int(data[3]))
			elif float(data[0]) <= 0.0:
				cells.erase(c)
				_paint_cell(img, c, 0, 0.0)
				if randf() < 0.35:
					_spawn_bit(_screen(cpos, _side), int(data[3]))
				var blob := int(data[2])
				_blob_left[_side][blob] = int(_blob_left[_side][blob]) - 1
				if int(_blob_left[_side][blob]) <= 0:
					_blob_cleared(blob)
			elif data.size() > 6 and bool(data[6]):
				_paint_speck(img, c, int(data[3]))    # 잔치석은 유니버설로 깎는 중에도 점 그대로 (다시 커지지 않게)
			else:
				_paint_cell(img, c, int(data[3]), float(data[0]) / float(data[1]))
			_dirty[_side] = true
			touched[int(data[2])] = true
	for blob in touched:
		_after_scrape(blob)


func _after_scrape(blob: int) -> void:
	## 깎인 이빨마다: (1) 1/3, 2/3 진행 때 작은 반짝임 (오래 걸리는 큰 이빨만, 글자·소리 없음)
	## (남은 칸이 적은 이빨 표시는 그리기 쪽에서)
	if not _blob_left[_side].has(blob) or int(_blob_left[_side][blob]) <= 0:
		return
	var cells: Dictionary = _cells[_side]
	var left := 0.0
	var keys: Array = []
	for c in cells:
		var d: Array = cells[c]
		if int(d[2]) == blob:
			left += float(d[0]) / float(d[1]) * float(d[5])
			keys.append(c)
	var work := float(_level.get("work", 1.0))
	var info: Dictionary = _blob_info[_side][blob]
	if float(info.get("expect", 0.0)) >= 2.0 and not keys.is_empty():
		var step := int(floor((1.0 - left / work) * 3.0))
		var key := _side * 100 + blob
		if step > int(_progress_steps.get(key, 0)) and step < 3:
			_progress_steps[key] = step
			var tc: Vector2 = _tooth_centers.get(int(info["tooth"]), info["pos"])
			_add_fx("sparkle", 5, _screen(tc, _side), 0.3, 0.55)
	# (예전: 남은 양이 아주 적으면 자동 정리 → 눈에 보이는 잔치석까지 갑자기 사라져서 없앰.
	#  대신 남은 칸이 3개 이하인 이빨은 그 칸들에 깜빡이는 동그라미를 그려서 찾기 쉽게 함 -> _draw_game)


func _paint_speck(img: Image, c: Vector2i, kind: int) -> void:
	## 잔치석: 한 칸(3x3) 중 가운데 한두 점만 진하게 남김
	_paint_cell(img, c, 0, 0.0)
	var cols: Array = _kind_colors()[mini(kind + 1, 2)]
	var p := c * CELL + Vector2i(1, 1)
	for dy in 2:
		for dx in 2:
			var q := p + Vector2i(dx, dy)
			if q.x < _mw and q.y < _mh:
				img.set_pixel(q.x, q.y, cols[1] if (dx + dy) % 2 == 0 else cols[0])


func _set_tip(id: String) -> void:
	if id == tip_id or not TIPS.has(id):
		return
	tip_id = id
	_tip_pop = 0.0
	Sfx.play("place")
	_popup(_tip + Vector2(0, -26), "", String(TIPS[id]["label"]), COL_MINT if id == "universal" else COL_YELLOW)


func _toggle_tip() -> void:
	_set_tip("beaver" if tip_id == "universal" else "universal")


func _tip_button_rect() -> Rect2:
	var frame := Rect2(_mouth_pos - Vector2(12, 32), Vector2(_mw + 24, _mh + 42))
	var fb := _flip_button_rect()
	return Rect2(fb.position.x - 126, fb.position.y, 120, 18)


func _blob_cleared(blob: int) -> void:
	## 이빨 하나의 치석이 전부 없어짐 (덩어리 = 이빨). 점수는 여기서만: +300, 실수 없이 이어지면 콤보 추가
	var info: Dictionary = _blob_info[_side][blob]
	_combo += 1
	_max_combo = maxi(_max_combo, _combo)
	_combo_pop = 0.0
	_combo_show = 1.4
	_score_pop = 0.0
	var tooth: int = info["tooth"]
	# 판정: 이 이빨에 대고 있던 시간 ÷ 작업량
	var used := float(_tooth_work.get(_side * 100 + tooth, 0.0))
	var work := float(info.get("expect", _level.get("work", 1.0)))
	var judge := "good"
	var rate := 0.5
	for jl in JUDGE_LIMITS:
		if used <= work * float(jl[1]):
			judge = String(jl[0])
			rate = float(jl[2])
			break
	_judge_counts[judge] = int(_judge_counts[judge]) + 1
	var tier := combo_tier(_combo)
	if tier > _last_tier:
		_tier_fx_t = 0.0
		_tier_fx_level = tier
		_tier_fx_pos = _tip
		Sfx.play("done")
	_last_tier = tier
	var base := int(round(SCORE_TOOTH * rate))
	var gain := int(round(SCORE_TOOTH * rate * combo_mult(_combo)))
	var combo_part := gain - base
	_score += gain
	_tooth_points += base
	_combo_points += combo_part
	_teeth_done += 1
	var tc: Vector2 = _tooth_centers.get(tooth, info["pos"])
	var tpos := _screen(tc, _side)
	_add_fx("crumble", 5, _screen(info["pos"], _side), 0.35, 1.4)
	for i in 6:
		_spawn_bit(_screen(info["pos"], _side), 0)
	if judge == "perfect":
		_add_fx("sparkle", 5, tpos, 0.5, 1.2)
		_add_fx("fx_perfect", 7, tpos, 0.35, 0.9)
		_popup(tpos + Vector2(0, -16), "word_perfect", "+%d" % gain, COL_MINT)
		_shake = 3.5
	elif judge == "great":
		_add_fx("sparkle", 5, tpos, 0.45, 0.9)
		_add_fx("fx_good", 7, tpos, 0.3, 0.9)
		if _tex.has("word_great"):
			_popup(tpos + Vector2(0, -16), "word_great", "+%d" % gain, Color("7cc4f0"))
		else:
			_popup(tpos + Vector2(0, -16), "", "GREAT  +%d" % gain, Color("7cc4f0"))
		_shake = 2.8
	else:
		_add_fx("fx_good", 7, tpos, 0.3, 0.8)
		_popup(tpos + Vector2(0, -16), "word_good", "+%d" % gain, COL_YELLOW)
		_shake = 2.0
	Sfx.play("cpr_hit")
	Sfx.play("done")


func _hit_gum(lp: Vector2) -> void:
	if _gum_cd > 0.0:
		return
	_gum_cd = GUM_COOLDOWN
	_gum_count += 1
	_mistake(PENALTY_GUM)
	_paint_inflam(lp)
	var pos := _screen(lp, _side)
	# 글자는 이빨 반대쪽(위 잇몸이면 위로, 아래 잇몸이면 아래로) 띄워서 이빨을 가리지 않게
	var upper := lp.y < _bounds.get_center().y
	_popup(pos + Vector2(0, -16 if upper else 16), "", "잇몸 염증 -%d" % PENALTY_GUM, COL_RED, -1.0 if upper else 1.0)


func _damage(lp: Vector2) -> void:
	_damage_count += 1
	_damaged[_side * 100 + _cur_tooth] = true
	_mistake(PENALTY_DAMAGE)
	_make_crack(lp)
	var pos := _screen(lp, _side)
	for i in 10:
		# 법랑질 가루
		_drops.append({"pos": pos, "vel": Vector2(randf_range(-50, 50), randf_range(-70, -10)), "age": 0.0,
				"life": randf_range(0.3, 0.5), "col": Color("d6d3cc") if i % 2 == 0 else Color("9a958a")})
	_popup(pos + Vector2(0, -14), "word_miss", "이빨 손상 -%d" % PENALTY_DAMAGE, COL_RED)
	Sfx.play("cpr_fail")


func _make_crack(lp: Vector2) -> void:
	## 이빨 표면에 직접 법랑질 손상을 그림: 하얗게 닳은(분필 같은) 자국 -> 작은 패임 -> 가지 친 금이 퍼져 나감
	var start := Vector2i(int(lp.x), int(lp.y))
	var tooth := _map_at(start).y
	var px: Array = []
	var cols: Array = []
	var seen := {}
	var add := func(p: Vector2i, c: Color) -> void:
		var info := _map_at(p)
		if info.x != 1 or info.y != tooth or seen.has(p):
			return
		seen[p] = true
		px.append(p)
		cols.append(c)
	# 1) 닳은 자국: 반경 4~5px 불규칙한 회백색 얼룩
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var d := Vector2(dx, dy).length() + randf_range(-1.2, 1.2)
			if d <= 5.0:
				add.call(start + Vector2i(dx, dy), Color("d3cec4") if randf() < 0.6 else Color("c2bcb0"))
	# 2) 패임 (진한 점)
	for i in 4:
		add.call(start + Vector2i(randi_range(-2, 2), randi_range(-2, 2)), Color("8a8376"))
	# 3) 금: 가운데에서 2~3갈래로 꺾이며 뻗어 나감 (금 옆은 밝은 빛 한 줄)
	var branches := randi_range(2, 3)
	for b in branches:
		var ang := randf() * TAU
		var p := Vector2(start)
		var steps := randi_range(7, 13)
		for i in steps:
			ang += randf_range(-0.6, 0.6)
			p += Vector2.RIGHT.rotated(ang)
			var ip := Vector2i(int(round(p.x)), int(round(p.y)))
			var info := _map_at(ip)
			if info.x != 1 or info.y != tooth:
				break
			seen.erase(ip)
			add.call(ip, Color("6e675c"))
			var side_px := ip + (Vector2i(0, -1) if absf(cos(ang)) > 0.7 else Vector2i(-1, 0))
			add.call(side_px, Color("ffffff"))
			if i > 4 and randf() < 0.18:
				# 잔금
				var q := ip + Vector2i(randi_range(-1, 1), randi_range(-1, 1))
				add.call(q, Color("807a6e"))
	_cracks.append({"side": _side, "px": px, "col": cols, "shown": 0, "age": 0.0})


func _mistake(penalty: int) -> void:
	_score -= penalty
	_penalty_points += penalty
	_last_tier = 0
	_score_pop = 0.0
	_combo = 0
	_shake = 4.5
	_red_flash = 1.0
	Sfx.play("cpr_miss")


func removal_points() -> int:
	## 제거량 점수: 이빨마다 깎은 비율 x 100 (제거율 계산과 같은 몫)
	return int(_removed_work / maxf(0.001, float(_level.get("work", 1.0))) * SCORE_REMOVE)


func total_score() -> int:
	return maxi(0, _score + removal_points())


func max_subtotal() -> int:
	## 시간 보너스를 뺀 최대 점수 (매판 같음): 이빨 수 x 제거량 + 이빨마다 완성 x 콤보 배율(전부 이었을 때)
	var total := _teeth_total * SCORE_REMOVE
	for k in range(1, _teeth_total + 1):
		total += int(round(SCORE_TOOTH * combo_mult(k)))
	return total


## 콤보 단계 (배율이 바뀌는 3 / 6 / 10 이빨). 숫자 대신 색과 이펙트로만 차이를 보여줌 (CPR 과 같은 방식)
const TIER_COLORS := [Color("f4f6fb"), Color("7cc4f0"), Color("f2d16b"), Color("a9dcc9")]
var _last_tier := 0
var _tier_fx_t := 99.0
var _tier_fx_level := 0
var _tier_fx_pos := Vector2.ZERO


func combo_tier(c: int) -> int:
	var n := COMBO_TIERS.size()
	for i in n:
		if c >= int(COMBO_TIERS[i][0]):
			return n - 1 - i
	return 0


func _tier_color(tier: int) -> Color:
	if tier >= 3:
		return Color.from_hsv(fposmod(_anim * 0.6, 1.0), 0.45, 1.0)
	return TIER_COLORS[clampi(tier, 0, 3)]


func _draw_tier_aura(center: Vector2, tier: int, alpha: float) -> void:
	if tier <= 0:
		return
	var col := _tier_color(tier)
	var count := tier * 4
	var r := 18.0 + tier * 3.0
	for i in count:
		var ang := _anim * (1.5 + tier) + TAU * float(i) / float(count)
		var p := center + Vector2(cos(ang) * r, sin(ang) * r * 0.5)
		_canvas.draw_rect(Rect2(p.round(), Vector2(2, 2) if i % 2 == 0 else Vector2(1, 1)), Color(col, alpha * 0.9))


func _draw_tier_burst() -> void:
	if _tier_fx_t > 0.7:
		return
	var t := _tier_fx_t / 0.7
	var col := _tier_color(_tier_fx_level)
	var a := 1.0 - t
	var fk := "tierfx_%d_%d" % [clampi(_tier_fx_level, 1, 3), clampi(int(t * 6.0) + 1, 1, 6)]
	if _tex.has(fk):
		_blit(fk, _tier_fx_pos, Vector2(1.2, 1.2))
		return
	for k in _tier_fx_level + 1:
		var rr := 8.0 + (t * 70.0) * (1.0 - k * 0.22)
		_canvas.draw_arc(_tier_fx_pos, rr, 0.0, TAU, 32, Color(col, a), 3.0 - k * 0.6)
	var rays := 8 + _tier_fx_level * 4
	for i in rays:
		var dir := Vector2.RIGHT.rotated(TAU * float(i) / float(rays) + _tier_fx_level)
		var r0 := 12.0 + t * 34.0
		_canvas.draw_line(_tier_fx_pos + dir * r0, _tier_fx_pos + dir * (r0 + 8.0 + _tier_fx_level * 4.0), Color(col, a), 2.0)


func combo_mult(c: int) -> float:
	for tier in COMBO_TIERS:
		if c >= int(tier[0]):
			return float(tier[1])
	return 1.0


func pass_score() -> int:
	## 합격 점수 = 최대 점수 x 난이도별 비율 (10점 단위)
	return int(round(max_subtotal() * float(_level.get("pass_ratio", 0.5)) / 10.0)) * 10


func grade() -> String:
	if _result != "win":
		return "F"
	var sub := float(total_score() - _bonus) / float(maxi(1, max_subtotal()))
	for g in GRADES:
		if sub >= float(g[1]) - 0.0001:
			return String(g[0])
	return "C"


func ratio() -> float:
	return clampf(_removed_work / maxf(0.001, _total_work), 0.0, 1.0)


func _end_round() -> void:
	Input.mouse_mode = _prev_mouse_mode
	_running = false
	_vibrating = false
	_buzz.stop()
	if (_cells[0] as Dictionary).is_empty() and (_cells[1] as Dictionary).is_empty():
		_bonus = int(_time_left) * TIME_BONUS
		_score += _bonus
	var ok := total_score() >= pass_score()
	_result = "win" if ok else "lose"
	_result_t = 0.0
	Sfx.play("done" if ok else "cpr_fail")
	await get_tree().create_timer(0.6).timeout
	finished.emit(ok)


# --- 연출 -----------------------------------------------------------------

func _add_fx(fx_name: String, frames: int, pos: Vector2, life: float, size := 1.0) -> void:
	_fx.append({"name": fx_name, "frames": frames, "pos": pos, "age": 0.0, "life": life, "scale": size})


func _spawn_bit(pos: Vector2, kind: int) -> void:
	var pick := kind * 3 + randi_range(1, 3)
	_bits.append({"pos": pos, "vel": Vector2(randf_range(-60, 60), randf_range(-90, -30)), "age": 0.0,
			"tex": "tartar_%d" % pick, "spin": randf_range(-8.0, 8.0)})


func _popup(pos: Vector2, tex: String, text: String, color: Color, drift := -1.0) -> void:
	_popups.append({"pos": pos, "tex": tex, "text": text, "color": color, "age": 0.0, "drift": drift})


func _paint_inflam(lp: Vector2) -> void:
	## 잇몸 픽셀에만 빨갛게 부은 자국 (가운데 진하고 바깥 옅게). 손상 그림처럼 0.4초 동안 퍼짐
	var c := Vector2i(int(lp.x), int(lp.y))
	var px: Array = []
	var cols: Array = []
	for r in range(0, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := c + Vector2i(dx, dy)
				var d := Vector2(dx, dy).length() + randf_range(-0.8, 0.8)
				if d > 6.5 or _map_at(p).x != 2:
					continue
				var col := Color("c8323f") if d < 2.5 else (Color("d9505a") if d < 4.5 else Color("e57a80"))
				col.a = 0.9 if d < 4.5 else 0.6
				px.append(p)
				cols.append(col)
	_cracks.append({"side": _side, "px": px, "col": cols, "shown": 0, "age": 0.0})


func _spray_dir() -> Vector2:
	## 손잡이 -> 팁 방향 (팁 앞쪽)
	return Vector2.RIGHT.rotated(SCALER_ANGLE) * -1.0


func _emit_water(delta: float, on_tooth: bool) -> void:
	## 팁 앞쪽으로 가는 물줄기. 이빨에 닿아 있으면 튀는 물방울도 섞음
	_drop_acc += delta * 110.0
	var fwd := _spray_dir()
	while _drop_acc >= 1.0:
		_drop_acc -= 1.0
		var spread := randf_range(-0.35, 0.35)
		var v := fwd.rotated(spread) * randf_range(70.0, 150.0)
		if on_tooth and randf() < 0.35:
			v = (-fwd).rotated(randf_range(-1.2, 1.2)) * randf_range(40.0, 90.0) + Vector2(0, -30)
		_drops.append({"pos": _tip + fwd * 2.0, "vel": v, "age": 0.0, "life": randf_range(0.18, 0.32)})


func _update_effects(delta: float) -> void:
	# 법랑질 손상이 0.4초 동안 퍼져 나감
	for c in _cracks:
		c["age"] = float(c["age"]) + delta
		var arr: Array = c["px"]
		var target := mini(arr.size(), int(float(c["age"]) / 0.4 * arr.size()) + 1)
		var img: Image = _wear_img[int(c["side"])]
		for i in range(int(c["shown"]), target):
			var p: Vector2i = arr[i]
			img.set_pixel(p.x, p.y, c["col"][i])
		if target > int(c["shown"]):
			c["shown"] = target
			_wear_dirty[int(c["side"])] = true
	_cracks = _cracks.filter(func(c): return int(c["shown"]) < (c["px"] as Array).size())
	for d in _drops:
		d["age"] = float(d["age"]) + delta
		d["vel"] = (d["vel"] as Vector2) * (1.0 - 3.0 * delta) + Vector2(0, 160) * delta
		d["pos"] = (d["pos"] as Vector2) + (d["vel"] as Vector2) * delta
	_drops = _drops.filter(func(d): return float(d["age"]) < float(d["life"]))
	for f in _fx:
		f["age"] = float(f["age"]) + delta
	_fx = _fx.filter(func(f): return float(f["age"]) < float(f["life"]))
	for b in _bits:
		b["age"] = float(b["age"]) + delta
		b["vel"] = (b["vel"] as Vector2) + Vector2(0, 260) * delta
		b["pos"] = (b["pos"] as Vector2) + (b["vel"] as Vector2) * delta
	_bits = _bits.filter(func(b): return float(b["age"]) < 0.6)
	for p in _popups:
		p["age"] = float(p["age"]) + delta
	_popups = _popups.filter(func(p): return float(p["age"]) < 0.9)


# --- 입력 / 선택창 ----------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _menu_active:
		_menu_input(event)
		return
	if _running and event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = _prev_mouse_mode
		_running = false
		_buzz.stop()
		_result = "lose"
		finished.emit(false)
	if _running:
		var flip := false
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_Q or event.physical_keycode == KEY_TAB):
			flip = true
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				flip = true
			elif event.button_index == MOUSE_BUTTON_LEFT and _flip_button_rect().has_point(_canvas.get_local_mouse_position()):
				flip = true
			elif event.button_index == MOUSE_BUTTON_LEFT and _tip_button_rect().has_point(_canvas.get_local_mouse_position()):
				_toggle_tip()
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN or event.button_index == MOUSE_BUTTON_MIDDLE:
				_toggle_tip()
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
			_toggle_tip()
		if flip:
			_request_flip()
	if event is InputEventKey or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()      # 게임 중 키 입력이 플레이어에게 새지 않게


func _choose(title: String, items: Array, start := 0) -> String:
	_menu_title = title
	_menu_items = items
	_menu_index = start
	_menu_active = true
	var id: String = await _menu_picked
	_menu_active = false
	return id


func _pick_level() -> String:
	var items := []
	for id in LEVELS:
		items.append({"id": id, "label": LEVELS[id]["label"], "icon": "badge_" + String(id)})
	return await _choose("스케일링 난이도 선택", items, maxi(0, LEVELS.keys().find(level_id)))


func _pick_result(ok: bool) -> String:
	var items := [
		{"id": "retry", "label": "다시 도전 (같은 난이도)", "icon": "icon_retry"},
		{"id": "change", "label": "난이도 변경", "icon": "icon_change"},
		{"id": "quit", "label": "그만하기", "icon": "icon_quit"},
	]
	var picked: String = await _choose("어떻게 할까요?", items, 0 if not ok else 2)
	return "quit" if picked.is_empty() else picked


var _menu_rects: Array = []   # 그릴 때 저장하는 줄 영역 (마우스로 고르기)


func _menu_row_at(pos: Vector2) -> int:
	for i in _menu_rects.size():
		if (_menu_rects[i] as Rect2).has_point(pos):
			return i
	return -1


func _menu_input(event: InputEvent) -> void:
	# 마우스: 올리면 그 줄 선택, 클릭하면 그 줄을 누름 (E 를 누른 것과 달리 클릭한 줄이 골라짐)
	if event is InputEventMouseMotion:
		var hover := _menu_row_at(_canvas.get_local_mouse_position())
		if hover >= 0:
			_menu_index = hover
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var hit := _menu_row_at(_canvas.get_local_mouse_position())
			if hit >= 0:
				_menu_index = hit
				Sfx.play("cpr_hit")
				_menu_picked.emit(String(_menu_items[hit]["id"]))
		get_viewport().set_input_as_handled()
		return
	var n := _menu_items.size()
	if event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
		_menu_index = (_menu_index + n - 1) % n
	elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
		_menu_index = (_menu_index + 1) % n
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		Sfx.play("cpr_hit")
		_menu_picked.emit(String(_menu_items[_menu_index]["id"]))
	elif event.is_action_pressed("ui_cancel"):
		_menu_picked.emit("")
	else:
		return
	get_viewport().set_input_as_handled()


# --- 그리기 ---------------------------------------------------------------

func _blit(key: String, center: Vector2, sc := Vector2.ONE, tint := Color.WHITE, rot := 0.0) -> void:
	var tex: Texture2D = _tex.get(key)
	if tex == null:
		return
	_canvas.draw_set_transform(center + _shake_off, rot, sc)
	_canvas.draw_texture(tex, -tex.get_size() / 2.0, tint)
	_canvas.draw_set_transform(Vector2.ZERO)


func _text(pos: Vector2, text: String, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	_canvas.draw_string_outline(font, pos, text, align, width, size, 4, Color(COL_NAVY, color.a))
	_canvas.draw_string(font, pos, text, align, width, size, color)


func _draw_game() -> void:
	_canvas.draw_set_transform(Vector2.ZERO)
	_canvas.draw_rect(Rect2(0, 0, 640, 360), Color(0.05, 0.06, 0.11, 0.92))
	if _mw == 0:
		return
	# 위쪽 바: 제목 / 남은 시간
	_blit("bar", BAR_POS + Vector2(304, 14))
	var lv_name := String(LEVELS[level_id]["label"]).split(" ")[0]
	_text(BAR_POS + Vector2(17, 17), "스케일링!  " + lv_name, 11, COL_TEXT, 172.0, HORIZONTAL_ALIGNMENT_CENTER)
	if not _level.is_empty():
		var t_ratio := clampf(_time_left / float(_level["time"]), 0.0, 1.0)
		var tcol := COL_MINT if t_ratio > 0.3 else (COL_YELLOW if t_ratio > 0.12 else COL_RED)
		_canvas.draw_rect(Rect2(BAR_POS + Vector2(211, 10), Vector2(379.0 * t_ratio, 6)), tcol)
		_text(BAR_POS + Vector2(530, 30), "%d초" % int(ceil(_time_left)), 10, COL_SUB, 60.0, HORIZONTAL_ALIGNMENT_RIGHT)

	# 입 틀
	var frame := Rect2(_mouth_pos - Vector2(12, 32), Vector2(_mw + 24, _mh + 42))
	if _frame_box != null:
		_canvas.draw_style_box(_frame_box, frame)
	var side_text := "왼쪽 면" if _side == 0 else "오른쪽 면"
	if not _level.is_empty():
		side_text += "   남은 치석 %d%%" % int(round(side_left(_side) * 100.0))
	_text(frame.position + Vector2(38, 17), side_text, 11, COL_TEXT)
	# 오른쪽: 반대쪽 면 버튼 (Q / Tab / 오른쪽 클릭, 또는 이 버튼을 왼쪽 클릭)
	var btn := _flip_button_rect()
	var other := 1 - _side
	var hover := btn.has_point(_canvas.get_local_mouse_position())
	_canvas.draw_rect(btn.grow(1.0), COL_NAVY)
	_canvas.draw_rect(btn, COL_MINT if hover else Color("2c3350"))
	var other_name := "오른쪽" if other == 1 else "왼쪽"
	var other_left := int(round(side_left(other) * 100.0)) if not _level.is_empty() else 100
	var btxt := "⇄ %s %d%%  [Q]" % [other_name, other_left] if other_left > 0 else "%s 면 완료 ✓" % other_name
	var font2 := ThemeDB.fallback_font
	_canvas.draw_string(font2, btn.position + Vector2(0, 13), btxt, HORIZONTAL_ALIGNMENT_CENTER, btn.size.x, 10, COL_NAVY if hover else COL_TEXT)
	# 가운데: 지금 팁 (클릭 / R / 휠로 바꿈). 바꾼 직후 통! 커짐
	var tb := _tip_button_rect()
	var thover := tb.has_point(_canvas.get_local_mouse_position())
	var tk := 1.0 + 0.25 * exp(-_tip_pop * 14.0)
	var tcolb := COL_MINT if tip_id == "universal" else COL_YELLOW
	var tr2 := Rect2(tb.get_center() - tb.size * tk / 2.0, tb.size * tk)
	_canvas.draw_rect(tr2.grow(1.0), COL_NAVY)
	_canvas.draw_rect(tr2, tcolb if thover else Color("2c3350"))
	_canvas.draw_rect(Rect2(tr2.position + Vector2(3, 4), Vector2(10, tr2.size.y - 8)), tcolb)
	_canvas.draw_string(font2, tr2.position + Vector2(16, 13), "%s [R]" % TIPS[tip_id]["label"], HORIZONTAL_ALIGNMENT_LEFT, tr2.size.x - 18, 10, COL_NAVY if thover else COL_TEXT)

	# 입 (면 바꿀 때는 가로로 접혔다 펴짐)
	var k := 1.0 if _side == 0 else -1.0
	var shown := _side
	if _flip_t >= 0.0:
		var c := cos(PI * _flip_t / FLIP_TIME)
		k = c * (1.0 if _flip_from == 0 else -1.0)
		shown = _flip_from if c > 0.0 else _flip_to
	var origin := _mouth_pos + Vector2(_mw / 2.0, 0) + _shake_off
	_canvas.draw_set_transform(origin, 0.0, Vector2(k, 1.0))
	var off := Vector2(-_mw / 2.0, 0)
	_canvas.draw_texture(_tex["mouth_base"], off)
	if _wear_tex[shown] != null:
		_canvas.draw_texture(_wear_tex[shown], off)
	if _overlay_tex[shown] != null:
		# 진한 갈색 테두리(1px)를 먼저 그려서 이빨/잇몸과 확실히 구분
		var ot: Texture2D = _overlay_tex[shown]
		var edge := Color(0.25, 0.14, 0.05, 0.9)
		for o in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			_canvas.draw_texture(ot, off + o, edge)
		_canvas.draw_texture(ot, off)
		# 남은 칸이 3개 이하인 이빨: 그 칸마다 작은 깜빡이 동그라미 (작은 잔치석을 놓치지 않게)
		if _running:
			var blink := 0.55 + 0.45 * sin(_anim * 10.0)
			for c in _cells[shown]:
				var d: Array = _cells[shown][c]
				if int(_blob_left[shown].get(int(d[2]), 99)) <= 3:
					_canvas.draw_arc(off + Vector2(c * CELL) + Vector2(1.5, 1.5), 4.0, 0.0, TAU, 12, Color(1, 1, 1, blink), 1.0)
		# 얼마 안 남았으면 남은 덩어리 위치에 깜빡이는 동그라미
		if _running and side_left(shown) <= 0.25:
			var pulse := 0.5 + 0.5 * sin(_anim * 8.0)
			for blob in _blob_left[shown]:
				if int(_blob_left[shown][blob]) <= 0:
					continue
				var bp: Vector2 = off + (_blob_info[shown][blob]["pos"] as Vector2)
				_canvas.draw_arc(bp, 7.0 + pulse * 2.0, 0.0, TAU, 16, Color(COL_YELLOW, 0.5 + 0.4 * pulse), 1.5)
	_canvas.draw_set_transform(Vector2.ZERO)

	_canvas.draw_set_transform(origin, 0.0, Vector2(k, 1.0))
	_draw_lips(off, shown)
	_canvas.draw_set_transform(Vector2.ZERO)
	# 스케일러는 입술/털 위에 그림 (코 쪽으로 가도 손잡이가 가려지지 않게). 끝이 입술 밑이면 입술이 반투명해짐
	if _running and _counting <= 0.0 and _flip_t < 0.0:
		_draw_drops()
		_draw_scaler()
	if _running and _counting <= 0.0 and _flip_t < 0.0 and _lip_alpha < 0.99:
		# 입술 밑에서도 스케일러 끝이 살짝 보이게
		_canvas.draw_circle(_tip, 1.5, Color(1, 1, 1, 0.6))

	# 이펙트
	for f in _fx:
		var n := int(f["frames"])
		var idx := clampi(int(float(f["age"]) / float(f["life"]) * n), 0, n - 1)
		var s := float(f["scale"])
		_blit("%s_%d" % [f["name"], idx + 1], f["pos"], Vector2(s, s))
	for b in _bits:
		var a := 1.0 - float(b["age"]) / 0.6
		_blit(b["tex"], b["pos"], Vector2(0.5, 0.5), Color(1, 1, 1, a), float(b["age"]) * float(b["spin"]))
	for p in _popups:
		var age := float(p["age"])
		var a2 := clampf((0.9 - age) / 0.3, 0.0, 1.0)
		var pop := 1.0 + 0.5 * exp(-age * 18.0)
		var pp: Vector2 = (p["pos"] as Vector2) + Vector2(0, float(p.get("drift", -1.0)) * age * 22.0)
		if not String(p["tex"]).is_empty():
			_blit(p["tex"], pp, Vector2(0.45, 0.45) * pop, Color(1, 1, 1, a2))
			pp.y += 16.0
		var pc: Color = p["color"]
		pc.a = a2
		_text(pp + Vector2(-60, 4), String(p["text"]), 11, pc, 120.0, HORIZONTAL_ALIGNMENT_CENTER)

	# 실수 시 붉은 테두리
	if _red_flash > 0.0:
		var rc := Color(COL_RED, 0.45 * _red_flash)
		_canvas.draw_rect(Rect2(0, 0, 640, 6), rc)
		_canvas.draw_rect(Rect2(0, 354, 640, 6), rc)
		_canvas.draw_rect(Rect2(0, 0, 6, 360), rc)
		_canvas.draw_rect(Rect2(634, 0, 6, 360), rc)

	_draw_tier_burst()
	_draw_hud()

	# 카운트다운 3 2 1 GO
	if _running and _counting > 0.0:
		var step := 0.6
		var left := int(ceil(_counting / step))
		var age := step - fposmod(_counting, step)
		var cname: String = {4: "count_3", 3: "count_2", 2: "count_1", 1: "count_go"}.get(left, "count_3")
		var kk := 1.0 + 0.3 * exp(-age * 9.0) * cos(age * 22.0) - 0.4 * exp(-age * 40.0)
		_blit(cname, Vector2(320, 170), Vector2(kk, kk) * 1.6)

	# 결과: 배너 + 점수 내역 + 등급
	if not _result.is_empty():
		_canvas.draw_rect(Rect2(0, 0, 640, 360), Color(0.03, 0.04, 0.08, 0.55))
		var win := _result == "win"
		var bc := Vector2(320, 56)
		_blit("banner_win" if win else "banner_lose", bc)
		var font := ThemeDB.fallback_font
		_canvas.draw_string(font, bc + Vector2(-170, 0), "스케일링 성공!" if win else "스케일링 실패...", HORIZONTAL_ALIGNMENT_CENTER, 340.0, 22, COL_NAVY)
		_canvas.draw_string(font, bc + Vector2(-170, 22), "점수 %d   (합격 %d)" % [total_score(), pass_score()], HORIZONTAL_ALIGNMENT_CENTER, 340.0, 13, COL_NAVY)
		# 내역 판
		var box := Rect2(150, 100, 340, 112)
		_canvas.draw_rect(box.grow(2.0), COL_NAVY)
		_canvas.draw_rect(box, Color("2c3350"))
		var rows := [
			["치석 제거량", "%d%%" % int(ratio() * 100.0), "+%d" % removal_points(), COL_TEXT],
			["이빨 완성", "%d / %d개" % [_teeth_done, _teeth_total], "+%d" % _tooth_points, COL_TEXT],
			["판정", "P %d · GR %d · G %d" % [_judge_counts["perfect"], _judge_counts["great"], _judge_counts["good"]], "", COL_SUB],
			["콤보", "최고 %d" % _max_combo, "+%d" % _combo_points, COL_YELLOW],
			["시간 보너스", "%d초 남음" % int(_time_left) if _bonus > 0 else "전부 제거 시", "+%d" % _bonus, COL_MINT],
			["감점", "잇몸 %d · 손상 %d" % [_gum_count, _damage_count], "-%d" % _penalty_points, COL_RED],
		]
		for i in rows.size():
			var ry := box.position.y + 15.0 + 16.0 * i
			var r: Array = rows[i]
			_canvas.draw_string(font, Vector2(box.position.x + 10, ry), String(r[0]), HORIZONTAL_ALIGNMENT_LEFT, 90, 11, COL_SUB)
			_canvas.draw_string(font, Vector2(box.position.x + 100, ry), String(r[1]), HORIZONTAL_ALIGNMENT_LEFT, 110, 11, COL_SUB)
			_canvas.draw_string(font, Vector2(box.position.x + 200, ry), String(r[2]), HORIZONTAL_ALIGNMENT_RIGHT, 60, 11, r[3])
		# 등급 (큰 글자, 통! 튀어나옴)
		var gtxt := grade()
		var gcol: Color = {"S": COL_YELLOW, "A": COL_MINT, "B": Color("5aa0d9"), "C": COL_SUB, "F": COL_RED}.get(gtxt, COL_TEXT)
		var gc := Vector2(box.end.x - 40, box.position.y + 48)
		var gkey := "grade_" + gtxt.to_lower()
		if _tex.has(gkey):
			# 0.4초 늦게 쾅! 하고 크게 나타났다 제자리로
			var rt := maxf(0.0, _result_t - 0.4)
			if _result_t >= 0.4:
				var gk := 1.0 + 0.6 * exp(-rt * 9.0) * cos(rt * 20.0)
				_blit(gkey, gc, Vector2(gk, gk))
		else:
			_canvas.draw_circle(gc, 24.0, COL_NAVY)
			_canvas.draw_circle(gc, 21.0, Color("18203a"))
			_canvas.draw_string_outline(font, gc + Vector2(-24, 12), gtxt, HORIZONTAL_ALIGNMENT_CENTER, 48, 34, 5, COL_NAVY)
			_canvas.draw_string(font, gc + Vector2(-24, 12), gtxt, HORIZONTAL_ALIGNMENT_CENTER, 48, 34, gcol)
		_canvas.draw_string(font, gc + Vector2(-30, 38), "등급", HORIZONTAL_ALIGNMENT_CENTER, 60, 9, COL_SUB)
	if _menu_active:
		_draw_menu()


func _draw_lips(off: Vector2, shown: int) -> void:
	## 입술/털. 스케일러 끝이 입술 밑에 있으면 끝 주변 32x32 창만 반투명하게 (얼굴 전체가 밝아지지 않게)
	var tex: Texture2D = _tex["mouth_lips"]
	if _lip_alpha >= 0.99 or not _running or _flip_t >= 0.0 or shown != _side:
		_canvas.draw_texture(tex, off)
		return
	var full := Rect2(Vector2.ZERO, Vector2(_mw, _mh))
	var lp := _local(_tip)
	var hole := Rect2(lp - Vector2(16, 16), Vector2(32, 32)).intersection(full)
	var pieces := [
		Rect2(0, 0, _mw, hole.position.y),
		Rect2(0, hole.end.y, _mw, _mh - hole.end.y),
		Rect2(0, hole.position.y, hole.position.x, hole.size.y),
		Rect2(hole.end.x, hole.position.y, _mw - hole.end.x, hole.size.y),
	]
	for piece in pieces:
		var r: Rect2 = piece
		if r.size.x > 0.0 and r.size.y > 0.0:
			_canvas.draw_texture_rect_region(tex, Rect2(off + r.position, r.size), r)
	if hole.size.x > 0.0 and hole.size.y > 0.0:
		_canvas.draw_texture_rect_region(tex, Rect2(off + hole.position, hole.size), hole, Color(1, 1, 1, _lip_alpha))


func _flip_button_rect() -> Rect2:
	var frame := Rect2(_mouth_pos - Vector2(12, 32), Vector2(_mw + 24, _mh + 42))
	return Rect2(frame.end.x - 132, frame.position.y + 5, 118, 18)


func _draw_scaler() -> void:
	var frame := 1
	if _vibrating:
		frame = 2 + int(_anim * 30.0) % 3
	# 팁별 그림이 있으면 그것을, 없으면 예전 스케일러 + 코드로 그린 비버테일 날
	var tex: Texture2D = _tex.get("scaler_%s_%d" % [tip_id, frame])
	var tip_pt: Vector2 = TIP_POINTS.get(tip_id, SCALER_TIP)
	var own_art := tex != null
	if not own_art:
		tex = _tex.get("scaler_%d" % frame)
		tip_pt = SCALER_TIP
	var jitter := Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)) if _vibrating else Vector2.ZERO
	if tex != null:
		_canvas.draw_set_transform(_tip + jitter, SCALER_ANGLE, Vector2.ONE)
		_canvas.draw_texture(tex, -tip_pt)
		if tip_id == "beaver" and not own_art:
			# 비버테일: 끝 9px 를 굵고 납작한 은색 날로 (테두리 + 밝은 면 + 반짝 한 줄)
			_canvas.draw_rect(Rect2(-1, -2.5, 11, 5), COL_NAVY)
			_canvas.draw_rect(Rect2(0, -1.5, 9, 3), Color("c9d3e6"))
			_canvas.draw_rect(Rect2(1, -1.5, 7, 1), Color("f4f6fb"))
			_canvas.draw_rect(Rect2(0, 0.5, 9, 1), Color("8f9bb8"))
		_canvas.draw_set_transform(Vector2.ZERO)
	else:
		_canvas.draw_line(_tip, _tip + Vector2(60, -36), COL_SUB, 4.0)
	if _vibrating:
		# 팁 바로 앞의 물안개 (팁 방향으로 기울여 그림)
		var fwd := _spray_dir()
		_blit("spray_%d" % (1 + int(_anim * 12.0) % 4), _tip + fwd * 8.0, Vector2(0.7, 0.7), Color(1, 1, 1, 0.7), fwd.angle() + PI)


func _draw_drops() -> void:
	for d in _drops:
		var a := 1.0 - float(d["age"]) / float(d["life"])
		var p: Vector2 = d["pos"]
		var col: Color = d["col"] if d.has("col") else (Color("dff3f7") if int(p.x + p.y) % 3 != 0 else Color("a9dcc9"))
		col.a = 0.9 * a
		var sz := 2.0 if float(d["age"]) < 0.08 else 1.0
		_canvas.draw_rect(Rect2(p.round(), Vector2(sz, sz)), col)


func _draw_hud() -> void:
	var y := 330.0
	# 좌측 하단: 점수 / 콤보 패널 (어두운 판 + 큰 숫자, 오를 때 통! 커짐)
	var panel := Rect2(18, 306, 176, 46)
	var tp: Texture2D = _tex.get("timer_panel")
	if tp != null:
		_canvas.draw_texture_rect(tp, panel, false)
	else:
		_canvas.draw_rect(panel.grow(2.0), COL_NAVY)
		_canvas.draw_rect(panel, Color("2c3350"))
	_canvas.draw_rect(Rect2(panel.position + Vector2(8, 7), Vector2(72, 32)), Color("12151f"))
	_canvas.draw_rect(Rect2(panel.position + Vector2(86, 7), Vector2(82, 32)), Color("12151f"))
	var font := ThemeDB.fallback_font
	_canvas.draw_string(font, panel.position + Vector2(12, 17), "점수", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COL_SUB)
	var sk := 1.0 + 0.35 * exp(-_score_pop * 14.0)
	_text(panel.position + Vector2(12, 35), str(total_score()), int(16.0 * sk), COL_TEXT, 64.0, HORIZONTAL_ALIGNMENT_RIGHT)
	_canvas.draw_string(font, panel.position + Vector2(90, 17), "콤보", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COL_SUB)
	var pop := 1.0 + 0.5 * exp(-_combo_pop * 16.0)
	var ccol := COL_SUB if _combo < 2 else _tier_color(combo_tier(_combo))
	_text(panel.position + Vector2(90, 35), "x%d" % _combo, int(16.0 * pop), ccol, 74.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# 가운데: 점수 막대 (합격선 빨간 표시, A/S 눈금). 감점되면 막대가 줄어드는 게 보임
	var bar := Rect2(214, y - 12, 220, 11)
	var sb: Texture2D = _tex.get("score_bar_frame")
	if sb != null:
		_canvas.draw_texture_rect(sb, bar.grow(4.0), false)
	else:
		_canvas.draw_rect(bar.grow(2.0), COL_NAVY)
	_canvas.draw_rect(bar, Color("18203a"))
	if not _level.is_empty():
		var mx := float(maxi(1, max_subtotal()))
		var total := total_score()
		var pass_s := pass_score()
		var fill := clampf(total / mx, 0.0, 1.0)
		var fcol := COL_MINT if total >= pass_s else COL_YELLOW
		if _red_flash > 0.5:
			fcol = COL_RED
		_canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), fcol)
		_canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, 2)), Color(1, 1, 1, 0.35))
		for g in GRADES:
			var gx := bar.position.x + bar.size.x * minf(1.0, float(g[1]))
			_canvas.draw_rect(Rect2(gx - 0.5, bar.position.y, 1, bar.size.y), Color(1, 1, 1, 0.35))
		var px := bar.position.x + bar.size.x * clampf(pass_s / mx, 0.0, 1.0)
		_canvas.draw_rect(Rect2(px - 1, bar.position.y - 4, 2, bar.size.y + 8), COL_RED)
		var font3 := ThemeDB.fallback_font
		_canvas.draw_string(font3, Vector2(px - 30, bar.position.y - 6), "합격 %d" % pass_s, HORIZONTAL_ALIGNMENT_CENTER, 60, 8, COL_RED)
		_text(Vector2(214, y + 16), "점수 %d / 최대 %d   치석 %d%%" % [total, int(mx), int(ratio() * 100.0)], 10, COL_SUB, 220.0, HORIZONTAL_ALIGNMENT_CENTER)
	# 오른쪽: 치아 시간 - 15칸 (1칸 = 1초). 10초부터 노랑/빨강으로 깜빡, 15초에 손상
	_draw_tooth_meter(Vector2(458, y - 18))
	# 스케일러 옆 작은 원형 게이지 (이빨에 대고 있을 때만)
	if _combo >= 2 and _combo_show > 0.0 and _running and _flip_t < 0.0:
		# 콤보가 오를 때마다 스케일러 오른쪽 아래에 1.4초 동안 "COMBO n" (통! 튀어나왔다 서서히 사라짐)
		var ca := clampf(_combo_show / 0.4, 0.0, 1.0)
		var cpop := 1.0 + 0.6 * exp(-_combo_pop * 14.0)
		var cpos := _tip + Vector2(30, 22)
		_blit("word_combo", cpos, Vector2(0.4, 0.4) * cpop, Color(1, 1, 1, ca))
		var nsize := int(14.0 * cpop)
		var ncol := _tier_color(combo_tier(_combo))
		ncol.a = ca
		_text(cpos + Vector2(25, 6), str(_combo), nsize, ncol)
		_draw_tier_aura(cpos + Vector2(10, 0), combo_tier(_combo), ca)
	if _margin_time > 0.4 and _running and _flip_t < 0.0:
		# 치은 경계 경고: 잇몸 아이콘 + 3초 막대
		var gp := _tip + Vector2(16, 10)
		_blit("warn_gum", gp, Vector2(0.8, 0.8) * (1.0 + 0.15 * absf(sin(_anim * 12.0))))
		var gb := Rect2(gp + Vector2(9, -3), Vector2(22, 5))
		_canvas.draw_rect(gb.grow(1.0), COL_NAVY)
		_canvas.draw_rect(Rect2(gb.position, Vector2(gb.size.x * clampf(_margin_time / _margin_limit, 0.0, 1.0), gb.size.y)), COL_RED)
	if _cur_tooth > 0 and _running and _counting <= 0.0 and _flip_t < 0.0:
		var t := float(_tooth_time.get(_side * 100 + _cur_tooth, 0.0))
		if t > 0.3:
			_draw_ring(_tip + Vector2(-18, -18), t)


## 치아 시간 패널(timer_panel.png 150x29) 안의 15칸 / 아이콘 자리 (tools/build_scaling.py 출력값)
const SLOT_X0 := 30.09
const SLOT_PITCH := 7.405
const SLOT_Y := 6.54
const SLOT_SIZE := Vector2(6, 15)
const ICON_CENTER := Vector2(16.6, 14.4)


func _tooth_state(t: float) -> String:
	## "mint"(안전) / "yellow"(10초~) / "red"(13초~)
	if t < _tooth_warn:
		return "mint"
	return "yellow" if t < _tooth_limit * 0.87 else "red"


func _draw_ring(center: Vector2, t: float) -> void:
	## 시계처럼 채워지는 원(8프레임) + 가운데 남은 초. 경고 구간이면 노랑/빨강으로 바뀌고 통통 튐
	var frac := clampf(t / _tooth_limit, 0.0, 1.0)
	var state := _tooth_state(t)
	var k := 1.0
	if state != "mint":
		k += 0.14 * absf(sin(_anim * 12.0))
	var key := "ring_%s_%d" % [state, 1 + int(round(frac * 7.0))]
	if _tex.has(key):
		_blit(key, center, Vector2(k, k))
	else:
		_canvas.draw_circle(center, 10.0, COL_NAVY)
		_canvas.draw_arc(center, 7.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 24, COL_MINT if state == "mint" else COL_RED, 3.0)
	var left := str(int(ceil(_tooth_limit - t)))
	var font := ThemeDB.fallback_font
	var col := COL_TEXT if state == "mint" else (COL_YELLOW if state == "yellow" else Color("ffb0b0"))
	_canvas.draw_string_outline(font, center + Vector2(-8, 4), left, HORIZONTAL_ALIGNMENT_CENTER, 16, 10, 3, COL_NAVY)
	_canvas.draw_string(font, center + Vector2(-8, 4), left, HORIZONTAL_ALIGNMENT_CENTER, 16, 10, col)


func _draw_tooth_meter(pos: Vector2) -> void:
	## 하단 오른쪽 치아 시간 패널: 이빨 아이콘(깨끗 / 경고 / 금 간) + 15칸(1칸 = 1초) + 아래 라벨
	var t := 0.0
	var key_t := _side * 100 + _cur_tooth
	var active := _cur_tooth > 0 and _running
	if active:
		t = float(_tooth_time.get(key_t, 0.0))
	var panel: Texture2D = _tex.get("timer_panel")
	if panel != null:
		_canvas.draw_texture(panel, pos)
	else:
		_canvas.draw_rect(Rect2(pos, Vector2(150, 29)), Color("2c3350"))
	var state := _tooth_state(t)
	var blink := state != "mint" and int(_anim * 8.0) % 2 == 0
	var fill := t / _tooth_limit * 15.0            # 15칸 = 그 난이도의 제한 시간 전체
	for i in 15:
		var slot := Rect2(pos + Vector2(round(SLOT_X0 + i * SLOT_PITCH), round(SLOT_Y)), SLOT_SIZE)
		var part := clampf(fill - float(i), 0.0, 1.0)
		if part <= 0.0:
			continue
		var cname := "mint" if i < 10 else ("yellow" if i < 13 else "red")
		if blink:
			cname = "white" if cname != "mint" else "mint"
		var tex: Texture2D = _tex.get("timer_cell_" + cname)
		var dst := Rect2(slot.position.x, slot.end.y - slot.size.y * part, slot.size.x, slot.size.y * part)
		if tex != null:
			var ts := tex.get_size()
			_canvas.draw_texture_rect_region(tex, dst, Rect2(0, ts.y * (1.0 - part), ts.x, ts.y * part))
		else:
			_canvas.draw_rect(dst, COL_MINT)
	# 아이콘
	var icon := "tooth_clean"
	if _damaged.has(key_t) and active:
		icon = "tooth_cracked"
	elif state != "mint":
		icon = "tooth_warn"
	var wob := sin(_anim * 20.0) * 1.2 if state != "mint" else 0.0
	_blit(icon, pos + ICON_CENTER + Vector2(wob, 0), Vector2.ONE, Color(1, 1, 1, 1.0 if active else 0.4))
	var label := "치아 시간  %.1f / %d초" % [t, int(_tooth_limit)] if active else "치아 시간 (이빨에 대면 표시)"
	var font := ThemeDB.fallback_font
	_canvas.draw_string(font, pos + Vector2(0, 40), label, HORIZONTAL_ALIGNMENT_CENTER, 150, 9, COL_SUB if active else Color("8f9bb8"))


func _draw_menu() -> void:
	var font := ThemeDB.fallback_font
	var after_game := not _result.is_empty()
	var n := _menu_items.size()
	var w := 340.0
	var h := 40.0 + 28.0 * n
	var pos := Vector2(320.0 - w / 2.0, 180.0 - h / 2.0 + 10.0)
	if after_game:
		pos.y = 360.0 - h - 18.0
	var frame := Rect2(pos, Vector2(w, h))
	if _menu_box != null:
		_canvas.draw_style_box(_menu_box, frame)
	else:
		_canvas.draw_rect(frame.grow(3.0), COL_NAVY)
		_canvas.draw_rect(frame, Color("2c3350"))
	_canvas.draw_string(font, Vector2(pos.x + 38, pos.y + 16), _menu_title, HORIZONTAL_ALIGNMENT_LEFT, w - 44, 12, COL_TEXT)
	for i in n:
		var item: Dictionary = _menu_items[i]
		var row := Rect2(pos.x + 12, pos.y + 30.0 + 28.0 * i, 316, 24)
		if i == 0:
			_menu_rects.clear()
		_menu_rects.append(row)
		var sel := i == _menu_index
		var row_tex: Texture2D = _tex.get("menu_row_sel" if sel else "menu_row")
		if row_tex != null:
			_canvas.draw_texture(row_tex, row.position)
		elif sel:
			_canvas.draw_rect(row, COL_MINT)
		if sel:
			var cur: Texture2D = _tex.get("menu_cursor_%d" % (int(_anim * 8.0) % 4 + 1))
			if cur != null:
				_canvas.draw_texture(cur, row.position + Vector2(-10, 5))
		var tx := row.position.x + 8.0
		var icon: Texture2D = _tex.get(String(item.get("icon", "")))
		if icon != null:
			var isz := icon.get_size()
			_canvas.draw_texture(icon, Vector2(tx, row.position.y + (24.0 - isz.y) / 2.0))
			tx += isz.x + 8.0
		var col := COL_NAVY if sel else COL_SUB
		_canvas.draw_string(font, Vector2(tx, row.position.y + 17), String(item["label"]), HORIZONTAL_ALIGNMENT_LEFT, row.end.x - tx - 8.0, 13, col)
	var hint := "↑↓ 이동   E/Space/클릭 선택" + ("" if after_game else "   Esc 취소")
	if not after_game:
		_canvas.draw_string(font, Vector2(pos.x - 40, pos.y + h + 27.0), "게임: 마우스 이동 · 클릭/E/Space 진동 · Q/우클릭 면 바꾸기 · R/휠 팁 바꾸기", HORIZONTAL_ALIGNMENT_CENTER, w + 80, 10, COL_SUB)
	_canvas.draw_string(font, Vector2(pos.x, pos.y + h + 13.0), hint, HORIZONTAL_ALIGNMENT_CENTER, w, 10, Color("8f9bb8"))
