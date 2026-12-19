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
	game.tier_unlocked.connect(_on_tier_unlocked)
	game.boss_unlocked.connect(_on_boss_unlocked)
	game.boss_finished.connect(_on_boss_finished)
	_build_settlement()
	_build_pause()
	_build_settings_button()
	_build_unlock()
	_last_tool = GameState.tool_tier()
	_last_helper_tool = GameState.helper_tool_tier()
	cheat = preload("res://scripts/cheat_panel.gd").new()
	cheat.clinic = self
	add_child(cheat)
	await get_tree().process_frame
	_show_intro()


## 미니게임이 키 입력을 모두 처리됨으로 표시하므로 _input 에서 먼저 받음
func _input(event: InputEvent) -> void:
	if _unlock_layer.visible:
		# 해금 창이 떠 있는 동안: Esc, 엔터, 스페이스는 확인
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
			_close_unlock()
		return
	if card_visible() and not _pause.visible and not cheat.visible and event.is_action_pressed("ui_accept"):
		# 진료 준비·결과 카드: 엔터, 스페이스로 다음
		get_viewport().set_input_as_handled()
		press_card()
		return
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
	box.add_child(_label("일시 정지 · 설정", 16, COL_YELLOW))
	box.add_child(_volume_row())
	var fs := CheckButton.new()
	fs.text = "전체 화면"
	fs.add_theme_font_size_override("font_size", 11)
	fs.button_pressed = bool(GameState.settings.get("fullscreen", false))
	fs.toggled.connect(func(on: bool):
		GameState.settings["fullscreen"] = on
		GameState.apply_settings()
		GameState.save_settings())
	box.add_child(fs)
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


func _volume_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var vl := _label("소리 크기", 11, COL_TEXT)
	vl.custom_minimum_size = Vector2(60, 0)
	row.add_child(vl)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = float(GameState.settings.get("volume", 0.8))
	slider.custom_minimum_size = Vector2(130, 16)
	var pct := _label("%d%%" % int(slider.value * 100), 10, COL_SUB)
	slider.value_changed.connect(func(v: float):
		GameState.settings["volume"] = v
		GameState.apply_settings()
		pct.text = "%d%%" % int(v * 100))
	slider.drag_ended.connect(func(_c): GameState.save_settings(); Sfx.play("menu_move"))
	row.add_child(slider)
	row.add_child(pct)
	return row


# --- 진료 화면 오른쪽 위 설정 버튼 (반투명, 마우스를 올리면 진해짐) → 일시 정지·설정 창 ---------

var _settings_layer: CanvasLayer


class GearButton extends Button:
	func _draw() -> void:
		var c := size / 2.0
		var col := Color("f4f6fb")
		for i in 8:
			var a := i * TAU / 8.0
			draw_line(c + Vector2.from_angle(a) * 3.0, c + Vector2.from_angle(a) * 6.5, col, 2.5)
		draw_circle(c, 4.5, col)
		draw_circle(c, 2.0, Color("2c3350"))


func _build_settings_button() -> void:
	_settings_layer = CanvasLayer.new()
	_settings_layer.layer = 30                  # 정산 화면(40)보다 아래: 진료 중에만 보임
	add_child(_settings_layer)
	var b := GearButton.new()
	b.tooltip_text = "설정 (Esc)"
	b.focus_mode = Control.FOCUS_NONE
	b.position = Vector2(24, 9)                  # 위쪽 바 맨 왼쪽 칸 (제목 칸 바로 왼쪽, clinic_scaling.gd _draw_game)
	b.custom_minimum_size = Vector2(17, 17)
	b.size = Vector2(17, 17)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_NAVY
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.bg_color = COL_PANEL.lightened(0.15)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.modulate = Color(1, 1, 1, 0.75)
	b.mouse_entered.connect(func(): b.modulate.a = 1.0)
	b.mouse_exited.connect(func(): b.modulate.a = 0.75)
	b.pressed.connect(func():
		if not _pause.visible and not cheat.visible:
			toggle_pause())
	_settings_layer.add_child(b)


func _process(_delta: float) -> void:
	_settings_layer.visible = not _layer.visible and not _pause.visible


# --- 해금 창: 새 환자, 새 치석, 새 도구가 열리면 게임을 멈추고 그림과 함께 작게 띄움 ---------

