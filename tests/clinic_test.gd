extends SceneTree
## 자동 점검: 진료 → 코인 → 환자 교대 → 동물보건사 → 하루 정산 → 업그레이드 → 다음 날.
## 실행: godot --headless --path . --script res://tests/clinic_test.gd

var fails := 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		printerr("FAIL " + msg)
		fails += 1


func _clear_patient(g) -> void:
	g._counting = 0.0
	for s in 2:
		g._side = s
		var guard := 0
		while not g._cells[s].is_empty() and guard < 5000:
			var c: Vector2i = g._cells[s].keys()[0]
			g._scrape(Vector2(c * 3) + Vector2(1.5, 1.5), 50.0)
			guard += 1
	g._side = 1
	g.collect_all_coins()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs = root.get_node("GameState")
	gs.reset_save()
	var main = load("res://scenes/clinic.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	var g = main.game
	# 진료 준비 카드가 먼저 뜨고, 누르면 시작
	_check(main.card_visible() and not g._running, "intro card first")
	main.press_card()
	await process_frame
	_check(g._running, "day not running")
	_check(not g._cells[0].is_empty(), "no tartar")
	var first: String = g.patient
	# 환자 한 마리 치료
	_clear_patient(g)
	await process_frame
	await process_frame
	_check(g.patients_today == 1, "patients_today=%d" % g.patients_today)
	_check(g.today_species.size() == 1 and g.today_stages.size() == 1 and gs.patients_total == 1 and g.today_tartar > 0.0 and gs.tartar_total >= g.today_tartar, "today log / totals")
	_check(g.today_earned > 0, "no coins earned")
	print("patient 1 (%s): earned %d coins" % [first, g.today_earned])
	# 다음 환자가 올라오는지
	await create_timer(1.6).timeout
	_check(g._running and not g._cells[0].is_empty(), "next patient not started")
	# 잇몸/손상 감점 없음
	var earned: int = g.today_earned
	g._hit_gum(Vector2(10, 10))
	g._damage(Vector2(10, 10))
	_check(g.today_earned == earned, "penalty changed coins")
	# 동물보건사 자동 치료
	gs.levels["helper"] = 4
	var work_before: float = g._removed_work
	gs.levels["focus"] = 6
	await create_timer(3.0).timeout
	_check(g._removed_work > work_before, "helper did not scrape")
	gs.levels["focus"] = 0
	# 스케일러 강화 하나가 힘(+0.25)과 속도(×1.1)를 같이 올림
	gs.levels["power"] = 4
	_check(is_equal_approx(gs.scrape_mult(), 4.0 * pow(1.1, 4)) and is_equal_approx(gs.power(), 2.0), "merged power=%f mult=%f" % [gs.power(), gs.scrape_mult()])
	_check(gs.speed_fx() > 1.1 and is_equal_approx(gs.scrape_speed_at(0), 1.0), "speed fx=%f" % gs.speed_fx())
	_check(not gs.get_upgrade("scaler").has("id") and not gs.get_upgrade("softener").has("id"), "scaler/softener removed")
	gs.levels["power"] = 0
	# 긁는 힘, 범위, 단단함
	_check(is_equal_approx(gs.power(), 1.0) and is_equal_approx(gs.scrape_radius(), 2.0), "base power/radius")
	# 긁는 힘 = 조건: 단단함 이상이면 1, 모자라면 거의 안 깎임, 넘어도 보너스 없음
	_check(is_equal_approx(gs.hardness_eff(1), 1.0) and gs.hardness_eff(2) < 0.1 and gs.max_clean_stage() == 1, "start eff1=%f eff2=%f" % [gs.hardness_eff(1), gs.hardness_eff(2)])
	gs.levels["range"] = 10
	_check(is_equal_approx(gs.scrape_radius(), 5.0), "range up %f" % gs.scrape_radius())
	gs.levels["power"] = 8
	_check(is_equal_approx(gs.hardness_eff(2), 1.0) and is_equal_approx(gs.hardness_eff(1), 1.0) and gs.max_clean_stage() == 2, "power up eff2=%f max=%d" % [gs.hardness_eff(2), gs.max_clean_stage()])
	gs.levels["power"] = 0
	gs.levels["range"] = 0
	# 업그레이드 나무: 앞 단계가 있어야 열림
	_check(gs.is_locked("research") and gs.is_locked("focus") and not gs.is_locked("power"), "tree locks")
	gs.coins = 100000
	_check(not gs.buy("research"), "locked buy")
	gs.coins = 0
	_check(g.helpers.size() == 2, "main chair helpers (max 2 in one mouth)=%d" % g.helpers.size())
	# 비버테일 팁 없음
	g._toggle_tip()
	_check(g.tip_id == "universal", "tip changed to %s" % g.tip_id)
	# 하루 길이: 기본 60초, 진료 시간 연장으로 늘어남, 최대 레벨
	_check(is_equal_approx(gs.day_length(), 15.0), "day_length=%f" % gs.day_length())
	gs.levels["hours"] = 33
	_check(is_equal_approx(gs.day_length(), 180.0), "day_length max=%f" % gs.day_length())
	gs.coins = 999999999
	_check(gs.is_maxed("hours") and not gs.can_buy("hours") and not gs.buy("hours"), "hours max not enforced")
	gs.coins = 0
	gs.levels["hours"] = 0
	# 도구: 스케일러 강화 10레벨마다 저절로 바뀜 (힘 +2.5, 범위 +1.5씩)
	gs.levels["power"] = 20
	_check(gs.tool_tier() == 2 and is_equal_approx(gs.power(), 11.0), "tool tier=%d power=%f" % [gs.tool_tier(), gs.power()])
	_check(gs.next_tool_level(12) == 20 and gs.next_tool_level(50) == -1 and gs.tool_tier_at(49) == 4, "next tool level")
	_check(not gs.get_upgrade("tool").has("id") and not gs.get_upgrade("helper_tool").has("id"), "tool upgrades removed")
	gs.levels["power"] = 0
	gs.levels["helper"] = 2
	gs.levels["training"] = 2
	_check(is_equal_approx(gs.helper_speed(), 0.9), "helper_speed=%f" % gs.helper_speed())
	gs.levels["helper"] = 0
	gs.levels["training"] = 0
	gs.levels["waiting"] = 10
	_check(is_equal_approx(gs.patient_delay(), 0.2), "patient_delay=%f" % gs.patient_delay())
	gs.levels["waiting"] = 0
	gs.levels["insurance"] = 4
	var before_ins: int = g.today_earned
	_clear_patient(g)
	for i in 3:
		await process_frame
	_check(g.today_earned > before_ins and g._popups.any(func(p): return String(p.text).begins_with("보험금")), "insurance not paid")
	gs.levels["insurance"] = 0
	gs.levels["scaler"] = 0
	gs.levels["helper"] = 0
	# 하루 끝 → 정산
	var today: int = g.today_earned
	# F2 로 치트 창 열기 (실제 키 입력으로) → 게임 멈춤 → 치트로 하루 끝
	var key := InputEventKey.new()
	key.keycode = KEY_F2
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await process_frame
	_check(main.cheat.visible and paused, "cheat panel not open/paused")
	var t_paused: float = g._time_left
	await create_timer(0.3).timeout
	_check(is_equal_approx(g._time_left, t_paused), "time moved while cheat open")
	main.cheat._add_coins(1000)
	_check(gs.coins == 1000, "cheat coins")
	gs.coins = 0
	main.cheat._set_level("range", 99)
	_check(gs.level("range") == 25, "cheat level clamp")
	main.cheat._set_level("range", 0)
	# 동물/치석 고르기
	main.cheat._pick_species("husky")
	_check(g.patient == "husky" and g.species == "husky", "cheat species=%s" % g.patient)
	_check(g.mouth_for("senior") == "senior" and g.mouth_for("wolf") == "wolf" and g.mouth_for("dino") == "dino" and g.mouth_for("nope") == "dog", "mouth_for")
	# 해금 단계: 캔 치석 양으로 동물과 치석이 같이 열림, 해금되면 알림
	gs.tartar_run = 0.0
	_check(gs.tier() == 1 and gs.unlocked_animals() == ["puppy", "cat"] and gs.max_stage() == 1, "tier1 puppy+cat")
	main.cheat._next_tier()
	_check(gs.tier() == 2 and gs.unlocked_animals().has("husky") and gs.max_stage() == 2 and main._unlock_layer.visible and g.unlocked_today[-1].contains("허스키"), "tier2 husky + stage2 + popup t=%d st=%d n=%d" % [gs.tier(), gs.max_stage(), g.unlocked_today.size()])
	main._close_unlock()
	main.cheat._next_tier()
	main.cheat._next_tier()
	_check(gs.unlocked_animals().has("wolf") and gs.unlocked_animals().has("panda") and gs.max_stage() == 4, "tier4 wolf panda")
	_check(gs.next_unlock().animals == ["mammoth", "sabertooth"], "next unlock mammoth sabertooth")
	main.cheat._next_tier()
	_check(gs.next_unlock().animals == ["dino"] and gs.max_stage() == 5, "next unlock dino")
	_check(g.mouth_for("sabertooth") == "sabertooth" and g.mouth_for("mammoth") == "mammoth" and g.sprite_for("mammoth") == "mammoth" and g.sprite_for("wolf") == "wolf", "fallback art")
	var keep_lv: int = gs.level("power")
	gs.levels["power"] = 0
	var r0: float = gs.scrape_anim_rate()
	gs.levels["power"] = 50
	var r30: float = gs.scrape_anim_rate()
	gs.levels["power"] = keep_lv
	_check(absf(r0 - 0.6) < 0.01 and absf(r30 - 2.5) < 0.01, "scrape anim rate %.2f %.2f" % [r0, r30])
	gs.tartar_run = 0.0
	main.cheat._pick_species("panda")
	_check(g.species == "panda" and g._level["teeth"] == 9, "panda patient")
	main.cheat._pick_species("husky")
	main.cheat._pick_tartar(4)
	_check(g.patient_stage == 4 and is_equal_approx(g._level["work"], 4.0 * 1.8) and g._level["teeth"] == 7, "cheat tartar stage 4 husky")
	main.cheat._pick_tartar(1)
	_check(g.patient_stage == 1 and g.patient == "husky", "cheat tartar stage 1")
	main.cheat._pick_species("")
	main.cheat._pick_tartar(0)
	_check(g.cheat_species == "" and g.cheat_tartar == 0, "cheat reset")
	main.cheat._end_day()
	_check(not main.cheat.visible and not paused, "cheat not closed")
	await process_frame
	_check(main.settling, "not settling")
	_check(gs.coins == today, "coins after settle %d vs %d" % [gs.coins, today])
	_check(main._layer.visible, "settlement hidden")
	# 오늘 결과 카드 → 업그레이드 화면
	_check(main.card_visible() and not main._map.visible and gs.days_total >= 1, "result card")
	main.press_card()
	_check(not main.card_visible(), "result card closes")
	# 마인드맵: 보이고, 노드 선택 후 상세 창에서 구매
	_check(main._map.visible and main._map._cards.has("power") and main._map._cards.has("unit"), "map shown")
	gs.coins = 50
	main._map.select("power")
	var lv0: int = gs.level("power")
	var buy_btn: Button = null
	for c in main._map._detail_box.get_children():
		if c is Button:
			buy_btn = c
	_check(buy_btn != null and not buy_btn.disabled, "map buy button")
	if buy_btn != null:
		buy_btn.pressed.emit()
	_check(gs.level("power") == lv0 + 1, "map purchase")
	main._map.zoom_at(0.5, Vector2(320, 180))
	_check(main._map.zoom < 0.7, "map zoom out")
	main._map.reset_view()
	gs.levels["power"] = 0
	# 업그레이드 구매
	gs.coins = 1000
	var c0: int = gs.cost("power")
	_check(gs.buy("power"), "buy power")
	_check(gs.cost("power") > c0, "cost did not grow")
	_check(gs.buy("range"), "buy range after power")
	# 다음 날
	main._on_next_day()
	await process_frame
	_check(main.card_visible() and not g._running, "intro before day 2")
	main.press_card()
	await process_frame
	_check(gs.day == 2 and not main.settling and g._running, "next day")
	_check(g.today_earned == 0, "today not reset")
	# 치석·동물 해금 (누적 수익)
	gs.tartar_run = 0.0
	_check(gs.max_stage() == 1 and gs.unlocked_animals().size() == 2, "start unlocks")
	gs.tartar_run = 7000.0
	_check(gs.max_stage() == 3 and gs.unlocked_animals().has("senior") and not gs.unlocked_animals().has("wolf"), "unlocks at 7000")
	gs.levels["power"] = 0
	_check(g.stage_penalty(3) < g.stage_penalty(2), "harder stage slower")
	gs.levels["power"] = 10
	_check(g.stage_penalty(3) > 0.4, "sonic power helps stage 3")
	gs.levels["power"] = 0
	_check(g.patient_mult("cat", 3) > g.patient_mult("puppy", 1), "patient mult")
	# 병원 확장, 치과 유닛: 유닛은 병원 자리까지만
	_check(gs.is_maxed("unit"), "unit needs hospital")
	gs.levels["hospital"] = 1
	_check(not gs.is_maxed("unit") and gs.income_mult() > 1.0, "hospital 1")
	gs.levels["unit"] = 1
	gs.levels["helper"] = 3
	var earned2: int = g.today_earned
	g.units.clear()
	g._update_units(0.0)
	_check(g.units.size() == 1, "one extra unit")
	g.units[0].done = g.units[0].work - 0.000001
	g._update_units(0.1)
	_check(g.today_earned > earned2 and g.units[0].done < 0.01, "unit patient finished and paid")
	# 새로 병원 열기
	gs.run_total = 800000000.0
	gs.coins = 5
	_check(gs.can_prestige() and gs.prestige_reward() >= 5, "prestige ready reward=%d" % gs.prestige_reward())
	main.open_new_clinic()
	_check(gs.golden >= 5 and gs.run_total == 0.0 and gs.level("hospital") == 0 and gs.prestige_count == 1, "prestige reset")
	main._show_office()
	_check(gs.buy_perm("career") and gs.perm_level("career") == 1, "buy perm")
	gs.golden += 20
	_check(gs.buy_perm("handy") and gs.buy_perm("loyal"), "buy handy/loyal")
	gs.reset_run()
	_check(gs.tool_tier() == 1 and gs.helper_count() == 1 and gs.income_mult() > 1.0, "perm start bonuses")
	main.restart_from_scratch()
	await process_frame
	main.press_card()
	await process_frame
	_check(g._running and not main.settling and gs.day == 1, "new clinic day 1")
	# 새 갈래: 치석, 돈, 보건사 장비, 코인 줍기, 화석 발굴기
	gs.levels["power"] = 0
	# 번개: 레벨 0 이면 안 튐, 올리면 1초에 0.5번부터. 위력·연쇄
	_check(gs.bolt_rate() == 0.0, "no bolt at 0")
	gs.levels["lightning"] = 3
	gs.levels["bolt_power"] = 2
	gs.levels["bolt_chain"] = 1
	_check(is_equal_approx(gs.bolt_rate(), 1.0) and is_equal_approx(gs.bolt_seconds(), 0.6 * 2.0) and gs.bolt_chain() == 1, "bolt stats %f %f" % [gs.bolt_rate(), gs.bolt_seconds()])
	var wb: float = g._removed_work
	if not g._cells[g._side].is_empty():
		var bk: Vector2i = g._cells[g._side].keys()[0]
		g._tip = g._screen(Vector2(bk * 3) + Vector2(1.5, 1.5), g._side) + Vector2(10, 0)
	var hits: int = g.fire_bolt()
	_check(hits >= 1 and g._removed_work > wb and g._bolts.size() >= 1, "bolt fired hits=%d" % hits)
	gs.levels["lightning"] = 0
	gs.levels["bolt_power"] = 0
	gs.levels["bolt_chain"] = 0
	# 보석 치석: 생기면 그 칸을 다 깼을 때 코인 보너스
	gs.levels["gem"] = 10
	var tries := 0
	while g._gems[g._side].is_empty() and tries < 40:
		g._place_gems()
		tries += 1
	_check(not g._gems[g._side].is_empty(), "gem placed")
	var gc: Vector2i = g._gems[g._side].keys()[0]
	var pc0: float = g._patient_coins
	var guard := 0
	while not g._gems[g._side].is_empty() and guard < 200:
		var k: Vector2i = g._gems[g._side].keys()[0]
		g._scrape(Vector2(k * 3) + Vector2(1.5, 1.5), 50.0)
		guard += 1
	_check(g._gems[g._side].is_empty() and g._patient_coins > pc0, "gem paid")
	gs.levels["gem"] = 0
	# 치석 단계: 같은 비율, 중증 환자 의뢰로 가장 높은 단계 확률 올라감
	var top_c: float = gs.top_stage_chance()
	gs.levels["referral"] = 5
	_check(is_equal_approx(gs.top_stage_chance(), minf(0.9, 1.0 / maxf(1.0, gs.max_stage()) + 0.3)) and gs.top_stage_chance() >= top_c, "referral %f" % gs.top_stage_chance())
	gs.levels["referral"] = 0
	gs.levels["helper_power"] = 10
	_check(gs.helper_tool_tier() == 1 and gs.helper_power() > gs.power() and gs.helper_radius() > gs.scrape_radius(), "helper tool %f %f %f %f" % [gs.helper_power(), gs.power(), gs.helper_radius(), gs.scrape_radius()])
	gs.levels["helper_power"] = 0
	_check(gs.get_upgrade("insurance").group == "money", "insurance in money")
	g._coin_fx.clear()
	var e0: int = g.today_earned
	g._drop_coins(5, Vector2(100, 100))
	_check(g.today_earned == e0 and g._coin_fx.size() > 0, "coins wait on the floor")
	g.collect_all_coins()
	_check(g.today_earned == e0 + 5, "coins collected")
	gs.levels["auto_collect"] = 8
	_check(gs.auto_collect_delay() >= 0.0, "auto collect")
	gs.levels["auto_collect"] = 0
	gs.levels["power"] = 30
	_check(g.current_tool() == "fossil", "tier 3 = fossil drill")
	gs.levels["power"] = 40
	_check(g.current_tool() == "laser", "tier 4 = laser")
	gs.levels["power"] = 50
	_check(g.current_tool() == "nanobot", "tier 5 = nanobot")
	gs.levels["power"] = 0
	# 해금 창: 캔 치석이 목표를 넘으면 게임이 멈추고 창이 뜸, 확인하면 다시 진행
	gs.tartar_run = 0.0
	g.note_tartar(100.0)
	await process_frame
	await process_frame
	_check(main._unlock_layer.visible and paused, "unlock popup pauses")
	while main._unlock_layer.visible:
		main._close_unlock()
		await process_frame
	_check(not main._unlock_layer.visible and not paused, "unlock popup closes q=%d pause=%s cheat=%s" % [main._unlock_queue.size(), main._pause.visible, main.cheat.visible])
	gs.levels["power"] = 5
	main._last_tool = 0
	gs.levels["power"] = 10
	main._on_purchased("power")
	await process_frame
	await process_frame
	_check(main._unlock_layer.visible and main._last_tool == 1, "tool popup")
	main._close_unlock()
	gs.levels["power"] = 0
	main._last_tool = 0
	gs.tartar_run = 0.0
	# 동물보건사: 의자(입) 하나당 2명, 전체 8명까지. 본 의자에 2명, 나머지는 유닛마다 2명
	gs.reset_run()
	gs.levels["helper"] = 2
	_check(gs.helper_cap() == 2 and gs.is_maxed("helper"), "helper cap 1 chair")
	gs.levels["hospital"] = 3
	gs.levels["unit"] = 3
	gs.levels["helper"] = 5
	_check(gs.helper_cap() == 8 and not gs.is_maxed("helper") and gs.helpers_main() == 2 and gs.helpers_at_unit(0) == 2 and gs.helpers_at_unit(1) == 1 and gs.helpers_at_unit(2) == 0, "helper split")
	_check(gs.cost("helper") > gs.get_upgrade("helper").base_cost, "helper cost rises")
	# 임대 계약: 첫 계약 무료 → 만료일 정산 뒤 연장 카드 → 임대료 내고 연장 / 못 내면 이사
	gs.reset_run()
	_check(gs.lease_no == 1 and gs.rent_due == 0 and gs.lease_days_left() == gs.lease_days(), "lease start")
	gs.day = gs.lease_days()
	_check(gs.is_lease_end(), "lease end day")
	main.settling = false
	main._on_day_finished()
	_check(main.card_visible() and main._card_button.text.contains("임대"), "result → lease button")
	main.press_card()
	_check(main.card_visible() and gs.can_pay_rent(), "lease card (free first)")
	gs.last_day_earned = 1000.0               # 임대료 = 계약하는 날 하루 수입 × 1.5 (두 번째 계약)
	main.press_card()
	_check(gs.lease_no == 2 and gs.rent_due == 1500 and gs.lease_day0 == gs.lease_days() + 1 and main._map.visible, "renew → rent %d" % gs.rent_due)
	gs.day = gs.lease_day0 + gs.lease_days() - 1
	gs.coins = 10
	var pc: int = gs.prestige_count
	main.settling = false
	main._on_day_finished()
	main.press_card()
	_check(main.card_visible() and not gs.can_pay_rent() and main._card_button.text.contains("이사"), "cannot pay → move only")
	main.press_card()
	_check(gs.prestige_count == pc + 1 and gs.lease_no == 1 and gs.day == 1, "evicted → new town")
	main._show_office()
	main.restart_from_scratch()
	await process_frame
	main.press_card()
	await process_frame
	# 엔딩 보스: 6단계 뒤 치석을 더 캐면 출현 → 진료 준비 카드에서 도전 → 다 깨면 엔딩, 시간이 다 되면 다시 개원
	_check(not gs.boss_ready(), "no boss at start")
	main.cheat._boss_now()
	_check(gs.boss_ready() and gs.boss_announced and main._unlock_layer.visible, "boss announced")
	while main._unlock_layer.visible:
		main._close_unlock()
	g._running = false
	main.settling = false
	main._show_intro()
	main._begin_boss()
	await process_frame
	_check(g.patient == "boss" and g.patient_stage == 7 and is_equal_approx(g.day_length, 240.0), "boss day %s %d" % [g.patient, g.patient_stage])
	g._counting = 0.0
	var bc0: int = gs.boss_cleared
	var gold0: int = gs.golden
	var win_reward: int = gs.boss_win_reward()
	_check(gs.stage_hardness(7) >= 20.0 and gs.stage_info(7).get("tier", 0) == 99, "boss tartar hard and never random")
	gs.levels["power"] = 60                  # 보스 치석(단단함 20)을 깰 만큼 강화
	_clear_patient(g)
	for i in 5:
		await process_frame
	_check(main.card_visible() and main._card_button.text.contains("새 마을"), "boss win → ending card")
	main.press_card()
	_check(gs.boss_cleared == bc0 + 1 and gs.golden == gold0 + win_reward and gs.day == 1 and not gs.boss_announced, "boss win reward")
	main._show_office()
	main.restart_from_scratch()
	await process_frame
	main.cheat._boss_now()
	while main._unlock_layer.visible:
		main._close_unlock()
	g._running = false
	main.settling = false
	main._show_intro()
	main._begin_boss()
	await process_frame
	g._counting = 0.0
	var pc2: int = gs.prestige_count
	g._time_left = 0.05
	for i in 8:
		await process_frame
	_check(main.card_visible() and main._card_button.text.contains("다시 개원"), "boss fail card")
	main.press_card()
	_check(gs.prestige_count == pc2 + 1 and gs.boss_cleared == bc0 + 1 and gs.day == 1, "boss fail → reopen")
	main._show_office()
	main.restart_from_scratch()
	await process_frame
	main.press_card()
	await process_frame
	# Esc 일시 정지
	main.toggle_pause()
	_check(paused and main._pause.visible, "pause open")
	main.toggle_pause()
	_check(not paused, "pause closed")
	# 메인 메뉴 장면이 열리는지
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	_check(menu._menu.get_child_count() == 4, "menu buttons")
	menu._show_gallery()
	_check(menu._popup.visible, "gallery popup")
	menu._close_popup()
	menu.queue_free()
	gs.reset_save()
	print("CLINIC TEST: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
