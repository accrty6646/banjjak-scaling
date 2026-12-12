extends SceneTree
## 자동 점검: 가져온 본편 스케일링 미니게임이 이 프로젝트에서 그대로 도는지 확인한다.
## 강아지/고양이 입을 불러 한 판을 차리고, 왼쪽 면 치석을 모두 깎아 본다.
## 실행: godot --headless --path . --script res://tests/original_scaling_test.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var fails := 0
	for sp in ["dog", "cat"]:
		var g = load("res://scripts/original/scaling_minigame.gd").new()
		g.species = sp
		root.add_child(g)
		await process_frame
		g.visible = true
		g._load_mouth()
		g.level_id = "medium"
		g._setup_round()
		g._counting = 0.0
		var start: int = g._cells[0].size()
		if start == 0:
			printerr("FAIL %s: no tartar generated" % sp); fails += 1
		var guard := 0
		while not g._cells[0].is_empty() and guard < 5000:
			var c: Vector2i = g._cells[0].keys()[0]
			g._scrape(Vector2(c * 3) + Vector2(1.5, 1.5), 0.5)
			guard += 1
		if not g._cells[0].is_empty():
			printerr("FAIL %s: tartar left %d" % [sp, g._cells[0].size()]); fails += 1
		for i in 30:
			await process_frame
		print("%s: tartar cells %d cleared, teeth done %d, score %d" % [sp, start, g._teeth_done, g.total_score()])
		g.queue_free()
		await process_frame
	print("ORIGINAL SCALING TEST: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
