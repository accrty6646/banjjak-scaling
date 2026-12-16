extends Node
## 효과음 재생기 (Autoload: Sfx).  사용 예)  Sfx.play("done")
## 소리 파일은 tools/build_sfx.py 로 만든 assets/audio/sfx_*.wav 입니다.

const MASTER_DB := -3.0   # 전체 효과음 볼륨 (낮추려면 더 작은 음수로)
const POOL_SIZE := 16     # 동시에 겹쳐 재생할 수 있는 소리 수 (인크리멘탈판: 타격음·코인 소리가 많아 6 → 16)
const SOUNDS := {
	"done": "res://assets/audio/sfx_done.wav",
	"place": "res://assets/audio/sfx_place.wav",
	"menu_move": "res://assets/audio/sfx_menu_move.wav",
	"menu_select": "res://assets/audio/sfx_menu_select.wav",
	"scaling": "res://assets/audio/sfx_scaling.wav",
	"scrape": "res://assets/audio/sfx_scrape.wav",     # 반짝 스케일링: 수동 스케일러 긁는 소리
	"scrape_1": "res://assets/audio/sfx_scrape_rec1.wav",   # 녹음에서 자른 6구간 (무작위로 씀)
	"scrape_2": "res://assets/audio/sfx_scrape_rec2.wav",
	"scrape_3": "res://assets/audio/sfx_scrape_rec3.wav",
	"scrape_4": "res://assets/audio/sfx_scrape_rec4.wav",
	"scrape_5": "res://assets/audio/sfx_scrape_rec5.wav",
	"scrape_6": "res://assets/audio/sfx_scrape_rec6.wav",
	"hit_ultra_1": "res://assets/audio/hit_ultra_1.wav",    # 초음파 타격 '톡'
	"hit_ultra_2": "res://assets/audio/hit_ultra_2.wav",
	"hit_ultra_3": "res://assets/audio/hit_ultra_3.wav",
	"hit_laser_1": "res://assets/audio/hit_laser_1.wav",    # 레이저 타격 '퐁'
	"hit_laser_2": "res://assets/audio/hit_laser_2.wav",
	"hit_laser_3": "res://assets/audio/hit_laser_3.wav",
	"hit_nano_1": "res://assets/audio/hit_nano_1.wav",      # 나노봇 '사각사각' (tools/make_nanobot_sounds.py)
	"hit_nano_2": "res://assets/audio/hit_nano_2.wav",
	"hit_nano_3": "res://assets/audio/hit_nano_3.wav",
	"zap_1": "res://assets/audio/zap_1.wav",              # 번개 스케일러 '지직' (tools/make_zap_sounds.py)
	"zap_2": "res://assets/audio/zap_2.wav",
	"zap_3": "res://assets/audio/zap_3.wav",
	"cpr_hit": "res://assets/audio/sfx_cpr_hit.wav",
	"cpr_miss": "res://assets/audio/sfx_cpr_miss.wav",
	"cpr_fail": "res://assets/audio/sfx_cpr_fail.wav",
}

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _started := {}                     # player -> 재생 시작 시각 (빈 자리가 없을 때 가장 오래된 소리를 끊음)


func _ready() -> void:
	for sound_name in SOUNDS:
		var path: String = SOUNDS[sound_name]
		if ResourceLoader.exists(path):
			_streams[sound_name] = load(path)
		else:
			push_warning("효과음 파일이 없습니다: " + path)
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


func play(sound_name: String, volume_db := 0.0) -> void:
	if not _streams.has(sound_name):
		return
	var player := _find_free_player()
	player.stream = _streams[sound_name]
	player.volume_db = MASTER_DB + volume_db
	player.play()
	_started[player] = Time.get_ticks_msec()


func _find_free_player() -> AudioStreamPlayer:
	var oldest := _players[0]
	for player in _players:
		if not player.playing:
			return player
		if int(_started.get(player, 0)) < int(_started.get(oldest, 0)):
			oldest = player
	return oldest