var _unlock_layer: CanvasLayer
var _unlock_box: VBoxContainer
var _unlock_panel: PanelContainer
var _unlock_queue: Array = []                  # [{title, items: [{tex, name, scale}]}]
var _unlock_mouse := Input.MOUSE_MODE_VISIBLE
var _last_tool := 0
var _last_helper_tool := 0


func _build_unlock() -> void:
	_unlock_layer = CanvasLayer.new()
	_unlock_layer.layer = 60
	_unlock_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_unlock_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_unlock_layer.add_child(dim)
	_unlock_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL
	sb.border_color = COL_YELLOW
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(10)
	_unlock_panel.add_theme_stylebox_override("panel", sb)
	_unlock_box = VBoxContainer.new()
	_unlock_box.add_theme_constant_override("separation", 6)
	_unlock_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_unlock_panel.add_child(_unlock_box)
	_unlock_layer.add_child(_unlock_panel)
	_unlock_layer.visible = false


func show_unlock(title: String, items: Array) -> void:
	_unlock_queue.append({"title": title, "items": items})
	if not _unlock_layer.visible:
		_unlock_mouse = Input.mouse_mode
		_open_next_unlock()


func _open_next_unlock() -> void:
	var u: Dictionary = _unlock_queue.pop_front()
	for c in _unlock_box.get_children():
		_unlock_box.remove_child(c)
		c.queue_free()
	var head := _label(String(u.title), 15, COL_YELLOW)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unlock_box.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for it in u.items:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		var frame := PanelContainer.new()
		var fb := StyleBoxFlat.new()
		fb.bg_color = COL_NAVY
		fb.set_corner_radius_all(3)
		fb.set_content_margin_all(6)
		frame.add_theme_stylebox_override("panel", fb)
		var tr_ := TextureRect.new()
		var tex: Texture2D = it.get("tex")
		tr_.texture = tex
		tr_.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var sc := float(it.get("scale", 2.0))
		tr_.custom_minimum_size = (tex.get_size() * sc) if tex != null else Vector2(40, 40)
		frame.add_child(tr_)
		frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(frame)
		var nm := _label(String(it.name), 10, COL_TEXT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(nm)
		if it.has("sub"):
			var sub := _label(String(it.sub), 8, COL_SUB)
			sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(sub)
		row.add_child(col)
	_unlock_box.add_child(row)
	var ok := _button("확인", 12)
	ok.custom_minimum_size = Vector2(90, 20)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(_close_unlock)
	_unlock_box.add_child(ok)
	_unlock_panel.reset_size()
	_unlock_panel.size = Vector2.ZERO
	_unlock_layer.visible = true
	await get_tree().process_frame
	if not _unlock_layer.visible:
		return                                  # 한 프레임 안에 닫힘
	_unlock_panel.reset_size()
	_unlock_panel.position = ((Vector2(640, 360) - _unlock_panel.size) / 2.0).round()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("done")


func _close_unlock() -> void:
	Sfx.play("menu_select")
	if not _unlock_queue.is_empty():
		_open_next_unlock()
		return
	_unlock_layer.visible = false
	get_tree().paused = _pause.visible or cheat.visible
	Input.mouse_mode = _unlock_mouse


## 진료 중 캔 치석이 목표를 넘음: 새 환자와 새 치석
func _on_tier_unlocked(t: int) -> void:
	var c := GameState.tier_contents(t)
	var items: Array = []
	for a in c.animals:
		items.append({"tex": game.sit_texture(a), "name": "새 환자: " + String(ClinicScaling.SPECIES_NAMES.get(a, a)), "scale": 2.0})
	for st in c.stages:
		items.append({"tex": ClinicScaling.tartar_swatch(st), "name": "새 치석 %d단계" % st, "sub": String(GameState.stage_info(st).get("name", "")), "scale": 3.0})
	show_unlock("해금!", items)


## 엔딩 보스 출현 알림 (해금 창과 같은 모양)
func _on_boss_unlocked() -> void:
	var t := int(GameState.boss_info().get("time_sec", 75))
	show_unlock("엔딩 보스 출현!", [{"tex": game.sit_texture("boss"), "name": ClinicScaling.SPECIES_NAMES.get("boss", "보스"),
			"sub": "진료 준비 화면에서 도전 · %d초 안에 못 깨면 다시 개원" % t, "scale": 2.0},
			{"tex": ClinicScaling.tartar_swatch(int(GameState.boss_info().get("stage", 7))), "name": "보스 치석",
			"sub": String(GameState.stage_info(int(GameState.boss_info().get("stage", 7))).get("name", "")), "scale": 3.0}])


## 긁는 힘을 올려 도구 단계가 바뀌었으면 새 도구 창
func _check_tool_unlock() -> void:
	var t := GameState.tool_tier()
	if t > _last_tool:
		var id := String(ClinicScaling.TOOLS[t])
		show_unlock("새 도구!", [{"tex": game.tool_texture(id), "name": tr("TOOL_%d" % t), "sub": "스케일러 강화 Lv.%d 달성 · 힘, 범위 크게 상승" % GameState.level("power"), "scale": 2.0}])
	var h := GameState.helper_tool_tier()
	if h > _last_helper_tool:
		var hid := String(ClinicScaling.TOOLS[h])
		show_unlock("동물보건사 새 도구!", [{"tex": game.tool_texture(hid), "name": tr("TOOL_%d" % h), "sub": "보건사 긁는 힘 Lv.%d 달성" % GameState.level("helper_power"), "scale": 2.0}])
	_last_tool = t
	_last_helper_tool = h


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
		_new_unlocks.append("이제 다른 마을로 이사할 수 있어요 (황금 이빨 +%d)" % GameState.prestige_reward())
	Sfx.play("done")
	_show_result()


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
	# 가운데 카드: 진료 시작 전(오늘 준비)과 끝난 뒤(오늘 결과)
	_card = PanelContainer.new()
	var cs := box.duplicate() as StyleBoxFlat
	cs.border_color = COL_SUB
	cs.set_content_margin_all(10)
	_card.add_theme_stylebox_override("panel", cs)
	_card.custom_minimum_size = Vector2(440, 0)
	_layer.add_child(_card)
	_card_box = VBoxContainer.new()
	_card_box.add_theme_constant_override("separation", 3)
	_card.add_child(_card_box)
	_card.visible = false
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
	_card.visible = false
	_panel.visible = true
	_map.visible = true
	_footer.visible = true
	_map.reset_view()
	_map.refresh()
	_refresh_header()
	_layer.visible = true


## 위쪽 요약 (오늘 번 코인, 새로 열린 것, 다음 목표)과 아래 버튼
func _on_purchased(id: String) -> void:
	if (id == "power" and GameState.tool_tier() > _last_tool) or (id == "helper_power" and GameState.helper_tool_tier() > _last_helper_tool):
		if id == "power":
			_new_unlocks.append("새 도구: " + tr("TOOL_%d" % GameState.tool_tier()))
		_check_tool_unlock()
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
	_box.add_child(_label(tr("SETTLE_SUMMARY") % [GameState.format_number(game.today_earned), game.today_species.size(),
			GameState.format_number(GameState.coins)], 10, COL_MINT))
	for line in _new_unlocks:
		_box.add_child(_label("★ " + line, 9, COL_YELLOW))
	_box.add_child(_record_row(9))
	_box.add_child(_label(lease_text(true), 9, COL_YELLOW if GameState.lease_days_left() <= 3 else COL_TEXT))
	var nxt := GameState.next_unlock()
	var goal := ""
	if not nxt.is_empty():
		goal = "다음 해금: %s (캔 치석 %s / %s)" % [ClinicScaling.tier_text(int(nxt.tier)), GameState.format_number(GameState.tartar_run), GameState.format_number(nxt.need)]
	if goal != "":
		_box.add_child(_label(goal, 8, COL_SUB))
	_panel.reset_size()
	for c in _footer.get_children():
		_footer.remove_child(c)
		c.queue_free()
	if GameState.can_prestige():
		var pr := _button("다른 마을로 이사 (황금 이빨 +%d)" % GameState.prestige_reward(), 10)
		pr.icon = _gold_tex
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

## why: "" 스스로 이사, "evicted" 임대료를 못 냄, "boss_win" 보스를 이김(보너스), "boss_fail" 보스에게 짐
func open_new_clinic(why: Variant = "") -> void:
	if why is bool:
		why = "evicted" if why else ""
	if not settling:
		# 치트로 진료 중에 부른 경우: 하루를 끝낸 것으로 하고 진행
		settling = true
		game.visible = false
	game.visible = false
	var old_name := GameState.island_name()
	var got := GameState.do_boss_win() if why == "boss_win" else GameState.do_prestige()
	_card.visible = false
	_panel.visible = true
	_map.visible = false
	_footer.visible = false
	Sfx.play("done")
	_clear()
	if why == "evicted":
		_box.add_child(_label("%s 병원의 임대료를 낼 수 없어서 병원을 비워야 해요..." % old_name, 13, COL_YELLOW))
	elif why == "boss_fail":
		_box.add_child(_label("%s 병원은 문을 닫았어요. 새 마을에서 다시 개원해요." % old_name, 13, COL_YELLOW))
	elif why == "boss_win":
		_box.add_child(_label("엔딩을 봤어요! %s를 떠나 새 마을에서 다시 시작해요." % old_name, 13, COL_YELLOW))
	else:
		_box.add_child(_label("%s의 병원 임대 계약을 정리하고 새 마을로 떠나요!" % old_name, 13, COL_YELLOW))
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
	_card.visible = false
	_panel.visible = true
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
	settling = false
	_show_intro()


## 치트의 저장 초기화: 정산 화면을 닫고 1일차부터 다시
func restart_from_scratch() -> void:
	_last_tool = GameState.tool_tier()
	_last_helper_tool = GameState.helper_tool_tier()
	settling = false
	_new_unlocks.clear()
	game.visible = true
	_show_intro()


# --- 진료 전후 카드: 오늘 준비(시작 전), 오늘 결과(끝난 뒤) ---------------------------

var _card: PanelContainer
var _card_box: VBoxContainer
var _card_button: Button
var _gold_tex: Texture2D = preload("res://assets/ui/golden_tooth.png")


func _card_clear() -> void:
	for c in _card_box.get_children():
		_card_box.remove_child(c)
		c.queue_free()
	_card.size = Vector2.ZERO


func _card_open(button_text: String, on_press: Callable) -> void:
	var b := _button(button_text, 12)
	b.custom_minimum_size = Vector2(0, 24)
	var st := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate()
	st.bg_color = COL_YELLOW
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_color_override("font_color", COL_NAVY)
	b.pressed.connect(on_press)
	_card_box.add_child(b)
	_card_button = b
	_map.visible = false
	_footer.visible = false
	_panel.visible = false
	_card.visible = true
	_layer.visible = true
	_card.reset_size()
	_card.position = ((Vector2(640, 360) - _card.size) / 2.0).round()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func card_visible() -> bool:
	return _layer.visible and _card.visible


func press_card() -> void:
	if card_visible() and _card_button != null:
		_card_button.pressed.emit()


## 숫자 칸: 작은 제목 + 큰 숫자
func _stat(title: String, value: String, col: Color, icon: Texture2D = null) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_NAVY
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(4)
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	p.add_child(v)
	var t := _label(title, 8, COL_SUB)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 3)
	if icon != null:
		var ic := TextureRect.new()
		ic.texture = icon
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		row.add_child(ic)
	row.add_child(_label(value, 13, col))
	v.add_child(row)
	return p


