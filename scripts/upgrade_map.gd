class_name UpgradeMap
extends Control
## 정산 화면의 업그레이드 마인드맵.
##   - 가운데 병원 노드에서 갈래(손 도구 / 동물보건사 / 병원 운영)가 뻗어 나감
##   - 앞 항목(balance.json "requires")이 부모. 부모를 올려야 자식이 열림
##   - 빈 곳을 끌면 이동, 마우스 휠·오른쪽 버튼으로 확대 축소
##     (픽셀 글자가 뭉개지지 않게 카드 크기는 그대로 두고 사이 거리만 늘고 줄어듦. 많이 축소하면 아이콘만 보임)
##   - 노드를 누르면 아래 상세 창에서 설명을 보고 구매
## 노드 위치는 자동 배치. balance.json 업그레이드에 "pos": [x, y] 를 넣으면 그 자리에 둠 (가운데 병원 = 0, 0)

signal purchased(id: String)

const COL_NAVY := Color("1f2233")
const COL_PANEL := Color("2c3350")
const COL_TEXT := Color("f4f6fb")
const COL_SUB := Color("c9d3e6")
const COL_MINT := Color("a9dcc9")
const COL_YELLOW := Color("f2d16b")
const GROUP_COLORS := {"tool": Color("a9dcc9"), "staff": Color("7cc4f0"), "clinic": Color("f2d16b"),
		"tartar": Color("d8b07a"), "money": Color("ffb3c7")}
const GROUP_NAMES := {"tool": "손 도구", "staff": "동물보건사", "clinic": "병원 운영", "tartar": "치석", "money": "돈"}
## 갈래가 뻗는 방향 (화면 좌표: 위가 -y)
const GROUP_DIRS := {"tool": Vector2(-1.0, -0.75), "staff": Vector2(1.0, -0.75), "money": Vector2(1.0, 0.55),
		"tartar": Vector2(-1.0, 0.55), "clinic": Vector2(0.0, 1.0)}
const STEP := 66.0                 # 부모에서 자식까지 거리 (노드는 아이콘만이라 촘촘하게)
const ZOOM_MIN := 0.4
const ZOOM_MAX := 2.2
const DETAIL_AREA := Rect2(4, 96, 596, 242)   # 설명 창이 들어갈 자리 (위 요약 창, 오른쪽 확대 버튼 피함)

var zoom := 0.85
var pan := Vector2.ZERO            # 화면 가운데 기준 이동량
var selected := ""

var _world: Control                # 확대·이동되는 판
var _links: Control                # 연결선 그리는 층
var _cards := {}                   # id -> PanelContainer
var _pos := {}                     # id -> 판 위 위치 (카드 가운데)
var _parent := {}                  # id -> 부모 id ("" = 가운데 병원)
var _detail: PanelContainer
var _detail_box: VBoxContainer
var _dragging := false
var _drag_moved := 0.0
var _hub: PanelContainer
var _card_click_frame := -1        # 카드를 누른 프레임: 같은 클릭으로 빈 곳 닫기가 되지 않게


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_world = Control.new()
	_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_world)
	_links = Control.new()
	_links.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_links.draw.connect(_draw_links)
	_world.add_child(_links)
	_layout()
	_build_cards()
	_build_zoom_buttons()
	_build_detail()
	_apply_view()


# --- 배치 -----------------------------------------------------------------------

func _layout() -> void:
	_pos.clear()
	_parent.clear()
	var children := {}                     # 부모 id -> [자식 id]
	for id in GameState.upgrade_ids():
		var req: Variant = GameState.get_upgrade(id).get("requires", null)
		var p := String(req.id) if req is Dictionary else ""
		_parent[id] = p
		if not children.has(p):
			children[p] = []
		children[p].append(id)
	# 가운데에서 바로 뻗는 갈래 뿌리들
	for root in children.get("", []):
		var g := String(GameState.get_upgrade(root).get("group", "tool"))
		var dir: Vector2 = (GROUP_DIRS.get(g, Vector2.RIGHT) as Vector2).normalized()
		_place(root, dir * STEP * 1.5, dir, children, 0)


## 자식이 하나면 같은 방향으로 이어 가며 살짝 휘게, 여럿이면 부채꼴로 벌림
func _place(id: String, at: Vector2, dir: Vector2, children: Dictionary, depth: int) -> void:
	var u := GameState.get_upgrade(id)
	if u.has("pos"):
		at = Vector2(float(u.pos[0]), float(u.pos[1]))
	_pos[id] = at
	var kids: Array = children.get(id, [])
	for i in kids.size():
		var spread := 0.0
		if kids.size() > 1:
			spread = lerpf(-0.6, 0.6, float(i) / (kids.size() - 1))
		else:
			spread = 0.28 * (1.0 if depth % 2 == 0 else -1.0)     # 한 줄기는 지그재그로 휘게
		var d := dir.rotated(spread).normalized()
		_place(kids[i], at + d * STEP, dir.rotated(spread * 0.3).normalized(), children, depth + 1)


