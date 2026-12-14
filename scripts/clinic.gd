extends Node
## 메인 씬: 하루 진료(ClinicScaling) → 하루 정산(업그레이드 구매) → 다음 날 반복.
## 하루 동안 번 코인은 정산 때 보유 코인으로 들어오고, 업그레이드는 정산 화면에서만 산다.
## 테스트용: F2 를 누르면 치트 창이 열림 (scripts/cheat_panel.gd).

const COL_NAVY := Color("1f2233")
const COL_PANEL := Color("2c3350")
const COL_TEXT := Color("f4f6fb")
const COL_SUB := Color("c9d3e6")
const COL_MINT := Color("a9dcc9")
const COL_YELLOW := Color("f2d16b")
## 업그레이드 갈래 색: 손 도구 / 동물보건사 / 병원 운영
const GROUP_COLORS := {"tool": Color("a9dcc9"), "staff": Color("7cc4f0"), "clinic": Color("f2d16b"),
		"tartar": Color("d8b07a"), "money": Color("ffb3c7")}

var game: ClinicScaling
var settling := false
var _new_unlocks: Array[String] = []       # 이번 정산으로 새로 열린 것들 (안내 문구)

var cheat: CanvasLayer
var _layer: CanvasLayer
var _panel: PanelContainer
var _box: VBoxContainer
var _map: UpgradeMap
var _footer: HBoxContainer


func _ready() -> void:
	RenderingServer.set_default_clear_color(COL_NAVY)
	process_mode = Node.PROCESS_MODE_ALWAYS     # 치트 창으로 멈춰도 F2 를 받게
	game = ClinicScaling.new()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game)
	game.day_finished.connect(_on_day_finished)
	_build_settlement()
	_build_pause()
	cheat = preload("res://scripts/cheat_panel.gd").new()
	cheat.clinic = self
	add_child(cheat)
	await get_tree().process_frame
	game.start_day()


## 미니게임이 키 입력을 모두 처리됨으로 표시하므로 _input 에서 먼저 받음
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("cheat_menu"):
		get_viewport().set_input_as_handled()
		if not _pause.visible:
			cheat.toggle()
	elif event.is_action_pressed("ui_cancel") and not cheat.visible:
		# 원본은 Esc 로 미니게임을 포기하므로 여기서 먼저 받아 일시 정지 창으로
		get_viewport().set_input_as_handled()
		toggle_pause()


# --- Esc 일시 정지: 계속하기 / 메인 메뉴로 -------------------------------------------

var _pause: CanvasLayer


func _build_pause() -> void:
	_pause = CanvasLayer.new()
	_pause.layer = 55
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(dim)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_label("일시 정지", 16, COL_YELLOW))
	var resume := _button("계속하기", 13)
	resume.pressed.connect(toggle_pause)
	box.add_child(resume)
	var menu := _button("메인 메뉴로", 13)
	menu.pressed.connect(go_to_menu)
	box.add_child(menu)
	box.add_child(_label("진료 중에 나가면 오늘 번 코인은 저장되지 않아요.\n(정산 화면에서 나가면 모두 저장돼요)", 9, COL_SUB))
	_pause.add_child(panel)
	panel.reset_size()
	panel.position = ((Vector2(640, 360) - panel.size) / 2.0).round()
	_pause.visible = false


func toggle_pause() -> void:
	_pause.visible = not _pause.visible
	get_tree().paused = _pause.visible
	if _pause.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Sfx.play("menu_move")


func go_to_menu() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameState.save_game()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_day_finished() -> void:
	if settling:
		return
	settling = true
	var could_prestige := GameState.can_prestige()
	GameState.settle_day(game.today_earned)
	_new_unlocks.clear()
	for line in game.unlocked_today:
		_new_unlocks.append("해금: " + line)
	if GameState.can_prestige() and not could_prestige:
		_new_unlocks.append("새로 병원 열기가 가능해졌어요!")
	Sfx.play("done")
	_show_settlement()


