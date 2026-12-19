extends SceneTree

const Sfx = preload("res://audio/sfx.gd")
const Synth = preload("res://audio/synth.gd")
const Round = preload("res://rules/round.gd")
const Playtest = preload("res://rules/playtest.gd")
var failures := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func fake(state := {}) -> Dictionary:
	var view := {
		"rivers": [[], []], "melds": [[], []], "remaining": 36, "actor": 0,
		"result": {}, "riichi": [false, false], "life": [12, 12],
		"phase": Round.Phase.SELECT,
	}
	view.merge(state, true)
	return view


func keys(before: Dictionary, after: Dictionary) -> Array:
	return Sfx.cues(before, after).map(func(cue): return cue.key)


func silence(sfx) -> void:
	for player in sfx.voices:
		player.stop()
	if sfx.ambient != null:
		sfx.ambient.stop()
	if sfx.music != null:
		sfx.music.stop()


func run() -> void:
	_test_synth()
	await _test_sfx()
	_test_cues()
	await _test_table()
	await _test_voice_button()
	print("Audio failures: ", failures)
	if failures:
		quit(failures)
	else:
		root.close_requested.emit()


func _test_synth() -> void:
	var lib: Dictionary = Synth.library()
	var names := ["tile_select", "tile_discard", "tile_draw", "tile_sort", "meld", "kan", "riichi",
		"win", "exhaust", "life_down", "life_up", "wall", "ambient"]
	for key in names:
		check(lib.has(key), "合成音效缺失：" + key)
		var stream = lib.get(key)
		check(stream is AudioStreamWAV, "%s 应为 AudioStreamWAV" % key)
		if stream is AudioStreamWAV:
			check(stream.data.size() > 400, "%s 数据非空" % key)
			check(stream.get_length() > 0.03, "%s 有可听时长" % key)
			check(stream.mix_rate in [Synth.RATE, Synth.AMBIENT_RATE], "%s 采样率" % key)
	check(lib["ambient"].loop_mode == AudioStreamWAV.LOOP_FORWARD, "环境音循环")
	check(lib["ambient"].get_length() > 7.0, "环境音约 8 秒")
	check(lib["tile_discard"].get_length() > lib["tile_draw"].get_length(), "打牌尾音长于摸牌")
	check(lib["tile_draw"].data != lib["tile_discard"].data, "摸牌与打牌音色不同")
	check(lib["tile_sort"].get_length() >= 0.8, "理牌回退音达到牌声规范时长")
	# 固定种子：两次合成结果逐字节一致，便于回归。
	var again: Dictionary = Synth.library()
	check(again["tile_discard"].data == lib["tile_discard"].data, "合成牌声可复现")
	check(again["tile_sort"].data == lib["tile_sort"].data, "理牌回退音可复现")
	check(again["ambient"].data == lib["ambient"].data, "环境音可复现")


