extends CanvasLayer
## 테스트용 치트 창. F2 로 열고 닫음. 열려 있는 동안 게임은 멈춤.
## 개발 빌드(에디터 실행, 디버그 내보내기)에서만 열림. 출시용 빌드에서는 열리지 않음.

const COL_NAVY := Color("1f2233")
const COL_PANEL := Color("2c3350")
const COL_TEXT := Color("f4f6fb")
const COL_SUB := Color("c9d3e6")
const COL_MINT := Color("a9dcc9")
const COL_YELLOW := Color("f2d16b")
const COL_RED := Color("e07a7a")
const SPEEDS := [1.0, 2.0, 4.0, 8.0]

var clinic: Node                     # scripts/clinic.gd
var _box: VBoxContainer
var _speed_i := 0


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL
	sb.border_color = COL_RED
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(20, 4)
	panel.size = Vector2(600, 352)
	add_child(panel)
	# 항목이 많아 화면을 넘으면 휠로 내려 볼 수 있게
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(586, 338)
	panel.add_child(scroll)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 1)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	visible = false


func can_open() -> bool:
	return OS.is_debug_build()


func toggle() -> void:
	if not visible and not can_open():
		return
	visible = not visible
	get_tree().paused = visible
	if visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		refresh()


func refresh() -> void:
	for c in _box.get_children():
		c.queue_free()
	var game: ClinicScaling = clinic.game
	_box.add_child(_label("치트 창 (F2로 닫기)   보유 %s · 오늘 +%s · %d일차" % [
			GameState.format_number(GameState.coins), GameState.format_number(game.today_earned), GameState.day], 12, COL_YELLOW))

	_box.add_child(_row("코인", [
		["+100", func(): _add_coins(100)],
		["+1,000", func(): _add_coins(1000)],
		["+10만", func(): _add_coins(100000)],
		["+1억", func(): _add_coins(100000000)],
		["0으로", func(): GameState.coins = 0; _changed()],
	]))
	_box.add_child(_row("하루", [
		["하루 종료", _end_day],
		["환자 즉시 완료", func(): toggle(); game.cheat_clear_patient()],
		["시간 멈춤: %s" % ("켬" if game.time_frozen else "끔"), func(): game.time_frozen = not game.time_frozen; refresh()],
		["일차 +1", func(): GameState.day += 1; _changed()],
	]))
	_box.add_child(_row("게임 속도", [
		["×%s" % str(SPEEDS[_speed_i]).trim_suffix(".0"), func():
			_speed_i = (_speed_i + 1) % SPEEDS.size()
			Engine.time_scale = SPEEDS[_speed_i]
			refresh()],
	]))
	_box.add_child(HSeparator.new())
	var sp_buttons := [["무작위%s" % (" ✓" if game.cheat_species == "" else ""), func(): _pick_species("")]]
	for sp in ClinicScaling.SPECIES:
		sp_buttons.append([String(ClinicScaling.SPECIES_NAMES[sp]) + (" ✓" if game.cheat_species == sp else ""),
				func(): _pick_species(sp)])
	_box.add_child(_row("동물 (지금 환자: %s)" % ClinicScaling.SPECIES_NAMES.get(game.patient, ""), sp_buttons))
	var st_buttons := [["기본%s" % (" ✓" if game.cheat_tartar == 0 else ""), func(): _pick_tartar(0)]]
	for st in GameState.tartar_stages():
		var sid := int(st.id)
		st_buttons.append(["%d%s" % [sid, " ✓" if game.cheat_tartar == sid else ""], func(): _pick_tartar(sid)])
	_box.add_child(_row("치석 단계 (지금 %d단계)" % game.patient_stage, st_buttons))
	_box.add_child(_row("캔 치석 %s (해금 %d단계)" % [GameState.format_number(GameState.tartar_run), GameState.tier()], [
		["다음 단계까지", func(): _next_tier()],
		["치석 0", func(): GameState.tartar_run = 0.0; _changed()],
		["보스 출현", func(): _boss_now()],
	]))
	_box.add_child(_row("이번 병원 누적 %s · 황금 이빨 %d" % [GameState.format_number(GameState.run_total), GameState.golden], [
		["누적 +1만", func(): _add_run(10000)],
		["누적 +100만", func(): _add_run(1000000)],
		["황금 이빨 +10", func(): GameState.golden += 10; _changed()],
		["새로 병원 열기", func(): toggle(); clinic.open_new_clinic()],
	]))
	_box.add_child(HSeparator.new())
	_box.add_child(_row("업그레이드 전체", [
		["모두 +1", func(): _all_levels(1)],
		["모두 최대(10)", func(): _all_levels(999)],
		["모두 0", func(): _all_levels(-999)],
	]))
	# 업그레이드는 두 줄로 나눠 보여 줌
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 1)
	for id in GameState.upgrade_ids():
		var u := GameState.get_upgrade(id)
		var max_lv := int(u.get("max_level", 10))
		var r := _row("%s Lv.%d" % [tr(u.name_key), GameState.level(id)], [
			["-1", func(): _set_level(id, GameState.level(id) - 1)],
			["+1", func(): _set_level(id, GameState.level(id) + 1)],
			["+10", func(): _set_level(id, GameState.level(id) + 10)],
			["최대" if u.has("max_level") else "0", func(): _set_level(id, max_lv if u.has("max_level") else 0)],
		])
		(r.get_child(0) as Control).custom_minimum_size = Vector2(100, 0)
		grid.add_child(r)
	_box.add_child(grid)
	_box.add_child(HSeparator.new())
	_box.add_child(_row("저장", [
		["저장 초기화 (처음부터)", _reset],
	]))