## 누적 기록 한 줄 (병원을 새로 열어도 남는 기록)
func _record_row(size: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(_label("누적 기록  깬 치석 %s · 치료한 환자 %s마리 · 진료 %d일" % [GameState.format_number(GameState.tartar_total),
			GameState.format_number(GameState.patients_total), GameState.days_total], size, COL_SUB))
	var ic := TextureRect.new()
	ic.texture = _gold_tex
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(ic)
	var gold := "황금 이빨 %d" % GameState.golden
	if GameState.can_prestige():
		gold += " (이사하면 +%d)" % GameState.prestige_reward()
	row.add_child(_label(gold, size, COL_YELLOW))
	return row


## 다음 해금까지 막대
func _goal_bar() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	var nxt := GameState.next_unlock()
	var text := ""
	var ratio := 1.0
	if not nxt.is_empty():
		text = "다음 해금: %s" % ClinicScaling.tier_text(int(nxt.tier))
		var prev := GameState.tier_need(int(nxt.tier) - 1) if int(nxt.tier) > 1 else 0.0
		ratio = clampf((GameState.tartar_run - prev) / maxf(1.0, float(nxt.need) - prev), 0.0, 1.0)
		text += "   (캔 치석 %s / %s)" % [GameState.format_number(GameState.tartar_run), GameState.format_number(nxt.need)]
	else:
		ratio = 1.0
		text = "모두 해금! 지금 이사하면 황금 이빨 +%d" % GameState.prestige_reward()
	v.add_child(_label(text, 9, COL_TEXT))
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 6)
	var bg := ColorRect.new()
	bg.color = COL_NAVY
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_child(bg)
	var fg := ColorRect.new()
	fg.color = COL_MINT
	fg.anchor_bottom = 1.0
	fg.anchor_right = ratio
	bar.add_child(fg)
	v.add_child(bar)
	return v