## 预生成的树脂牌 WAV 优先于合成回退加载；实录牌声单条生效，其余键 8 条 take 满足格式和时长规范。
func _test_tile_takes(sfx) -> void:
	check(sfx.tile_takes.size() == Sfx.TILE_KEYS.size(), "八个牌声键均加载了预生成 take")
	var length_limits := {
		"tile_draw": [0.08, 0.30],
		"tile_discard": [0.06, 0.20],
		"tile_sort": [0.8, 1.2],
		"wall": [1.5, 2.0],
	}
	for key in Sfx.TILE_KEYS:
		var takes: Array = sfx.tile_takes.get(key, [])
		var recorded: String = Sfx.TILE_RECORDED.get(key, "")
		check(takes.size() == (1 if recorded != "" else Sfx.TILE_TAKES.size()),
			"%s 有 %d 条 take" % [key, 1 if recorded != "" else Sfx.TILE_TAKES.size()])
		if not takes.is_empty():
			check(sfx.streams.get(key) == takes[0], "%s 优先加载预生成素材" % key)
		for take in takes:
			var stream: AudioStreamWAV = take
			check(stream != null, "%s take 可解码" % key)
			if stream == null:
				continue
			check(stream.format == AudioStreamWAV.FORMAT_16_BITS, "%s take 为 16-bit" % key)
			check(not stream.stereo, "%s take 为单声道" % key)
			check(stream.mix_rate == Synth.RATE, "%s take 为 44.1 kHz" % key)
			check(stream.data.size() > 400, "%s take 数据非空" % key)
			if length_limits.has(key):
				check(stream.get_length() >= length_limits[key][0] and stream.get_length() <= length_limits[key][1],
					"%s take 时长在规范范围内" % key)
	check(Sfx.MIX.has("tile_sort"), "理牌有独立混音项")
	if Sfx.MIX.has("tile_sort"):
		check(Sfx.MIX["tile_sort"][0] > Sfx.MIX["tile_draw"][0] and Sfx.MIX["tile_sort"][0] < Sfx.MIX["tile_discard"][0],
			"理牌音量介于摸牌与打牌之间")
	# 多条 take 的键随机取用，连续两次不会抽到同一条；实录牌声只有一条，固定复用。
	var pool := "tile_sort"
	sfx.play(pool)
	var previous := int(sfx.last_take.get(pool, -1))
	check(previous >= 0 and previous < Sfx.TILE_TAKES.size(), "多条 take 的键从 take 池取用")
	for i in 48:
		sfx.play(pool)
		var picked := int(sfx.last_take.get(pool, -1))
		check(picked >= 0 and picked < Sfx.TILE_TAKES.size(), "take 下标有效")
		check(picked != previous, "同一键不连续使用同一 take")
		previous = picked
	sfx.play("tile_draw")
	check(sfx.tile_takes["tile_draw"].size() == 1 and int(sfx.last_take.get("tile_draw", -1)) == 0,
		"实录摸牌单条复用")


## 每类牌声的实际播放参数都要有 ±1.5 dB 音量抖动与既有音高抖动；界面等非牌音保持确定值。
func _test_tile_randomization(sfx) -> void:
	seed(20261218)
	for key in Sfx.TILE_KEYS:
		var base_db: float = float(Sfx.MIX[key][0])
		var pitch_jitter: float = float(Sfx.MIX[key][1])
		var min_offset := INF
		var max_offset := -INF
		var min_pitch := INF
		var max_pitch := -INF
		var distinct_offsets := {}
		for i in 240:
			sfx.play(key)
			var offset: float = sfx.last_db - base_db
			min_offset = minf(min_offset, offset)
			max_offset = maxf(max_offset, offset)
			min_pitch = minf(min_pitch, sfx.last_pitch)
			max_pitch = maxf(max_pitch, sfx.last_pitch)
			distinct_offsets[snappedf(offset, 0.0001)] = true
			check(absf(offset) <= Sfx.TILE_VOLUME_JITTER_DB + 0.0001,
				"%s 音量围绕基础值浮动且不超过 ±1.5 dB" % key)
			check(absf(sfx.last_pitch - 1.0) <= pitch_jitter + 0.0001,
				"%s 音高浮动不超过原幅度" % key)
			var player: AudioStreamPlayer = sfx.voices[(sfx.next_voice + sfx.voices.size() - 1) % sfx.voices.size()]
			check(is_equal_approx(player.volume_db, sfx.last_db)
				and is_equal_approx(player.pitch_scale, sfx.last_pitch),
				"%s 实际播放器使用抖动后的音量与音高" % key)
		check(min_offset < -0.75 and max_offset > 0.75 and max_offset - min_offset > 1.0,
			"%s 音量在基础值两侧都有足够随机范围" % key)
		check(distinct_offsets.size() >= 20, "%s 连续播放的音量不恒定" % key)
		check(max_pitch - min_pitch > pitch_jitter, "%s 连续播放的音高不恒定" % key)
	for key in ["win", "exhaust", "ui_click"]:
		sfx.play(key)
		check(is_equal_approx(sfx.last_db, float(Sfx.MIX[key][0]))
			and is_equal_approx(sfx.last_pitch, 1.0),
			"%s 等非牌音不加入随机音量" % key)


