extends SceneTree
## 보스 진료를 사람처럼 문질러 몇 초 걸리는지 잼 (팁이 가장 가까운 치석으로 초당 SPEED px 로 이동, 보스가 나올 즈음 업그레이드)
## 실행: SPEED=400 godot --headless --fixed-fps 60 --path . --script res://tests/_boss_bot.gd
var won := false
var done := false
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var gs = root.get_node("GameState")
	gs.reset_save()
	var lv := {'power': 52, 'range': 25, 'lightning': 10, 'bolt_power': 10, 'bolt_chain': 4, 'helper': 8, 'training': 15, 'focus': 6, 'helper_power': 28, 'helper_range': 10, 'thin': 10, 'research': 6, 'hospital': 3, 'unit': 3}
	for k in lv:
		gs.levels[k] = lv[k]
	var speed := float(OS.get_environment("SPEED")) if OS.get_environment("SPEED") != "" else 400.0
	gs.balance["boss"]["time_sec"] = 2000
	var main = load("res://scenes/clinic.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.cheat._boss_now()
	while main._unlock_layer.visible:
		main._close_unlock()
	main._show_intro()
	var g = main.game
	g.boss_finished.connect(func(w): won = w; done = true)
	main._begin_boss()
	await process_frame
	g._counting = 0.0
	Input.action_press(&"interact")
	var pos: Vector2 = g._tip
	var t := 0.0
	var dt := 1.0 / 60.0
	var last_print := -1
	while not done and t < 1500.0:
		var keys: Array = g._cells[g._side].keys()
		if not keys.is_empty():
			var best: Vector2 = pos
			var bd := INF
			for c in keys:
				var sp: Vector2 = g._screen(Vector2(c * 3) + Vector2(1.5, 1.5), g._side)
				var d := sp.distance_squared_to(pos)
				if d < bd:
					bd = d
					best = sp
			pos = pos.move_toward(best, speed * dt)
		g.bot_tip = pos
		await process_frame
		if int(t) % 20 == 0 and int(t) != last_print:
			last_print = int(t)
			print("t=%d cells=%d/%d side=%d" % [int(t), g._cells[0].size(), g._cells[1].size(), g._side])
		t = 2000.0 - g._time_left
	print("BOSS BOT speed=%d won=%s time=%.1f s" % [speed, won, 2000.0 - g._time_left])
	quit()