## 진료 시작 전: 오늘 준비
func _show_intro() -> void:
	_layer.visible = true
	_card_clear()
	_card_box.add_child(_label("%d일차 진료 준비" % GameState.day, 15, COL_YELLOW))
	_card_box.add_child(_label("%s · %s" % [GameState.island_name(), GameState.hospital_info().get("name", "")], 9, COL_SUB))
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 4)
	stats.add_child(_stat("진료 시간", "%d초" % int(GameState.day_length()), COL_TEXT))
	stats.add_child(_stat("손 도구", tr("TOOL_%d" % GameState.tool_tier()), COL_MINT))
	stats.add_child(_stat("동물보건사", "%d명" % GameState.helper_count(), COL_MINT))
	stats.add_child(_stat("보유 코인", GameState.format_number(GameState.coins), COL_YELLOW))
	_card_box.add_child(stats)
	var nxt_tool := GameState.next_tool_level(GameState.level("power"))
	if nxt_tool > 0:
		_card_box.add_child(_label("스케일러 강화 Lv.%d → Lv.%d에 새 도구: %s" % [GameState.level("power"), nxt_tool,
				tr("TOOL_%d" % GameState.tool_tier_at(nxt_tool))], 9, COL_SUB))
	_card_box.add_child(_goal_bar())
	var lt := _label(lease_text(), 10, COL_YELLOW if GameState.lease_days_left() <= 2 else COL_TEXT)
	_card_box.add_child(lt)
	if GameState.is_lease_end():
		var need := GameState.rent_due - GameState.coins
		_card_box.add_child(_label("오늘 진료가 끝나면 임대료를 내야 해요." + (" 앞으로 %s 코인을 더 벌어야 해요." % GameState.format_number(need) if need > 0 else " 지금 코인으로 낼 수 있어요."), 9, COL_YELLOW))
	if GameState.boss_ready():
		_card_box.add_child(_boss_box())
	_card_box.add_child(HSeparator.new())
	_card_box.add_child(_record_row(8))
	_card_open("진료 시작  (Space)", _begin_day)