func _test_sfx() -> void:
	var sfx = Sfx.new()
	root.add_child(sfx)
	for bus_name in Sfx.BUSES:
		var index := AudioServer.get_bus_index(bus_name)
		check(index >= 0, "总线存在：" + bus_name)
		if index >= 0:
			check(String(AudioServer.get_bus_send(index)) == "Master", bus_name + " 送往 Master")
	check(sfx.voices.size() == Sfx.VOICES, "播放池数量")
	check(sfx.streams.has("ui_click") and sfx.streams["ui_click"] is AudioStream, "UI 点击音可用")
	check(sfx.cc0_loaded.get("ui_click", false), "UI 点击音来自 CC0 素材")
	check(sfx.streams["ui_click"].get_length() > 0.03, "CC0 点击音时长")
	# 试玩反馈整体音量偏小：锁住抬高后的下限，避免被无意调回。
	check(Sfx.CALL_DB >= -4.0, "语音基础音量不低于 -4 dB")
	check(Sfx.BGM_DB >= -10.0, "背景音乐基础音量不低于 -10 dB")
	check(Sfx.MIX["tile_draw"][0] >= -8.0, "摸牌基础音量不低于 -8 dB")
	check(Sfx.MIX["tile_discard"][0] > Sfx.MIX["tile_draw"][0], "打牌仍比摸牌响")
	_test_tile_takes(sfx)
	_test_tile_randomization(sfx)
	for i in 40:
		sfx.play("tile_discard")
	check(sfx.voices.size() == Sfx.VOICES, "播放池循环复用")
	check(sfx.last_key == "tile_discard", "记录最后播放的音效")
	var silent: AudioStreamPlayer = sfx.voices[sfx.next_voice]
	silent.stop()
	sfx.set_muted(true)
	sfx.play("tile_discard")
	check(not silent.playing, "静音时不启动播放")
	sfx.set_muted(false)
	sfx.ambient_on()
	check(sfx.ambient != null and sfx.ambient.playing, "环境音开始播放")
	var normal: float = sfx.ambient.volume_db
	sfx.set_ducked(true)
	check(sfx.ambient.volume_db < normal, "立直时压低环境声")
	sfx.set_ducked(false)
	check(is_equal_approx(sfx.ambient.volume_db, normal), "取消压低后恢复音量")
	check(FileAccess.file_exists(Sfx.BGM_PATH), "BGM 文件在库内")
	sfx.music_on()
	check(sfx.music != null and sfx.music.playing, "背景音乐开始播放")
	check(sfx.music.stream is AudioStreamMP3 and sfx.music.stream.loop, "背景音乐循环")
	check(sfx.music.stream.get_length() > 180.0, "背景音乐可解码（约 3.5 分钟）")
	check(sfx.music.bus == &"Music", "背景音乐走 Music 总线")
	check(sfx.call_streams.size() == Sfx.CALL_PACKS.size(), "吃碰杠语音包数量")
	for pack_name in Sfx.CALL_PACKS:
		var pack: Dictionary = sfx.call_streams.get(pack_name, {})
		for action in Sfx.CALL_ACTIONS:
			var stream = pack.get(action)
			check(stream is AudioStream and stream.get_length() > 0.2, "%s_%s 语音可解码" % [pack_name, action])
	check(sfx.call_voice == Sfx.CALL_DEFAULT, "默认吃碰杠语音包")
	sfx.play_call("pon")
	check(sfx.last_call == "pon", "播放碰语音")
	sfx.play_call("rich")
	check(sfx.last_call == "rich", "播放立直语音")
	var kept_voice: String = sfx.call_voice
	sfx.call_voice = "missing"
	sfx.last_key = ""
	sfx.play_call("ron")
	check(sfx.last_key == "win", "语音缺失时回落到和牌声")
	sfx.call_voice = kept_voice
	var first_voice: String = sfx.call_voice
	var next_voice: String = sfx.cycle_call_voice()
	check(next_voice != first_voice and sfx.call_voice == next_voice, "可切换吃碰杠语音包")
	check(not sfx.set_call_voice("nope"), "拒绝不存在的语音包")
	check(sfx.set_call_voice(first_voice), "切回原语音包")
	silence(sfx)
	sfx.queue_free()
	await process_frame

