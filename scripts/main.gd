extends Control
## 프로토타입 메인 화면: 상단 바, 진료 유닛, 하루 타이머, 정산 화면.
## 하루 동안 번 코인은 "오늘 번 코인"에 모였다가, 하루가 끝나면 정산 화면에서 보유 코인으로 들어온다.
## 업그레이드는 정산 화면에서만 살 수 있다. (F2: 하루 바로 끝내기, 테스트용)

const TreatmentScreen := preload("res://scripts/treatment_screen.gd")

var today_earned := 0
var animals_today := 0
var time_left := 0.0
var settling := false

var _bg: ColorRect
var _lbl_coins: Label
var _lbl_today: Label
var _lbl_day: Label
var _lbl_helpers: Label
var _lbl_animal: Label
var _lbl_progress: Label
var _lbl_hint: Label
var _progress: ProgressBar
var _treatment: Control
var _scrape_button: Button
var _settle_panel: PanelContainer
var _settle_box: VBoxContainer


func _ready() -> void:
	_build_ui()
	resized.connect(_layout)
	_layout()
	_start_day()


func _build_ui() -> void:
	_bg = ColorRect.new()
	_bg.color = Color("dff1f3")
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_lbl_coins = _label(34, true)
	_lbl_today = _label(30)
	_lbl_day = _label(30)
	_lbl_helpers = _label(26)
	_lbl_animal = _label(30, true)
	_lbl_progress = _label(26)
	_lbl_hint = _label(24)
	_lbl_hint.text = tr("HINT_CURSOR")

	_treatment = TreatmentScreen.new()
	add_child(_treatment)
	_treatment.coins_earned.connect(_on_coins_earned)
	_treatment.animal_finished.connect(_on_animal_finished)

	_progress = ProgressBar.new()
	_progress.show_percentage = false
	add_child(_progress)

	_scrape_button = Button.new()
	_scrape_button.text = tr("BTN_SCRAPE")
	_scrape_button.add_theme_font_size_override("font_size", 40)
	_scrape_button.pressed.connect(func(): _treatment.scrape())
	_scrape_button.visible = DisplayServer.is_touchscreen_available()
	add_child(_scrape_button)

	_settle_panel = PanelContainer.new()
	_settle_panel.visible = false
	add_child(_settle_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	_settle_panel.add_child(margin)
	_settle_box = VBoxContainer.new()
	_settle_box.add_theme_constant_override("separation", 18)
	margin.add_child(_settle_box)


func _label(font_size: int, bold := false) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color("1f2a2e"))
	if bold:
		l.add_theme_constant_override("outline_size", 2)
		l.add_theme_color_override("font_outline_color", Color("1f2a2e"))
	add_child(l)
	return l


func _layout() -> void:
	var s := size
	_bg.size = s
	var top := 24.0
	_lbl_coins.position = Vector2(40, top)
	_lbl_today.position = Vector2(40, top + 48)
	_lbl_day.position = Vector2(s.x / 2.0 - 220, top + 8)
	_lbl_helpers.position = Vector2(s.x - 340, top + 8)
	var area := Rect2(160, 150, s.x - 400, s.y - 330)
	_treatment.position = area.position
	_treatment.size = area.size
	_lbl_animal.position = Vector2(area.position.x, area.position.y - 50)
	_progress.position = Vector2(area.position.x, area.end.y + 20)
	_progress.size = Vector2(area.size.x, 24)
	_lbl_progress.position = Vector2(area.position.x, area.end.y + 54)
	_lbl_hint.position = Vector2(area.position.x + 20, area.end.y - 50)
	_scrape_button.position = Vector2(s.x - 210, s.y - 260)
	_scrape_button.size = Vector2(170, 170)
	_settle_panel.position = Vector2(s.x / 2.0 - 450, 120)
	_settle_panel.size = Vector2(900, 0)


