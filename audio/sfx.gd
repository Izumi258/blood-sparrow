extends Node
## 牌桌音效管理：初始化音频总线、维护播放池、环境音压低与静音，
## 并从两帧公开视图的差异推导该播哪些事件音。不参与规则，不读取隐藏信息。

const Synth = preload("res://audio/synth.gd")
const Round = preload("res://rules/round.gd")

const BUSES := ["SFX", "Ambient", "Music"]
const VOICES := 10
const AMBIENT_NORMAL := -12.0
const AMBIENT_DUCKED := -22.0
## 背景音乐直接读取 mp3 字节，不依赖 Godot 导入缓存；版权说明见同目录 README.txt。
const BGM_PATH := "res://assets/audio/bgm/jakki_no_sukutsu.mp3"
const BGM_DB := -9.0
## 立直后的背景音乐（玩家指定：固定沿用旧立直曲，导出与原创模式也优先本地文件）。
const RIICHI_BGM_PATH := "res://assets/audio/bgm/raise_or_fold.mp3"
## 换曲与结算淡出的时长；结算淡出更慢，和牌演出期间音乐渐渐消失。
const MUSIC_FADE := 0.8
const MUSIC_SETTLE_FADE := 2.2
const MUSIC_SILENT_DB := -48.0
const SCORE := ["res://assets/audio/score/felt.ogg","res://assets/audio/score/stake.ogg"]
var original_audio := not OS.has_feature("editor") or "--original-audio" in OS.get_cmdline_user_args()
var riichi_active := false
## 吃碰杠语音包：每位配音者一个目录，按人分组，便于切换。来源与授权见 assets/audio/calls/README.txt。
const CALL_DIR := "res://assets/audio/calls/"
const CALL_PACKS := ["hisa", "kai", "sakurai"]
const CALL_ACTIONS := ["chi", "pon", "kan", "rich", "ron", "tumo"]
const CALL_DEFAULT := "hisa"
const CALL_DB := -2.0
## 语音缺失时回落的合成音；rich 已有独立的点棒声，不再回落。
const CALL_FALLBACK := {"chi": "meld", "pon": "meld", "kan": "kan", "rich": "", "ron": "win", "tumo": "win"}

## UI 点击优先用 CC0 素材（Kenney UI Audio，见 assets/audio/ui/LICENSE.txt），缺失时回落到合成音。
const CC0 := {
	"ui_click": "res://assets/audio/ui/click1.wav",
	"ui_confirm": "res://assets/audio/ui/click5.wav",
	"ui_hover": "res://assets/audio/ui/rollover1.wav",
	"ui_toggle": "res://assets/audio/ui/switch1.wav",
	"item": "res://assets/audio/ui/click2.wav",
}

## 树脂牌声：assets/audio/tile/<键>_<后缀>.wav，由 tools/synth_tile_audio.py 生成。
## 直接读取 WAV，不依赖 Godot 导入缓存；同键多个 take 由 play() 随机取用。
const TILE_DIR := "res://assets/audio/tile/"
const TILE_TAKES := ["a", "b", "c", "d", "e", "f", "g", "h"]
const TILE_KEYS := ["tile_select", "tile_draw", "tile_discard", "tile_sort",
	"meld", "kan", "riichi", "wall"]
## 玩家提供的实录牌声：出牌落桌、摸牌靠手各一条，优先于合成 take。
const TILE_RECORDED := {
	"tile_draw": TILE_DIR + "tile_draw_rec.wav",
	"tile_discard": TILE_DIR + "tile_discard_rec.wav",
}
## 牌声每次播放另加 ±1.5 dB 音量抖动；只围绕原 MIX 浮动，不改平均层次，也不抖动界面等非牌音。
const TILE_VOLUME_JITTER_DB := 1.5

## 键名 → [基础分贝, 随机音高幅度]。牌声带一点随机音高，连续摸打不会机械重复。
## 按试玩反馈整体抬高约 3～4 dB；保留打牌响于摸牌、界面音最轻的层次。
const MIX := {
	"tile_select": [-9.0, 0.03],
	"tile_discard": [-1.0, 0.05],
	"tile_draw": [-6.0, 0.05],
	"tile_sort": [-4.0, 0.03],
	"meld": [-2.0, 0.04],
	"kan": [-1.0, 0.04],
	"riichi": [-1.0, 0.02],
	"win": [-2.0, 0.0],
	"exhaust": [-3.0, 0.0],
	"life_down": [-2.0, 0.0],
	"life_up": [-5.0, 0.0],
	"wall": [-6.0, 0.03],
	"ui_click": [-11.0, 0.0],
	"ui_confirm": [-8.0, 0.0],
	"ui_hover": [-16.0, 0.0],
	"ui_toggle": [-9.0, 0.0],
	"item": [-5.0, 0.0],
	"ambient": [-12.0, 0.0],
}

