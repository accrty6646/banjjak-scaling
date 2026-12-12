extends SceneTree
## 자동 점검: 치석 깨기 → 코인 → 하루 정산 → 업그레이드 구매 → 다음 날.
## 실행: godot --headless --path . --script res://tests/smoke_test.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs = root.get_node("GameState")
	gs.reset_save()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var t = main._treatment
	var fails := 0
	# 첫 환자의 치석을 모두 깬다.
	var guard := 0
	# 누르지 않고 움직이기만 하면 깎이지 않는다.
	if t.is_scraping():
		printerr("FAIL scraping without input"); fails += 1
	# 문지르기: 치석 중심을 좌우로 오가며 문지른다.
	while not t._tartars.is_empty() and guard < 2000:
		var c: Vector2 = t._tartar_pos(t._tartars[0])
		t.scrub(c + Vector2(-20, 0), c + Vector2(20, 0))
		guard += 1
	if guard >= 2000:
		printerr("FAIL scrubbing never cleared tartar"); fails += 1
	var per := int(gs.balance.coin_per_tartar)
	var expected: int = t.total * per + int(gs.balance.finish_bonus)
	if main.today_earned != expected:
		printerr("FAIL today_earned=%d expected=%d" % [main.today_earned, expected]); fails += 1
	if main.animals_today != 1:
		printerr("FAIL animals_today=%d" % main.animals_today); fails += 1
	# 치석에 닿지 않는 곳을 문지르면 아무 일도 없다.
	var earned_before: int = main.today_earned
	t.scrub(Vector2(-500, -500), Vector2(-400, -500))
	if main.today_earned != earned_before:
		printerr("FAIL scrub off-target earned coins"); fails += 1
	# 하루 끝 → 정산
	main._end_day()
	if gs.coins != expected:
		printerr("FAIL coins after settle=%d" % gs.coins); fails += 1
	if not main._settle_panel.visible:
		printerr("FAIL settlement not visible"); fails += 1
	# 업그레이드: 10코인짜리 스케일러 강화
	gs.coins = 1000
	var before_power: int = gs.click_power()
	var cost_before: int = gs.cost("scaler")
	if not gs.buy("scaler"):
		printerr("FAIL buy scaler"); fails += 1
	if gs.click_power() != before_power + 1:
		printerr("FAIL click power"); fails += 1
	if gs.cost("scaler") <= cost_before:
		printerr("FAIL cost did not grow"); fails += 1
	gs.buy("helper")
	if gs.auto_power_per_sec() != 1.0:
		printerr("FAIL helper"); fails += 1
	# 다음 날
	var day_before: int = gs.day
	main._on_next_day()
	if gs.day != day_before + 1 or main.settling:
		printerr("FAIL next day"); fails += 1
	# 동물보건사 자동 치료가 시간이 지나면 치석을 깎는지
	var hp_before: float = t._tartars[0].hp
	await create_timer(1.5).timeout
	if t._tartars.size() == t.total and t._tartars[0].hp >= hp_before:
		printerr("FAIL helper did not damage tartar"); fails += 1
	# 숫자 표시
	TranslationServer.set_locale("ko")
	if gs.format_number(123456) != "12.3만":
		printerr("FAIL format ko: " + gs.format_number(123456)); fails += 1
	# 저장/불러오기
	var coins_now: int = gs.coins
	gs.save_game()
	gs.coins = 0
	gs.load_game()
	if gs.coins != coins_now:
		printerr("FAIL save/load"); fails += 1
	gs.reset_save()
	print("SMOKE TEST: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