func _build_settlement() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	var dim := ColorRect.new()
	dim.color = Color("161a28")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(dim)
	_map = UpgradeMap.new()
	_map.size = Vector2(640, 360)
	_map.purchased.connect(_on_purchased)
	_layer.add_child(_map)
	_footer = HBoxContainer.new()
	_footer.add_theme_constant_override("separation", 6)
	_footer.position = Vector2(330, 328)
	_layer.add_child(_footer)
	_panel = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = COL_PANEL
	box.border_color = COL_NAVY
	box.set_border_width_all(2)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(7)
	_panel.add_theme_stylebox_override("panel", box)
	_panel.position = Vector2(8, 4)
	_panel.custom_minimum_size = Vector2(624, 0)
	_layer.add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 1)
	_panel.add_child(_box)
	_layer.visible = false


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	var normal := StyleBoxFlat.new()
	normal.bg_color = COL_NAVY
	normal.set_corner_radius_all(3)
	normal.set_content_margin_all(2)
	var hover := normal.duplicate()
	hover.bg_color = COL_MINT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", COL_NAVY)
	b.mouse_entered.connect(func(): Sfx.play("menu_move"))
	return b


## 바로 떼어내야 패널 크기가 내용에 맞게 줄어듦
func _clear() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_panel.size = Vector2.ZERO


func _show_settlement() -> void:
	_map.visible = true
	_footer.visible = true
	_map.reset_view()
	_map.refresh()
	_refresh_header()
	_layer.visible = true


## 위쪽 요약 (오늘 번 코인, 새로 열린 것, 다음 목표)과 아래 버튼
func _on_purchased(id: String) -> void:
	if id == "tool":
		var name := tr("TOOL_%d" % GameState.tool_tier())
		_new_unlocks.append("새 도구: " + name)
		_toast("해금! 새 도구 " + name)
	_refresh_header()


## 정산 화면 위에 잠깐 뜨는 알림
func _toast(text: String) -> void:
	Sfx.play("done")
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", 12)
	lb.add_theme_color_override("font_color", COL_YELLOW)
	lb.add_theme_color_override("font_outline_color", Color("161a28"))
	lb.add_theme_constant_override("outline_size", 4)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.position = Vector2(0, 150)
	lb.size = Vector2(640, 20)
	_layer.add_child(lb)
	var tw := lb.create_tween()
	tw.tween_property(lb, "position:y", 130.0, 2.5)
	tw.parallel().tween_property(lb, "modulate:a", 0.0, 2.5).set_delay(1.2)
	tw.tween_callback(lb.queue_free)


func _refresh_header() -> void:
	_clear()
	_box.add_child(_label(tr("SETTLE_TITLE") % GameState.day + "   %s · %s" % [GameState.island_name(), GameState.hospital_info().get("name", "")], 13, COL_YELLOW))
	_box.add_child(_label(tr("SETTLE_SUMMARY") % [GameState.format_number(game.today_earned), game.patients_today,
			GameState.format_number(GameState.coins)], 10, COL_MINT))
	for line in _new_unlocks:
		_box.add_child(_label("★ " + line, 9, COL_YELLOW))
	var nxt := GameState.next_unlock()
	var goal := ""
	if not nxt.is_empty():
		goal = "다음 해금: %s (캔 치석 %s / %s)" % [ClinicScaling.tier_text(int(nxt.tier)), GameState.format_number(GameState.tartar_run), GameState.format_number(nxt.need)]
	elif not GameState.can_prestige():
		goal = "새로 병원 열기까지: 누적 %s / %s" % [GameState.format_number(GameState.run_total),
				GameState.format_number(float(GameState.balance.get("prestige", {}).get("min_total", 0)))]
	if goal != "":
		_box.add_child(_label(goal, 8, COL_SUB))
	_panel.reset_size()
	for c in _footer.get_children():
		_footer.remove_child(c)
		c.queue_free()
	if GameState.can_prestige():
		var pr := _button("새로 병원 열기 (황금 이빨 +%d)" % GameState.prestige_reward(), 10)
		var st := (pr.get_theme_stylebox("normal") as StyleBoxFlat).duplicate()
		st.bg_color = COL_YELLOW
		pr.add_theme_stylebox_override("normal", st)
		pr.add_theme_color_override("font_color", COL_NAVY)
		pr.pressed.connect(open_new_clinic)
		_footer.add_child(pr)
	var next := _button(tr("SETTLE_NEXT"), 12)
	next.custom_minimum_size = Vector2(120, 22)
	next.pressed.connect(_on_next_day)
	_footer.add_child(next)
	_footer.reset_size()
	_footer.position = Vector2(632 - _footer.size.x, 330)