func _build_cards() -> void:
	for c in _cards.values():
		c.queue_free()
	_cards.clear()
	if _hub != null:
		_hub.queue_free()
	# 가운데 병원
	_hub = PanelContainer.new()
	_hub.add_theme_stylebox_override("panel", _style(COL_PANEL, COL_TEXT, 2))
	var hl := _label("%s\n%s" % [GameState.island_name(), GameState.hospital_info().get("name", "")], 9, COL_TEXT)
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hub.add_child(hl)
	_hub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world.add_child(_hub)
	_hub.reset_size()
	_hub.position = (-_hub.size / 2.0).round()
	# 갈래 이름표
	for g in GROUP_DIRS:
		var gl := _label(GROUP_NAMES[g], 10, GROUP_COLORS[g])
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_world.add_child(gl)
		gl.reset_size()
		var dir: Vector2 = (GROUP_DIRS[g] as Vector2).normalized()
		gl.set_meta("at", dir * STEP * 0.8)
		_cards["_g_" + g] = gl
	for id in GameState.upgrade_ids():
		var card := _make_card(id)
		_world.add_child(card)
		_cards[id] = card
	_place_cards()
	_links.queue_redraw()


## 카드 자리 = 판 위 위치 × 확대율 (카드 자체는 확대하지 않음)
func _place_cards() -> void:
	for key in _cards:
		var c: Control = _cards[key]
		c.reset_size()
		var at: Vector2 = c.get_meta("at") if c.has_meta("at") else Vector2(_pos[key])
		c.position = (at * zoom - c.size / 2.0).round()
	_links.queue_redraw()


func _make_card(id: String) -> PanelContainer:
	var u := GameState.get_upgrade(id)
	var g := String(u.get("group", "tool"))
	var locked := GameState.is_locked(id)
	var buyable := GameState.can_buy(id)
	var border: Color = GROUP_COLORS[g] if not locked else Color(COL_SUB, 0.3)
	if id == selected:
		border = COL_TEXT
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(26, 26)          # 노드는 아이콘만, 누르면 설명 창
	if buyable and id != selected:
		border = COL_YELLOW                              # 살 수 있으면 노란 테두리
	card.add_theme_stylebox_override("panel", _style(COL_NAVY if not locked else Color(COL_NAVY, 0.6), border, 2 if id == selected else 1))
	card.mouse_filter = Control.MOUSE_FILTER_PASS        # 카드 위에서 끌어도 판이 움직이게 (뗄 때 거의 안 움직였으면 선택)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var icon_path := "res://assets/ui/upgrade_%s.png" % id
	if ResourceLoader.exists(icon_path):
		var icon := TextureRect.new()
		icon.texture = load(icon_path)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.custom_minimum_size = Vector2(20, 20)
		icon.modulate = Color.WHITE if not locked else Color(1, 1, 1, 0.3)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
	else:
		# 아이콘 그림이 아직 없는 항목: 이름 앞 두 글자
		var short := _label(tr(u.name_key).substr(0, 2), 8, border)
		short.custom_minimum_size = Vector2(20, 20)
		short.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		short.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(short)
	_add_click(card, id)
	return card


func _add_click(card: Control, id: String) -> void:
	card.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and _drag_moved < 4.0:
			_card_click_frame = Engine.get_process_frames()
			select(id))


func _draw_links() -> void:
	for id in _pos:
		var p := String(_parent.get(id, ""))
		var from: Vector2 = (Vector2.ZERO if p == "" else Vector2(_pos[p])) * zoom
		var to: Vector2 = Vector2(_pos[id]) * zoom
		var g := String(GameState.get_upgrade(id).get("group", "tool"))
		var col: Color = GROUP_COLORS[g] if not GameState.is_locked(id) else Color(COL_SUB, 0.25)
		# 살짝 휜 선 (가운데를 옆으로 밀어서)
		var mid := (from + to) / 2.0 + (to - from).orthogonal().normalized() * 6.0
		var pts := PackedVector2Array()
		for i in 9:
			var t := i / 8.0
			pts.append(from.lerp(mid, t).lerp(mid.lerp(to, t), t))
		_links.draw_polyline(pts, col, 2.0 if not GameState.is_locked(id) else 1.0)


# --- 보기 (이동, 확대) -----------------------------------------------------------

func _apply_view() -> void:
	_world.position = ((size if size != Vector2.ZERO else Vector2(640, 360)) / 2.0 + pan).round()
	_place_detail()