func _test_cues() -> void:
	check(keys(fake(), fake()) == [], "无变化不发声")
	check(keys(fake(), fake({"rivers": [[3], []], "last_discard": 3})) == ["tile_discard"], "舍牌声")
	check(keys(fake(), fake({"remaining": 35})) == ["tile_draw"], "摸牌声")
	var chi_cues := Sfx.cues(fake(), fake({"melds": [[], [{"action": &"chi", "tiles": [1, 2, 3]}]]}))
	check(chi_cues.size() == 1 and chi_cues[0].get("call") == "chi", "吃的事件带吃语音")
	var pon_cues := Sfx.cues(fake(), fake({"melds": [[], [{"action": &"pon", "tiles": [1, 2, 3]}]]}))
	check(pon_cues.size() == 1 and pon_cues[0].get("call") == "pon", "碰的事件带碰语音")
	var kan_cues := Sfx.cues(fake(), fake({"melds": [[], [{"action": &"kan", "tiles": [4, 5, 6, 7]}]]}))
	check(kan_cues.size() == 1 and kan_cues[0].get("call") == "kan", "杠的事件带杠语音")
	var kakan_before := fake({"melds": [[], [{"action": &"pon", "tiles": [1, 2, 3]}]]})
	var kakan_after := fake({"melds": [[], [{"action": &"kakan", "tiles": [1, 2, 3, 4]}]]})
	check(keys(kakan_before, kakan_after) == ["kan"], "加杠升级为杠声")
	check(keys(fake(), fake({"riichi": [true, false]})) == ["riichi"], "立直点棒声")
	var riichi_cues := Sfx.cues(fake(), fake({"riichi": [true, false]}))
	check(riichi_cues[0].get("call") == "rich", "立直事件带立直语音")
	check(keys(fake(), fake({"result": {"winner": 0, "action": &"tsumo"}, "phase": Round.Phase.END})) == ["win"], "和牌声")
	var tsumo_cues := Sfx.cues(fake(), fake({"result": {"winner": 0, "action": &"tsumo"}, "phase": Round.Phase.END}))
	check(tsumo_cues[0].get("call") == "tumo", "自摸带自摸语音")
	var ron_cues := Sfx.cues(fake(), fake({"result": {"winner": 1, "action": &"ron"}, "phase": Round.Phase.END}))
	check(ron_cues[0].get("call") == "ron", "荣和带荣和语音")
	var chankan_cues := Sfx.cues(fake(), fake({"result": {"winner": 0, "action": &"chankan"}, "phase": Round.Phase.END}))
	check(chankan_cues[0].get("call") == "ron", "抢杠使用荣和语音")
	check(keys(fake(), fake({"phase": Round.Phase.END})) == ["exhaust"], "流局声")
	check(keys(fake(), fake({"life": [12, 9]})) == ["life_down"], "扣血声")
	check(keys(fake(), fake({"life": [11, 13]})) == ["life_down", "life_up"], "扣血与回血分别发声")


