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
	GameState.settle_day(game.today_earned)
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
	box.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", box)
	_panel.position = Vector2(100, 14)
	_panel.custom_minimum_size = Vector2(440, 0)
	_layer.add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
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


func _show_settlement() -> void:
	for c in _box.get_children():
		c.queue_free()
	_box.add_child(_label(tr("SETTLE_TITLE") % GameState.day, 18, COL_YELLOW))
	_box.add_child(_label(tr("SETTLE_SUMMARY") % [GameState.format_number(game.today_earned), game.patients_today,
			GameState.format_number(GameState.coins)], 11, COL_MINT))
	_box.add_child(HSeparator.new())
	for id in GameState.upgrade_ids():
		_box.add_child(_upgrade_row(id))
	_box.add_child(HSeparator.new())
	var next := _button(tr("SETTLE_NEXT"), 14)
	next.pressed.connect(_on_next_day)
	_box.add_child(next)
	_layer.visible = true
	_panel.reset_size()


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
	var name_label := _label("%s %s" % [tr(u.name_key), tr("UPG_LEVEL") % GameState.level(id)], 11, COL_TEXT)
	name_label.custom_minimum_size = Vector2(130, 0)
	row.add_child(name_label)
	var desc_text := tr(u.desc_key)
	if id == "tool":
		desc_text = tr("TOOL_3") if GameState.is_maxed(id) else desc_text % tr("TOOL_%d" % (GameState.tool_tier() + 1))
	var desc := _label(desc_text, 10, COL_SUB)
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(desc)
	var buy_text := tr("UPG_MAX") if GameState.is_maxed(id) else tr("UPG_BUY") % GameState.format_number(GameState.cost(id))
	var buy := _button(buy_text, 11)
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
	game.start_day()