## 진료 준비 카드의 보스 칸: 보스 그림 + 설명 + 빨간 "보스 도전" 버튼
func _boss_box() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("3a1a24")
	sb.border_color = Color("ff6a4a")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(4)
	p.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	p.add_child(row)
	var ic := TextureRect.new()
	ic.texture = game.sit_texture("boss")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(34, 34)
	row.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	var t := int(GameState.boss_info().get("time_sec", 75))
	v.add_child(_label("엔딩 보스 %s가 찾아왔어요" % ClinicScaling.SPECIES_NAMES.get("boss", ""), 11, Color("ff9a7a")))
	v.add_child(_label("%d초 안에 용암 흑요석 치석을 다 깨면 엔딩 (황금 이빨 +%d)" % [t, GameState.boss_win_reward()], 8, COL_TEXT))
	v.add_child(_label("못 깨면 이 병원을 닫고 처음부터 다시 개원해야 해요", 8, COL_YELLOW))
	var b := _button("보스 도전", 11)
	var st := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate()
	st.bg_color = Color("e0503c")
	b.add_theme_stylebox_override("normal", st)
	b.pressed.connect(_begin_boss)
	row.add_child(b)
	return p


func _begin_boss() -> void:
	if not card_visible():
		return
	Sfx.play("menu_select")
	_card.visible = false
	_layer.visible = false
	game.start_boss_day()


