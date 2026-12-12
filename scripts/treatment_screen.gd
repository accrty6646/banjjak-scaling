extends Control
## 진료 유닛 하나: 동물 입 클로즈업, 치석, 스케일러 커서.
## 마우스 버튼(또는 스페이스)을 누른 채 움직이거나, 모바일에서 손가락을 댄 채 움직여
## 스케일러가 치석에 닿으면 문지른 만큼 치석이 깎인다.
## 그림은 프로토타입용 도형이다. 본편 에셋으로 바꿀 때 _draw 만 교체하면 된다.

signal coins_earned(amount: int)
signal animal_finished

const TOOTH_COUNT := 8
const COLOR_BG := Color("f3fbfb")
const COLOR_GUM := Color("f2a7b3")
const COLOR_TOOTH := Color("fffdf6")
const COLOR_OUTLINE := Color("b9b3a3")
const COLOR_TARTAR_FRESH := Color("e8c34a")
const COLOR_TARTAR_HARD := Color("9a6b2f")
const COLOR_SCALER := Color("2f7de1")
const SCRAPER_REACH := 8.0

var active := true
var cursor_pos := Vector2(-100, -100)
var removed := 0
var total := 0

var _teeth: Array[Rect2] = []
var _tartars: Array[Dictionary] = []
var _fragments: Array = []
var _popups: Array = []
var _waiting := 0.0
var _auto_accum := 0.0
var _touch_held := false
var _last_pos := Vector2(-100, -100)


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	resized.connect(_layout)
	_layout()
	new_animal()


func _layout() -> void:
	_teeth.clear()
	var tooth_w := size.x * 0.085
	var gap := tooth_w * 0.22
	var total_w := TOOTH_COUNT * tooth_w + (TOOTH_COUNT - 1) * gap
	var x0 := (size.x - total_w) / 2.0
	var y0 := size.y * 0.30
	for i in TOOTH_COUNT:
		_teeth.append(Rect2(x0 + i * (tooth_w + gap), y0, tooth_w, tooth_w * 1.6))


func new_animal() -> void:
	_tartars.clear()
	var count: int = int(GameState.balance.get("tartar_per_animal", 5))
	var hp: float = float(GameState.balance.get("tartar_hp", 6))
	var slots: Array = range(TOOTH_COUNT)
	slots.shuffle()
	for i in min(count, TOOTH_COUNT):
		_tartars.append({
			"tooth": slots[i],
			"ox": randf_range(0.35, 0.65),
			"oy": randf_range(0.45, 0.75),
			"rr": randf_range(0.26, 0.36),
			"hp": hp,
			"max_hp": hp,
			"shake": 0.0,
			"scrub": 0.0,
		})
	total = _tartars.size()
	removed = 0
	_waiting = 0.0


func _tartar_pos(t: Dictionary) -> Vector2:
	var rect: Rect2 = _teeth[t.tooth]
	return rect.position + Vector2(rect.size.x * t.ox, rect.size.y * t.oy)


func _tartar_radius(t: Dictionary) -> float:
	return _teeth[t.tooth].size.x * float(t.rr)


func _tartar_at(p: Vector2) -> Variant:
	for t in _tartars:
		if p.distance_to(_tartar_pos(t)) <= _tartar_radius(t) + 10.0:
			return t
	return null


func _input(event: InputEvent) -> void:
	# 모바일: 손가락을 댄 채로 움직이면 그 자체가 문지르기다.
	if event is InputEventScreenTouch:
		_touch_held = event.pressed
		cursor_pos = _to_local(event.position)
		_last_pos = cursor_pos
	elif event is InputEventScreenDrag:
		cursor_pos = _to_local(event.position)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		cursor_pos = event.position