func zoom_at(factor: float, screen_pos: Vector2) -> void:
	var before := (screen_pos - _world.position) / zoom
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	pan = screen_pos - before * zoom - size / 2.0
	_apply_view()
	_place_cards()


func reset_view() -> void:
	zoom = 1.0
	pan = Vector2(0, 30)                   # 위쪽 요약 창 아래로
	_apply_view()
	_build_cards()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(1.12, get_local_mouse_position())
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(1.0 / 1.12, get_local_mouse_position())
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = mb.pressed
			if mb.pressed:
				_drag_moved = 0.0
			elif mb.button_index == MOUSE_BUTTON_LEFT and _drag_moved < 4.0 and selected != "" \
					and _card_click_frame != Engine.get_process_frames():
				close_detail()                 # 빈 곳을 누르면 설명 창 닫기
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		pan += mm.relative
		_drag_moved += mm.relative.length()
		_apply_view()
	elif event is InputEventMagnifyGesture:
		zoom_at((event as InputEventMagnifyGesture).factor, (event as InputEventMagnifyGesture).position)
	elif event is InputEventPanGesture:
		pan -= (event as InputEventPanGesture).delta * 8.0
		_apply_view()


func _build_zoom_buttons() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.position = Vector2(604, 96)
	for spec in [["+", func(): zoom_at(1.25, size / 2.0)], ["−", func(): zoom_at(0.8, size / 2.0)], ["◎", reset_view]]:
		var b := _button(String(spec[0]), 12)
		b.custom_minimum_size = Vector2(26, 22)
		b.pressed.connect(spec[1])
		box.add_child(b)
	add_child(box)


# --- 상세 창 ---------------------------------------------------------------------

func _build_detail() -> void:
	_detail = PanelContainer.new()
	_detail.add_theme_stylebox_override("panel", _style(COL_PANEL, COL_SUB, 1))
	_detail.custom_minimum_size = Vector2(150, 0)
	_detail.mouse_filter = Control.MOUSE_FILTER_STOP
	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 1)
	_detail.add_child(_detail_box)
	add_child(_detail)
	# 조작 안내: 왼쪽 아래 구석에 작고 흐리게
	var hint := _label("아이콘을 누르면 설명 · 끌어서 이동 · 휠로 확대", 7, Color(COL_SUB, 0.55))
	hint.position = Vector2(6, 346)
	add_child(hint)
	_refresh_detail()


func close_detail() -> void:
	selected = ""
	refresh()


## 설명 창: 고른 아이콘 바로 옆 (오른쪽이 모자라면 왼쪽), 화면 안으로
func _place_detail() -> void:
	if _detail == null or not _detail.visible or not _pos.has(selected):
		return
	_detail.reset_size()
	var node: Vector2 = _world.position + Vector2(_pos[selected]) * zoom
	var p := node + Vector2(18, -_detail.size.y / 2.0)
	if p.x + _detail.size.x > DETAIL_AREA.end.x:
		p.x = node.x - 18 - _detail.size.x
	p.x = clampf(p.x, DETAIL_AREA.position.x, DETAIL_AREA.end.x - _detail.size.x)
	p.y = clampf(p.y, DETAIL_AREA.position.y, DETAIL_AREA.end.y - _detail.size.y)
	_detail.position = p.round()


func select(id: String) -> void:
	selected = id
	Sfx.play("menu_move")
	refresh()


func refresh() -> void:
	_layout()
	_build_cards()
	_refresh_detail()