## 보스 진료 끝: 이기면 엔딩 카드, 지면 다시 개원 카드
func _on_boss_finished(won: bool) -> void:
	settling = true
	_card_clear()
	var name: String = ClinicScaling.SPECIES_NAMES.get("boss", "보스")
	if won:
		_card_box.add_child(_label("엔딩!  %s 치료 성공" % name, 16, COL_YELLOW))
		_card_box.add_child(_label("%s의 작은 동물병원이 전설의 공룡왕까지 반짝반짝하게 만들었어요." % GameState.island_name(), 10, COL_TEXT))
		_card_box.add_child(_label("소문을 들은 동물들이 다음 마을에서도 원장님을 기다리고 있어요. (임시 연출)", 9, COL_SUB))
		var stats := HBoxContainer.new()
		stats.add_theme_constant_override("separation", 4)
		stats.add_child(_stat("이번 병원", "%d일" % GameState.day, COL_TEXT))
		stats.add_child(_stat("치료한 환자(누적)", GameState.format_number(GameState.patients_total), COL_MINT))
		stats.add_child(_stat("보스 승리", "%d번째" % (GameState.boss_cleared + 1), Color("ff9a7a")))
		stats.add_child(_stat("황금 이빨", "+%d" % GameState.boss_win_reward(), COL_YELLOW, _gold_tex))
		_card_box.add_child(stats)
		_card_open("새 마을에서 다시 개원", func(): open_new_clinic("boss_win"))
	else:
		_card_box.add_child(_label("%s 치료 실패..." % name, 16, Color("ff7a6a")))
		_card_box.add_child(_label("시간 안에 용암 흑요석 치석을 다 깨지 못했어요. 소문이 나서 이 병원은 문을 닫아야 해요.", 10, COL_TEXT))
		_card_box.add_child(_label("황금 이빨 +%d을 들고 새 마을에서 다시 개원해요. 더 강해져서 다시 도전하세요!" % GameState.prestige_reward(), 9, COL_YELLOW))
		_card_open("다시 개원", func(): open_new_clinic("boss_fail"))


func _begin_day() -> void:
	if not card_visible():
		return
	Sfx.play("menu_select")
	_card.visible = false
	_layer.visible = false
	game.start_day()


## 진료 끝난 뒤: 오늘 결과 (치료한 환자, 번 코인, 깬 치석, 치석 단계별 보상, 새로 열린 것, 누적 기록)
func _show_result() -> void:
	_card_clear()
	_card_box.add_child(_label(tr("SETTLE_TITLE") % GameState.day, 15, COL_YELLOW))
	_card_box.add_child(_label("%s · %s" % [GameState.island_name(), GameState.hospital_info().get("name", "")], 9, COL_SUB))
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 4)
	stats.add_child(_stat("치료한 환자", "%d마리" % game.today_species.size(), COL_MINT))
	stats.add_child(_stat("번 코인", "+" + GameState.format_number(game.today_earned), COL_YELLOW))
	stats.add_child(_stat("깬 치석", GameState.format_number(game.today_tartar), COL_TEXT))
	_card_box.add_child(stats)
	# 오늘 치료한 동물들 (앉은 모습, 순서대로)
	if not game.today_species.is_empty():
		var pets := HBoxContainer.new()
		pets.add_theme_constant_override("separation", 1)
		var shown := mini(game.today_species.size(), 16)
		for i in shown:
			var tex := game.sit_texture(game.today_species[i])
			if tex == null:
				continue
			var tr_ := TextureRect.new()
			tr_.texture = tex
			tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr_.custom_minimum_size = Vector2(22, 22)
			pets.add_child(tr_)
		if game.today_species.size() > shown:
			pets.add_child(_label("+%d" % (game.today_species.size() - shown), 9, COL_SUB))
		_card_box.add_child(pets)
	# 치석 단계별 보상
	_card_box.add_child(_label("치석 단계별 보상", 10, COL_TEXT))
	var stages: Array = game.today_stages.keys()
	stages.sort()
	if stages.is_empty():
		_card_box.add_child(_label("오늘은 치료를 끝낸 환자가 없어요", 9, COL_SUB))
	for st in stages:
		var row_d: Dictionary = game.today_stages[st]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var sw := TextureRect.new()
		sw.texture = ClinicScaling.tartar_swatch(int(st))
		sw.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		sw.custom_minimum_size = Vector2(28, 16)
		row.add_child(sw)
		var nm := _label("%d단계 %s" % [int(st), GameState.stage_info(int(st)).get("name", "")], 9, COL_TEXT)
		nm.custom_minimum_size = Vector2(170, 0)
		row.add_child(nm)
		var cnt := _label("%d마리" % int(row_d.count), 9, COL_MINT)
		cnt.custom_minimum_size = Vector2(60, 0)
		row.add_child(cnt)
		row.add_child(_label("+%s 코인" % GameState.format_number(float(row_d.coins)), 9, COL_YELLOW))
		_card_box.add_child(row)
	for line in _new_unlocks:
		_card_box.add_child(_label("★ " + line, 9, COL_YELLOW))
	_card_box.add_child(HSeparator.new())
	_card_box.add_child(_record_row(8))
	if GameState.is_lease_end():
		_card_open("임대 계약 만료 확인  (Space)", func():
			Sfx.play("menu_select")
			_show_lease())
	else:
		_card_open("업그레이드하러 가기  (Space)", func():
			Sfx.play("menu_select")
			_show_settlement())


