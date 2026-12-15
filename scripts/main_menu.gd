extends Control
## 메인 메뉴: 새 게임, 이어 하기, 설정, 갤러리 / 오른쪽 위 크레딧, 나가기.
## 진료 화면(scenes/clinic.tscn)에서 Esc → 메인 메뉴로 돌아옴.

const CLINIC_SCENE := "res://scenes/clinic.tscn"
const COL_NAVY := Color("1f2233")
const COL_BG := Color("161a28")
const COL_PANEL := Color("2c3350")
const COL_TEXT := Color("f4f6fb")
const COL_SUB := Color("c9d3e6")
const COL_MINT := Color("a9dcc9")
const COL_YELLOW := Color("f2d16b")

var _menu: VBoxContainer
var _popup: PanelContainer           # 설정·갤러리·크레딧·확인 창 (하나만 뜸)
var _popup_box: VBoxContainer
var _t := 0.0
var _pets: Array[TextureRect] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	RenderingServer.set_default_clear_color(COL_BG)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	Engine.time_scale = 1.0
	var title := _label("반짝반짝 스케일링", 30, COL_YELLOW)
	title.position = Vector2(0, 46)
	title.size = Vector2(640, 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", COL_NAVY)
	title.add_theme_constant_override("outline_size", 6)
	add_child(title)
	var sub := _label("동물 치석 클리닉 (프로토타입)", 10, COL_SUB)
	sub.position = Vector2(0, 86)
	sub.size = Vector2(640, 16)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sub)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 5)
	_menu.position = Vector2(250, 130)
	_menu.custom_minimum_size = Vector2(140, 0)
	add_child(_menu)
	var cont := _button("이어 하기", 14)
	cont.disabled = not GameState.has_save()
	cont.pressed.connect(_continue)
	var newg := _button("새 게임", 14)
	newg.pressed.connect(_new_game)
	var sett := _button("설정", 14)
	sett.pressed.connect(_show_settings)
	var gal := _button("갤러리", 14)
	gal.pressed.connect(_show_gallery)
	for b in [cont, newg, sett, gal]:
		b.custom_minimum_size = Vector2(140, 28)
		_menu.add_child(b)
	# 오른쪽 위: 크레딧, 나가기
	var corner := HBoxContainer.new()
	corner.add_theme_constant_override("separation", 4)
	var cred := _button("크레딧", 10)
	cred.pressed.connect(_show_credits)
	var quit := _button("나가기", 10)
	quit.pressed.connect(func(): get_tree().quit())
	corner.add_child(cred)
	corner.add_child(quit)
	add_child(corner)
	corner.reset_size()
	corner.position = Vector2(632 - corner.size.x, 8)
	# 바닥에 앉은 동물들 (만난 동물만 색, 나머지는 그림자)
	var animals := ["puppy", "cat", "husky", "senior"]
	for i in animals.size():
		var path := "res://assets/sprites/%s_pose_sit.png" % animals[i]
		if not ResourceLoader.exists(path):
			continue
		var pic := TextureRect.new()
		pic.texture = load(path)
		pic.modulate = Color.WHITE if GameState.seen_animals.has(animals[i]) or i == 0 else Color(0.12, 0.14, 0.22)
		add_child(pic)
		pic.reset_size()
		pic.position = Vector2(200.0 + i * 80.0 - pic.size.x / 2.0, 300 - pic.size.y).round()
		_pets.append(pic)
	var ver := _label(String(ProjectSettings.get_setting("application/config/version", "")), 8, Color(COL_SUB, 0.5))
	ver.position = Vector2(8, 344)
	add_child(ver)
	_popup = PanelContainer.new()
	var sb := _style(COL_PANEL, COL_SUB, 1)
	sb.set_content_margin_all(10)
	_popup.add_theme_stylebox_override("panel", sb)
	_popup_box = VBoxContainer.new()
	_popup_box.add_theme_constant_override("separation", 5)
	_popup.add_child(_popup_box)
	_popup.visible = false
	add_child(_popup)
	(cont if not cont.disabled else newg).grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	for i in _pets.size():
		_pets[i].position.y = round(300 - _pets[i].size.y + sin(_t * 2.0 + i) * 1.0)
	queue_redraw()


## 바닥에 해금한 동물들이 앉아 있는 배경
func _draw() -> void:
	draw_rect(Rect2(0, 300, 640, 60), COL_NAVY)
	draw_rect(Rect2(0, 300, 640, 1), COL_PANEL)
	for i in 6:
		var p := Vector2(80 + i * 96, 120 + sin(_t * 1.3 + i * 1.7) * 30.0)
		draw_circle(p, 1.5, Color(COL_YELLOW, 0.35 + 0.25 * sin(_t * 3.0 + i)))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _popup.visible:
		_close_popup()
		get_viewport().set_input_as_handled()


# --- 메뉴 동작 ------------------------------------------------------------------

func _continue() -> void:
	Sfx.play("menu_select")
	get_tree().change_scene_to_file(CLINIC_SCENE)


func _new_game() -> void:
	Sfx.play("menu_select")
	if GameState.has_save():
		_open_popup("새 게임")
		_popup_box.add_child(_label("지금까지의 병원, 황금 이빨, 영구 업그레이드가 모두 지워져요.\n(갤러리는 남아요) 새로 시작할까요?", 11, COL_TEXT))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var yes := _button("새로 시작", 12)
		yes.pressed.connect(_start_new)
		var no := _button("취소", 12)
		no.pressed.connect(_close_popup)
		row.add_child(yes)
		row.add_child(no)
		_popup_box.add_child(row)
		_fit_popup()
		no.grab_focus()
		return
	_start_new()