func _start_day() -> void:
	today_earned = 0
	animals_today = 0
	time_left = float(GameState.balance.get("day_length_sec", 180))
	settling = false
	_settle_panel.visible = false
	_treatment.active = true
	_treatment.new_animal()
	_refresh_hud()


func _process(delta: float) -> void:
	if settling:
		return
	time_left -= delta
	if time_left <= 0.0:
		_end_day()
		return
	_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if settling:
		return
	if event.is_action_pressed("scrape") and event is InputEventKey:
		_treatment.scrape()
	elif event.is_action_pressed("debug_end_day"):
		_end_day()


func _refresh_hud() -> void:
	_lbl_coins.text = tr("TOP_COINS") % GameState.format_number(GameState.coins)
	_lbl_today.text = tr("TOP_TODAY") % GameState.format_number(today_earned)
	var secs := int(ceil(maxf(time_left, 0.0)))
	_lbl_day.text = tr("TOP_DAY") % [GameState.day, "%d:%02d" % [secs / 60, secs % 60]]
	_lbl_helpers.text = tr("TOP_HELPERS") % GameState.helper_count()
	_lbl_animal.text = tr("ANIMAL_SMALL_DOG")
	_lbl_progress.text = tr("PROGRESS_TARTAR") % [_treatment.removed, _treatment.total]
	_progress.max_value = max(_treatment.total, 1)
	_progress.value = _treatment.removed


func _on_coins_earned(amount: int) -> void:
	today_earned += amount


func _on_animal_finished() -> void:
	animals_today += 1


func _end_day() -> void:
	if settling:
		return
	settling = true
	_treatment.active = false
	GameState.settle_day(today_earned)
	_refresh_hud()
	_show_settlement()


func _show_settlement() -> void:
	for c in _settle_box.get_children():
		c.queue_free()
	var title := Label.new()
	title.text = tr("SETTLE_TITLE") % GameState.day
	title.add_theme_font_size_override("font_size", 48)
	_settle_box.add_child(title)
	for line in [
		tr("SETTLE_EARNED") % GameState.format_number(today_earned),
		tr("SETTLE_ANIMALS") % animals_today,
		tr("SETTLE_WALLET") % GameState.format_number(GameState.coins),
	]:
		var l := Label.new()
		l.text = line
		l.add_theme_font_size_override("font_size", 30)
		_settle_box.add_child(l)
	_settle_box.add_child(HSeparator.new())
	for id in GameState.upgrade_ids():
		_settle_box.add_child(_upgrade_row(id))
	_settle_box.add_child(HSeparator.new())
	var next := Button.new()
	next.text = tr("SETTLE_NEXT")
	next.add_theme_font_size_override("font_size", 34)
	next.pressed.connect(_on_next_day)
	_settle_box.add_child(next)
	_settle_panel.visible = true
	_settle_panel.reset_size()


func _upgrade_row(id: String) -> HBoxContainer:
	var u := GameState.get_upgrade(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var name_label := Label.new()
	name_label.text = "%s  %s" % [tr(u.name_key), tr("UPG_LEVEL") % GameState.level(id)]
	name_label.custom_minimum_size = Vector2(320, 0)
	name_label.add_theme_font_size_override("font_size", 28)
	row.add_child(name_label)
	var desc := Label.new()
	desc.text = tr(u.desc_key)
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.add_theme_font_size_override("font_size", 24)
	row.add_child(desc)
	var buy := Button.new()
	buy.text = tr("UPG_BUY") % GameState.format_number(GameState.cost(id))
	buy.custom_minimum_size = Vector2(200, 0)
	buy.add_theme_font_size_override("font_size", 26)
	buy.disabled = not GameState.can_buy(id)
	buy.pressed.connect(func():
		if GameState.buy(id):
			_show_settlement())
	row.add_child(buy)
	return row


func _on_next_day() -> void:
	GameState.start_next_day()
	_start_day()
