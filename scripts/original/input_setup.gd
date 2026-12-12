extends Node
## 키 입력을 InputMap 액션으로 등록합니다.
## 게임 로직은 키가 아니라 "액션 이름"만 사용하므로,
## 나중에 터치 조작이나 게임패드를 추가할 때 이 파일만 확장하면 됩니다.


func _ready() -> void:
	_bind(&"move_left", KEY_A, KEY_LEFT)
	_bind(&"move_right", KEY_D, KEY_RIGHT)
	_bind(&"move_up", KEY_W, KEY_UP)
	_bind(&"move_down", KEY_S, KEY_DOWN)
	_bind(&"interact", KEY_E, KEY_SPACE)
	_bind(&"dash", KEY_SHIFT)
	# 마우스 왼쪽 클릭도 E/Space 와 같은 "interact" (메뉴 선택, 미니게임 등 모든 곳에서 같은 조작)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event(&"interact", click)
	set_cursor(false)
	_build_click_fx()


var _hover := false
var _pressed := false


func set_cursor(hover: bool) -> void:
	## 강아지 발바닥 커서. hover = 상호작용 가능한 것 위(민트 테두리)
	_hover = hover
	_apply_cursor()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pressed = event.pressed
		_apply_cursor()
		if event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			_stamp(_fx_canvas.get_local_mouse_position())


# --- 클릭 모션: 클릭한 곳에 발바닥 도장이 뽁! 찍히며 커졌다 줄고, 링이 퍼지며 사라짐 + 뽁 소리 ----------
const STAMP_LIFE := 0.45
var _fx_layer: CanvasLayer
var _fx_canvas: Control
var _stamps: Array = []          # {pos, age, rot}
var _stamp_tex: Texture2D
var _click_sound: AudioStreamPlayer


func _build_click_fx() -> void:
	_fx_layer = CanvasLayer.new()
	_fx_layer.layer = 100          # 미니게임 위에도 보이게
	add_child(_fx_layer)
	_fx_canvas = Control.new()
	_fx_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_canvas.draw.connect(_draw_stamps)
	_fx_layer.add_child(_fx_canvas)
	if ResourceLoader.exists("res://assets/ui/paw_stamp.png"):
		_stamp_tex = load("res://assets/ui/paw_stamp.png")
	_click_sound = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/paw_click.wav"):
		_click_sound.stream = load("res://assets/audio/paw_click.wav")
	_click_sound.volume_db = -6.0
	add_child(_click_sound)


func _stamp(pos: Vector2) -> void:
	_stamps.append({"pos": pos, "age": 0.0, "rot": randf_range(-0.35, 0.35)})
	if _click_sound.stream != null:
		_click_sound.pitch_scale = randf_range(0.92, 1.1)
		_click_sound.play()


func _process(delta: float) -> void:
	if _stamps.is_empty():
		return
	for st in _stamps:
		st["age"] = float(st["age"]) + delta
	_stamps = _stamps.filter(func(st): return float(st["age"]) < STAMP_LIFE)
	_fx_canvas.queue_redraw()


func _draw_stamps() -> void:
	for st in _stamps:
		var age := float(st["age"])
		var a := clampf((STAMP_LIFE - age) / 0.25, 0.0, 1.0)
		var p: Vector2 = st["pos"]
		# 퍼지는 링 (분홍 → 투명)
		var r := 3.0 + age * 40.0
		_fx_canvas.draw_arc(p, r, 0.0, TAU, 20, Color(0.91, 0.63, 0.66, 0.8 * a), 2.0)
		# 도장: 크게 뽁 → 살짝 작게 → 원래 크기 (쫀득하게)
		var k := 1.0 + 0.6 * exp(-age * 16.0) * cos(age * 26.0)
		if _stamp_tex != null:
			_fx_canvas.draw_set_transform(p, float(st["rot"]), Vector2(k, k))
			_fx_canvas.draw_texture(_stamp_tex, -_stamp_tex.get_size() / 2.0, Color(1, 1, 1, a))
			_fx_canvas.draw_set_transform(Vector2.ZERO)
		# 작은 반짝이 4개
		for i in 4:
			var d := Vector2.RIGHT.rotated(TAU * i / 4.0 + 0.6) * (6.0 + age * 30.0)
			_fx_canvas.draw_rect(Rect2((p + d).round(), Vector2(2, 2)), Color(1, 1, 1, a))


func _apply_cursor() -> void:
	var cursor_name := "cursor_paw_press" if _pressed else ("cursor_paw_hover" if _hover else "cursor_paw")
	var path := "res://assets/ui/%s.png" % cursor_name
	if ResourceLoader.exists(path):
		Input.set_custom_mouse_cursor(load(path), Input.CURSOR_ARROW, Vector2(16, 16))


func _bind(action: StringName, primary: Key, secondary: Key = KEY_NONE) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for key in [primary, secondary]:
		if key == KEY_NONE:
			continue
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