func _refresh_detail() -> void:
	for c in _detail_box.get_children():
		_detail_box.remove_child(c)
		c.queue_free()
	_detail.size = Vector2.ZERO
	_detail.visible = selected != ""
	if selected == "":
		return
	var u := GameState.get_upgrade(selected)
	var g := String(u.get("group", "tool"))
	var head := HBoxContainer.new()
	var title := _label("%s  Lv.%d" % [tr(u.name_key), GameState.level(selected)], 10, GROUP_COLORS[g])
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var x := _button("×", 9)
	x.custom_minimum_size = Vector2(14, 12)
	x.pressed.connect(close_detail)
	head.add_child(x)
	_detail_box.add_child(head)
	var desc := _label(desc_text(selected), 8, COL_TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(170, 0)
	_detail_box.add_child(desc)
	if GameState.is_locked(selected):
		var req: Dictionary = u.requires
		_detail_box.add_child(_label("열림 조건: %s Lv.%d" % [tr(GameState.get_upgrade(String(req.id)).name_key), int(req.level)], 9, COL_YELLOW))
	elif GameState.is_maxed(selected):
		_detail_box.add_child(_label("최대 레벨이에요", 9, COL_MINT))
	else:
		var b := _button("%s 코인으로 올리기" % GameState.format_number(GameState.cost(selected)), 10)
		b.disabled = not GameState.can_buy(selected)
		if not b.disabled:
			b.add_theme_stylebox_override("normal", _style(COL_YELLOW, COL_YELLOW, 0))
			b.add_theme_color_override("font_color", COL_NAVY)
		var id := selected
		b.pressed.connect(func():
			if GameState.buy(id):
				Sfx.play("menu_select")
				purchased.emit(id)
				refresh())
		_detail_box.add_child(b)
	_detail.reset_size()
	_place_detail()


static func desc_text(id: String) -> String:
	var u := GameState.get_upgrade(id)
	var text := TranslationServer.translate(u.desc_key)
	if id == "power":
		# 스케일러 강화: 속도는 지금 배율 → 다음 배율
		var lv := GameState.level(id)
		text += "\n속도 ×%s → ×%s" % [_mult_str(GameState.scrape_speed_at(lv)), _mult_str(GameState.scrape_speed_at(lv + 1))]
	elif id == "lightning":
		text += "\n1초에 번개 %s번 → %s번" % [_num1(GameState.bolt_rate()), _num1(_next_bolt_rate())]
	elif id == "bolt_power":
		text += "\n번개 하나 = 스케일러 %s초어치 · 반지름 %s" % [_num1(GameState.bolt_seconds()), _num1(GameState.bolt_radius())]
	elif id == "gem":
		text += "\n한 면에 보석이 생길 확률 %d%% · 보석 칸 = 치석 값 ×%d" % [int(round(GameState.gem_chance() * 100.0)), int(GameState.gem_mult())]
	elif id == "referral":
		text += "\n가장 높은 단계 치석이 나올 확률 %d%%" % int(round(GameState.top_stage_chance() * 100.0))
	elif id == "bolt_chain":
		text += "\n지금 번개 하나가 치석 %d곳을 침" % (1 + GameState.bolt_chain())
	if id == "power" or id == "helper_power":
		# 긁는 힘 = 깎을 수 있는 치석 단계 조건. 지금 어디까지 깎이는지, 다음 단계엔 얼마가 필요한지
		var pw := GameState.power() if id == "power" else GameState.helper_power()
		var ok := GameState.max_clean_stage(pw)
		var line := "\n힘 %s" % _num1(pw)
		if ok > 0:
			line += " · %d단계 %s까지 깎임" % [ok, String(GameState.stage_info(ok).get("name", ""))]
		var stages: Array = GameState.balance.get("tartar_stages", [])
		if ok < stages.size():
			line += " · 다음 단계는 힘 %s 필요" % _num1(GameState.stage_hardness(ok + 1))
		text += line
		# 긁는 힘이 정해진 레벨에 닿으면 도구가 저절로 바뀜: 다음 도구를 미리 알려 줌
		var nxt := GameState.next_tool_level(GameState.level(id))
		if nxt > 0:
			text = TranslationServer.translate("UPG_POWER_NEXT") % [text, nxt, TranslationServer.translate("TOOL_%d" % (GameState.tool_tier_at(nxt)))]
	elif id == "helper":
		# 입 하나당 2명, 전체 8명: 자리가 다 차면 유닛을 늘려야 함
		text += "\n고용 %d명 · 지금 자리 %d명 (의자 %d개 × 2명) · 최대 %d명" % [GameState.helper_count(), GameState.helper_cap(), GameState.unit_count(), GameState.HELPERS_MAX]
		if GameState.is_maxed(id) and GameState.helper_count() < GameState.HELPERS_MAX:
			text += "\n치과 유닛을 늘리면 더 고용할 수 있어요"
	elif id == "hospital":
		var hs: Array = GameState.balance.get("hospitals", [])
		text = "최대" if GameState.is_maxed(id) else text % hs[mini(GameState.hospital_stage() + 1, hs.size() - 1)].name
	elif id == "unit" and GameState.is_maxed(id) and GameState.level("unit") < 3:
		text = "병원을 확장하면 자리가 생겨요"
	return text


static func _next_bolt_rate() -> float:
	var L: Dictionary = GameState.balance.get("lightning", {})
	return float(L.get("base_rate", 0.5)) + float(L.get("rate_step", 0.25)) * GameState.level("lightning")


static func _mult_str(v: float) -> String:
	return "%.2f" % v if v < 10.0 else ("%.1f" % v if v < 100.0 else str(int(v)))


static func _num1(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


# --- 꾸밈 ------------------------------------------------------------------------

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
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	var normal := _style(COL_NAVY, COL_SUB, 1)
	var hover := _style(COL_MINT, COL_MINT, 1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", COL_NAVY)
	return b
