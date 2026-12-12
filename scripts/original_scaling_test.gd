extends Node
## 본편 스케일링 미니게임을 그대로 띄워 보는 확인용 씬.
## 난이도 선택 → 한 판 → 결과. "그만하기"를 고르면 다시 처음부터 (강아지 ↔ 고양이 번갈아).

var _species := "dog"


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("1f2233"))
	_loop()


func _loop() -> void:
	while true:
		var game := ScalingMinigame.new()
		game.species = _species
		add_child(game)
		await game.play()
		game.queue_free()
		_species = "cat" if _species == "dog" else "dog"
		await get_tree().process_frame