func _start_new() -> void:
	GameState.reset_save()
	get_tree().change_scene_to_file(CLINIC_SCENE)


func _show_settings() -> void:
	Sfx.play("menu_select")
	_open_popup("설정")
	var vrow := HBoxContainer.new()
	vrow.add_theme_constant_override("separation", 8)
	var vl := _label("소리 크기", 11, COL_TEXT)
	vl.custom_minimum_size = Vector2(70, 0)
	vrow.add_child(vl)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = float(GameState.settings.get("volume", 0.8))
	slider.custom_minimum_size = Vector2(160, 16)
	var pct := _label("%d%%" % int(slider.value * 100), 10, COL_SUB)
	slider.value_changed.connect(func(v: float):
		GameState.settings["volume"] = v
		GameState.apply_settings()
		pct.text = "%d%%" % int(v * 100))
	slider.drag_ended.connect(func(_c): GameState.save_settings(); Sfx.play("menu_move"))
	vrow.add_child(slider)
	vrow.add_child(pct)
	_popup_box.add_child(vrow)
	var fs := CheckButton.new()
	fs.text = "전체 화면"
	fs.add_theme_font_size_override("font_size", 11)
	fs.button_pressed = bool(GameState.settings.get("fullscreen", false))
	fs.toggled.connect(func(on: bool):
		GameState.settings["fullscreen"] = on
		GameState.apply_settings()
		GameState.save_settings())
	_popup_box.add_child(fs)
	_popup_box.add_child(_label("언어: 한국어 (다른 언어는 준비 중)", 9, COL_SUB))
	_add_close()


func _show_gallery() -> void:
	Sfx.play("menu_select")
	_open_popup("갤러리")
	_popup_box.add_child(_label("만난 환자", 10, COL_MINT))
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 10)
	for a in GameState.balance.get("animals", []):
		var id := String(a.id)
		var seen := GameState.seen_animals.has(id)
		var cell := VBoxContainer.new()
		var path := "res://assets/sprites/%s_pose_sit.png" % ClinicScaling.sprite_for(id)
		var pic := TextureRect.new()
		if ResourceLoader.exists(path):
			pic.texture = load(path)
		pic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		pic.custom_minimum_size = Vector2(48, 40)
		pic.modulate = Color.WHITE if seen else Color(0.12, 0.14, 0.22)
		cell.add_child(pic)
		var hidden := "특별 손님" if a.has("guest") else "???"
		var name := _label(String(ClinicScaling.SPECIES_NAMES.get(id, id)) if seen else hidden, 9, COL_TEXT if seen else COL_SUB)
		if not seen and a.has("guest"):
			cell.tooltip_text = String(a.guest.get("text", ""))
			cell.mouse_filter = Control.MOUSE_FILTER_PASS
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(name)
		arow.add_child(cell)
	_popup_box.add_child(arow)
	_popup_box.add_child(_label("만난 치석", 10, COL_MINT))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 6)
	for st in GameState.tartar_stages():
		var sid := int(st.id)
		var seen := GameState.seen_stages.has(sid)
		var cell := VBoxContainer.new()
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(44, 14)
		sw.color = Color(String(st.colors[1][0])) if seen else Color(0.12, 0.14, 0.22)
		cell.add_child(sw)
		var name := _label("%d. %s" % [sid, st.name] if seen else "%d. ???" % sid, 7, COL_TEXT if seen else COL_SUB)
		name.custom_minimum_size = Vector2(60, 0)
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cell.add_child(name)
		srow.add_child(cell)
	_popup_box.add_child(srow)
	_popup_box.add_child(_label("(임시 화면: 그림과 설명은 나중에 채워요)", 8, Color(COL_SUB, 0.6)))
	_add_close()


func _show_credits() -> void:
	Sfx.play("menu_select")
	_open_popup("크레딧")
	_popup_box.add_child(_label("반짝반짝 스케일링 (가제)", 12, COL_YELLOW))
	_popup_box.add_child(_label("기획 · 그림 · 개발: (이름을 넣어 주세요)\n엔진: Godot Engine 4.7 (MIT 라이선스)\n본편: 동물병원 게임\n\n(임시 크레딧)", 10, COL_TEXT))
	_add_close()


# --- 창 ------------------------------------------------------------------------

func _open_popup(title: String) -> void:
	for c in _popup_box.get_children():
		_popup_box.remove_child(c)
		c.queue_free()
	_popup_box.add_child(_label(title, 14, COL_YELLOW))
	_popup.visible = true
	_menu.visible = false


func _add_close() -> void:
	var close := _button("닫기", 12)
	close.pressed.connect(_close_popup)
	_popup_box.add_child(close)
	_fit_popup()
	close.grab_focus()


func _fit_popup() -> void:
	_popup.size = Vector2.ZERO
	_popup.reset_size()
	_popup.position = ((Vector2(640, 360) - _popup.size) / 2.0).round()


func _close_popup() -> void:
	Sfx.play("menu_move")
	_popup.visible = false
	_menu.visible = true


func _style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(3)
	return sb


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", _style(COL_NAVY, COL_SUB, 1))
	b.add_theme_stylebox_override("hover", _style(COL_MINT, COL_MINT, 1))
	b.add_theme_stylebox_override("pressed", _style(COL_MINT, COL_MINT, 1))
	b.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), COL_YELLOW, 1))
	b.add_theme_stylebox_override("disabled", _style(Color(COL_NAVY, 0.5), Color(COL_SUB, 0.3), 1))
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", COL_NAVY)
	b.add_theme_color_override("font_disabled_color", Color(COL_SUB, 0.4))
	b.mouse_entered.connect(func(): if not b.disabled: Sfx.play("menu_move"))
	return b