# --- 임대 계약: 만료일 정산 뒤 연장하거나 이사 -------------------------------------------

## "임대 계약 3번째 · 만료까지 2일 · 만료일 임대료 1,200"
## after_day: 오늘 진료가 끝난 뒤(정산 화면)라 내일부터 센 남은 날로 보여 줌
func lease_text(after_day := false) -> String:
	var left := GameState.lease_days_left()
	var when := "오늘 만료" if left <= 1 else "만료까지 %d일 (오늘 포함)" % left
	if after_day:
		when = "남은 진료 %d일" % (left - 1) if left > 1 else "오늘 만료"
	var rent := "첫 계약은 개원 기념 무료" if GameState.rent_due <= 0 else "만료일 임대료 %s 코인" % GameState.format_number(GameState.rent_due)
	return "임대 계약 %d번째 · %s · %s" % [GameState.lease_no, when, rent]


func _show_lease() -> void:
	_card_clear()
	var pay := GameState.can_pay_rent()
	_card_box.add_child(_label("임대 계약 만료!  (%d번째 계약)" % GameState.lease_no, 15, COL_YELLOW))
	_card_box.add_child(_label("%s · %s" % [GameState.island_name(), GameState.hospital_info().get("name", "")], 9, COL_SUB))
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 4)
	stats.add_child(_stat("낼 임대료", GameState.format_number(GameState.rent_due), COL_YELLOW))
	stats.add_child(_stat("보유 코인", GameState.format_number(GameState.coins), COL_MINT if pay else Color("ff8a8a")))
	stats.add_child(_stat("이사하면", "+%d" % GameState.prestige_reward(), COL_YELLOW, _gold_tex))
	_card_box.add_child(stats)
	if pay:
		var nr := GameState.next_rent()
		_card_box.add_child(_label("임대료를 내면 %d일 더 진료해요. 다음 임대료는 %s 코인이에요 (이번 계약 동안 번 코인 %s 기준)." % [
				GameState.lease_days(), GameState.format_number(nr), GameState.format_number(GameState.term_earned)], 9, COL_TEXT))
		_card_box.add_child(_label("임대료는 계약을 거듭할수록 올라요. 버틸 만큼 버티다가 다른 마을로 옮겨도 돼요.", 8, COL_SUB))
	else:
		_card_box.add_child(_label("임대료가 %s 코인 모자라요. 병원을 비우고 다른 마을로 이사해야 해요." % GameState.format_number(GameState.rent_due - GameState.coins), 10, Color("ff8a8a")))
		_card_box.add_child(_label("그래도 이번 마을에서 쌓은 만큼 황금 이빨을 받아요. 원장실 영구 업그레이드에 쓸 수 있어요.", 8, COL_SUB))
	_card_box.add_child(HSeparator.new())
	if pay:
		var mv := _button("다른 마을로 이사 (황금 이빨 +%d)" % GameState.prestige_reward(), 10)
		mv.pressed.connect(func(): open_new_clinic())
		_card_box.add_child(mv)
		_card_open("임대료 내고 %d일 연장  (Space)" % GameState.lease_days(), _renew_lease)
	else:
		_card_open("이사하기  (Space)", func(): open_new_clinic(true))


func _renew_lease() -> void:
	if not GameState.renew_lease():
		return
	Sfx.play("menu_select")
	_show_settlement()
	_toast("임대 계약 연장! 다음 임대료 %s 코인 (%d일 뒤)" % [GameState.format_number(GameState.rent_due), GameState.lease_days()])