var streams := {}
var cc0_loaded := {}
## 牌桌专用：key → Array[AudioStreamWAV]（同键多个 take），以及上次用到的下标。
var tile_takes := {}
var last_take := {}
var voices: Array = []
var ambient: AudioStreamPlayer
var music: AudioStreamPlayer
## 当前曲目路径、换曲补间、每首曲目上次播到的秒数、结算淡出标记。
var music_path := ""
var music_tween: Tween
var music_positions := {}
var music_settled := false
## 三维定位音池，由三维版牌桌注入；为空时所有声音走二维播放池。
var spatial: Node = null
var call_streams := {}
var call_voice := CALL_DEFAULT
var last_call := ""
var next_voice := 0
var muted := false
var ducked := false
var last_key := ""
var last_db := 0.0
var last_pitch := 1.0
## 最近一次请求的座位；-1 表示不定位（界面音）。
var last_seat := -1


func _ready() -> void:
	_setup_buses()
	_build()
	# 配乐与角色语音独立；是否提供配音由实际存在的文件决定。
	_build_calls()
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		player.name = "Voice%d" % i
		add_child(player)
		voices.append(player)


static func apply_mix(music: float, effects: float) -> void:
	for bus in BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0:
			var level := music if bus == "Music" else effects
			AudioServer.set_bus_volume_db(index,linear_to_db(clampf(level,0.0001,1.0)))


func _setup_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, &"Master")


func _build() -> void:
	streams = Synth.library()
	_load_tile_takes()
	streams["ui_click"] = Synth.ui_click(1800.0, 101)
	for key in CC0:
		var path: String = CC0[key]
		var res: AudioStream = null
		if ResourceLoader.exists(path):
			var imported = load(path)
			if imported is AudioStream:
				res = imported
		if res == null:
			res = Synth.load_wav(path)
		if res != null:
			streams[key] = res
			cc0_loaded[key] = true
	# 道具音没有现成素材时用短促金属声代替。
	if not cc0_loaded.has("item"):
		streams["item"] = Synth.ui_click(1200.0, 103)


## 优先按路径加载预生成的树脂牌 take；实录牌声优先于合成 take；
## 某个键全部不可用时保留 Synth.library() 的合成音。
func _load_tile_takes() -> void:
	var recordings := 0
	for key in TILE_KEYS:
		var takes: Array = []
		var recorded: String = TILE_RECORDED.get(key, "")
		if recorded != "":
			var take: AudioStreamWAV = Synth.load_wav(recorded)
			if take != null and not take.data.is_empty():
				takes.append(take)
				recordings += 1
		if takes.is_empty():
			for suffix in TILE_TAKES:
				var stream: AudioStreamWAV = Synth.load_wav(TILE_DIR + key + "_" + suffix + ".wav")
				if stream != null and not stream.data.is_empty():
					takes.append(stream)
		if not takes.is_empty():
			tile_takes[key] = takes
			streams[key] = takes[0]
	print("[audio] tile_keys=%d recordings=%d" % [tile_takes.size(), recordings])


## 按配音者分组载入吃碰杠语音；缺文件时该人该动作回落到合成牌声。
func _build_calls() -> void:
	var loaded := 0
	for pack_name in CALL_PACKS:
		var pack := {}
		for action in CALL_ACTIONS:
			var path: String = CALL_DIR + pack_name + "/" + pack_name + "_" + action + ".mp3"
			if not FileAccess.file_exists(path):
				continue
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes.is_empty():
				continue
			var stream := AudioStreamMP3.new()
			stream.data = bytes
			if stream.get_length() <= 0:
				continue
			pack[action] = stream
			loaded += 1
		if not pack.is_empty():
			call_streams[pack_name] = pack
	if not call_streams.is_empty() and not call_streams.has(call_voice):
		call_voice = call_streams.keys().front()
	print("[audio] calls=",loaded)


## 同键多个 take 时随机取一条；有多个 take 时避免连续两次完全相同的牌声。
func _pick_tile_stream(key: String) -> AudioStream:
	var takes: Array = tile_takes.get(key, [])
	if takes.is_empty():
		return streams[key]
	var index := randi() % takes.size()
	if takes.size() > 1 and index == int(last_take.get(key, -1)):
		index = (index + 1) % takes.size()
	last_take[key] = index
	return takes[index]