func _to_local(screen_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_pos


## 누르고 있는지: 마우스 왼쪽 버튼, 스페이스, 또는 화면에 댄 손가락
func is_scraping() -> bool:
	return _touch_held or Input.is_action_pressed("scrape")


## 누른 채 from → to 로 움직였을 때, 그 길에 닿은 치석을 문지른 거리만큼 깎는다.
## scrub_px_per_hit 픽셀을 문지를 때마다 치료력만큼 한 번 깎인다.
func scrub(from: Vector2, to: Vector2) -> void:
	if not active or _waiting > 0.0:
		return
	var dist := from.distance_to(to)
	if dist <= 0.0:
		return
	var per_hit := float(GameState.balance.get("scrub_px_per_hit", 40))
	for t in _tartars.duplicate():
		var center := _tartar_pos(t)
		var closest := Geometry2D.get_closest_point_to_segment(center, from, to)
		if closest.distance_to(center) > _tartar_radius(t) + SCRAPER_REACH:
			continue
		t.scrub += dist
		if randf() < 0.35:
			_burst(closest, Color(0.95, 0.9, 0.7), 1, 50.0)
		while t.scrub >= per_hit and _tartars.has(t):
			t.scrub -= per_hit
			var dmg := float(GameState.click_power())
			if randf() < GameState.crit_chance():
				dmg *= float(GameState.balance.get("crit_multiplier", 2))
				_popup(center + Vector2(0, -40), "×2", Color("e0453a"))
			_damage(t, dmg)


func _damage(t: Dictionary, amount: float) -> void:
	t.hp -= amount
	t.shake = 0.15
	_burst(_tartar_pos(t), COLOR_TARTAR_FRESH, 2, 80.0)
	if t.hp > 0.0:
		return
	_tartars.erase(t)
	removed += 1
	_burst(_tartar_pos(t), _tartar_color(t), 10, 260.0)
	var gain := int(GameState.balance.get("coin_per_tartar", 1))
	_popup(_tartar_pos(t), "+%d" % gain, Color("d49b00"))
	coins_earned.emit(gain)
	if _tartars.is_empty():
		var bonus := int(GameState.balance.get("finish_bonus", 0))
		if bonus > 0:
			coins_earned.emit(bonus)
			_popup(size / 2.0, "+%d" % bonus, Color("2f9e5b"))
		animal_finished.emit()
		_waiting = float(GameState.balance.get("next_animal_delay_sec", 1.0))


func _process(delta: float) -> void:
	if is_scraping():
		scrub(_last_pos, cursor_pos)
	_last_pos = cursor_pos
	if _waiting > 0.0:
		_waiting -= delta
		if _waiting <= 0.0 and active:
			new_animal()
	elif active and not _tartars.is_empty():
		# 동물보건사 자동 치료: 쌓인 치료력이 1이 넘을 때마다 첫 치석을 깎는다.
		_auto_accum += GameState.auto_power_per_sec() * delta
		if _auto_accum >= 1.0:
			var whole := floorf(_auto_accum)
			_auto_accum -= whole
			_damage(_tartars[0], whole)
	for t in _tartars:
		t.shake = maxf(0.0, t.shake - delta)
	for f in _fragments:
		f.vel += Vector2(0, 900) * delta
		f.pos += f.vel * delta
		f.life -= delta
	_fragments = _fragments.filter(func(f): return f.life > 0.0)
	for p in _popups:
		p.pos += Vector2(0, -60) * delta
		p.life -= delta
	_popups = _popups.filter(func(p): return p.life > 0.0)
	queue_redraw()


func _tartar_color(t: Dictionary) -> Color:
	return COLOR_TARTAR_HARD.lerp(COLOR_TARTAR_FRESH, clampf(t.hp / t.max_hp, 0.0, 1.0))


func _burst(at: Vector2, color: Color, count: int, speed: float) -> void:
	for i in count:
		var dir := Vector2.from_angle(randf_range(-PI, 0.0))
		_fragments.append({
			"pos": at, "vel": dir * randf_range(speed * 0.4, speed),
			"life": randf_range(0.3, 0.6), "r": randf_range(2.0, 6.0), "color": color,
		})


func _popup(at: Vector2, text: String, color: Color) -> void:
	_popups.append({"pos": at, "text": text, "life": 0.8, "color": color})


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG)
	if _teeth.is_empty():
		return
	var first := _teeth[0]
	var last := _teeth[_teeth.size() - 1]
	var gum := Rect2(first.position.x - 30, first.position.y - first.size.x * 0.45,
			last.end.x - first.position.x + 60, first.size.x * 0.7)
	draw_rect(gum, COLOR_GUM)
	for rect in _teeth:
		draw_rect(rect, COLOR_TOOTH)
		draw_rect(rect, COLOR_OUTLINE, false, 3.0)
	for t in _tartars:
		var shake := Vector2(sin(t.shake * 120.0) * 4.0 * (t.shake / 0.15), 0)
		var pos := _tartar_pos(t) + shake
		var r := _tartar_radius(t)
		draw_circle(pos, r, _tartar_color(t))
		draw_arc(pos, r + 5, -PI / 2, -PI / 2 + TAU * (t.hp / t.max_hp), 32, Color(0, 0, 0, 0.25), 3.0)
	for f in _fragments:
		draw_circle(f.pos, f.r, f.color)
	var font := ThemeDB.fallback_font
	for p in _popups:
		var c: Color = p.color
		c.a = clampf(p.life / 0.4, 0.0, 1.0)
		draw_string(font, p.pos, p.text, HORIZONTAL_ALIGNMENT_CENTER, -1, 40, c)
	# 스케일러 커서: 손잡이 + 끝
	var tip_color := COLOR_SCALER.lightened(0.35) if is_scraping() else COLOR_SCALER
	draw_line(cursor_pos + Vector2(70, 110), cursor_pos, COLOR_SCALER, 10.0, true)
	draw_circle(cursor_pos, 9.0 if is_scraping() else 7.0, tip_color)