func _test_table() -> void:
	var table = load("res://table.tscn").instantiate()
	# 入树前替换记录，避免 _ready 创建默认 Playtest 写真实 user://playtest.jsonl。
	table.playtest = Playtest.new("")
	root.add_child(table)
	await process_frame
	check(table.sfx != null, "牌桌创建音效管理器")
	if table.sfx == null:
		table.queue_free()
		await process_frame
		return
	check(table.sfx.voices.size() == Sfx.VOICES, "牌桌播放池")
	check(table.sfx.ambient != null and table.sfx.ambient.playing, "牌桌开局环境音")
	check(table.sfx.music != null and table.sfx.music.playing, "牌桌开局背景音乐")
	var hand: Array = table.game.view(0).hand
	table.sfx.last_key = ""
	table.submit(&"toggle", hand[0])
	check(table.sfx.last_key == "tile_select", "勾选手牌播放轻响")
	var was_on: bool = table.sound_on
	table.toggle_sound()
	check(table.sound_on == not was_on, "声音开关切换")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")) == not table.sound_on, "总线静音同步")
	table.toggle_sound()
	table.sfx.last_key = ""
	table.play_cues(fake(), fake({"remaining": 35}))
	check(table.sfx.last_key == "tile_draw", "牌桌转发摸牌事件")
	table.sfx.last_key = ""
	table.play_cues(fake(), fake({"remaining": 3}))
	check(table.sfx.last_key == "tile_draw" and table.sfx.last_db > -7.0 and table.sfx.last_pitch > 1.0,
		"最后四张摸牌声抬高")
	table.sfx.last_call = ""
	table.play_cues(fake(), fake({"melds": [[], [{"action": &"pon", "tiles": [1, 2, 3]}]]}))
	check(table.sfx.last_call == "pon", "牌桌转发碰语音")
	table.sfx.last_call = ""
	table.play_cues(fake(), fake({"melds": [[], [{"action": &"kan", "tiles": [1, 2, 3, 4]}]]}))
	check(table.sfx.last_call == "kan", "牌桌转发杠语音")
	table.sfx.last_call = ""
	table.sfx.last_key = ""
	table.play_cues(fake(), fake({"riichi": [true, false]}))
	check(table.sfx.last_key == "riichi" and table.sfx.last_call == "rich", "立直同时播点棒声与立直语音")
	table.sfx.last_call = ""
	table.play_cues(fake(), fake({"result": {"winner": 0, "action": &"tsumo"}, "phase": Round.Phase.END}))
	check(table.sfx.last_call == "tumo", "牌桌转发自摸语音")
	table.sfx.last_call = ""
	table.play_cues(fake(), fake({"result": {"winner": 1, "action": &"ron"}, "phase": Round.Phase.END}))
	check(table.sfx.last_call == "ron", "牌桌转发荣和语音")
	var voice_before: String = table.sfx.call_voice
	table.cycle_call_voice()
	check(table.sfx.call_voice != voice_before and table.notice_text.begins_with("吃碰杠语音"),
		"V 键轮换语音包并提示")
	silence(table.sfx)
	table.queue_free()
	await process_frame


## 三维牌桌顶栏的“语音 <人>”按钮：点击轮换配音者，并给出提示。
func _test_voice_button() -> void:
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = Playtest.new("")
	root.add_child(table)
	await process_frame
	var label := ""
	for node in table.layer.get_children():
		if node is Button and node.text.begins_with("语音 "):
			label = node.text
			break
	check(label != "", "三维牌桌有语音切换按钮")
	if label == "":
		silence(table.sfx)
		table.queue_free()
		await process_frame
		return
	var ceremony: Node3D = table.current_ceremony
	var tiles: Node3D = table.desk.tiles
	var dealing_layer: Control = table.layer
	var voice_before: String = table.sfx.call_voice
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_V
	table._unhandled_input(key)
	check(ceremony != null and table.ceremony_active and table.current_ceremony == ceremony,
		"V 键不结束起牌仪式")
	check(table.desk.tiles == tiles and table.layer == dealing_layer,
		"V 键不重建起牌中的实体牌和界面")
	check(table.sfx.call_voice == voice_before, "起牌期间暂不切换语音")
	var deadline := Time.get_ticks_msec() + 15000
	while table.ceremony_active and Time.get_ticks_msec() < deadline:
		await create_timer(0.1).timeout
	check(not table.ceremony_active, "起牌仪式正常结束")
	var before_voice: String = table.sfx.call_voice
	for node in table.layer.get_children():
		if node is Button and node.text.begins_with("语音 "):
			node.pressed.emit()
			break
	check(table.sfx.call_voice != before_voice, "语音按钮可切换配音者")
	check(table.notice_text.begins_with("吃碰杠语音"), "切换后提示当前语音")
	var relabel := ""
	for node in table.layer.get_children():
		if node is Button and node.text.begins_with("语音 "):
			relabel = node.text
			break
	check(relabel.ends_with(table.sfx.call_voice), "按钮文字跟随当前配音者")
	silence(table.sfx)
	table.queue_free()
	await process_frame