func play(key: String, db_offset := 0.0, pitch := 1.0, seat := -1) -> void:
	if muted or not streams.has(key):
		return
	var mix: Array = MIX.get(key, [0.0, 0.0])
	var jitter: float = mix[1]
	last_key = key
	last_db = float(mix[0]) + db_offset
	if key in TILE_KEYS:
		last_db += randf_range(-TILE_VOLUME_JITTER_DB, TILE_VOLUME_JITTER_DB)
	last_pitch = clampf(pitch * (1.0 + randf_range(-jitter, jitter)), 0.5, 2.0)
	var stream := _pick_tile_stream(key)
	if seat >= 0:
		last_seat = seat
		# 三维版按座位发声；没有定位池（二维牌桌）时仍用二维播放池。
		if spatial != null and spatial.play_stream(stream, last_db, last_pitch, seat):
			return
	if voices.is_empty():
		return
	var player: AudioStreamPlayer = voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	player.stream = stream
	player.volume_db = last_db
	player.pitch_scale = last_pitch
	player.play()


## 播放吃/碰/杠/立直/荣和/自摸语音；当前语音包缺少该动作时回落到合成牌声。
func play_call(action: String, db_offset := 0.0, seat := -1) -> void:
	if muted:
		return
	var pack: Dictionary = call_streams.get(call_voice, {})
	var stream = pack.get(action)
	if stream == null:
		var fallback: String = CALL_FALLBACK.get(action, "")
		if fallback != "":
			play(fallback, db_offset, 1.0, seat)
		return
	last_call = action
	if seat >= 0:
		last_seat = seat
		if spatial != null and spatial.play_stream(stream, CALL_DB + db_offset, 1.0, seat):
			return
	if voices.is_empty():
		return
	var player: AudioStreamPlayer = voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	player.stream = stream
	player.volume_db = CALL_DB + db_offset
	player.pitch_scale = 1.0
	player.play()


## 切换吃碰杠语音包；只在已有可用素材时成功，便于以后接设置界面。
func set_call_voice(pack_name: String) -> bool:
	var pack = call_streams.get(pack_name)
	if pack == null or pack.is_empty():
		return false
	call_voice = pack_name
	return true


func has_call_voice() -> bool:
	for pack in call_streams.values():
		if not pack.is_empty():
			return true
	return false


func cycle_call_voice() -> String:
	var index := CALL_PACKS.find(call_voice)
	for step in CALL_PACKS.size():
		var next: String = CALL_PACKS[(index + 1 + step) % CALL_PACKS.size()]
		if set_call_voice(next):
			return next
	return call_voice


func ambient_on() -> void:
	if ambient != null or not streams.has("ambient"):
		return
	ambient = AudioStreamPlayer.new()
	ambient.name = "Ambient"
	ambient.bus = &"Ambient"
	ambient.stream = streams["ambient"]
	ambient.volume_db = AMBIENT_DUCKED if ducked else AMBIENT_NORMAL
	add_child(ambient)
	ambient.play()


func set_ducked(state: bool) -> void:
	if ducked == state:
		return
	ducked = state
	if ambient != null:
		ambient.volume_db = AMBIENT_DUCKED if state else AMBIENT_NORMAL


## 背景音乐整场播放，不随小局重开；音量与静音跟随 Music 总线。
func music_on() -> void:
	if music != null:
		return
	var stream := _bgm_stream(BGM_PATH)
	if stream == null:
		return
	music = AudioStreamPlayer.new()
	music.name = "Music"
	music.bus = &"Music"
	music.stream = stream
	music.volume_db = BGM_DB
	music_path = BGM_PATH
	add_child(music)
	music.play()


func _bgm_stream(path: String) -> AudioStream:
	# 立直曲固定用玩家指定的旧曲目：导出包与原创模式也优先本地文件，缺失才回落原创曲。
	if (path == RIICHI_BGM_PATH or not original_audio) and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var local := AudioStreamMP3.new()
			local.data = bytes
			local.loop = true
			return local
	# 导出包内用已导入的资源，免导入试玩副本直接解码 Ogg。
	var score_path: String = SCORE[int(path == RIICHI_BGM_PATH)]
	var stream: AudioStreamOggVorbis
	if ResourceLoader.exists(score_path):
		stream = load(score_path) as AudioStreamOggVorbis
	if stream == null and FileAccess.file_exists(score_path):
		stream = AudioStreamOggVorbis.load_from_file(score_path)
	if stream != null:
		stream.loop = true
	return stream


## 记住当前曲目播到的位置：同一首再次上场时接着放，不从头开始。
func _remember_music() -> void:
	if music != null and music.playing and music_path != "":
		music_positions[music_path] = music.get_playback_position()


func _stop_music_tween() -> void:
	if music_tween != null and music_tween.is_valid():
		music_tween.kill()
	music_tween = null


