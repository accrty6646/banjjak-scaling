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
const GROUP_COLORS := {"tool": Color("a9dcc9"), "staff": Color("7cc4f0"), "clinic": Color("f2d16b")}

var game: ClinicScaling
var settling := false
var _new_unlocks: Array[String] = []       # 이번 정산으로 새로 열린 것들 (안내 문구)

var cheat: CanvasLayer
var _layer: CanvasLayer
var _panel: PanelContainer
var _box: VBoxContainer


func _ready() -> void:
	RenderingServer.set_default_clear_color(COL_NAVY)
	process_mode = Node.PROCESS_MODE_ALWAYS     # 치트 창으로 멈춰도 F2 를 받게
	game = ClinicScaling.new()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game)
	game.day_finished.connect(_on_day_finished)
	_build_settlement()
	cheat = preload("res://scripts/cheat_panel.gd").new()
	cheat.clinic = self
	add_child(cheat)
	await get_tree().process_frame
	game.start_day()


## 미니게임이 키 입력을 모두 처리됨으로 표시하므로 _input 에서 먼저 받음
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("cheat_menu"):
		get_viewport().set_input_as_handled()
		cheat.toggle()


func _on_day_finished() -> void:
	if settling:
		return
	settling = true
	var stage_before := GameState.max_stage()
	var animals_before := GameState.unlocked_animals()
	var could_prestige := GameState.can_prestige()
	GameState.settle_day(game.today_earned)
	_new_unlocks.clear()
	for id in range(stage_before + 1, GameState.max_stage() + 1):
		_new_unlocks.append("새 치석: %s (%d단계)" % [GameState.stage_info(id).get("name", ""), id])
	for a in GameState.unlocked_animals():
		if not animals_before.has(a):
			_new_unlocks.append("새 환자: %s" % ClinicScaling.SPECIES_NAMES.get(a, a))
	if GameState.can_prestige() and not could_prestige:
		_new_unlocks.append("새로 병원 열기가 가능해졌어요!")
	Sfx.play("done")
	_show_settlement()


func _build_settlement() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(dim)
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
	_clear()
	_box.add_child(_label(tr("SETTLE_TITLE") % GameState.day + "   %s · %s" % [GameState.island_name(), GameState.hospital_info().get("name", "")], 14, COL_YELLOW))
	_box.add_child(_label(tr("SETTLE_SUMMARY") % [GameState.format_number(game.today_earned), game.patients_today,
			GameState.format_number(GameState.coins)], 10, COL_MINT))
	for line in _new_unlocks:
		_box.add_child(_label("★ " + line, 10, COL_YELLOW))
	var nxt := GameState.next_unlock()
	var goal := ""
	if not nxt.is_empty():
		var nm := String(nxt.name) if nxt.kind == "치석" else String(ClinicScaling.SPECIES_NAMES.get(nxt.name, nxt.name))
		goal = "다음 해금: %s %s (누적 %s / %s)" % [nxt.kind, nm, GameState.format_number(GameState.run_total), GameState.format_number(nxt.need)]
	elif not GameState.can_prestige():
		goal = "새로 병원 열기까지: 누적 %s / %s" % [GameState.format_number(GameState.run_total),
				GameState.format_number(float(GameState.balance.get("prestige", {}).get("min_total", 0)))]
	if goal != "":
		_box.add_child(_label(goal, 9, COL_SUB))
	_box.add_child(_upgrade_tree())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var next := _button(tr("SETTLE_NEXT"), 13)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.pressed.connect(_on_next_day)
	row.add_child(next)
	if GameState.can_prestige():
		var pr := _button("새로 병원 열기 (황금 이빨 +%d)" % GameState.prestige_reward(), 11)
		var st := (pr.get_theme_stylebox("normal") as StyleBoxFlat).duplicate()
		st.bg_color = COL_YELLOW
		pr.add_theme_stylebox_override("normal", st)
		pr.add_theme_color_override("font_color", COL_NAVY)
		pr.pressed.connect(open_new_clinic)
		row.add_child(pr)
	_box.add_child(row)
	_layer.visible = true
	_panel.reset_size()


# --- 새로 병원 열기 (환생): 이사 안내 → 원장실(영구 업그레이드) → 새 병원 1일차 ----------

func open_new_clinic() -> void:
	if not settling:
		# 치트로 진료 중에 부른 경우: 하루를 끝낸 것으로 하고 진행
		settling = true
		game.visible = false
	var old_name := GameState.island_name()
	var got := GameState.do_prestige()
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


## 업그레이드 나무: 갈래(손 도구 / 동물보건사 / 병원 운영)마다 한 줄기. 위 항목을 올려야 아래 항목이 열림
const GROUP_NAMES := {"tool": "손 도구", "staff": "동물보건사", "clinic": "병원 운영"}


func _upgrade_tree() -> HBoxContainer:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 6)
	for g in ["tool", "staff", "clinic"]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.custom_minimum_size = Vector2(200, 0)
		var head := _label(GROUP_NAMES[g], 11, GROUP_COLORS[g])
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(head)
		var first := true
		for id in GameState.upgrade_ids():
			if String(GameState.get_upgrade(id).get("group", "")) != g:
				continue
			if not first:
				var line := ColorRect.new()
				line.color = GROUP_COLORS[g] if not GameState.is_locked(id) else Color(COL_SUB, 0.25)
				line.custom_minimum_size = Vector2(2, 5)
				line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				col.add_child(line)
			first = false
			col.add_child(_upgrade_node(id, g))
		cols.add_child(col)
	return cols