func _add_coins(n: int) -> void:
	GameState.coins += n
	_changed()


func _set_level(id: String, lv: int) -> void:
	var u := GameState.get_upgrade(id)
	var top := int(u.get("max_level", 1000000))
	GameState.levels[id] = clampi(lv, 0, top)
	_changed()


## 최대가 정해지지 않은 업그레이드는 "모두 최대"일 때 10으로 맞춤
func _all_levels(step: int) -> void:
	for id in GameState.upgrade_ids():
		var u := GameState.get_upgrade(id)
		if step >= 999:
			_set_level(id, int(u.get("max_level", 10)))
		else:
			_set_level(id, GameState.level(id) + step)


## 동물/치석을 고르면 지금 환자가 바로 바뀌고, 다음 환자들도 계속 그렇게 나옴 (무작위/기본으로 되돌림)
func _pick_species(sp: String) -> void:
	clinic.game.cheat_species = sp
	if sp != "":
		clinic.game.cheat_restart_patient()
	refresh()


func _pick_tartar(st: int) -> void:
	clinic.game.cheat_tartar = st
	clinic.game.cheat_restart_patient()
	refresh()


## 캔 치석을 다음 해금 단계까지 채움 (게임 화면에 해금 알림이 뜸)
func _next_tier() -> void:
	var need := GameState.tier_need(GameState.tier() + 1)
	if need != INF:
		var unit := float(GameState.balance.get("tartar_unit", 10)) / maxf(0.01, GameState.tartar_work_mult())
		clinic.game.note_tartar((need - GameState.tartar_run) / unit + 0.001)
	_changed()


## 엔딩 보스 시험: 6단계까지 열고 보스 목표만큼 치석을 캔 것으로 함 (다음 진료 준비 화면에 보스 도전 버튼)
func _boss_now() -> void:
	var unit := float(GameState.balance.get("tartar_unit", 10)) / maxf(0.01, GameState.tartar_work_mult())
	var need := maxf(GameState.boss_need(), GameState.tier_need(GameState.balance.get("unlock_tiers", []).size()))
	if need > GameState.tartar_run:
		clinic.game.note_tartar((need - GameState.tartar_run) / unit + 0.001)
	_changed()


## 누적 수익만 늘림 (치석·동물 해금, 환생 시험용)
func _add_run(n: float) -> void:
	GameState.run_total += n
	GameState.lifetime_total += n
	_changed()


func _end_day() -> void:
	toggle()
	clinic.game.cheat_end_day()


func _reset() -> void:
	GameState.reset_save()
	Engine.time_scale = 1.0
	_speed_i = 0
	toggle()
	clinic.restart_from_scratch()


## 값이 바뀌면 저장하고, 정산 화면이 떠 있으면 그것도 새로 그림
func _changed() -> void:
	GameState.save_game()
	if clinic.settling:
		clinic._show_settlement()
	refresh()


func _row(title: String, buttons: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var l := _label(title, 10, COL_TEXT)
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	for b in buttons:
		var btn := _button(String(b[0]))
		btn.pressed.connect(b[1])
		row.add_child(btn)
	return row


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 10)
	var normal := StyleBoxFlat.new()
	normal.bg_color = COL_NAVY
	normal.set_corner_radius_all(3)
	normal.set_content_margin_all(1)
	normal.content_margin_left = 6
	normal.content_margin_right = 6
	var hover := normal.duplicate()
	hover.bg_color = COL_MINT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", COL_NAVY)
	return b
