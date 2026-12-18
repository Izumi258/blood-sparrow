extends Node3D
## 三维定位音池：吃碰杠、和牌与摸打按座位发声，界面音仍走 Sfx 的二维播放池。
## 座椅锚点取双方嘴部高度，我方在近端手牌后、对手在远端牌背外，靠距离衰减区分方向感。

const VOICES := 8
const SEATS := [Vector3(0,0.24,0.30), Vector3(0,0.24,-0.30)]
## 参考距离。试玩反馈对手声音太小：0.45 米时对岸衰减约 6 dB，
## 提高到 0.9 米后对手约 0.93 米、只轻 0.3 dB，双方语音响度基本一致。
const UNIT := 0.9
const MAX_DISTANCE := 4.0
var players: Array = []
var next := 0
var last_player: AudioStreamPlayer3D
var last_seat := -1


func mount(_desk) -> void:
	for i in VOICES:
		var player := AudioStreamPlayer3D.new()
		player.name = "Voice3D%d" % i
		player.bus = &"SFX"
		player.unit_size = UNIT
		player.max_distance = MAX_DISTANCE
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(player)
		players.append(player)


func seat_position(seat: int) -> Vector3:
	if seat < 0 or seat >= SEATS.size():
		return global_position
	return to_global(SEATS[seat])


## Sfx 的定位入口；座位无效或池未建好时返回 false，由调用方回落到二维播放池。
func play_stream(stream: AudioStream, db: float, pitch: float, seat: int) -> bool:
	if players.is_empty() or seat < 0 or seat >= SEATS.size() or stream == null:
		return false
	var player: AudioStreamPlayer3D = players[next]
	next = (next+1) % players.size()
	last_player = player
	last_seat = seat
	player.stream = stream
	player.volume_db = db
	player.pitch_scale = pitch
	player.global_position = seat_position(seat)
	player.play()
	return true


func stop_all() -> void:
	for player in players:
		player.stop()