## 换曲：正在播时先淡出再换流淡入，已停时直接淡入，不出现硬切。
func _play_music(path: String) -> bool:
	if music == null:
		return false
	var stream := _bgm_stream(path)
	if stream == null:
		return false
	_remember_music()
	_stop_music_tween()
	var from: float = music_positions.get(path, 0.0)
	if not music.playing:
		music.stream = stream
		music_path = path
		music.volume_db = MUSIC_SILENT_DB
		music.play(maxf(from, 0.0))
		music_tween = create_tween()
		music_tween.tween_property(music, "volume_db", BGM_DB, MUSIC_FADE)
		return true
	music_tween = create_tween()
	music_tween.tween_property(music, "volume_db", MUSIC_SILENT_DB, MUSIC_FADE)
	music_tween.tween_callback(_swap_music.bind(stream, path, from))
	music_tween.tween_property(music, "volume_db", BGM_DB, MUSIC_FADE)
	return true


func _swap_music(stream: AudioStream, path: String, from: float) -> void:
	if music == null:
		return
	music.stream = stream
	music_path = path
	music.volume_db = MUSIC_SILENT_DB
	music.play(maxf(from, 0.0))


## 立直后切换为立直曲；下一小局 open_round 时恢复默认曲目。
func riichi_music() -> void:
	if riichi_active or music == null:
		return
	if _play_music(RIICHI_BGM_PATH):
		riichi_active = true


## 和牌结算：背景音乐渐渐消失并停住，下一小局开局再接着播。
func settle_music() -> void:
	if music == null or music_settled or not music.playing:
		return
	music_settled = true
	_remember_music()
	_stop_music_tween()
	music_tween = create_tween()
	music_tween.tween_property(music, "volume_db", MUSIC_SILENT_DB, MUSIC_SETTLE_FADE)
	music_tween.tween_callback(_halt_music)


func _halt_music() -> void:
	if music != null:
		music.stop()


## 下一小局开局：回到常规曲目并淡入；结算淡出过的曲目从原进度接着播。
func restore_music() -> void:
	if music == null:
		return
	var resting := music_settled
	music_settled = false
	riichi_active = false
	if not resting and music_path == BGM_PATH and music.playing:
		return
	_play_music(BGM_PATH)


func set_muted(state: bool) -> void:
	muted = state
	for bus_name in BUSES:
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0:
			AudioServer.set_bus_mute(index, state)


func toggle_muted() -> bool:
	set_muted(not muted)
	return muted


## 比较前后两帧 view(0)，返回需要播放的事件音，按发生顺序排列。
static func cues(before: Dictionary, after: Dictionary) -> Array:
	var out: Array = []
	if before.is_empty() or after.is_empty():
		return out
	for seat in 2:
		if after.rivers[seat].size() > before.rivers[seat].size():
			out.append({"key": "tile_discard", "seat": seat})
		if _meld_tiles(after.melds[seat]) > _meld_tiles(before.melds[seat]):
			var kan: bool = _kan_count(after.melds[seat]) > _kan_count(before.melds[seat])
			var call := "kan" if kan else _new_meld_action(before.melds[seat], after.melds[seat])
			out.append({"key": "kan" if kan else "meld", "seat": seat, "call": call})
	if int(after.remaining) < int(before.remaining):
		out.append({"key": "tile_draw", "seat": int(after.actor)})
	if before.result.is_empty() and not after.result.is_empty():
		var action := String(after.result.get("action", "ron"))
		out.append({"key": "win", "seat": int(after.result.winner), "call": "tumo" if action == "tsumo" else "ron"})
	for seat in 2:
		if after.riichi[seat] and not before.riichi[seat]:
			out.append({"key": "riichi", "seat": seat, "call": "rich"})
		var old_life: int = int(before.life[seat])
		var new_life: int = int(after.life[seat])
		if new_life < old_life:
			out.append({"key": "life_down", "seat": seat})
		elif new_life > old_life:
			out.append({"key": "life_up", "seat": seat})
	if int(before.phase) != Round.Phase.END and int(after.phase) == Round.Phase.END and after.result.is_empty():
		out.append({"key": "exhaust"})
	return out


static func _meld_tiles(groups: Array) -> int:
	var total := 0
	for group in groups:
		total += group.tiles.size()
	return total


static func _kan_count(groups: Array) -> int:
	var total := 0
	for group in groups:
		if String(group.get("action", "")) in ["kan", "ankan", "kakan"]:
			total += 1
	return total


## 新增副露的动作：chi / pon；用于选择同一位配音者的吃碰语音。
static func _new_meld_action(before_groups: Array, after_groups: Array) -> String:
	if after_groups.size() > before_groups.size():
		return String(after_groups.back().get("action", "pon"))
	return "pon"