func _upgrade_node(id: String, g: String) -> PanelContainer:
	var u := GameState.get_upgrade(id)
	var locked := GameState.is_locked(id)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_NAVY if not locked else Color(COL_NAVY, 0.5)
	sb.border_color = GROUP_COLORS[g] if not locked else Color(COL_SUB, 0.25)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(2)
	sb.content_margin_left = 3
	card.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	card.add_child(row)
	var icon_path := "res://assets/ui/upgrade_%s.png" % id
	if ResourceLoader.exists(icon_path):
		var icon := TextureRect.new()
		icon.texture = load(icon_path)
		icon.custom_minimum_size = Vector2(20, 20)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.modulate = Color.WHITE if not locked else Color(1, 1, 1, 0.3)
		row.add_child(icon)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", -3)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_child(_label("%s %s" % [tr(u.name_key), tr("UPG_LEVEL") % GameState.level(id)], 9, COL_TEXT if not locked else Color(COL_SUB, 0.5)))
	var desc_text := tr(u.desc_key)
	if id == "tool":
		desc_text = tr("TOOL_3") if GameState.is_maxed(id) else desc_text % tr("TOOL_%d" % (GameState.tool_tier() + 1))
	elif id == "hospital":
		var hs: Array = GameState.balance.get("hospitals", [])
		desc_text = "최대" if GameState.is_maxed(id) else desc_text % hs[mini(GameState.hospital_stage() + 1, hs.size() - 1)].name
	elif id == "unit" and GameState.is_maxed(id) and GameState.level("unit") < 3:
		desc_text = "병원을 확장하면 자리가 생겨요"
	if locked:
		var req: Dictionary = u.requires
		desc_text = "%s Lv.%d 필요" % [tr(GameState.get_upgrade(String(req.id)).name_key), int(req.level)]
	var d := _label(desc_text, 7, COL_SUB if not locked else Color(COL_SUB, 0.5))
	d.autowrap_mode = TextServer.AUTOWRAP_OFF
	d.clip_text = true
	d.custom_minimum_size = Vector2(110, 0)
	texts.add_child(d)
	row.add_child(texts)
	var buy_text := "잠김" if locked else (tr("UPG_MAX") if GameState.is_maxed(id) else GameState.format_number(GameState.cost(id)))
	var buy := _button(buy_text, 9)
	buy.custom_minimum_size = Vector2(46, 0)
	buy.disabled = not GameState.can_buy(id)
	if GameState.can_buy(id):
		var ready := (buy.get_theme_stylebox("normal") as StyleBoxFlat).duplicate()
		ready.bg_color = COL_YELLOW
		buy.add_theme_stylebox_override("normal", ready)
		buy.add_theme_color_override("font_color", COL_NAVY)
	else:
		buy.add_theme_color_override("font_disabled_color", Color(COL_SUB, 0.5))
	buy.pressed.connect(func():
		if GameState.buy(id):
			Sfx.play("menu_select")
			_show_settlement())
	row.add_child(buy)
	return card


func _upgrade_row(id: String) -> HBoxContainer:
	var u := GameState.get_upgrade(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	# 아이콘 그림(assets/ui/upgrade_<id>.png)이 생기면 그걸, 없으면 갈래 색 막대
	var icon_path := "res://assets/ui/upgrade_%s.png" % id
	if ResourceLoader.exists(icon_path):
		var icon := TextureRect.new()
		icon.texture = load(icon_path)
		icon.custom_minimum_size = Vector2(20, 20)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		row.add_child(icon)
	else:
		var bar := ColorRect.new()
		bar.color = GROUP_COLORS.get(String(u.get("group", "tool")), COL_MINT)
		bar.custom_minimum_size = Vector2(3, 14)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
	var name_label := _label("%s %s" % [tr(u.name_key), tr("UPG_LEVEL") % GameState.level(id)], 10, COL_TEXT)
	name_label.custom_minimum_size = Vector2(130, 0)
	row.add_child(name_label)
	var desc_text := tr(u.desc_key)
	if id == "tool":
		desc_text = tr("TOOL_3") if GameState.is_maxed(id) else desc_text % tr("TOOL_%d" % (GameState.tool_tier() + 1))
	elif id == "hospital":
		var hs: Array = GameState.balance.get("hospitals", [])
		desc_text = "최대" if GameState.is_maxed(id) else desc_text % hs[mini(GameState.hospital_stage() + 1, hs.size() - 1)].name
	elif id == "unit" and GameState.is_maxed(id) and not GameState.get_upgrade("unit").has("max_level"):
		desc_text += " (병원 확장 필요)"
	elif id == "unit" and GameState.level("unit") >= GameState.level("hospital") and GameState.level("unit") < 3:
		desc_text = "병원을 확장하면 자리가 생겨요"
	var desc := _label(desc_text, 10, COL_SUB)
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(desc)
	var buy_text := tr("UPG_MAX") if GameState.is_maxed(id) else tr("UPG_BUY") % GameState.format_number(GameState.cost(id))
	var buy := _button(buy_text, 10)
	buy.custom_minimum_size = Vector2(80, 0)
	buy.disabled = not GameState.can_buy(id)
	if GameState.can_buy(id):
		# 살 수 있으면 노란 버튼으로 눈에 띄게
		var ready := (buy.get_theme_stylebox("normal") as StyleBoxFlat).duplicate()
		ready.bg_color = COL_YELLOW
		buy.add_theme_stylebox_override("normal", ready)
		buy.add_theme_color_override("font_color", COL_NAVY)
	else:
		buy.add_theme_color_override("font_disabled_color", Color(COL_SUB, 0.5))
	buy.pressed.connect(func():
		if GameState.buy(id):
			Sfx.play("menu_select")
			_show_settlement())
	row.add_child(buy)
	return row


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