# --- 새로 병원 열기 (환생): 이사 안내 → 원장실(영구 업그레이드) → 새 병원 1일차 ----------

func open_new_clinic() -> void:
	if not settling:
		# 치트로 진료 중에 부른 경우: 하루를 끝낸 것으로 하고 진행
		settling = true
		game.visible = false
	var old_name := GameState.island_name()
	var got := GameState.do_prestige()
	_map.visible = false
	_footer.visible = false
	Sfx.play("done")
	_clear()
	_box.add_child(_label("%s의 동물들 이빨이 너무 깨끗해져서 더 할 일이 없어요!" % old_name, 13, COL_YELLOW))
	_box.add_child(_label("원장님이 이삿짐 트럭에 짐을 싣고, 동물보건사들이 울면서 따라 탑니다... (임시 연출)", 10, COL_SUB))
	_box.add_child(_label("새 동네: %s" % GameState.island_name(), 14, COL_MINT))
	_box.add_child(_label("황금 이빨 +%d  (보유 %d)" % [got, GameState.golden], 13, COL_YELLOW))
	var go := _button("원장실로", 13)
	go.pressed.connect(_show_office)
	_box.add_child(go)
	_layer.visible = true
	_panel.reset_size()


func _show_office() -> void:
	Sfx.play("menu_select")
	_map.visible = false
	_footer.visible = false
	_clear()
	_box.add_child(_label("원장실   황금 이빨 %d개" % GameState.golden, 16, COL_YELLOW))
	_box.add_child(_label("영구 업그레이드는 병원을 새로 열어도 계속 적용돼요.", 10, COL_SUB))
	_box.add_child(HSeparator.new())
	for id in GameState.perm_ids():
		var u := GameState.get_perm(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var name_label := _label("%s Lv.%d" % [u.name, GameState.perm_level(id)], 11, COL_TEXT)
		name_label.custom_minimum_size = Vector2(130, 0)
		row.add_child(name_label)
		var desc := _label(String(u.desc), 10, COL_SUB)
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(desc)
		var maxed := GameState.perm_maxed(id)
		var b := _button("최대" if maxed else "황금 이빨 %d" % GameState.perm_cost(id), 11)
		b.custom_minimum_size = Vector2(80, 0)
		b.disabled = maxed or GameState.golden < GameState.perm_cost(id)
		b.pressed.connect(func():
			if GameState.buy_perm(id):
				Sfx.play("menu_select")
				_show_office())
		row.add_child(b)
		_box.add_child(row)
	_box.add_child(HSeparator.new())
	var open := _button("%s에 새 병원 개원" % GameState.island_name(), 13)
	open.pressed.connect(func():
		GameState.reset_run()                  # 영구 업그레이드 시작 보너스(개원 자금, 도구, 동물보건사) 반영
		restart_from_scratch())
	_box.add_child(open)
	_layer.visible = true
	_panel.reset_size()


func _on_next_day() -> void:
	Sfx.play("menu_select")
	GameState.start_next_day()
	_layer.visible = false
	settling = false
	game.start_day()


## 치트의 저장 초기화: 정산 화면을 닫고 1일차부터 다시
func restart_from_scratch() -> void:
	_layer.visible = false
	settling = false
	_new_unlocks.clear()
	game.visible = true
	game.start_day()
