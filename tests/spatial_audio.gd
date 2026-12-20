extends SceneTree

# 三维定位音：吃碰杠、和牌与摸打按座位从三维播放池发声，界面音仍走二维播放池。
const Sfx = preload("res://audio/sfx.gd")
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
		"result": {}, "riichi": [false, false], "life": [2000, 2000],
		"phase": Round.Phase.SELECT,
	}
	view.merge(state, true)
	return view


func silence(sfx) -> void:
	for player in sfx.voices:
		player.stop()
	if sfx.ambient != null:
		sfx.ambient.stop()
	if sfx.music != null:
		sfx.music.stop()


func run() -> void:
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = Playtest.new("")
	table.settings_path = ""
	root.add_child(table)
	await process_frame
	var space = table.space
	var sfx = table.sfx
	check(space != null and sfx != null, "三维牌桌创建定位音池")
	if space == null or sfx == null:
		table.queue_free()
		await process_frame
		quit(1)
		return
	check(space.players.size() == space.VOICES, "定位播放池数量")
	for player in space.players:
		check(player is AudioStreamPlayer3D, "定位池使用 AudioStreamPlayer3D")
		check(player.bus == &"SFX", "定位音走 SFX 总线")
		check(player.attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			and player.max_distance > 1.0, "定位音按距离衰减")
	check(sfx.spatial == space, "牌桌把定位池注入音效管理器")
	var camera: Camera3D = table.desk.camera
	var near: Vector3 = space.seat_position(0)
	var far: Vector3 = space.seat_position(1)
	check(near.z > far.z, "我方座位在近端、对手在远端")
	check(camera.global_position.distance_to(far) > camera.global_position.distance_to(near) + 0.4,
		"对手座位离听者明显更远")
	check(absf(near.x) < 0.05 and absf(far.x) < 0.05, "座位锚点在桌中线")
	check(near.y > 0.15 and near.y < 0.35, "座位锚点取听者高度")
	# 试玩反馈对手声音太小：参考距离必须保证对岸几乎不衰减。
	var far_gain: float = space.UNIT / maxf(space.UNIT, camera.global_position.distance_to(far))
	var near_gain: float = space.UNIT / maxf(space.UNIT, camera.global_position.distance_to(near))
	check(far_gain > 0.8, "对手座位衰减不超过 2 dB")
	check(near_gain >= 0.99, "我方座位不按距离衰减")
	# 直接播放：带座位时走三维池，不占用二维播放池。
	space.stop_all()
	var before_next: int = sfx.next_voice
	sfx.play("tile_discard", 0.0, 1.0, 1)
	check(space.last_seat == 1, "记录最近定位座位")
	check(space.last_player != null and space.last_player.playing, "对手舍牌从对手座位发声")
	check(space.last_player.global_position.is_equal_approx(space.seat_position(1)), "定位点对齐对手座位")
	check(sfx.next_voice == before_next, "定位音不占二维播放池")
	# 界面音不定位，仍走二维池。
	var positional = space.last_player
	sfx.play("ui_click")
	check(sfx.next_voice != before_next, "界面音走二维播放池")
	check(space.last_player == positional and space.last_seat == 1, "界面音不改定位状态")
	# 吃碰语音按座位。
	space.stop_all()
	sfx.play_call("pon", 0.0, 1)
	check(space.last_seat == 1 and space.last_player.playing, "碰语音从对手座位发声")
	check(space.last_player.stream == sfx.call_streams["hisa"]["pon"], "定位播放的是碰语音")
	# 静音时不启动定位播放。
	sfx.set_muted(true)
	space.stop_all()
	sfx.play("tile_draw", 0.0, 1.0, 0)
	check(space.last_player != null and not space.last_player.playing, "静音时不启动定位播放")
	sfx.set_muted(false)
	# 没有定位池时回落二维池。
	var plain = Sfx.new()
	root.add_child(plain)
	var plain_next: int = plain.next_voice
	plain.play("tile_draw", 0.0, 1.0, 0)
	check(plain.spatial == null and plain.voices[plain_next].playing, "无定位池回落到二维播放")
	silence(plain)
	plain.queue_free()
	# 事件路由：摸牌、碰、立直与和牌都带座位。
	space.stop_all()
	table.play_cues(fake(), fake({"remaining": 35, "actor": 0}))
	check(space.last_seat == 0 and space.last_player.playing
		and space.last_player.global_position.is_equal_approx(space.seat_position(0)),
		"摸牌从自己座位发声")
	space.stop_all()
	table.play_cues(fake(), fake({"melds": [[], [{"action": &"pon", "tiles": [1, 2, 3]}]]}))
	check(space.last_seat == 1 and space.last_player.playing, "碰事件定位到对手座位")
	space.stop_all()
	table.play_cues(fake(), fake({"riichi": [false, true]}))
	check(space.last_seat == 1 and space.last_player.playing, "立直语音定位到宣告者座位")
	space.stop_all()
	table.play_cues(fake(), fake({"result": {"winner": 1, "action": &"ron"}, "phase": Round.Phase.END}))
	check(space.last_seat == 1 and space.last_player.playing, "荣和语音定位到和牌方座位")
	# 舍牌音由三维轨迹延迟触发，等它真正开始后再检查座位。
	space.stop_all()
	table.play_cues(fake(), fake({"rivers": [[3], []], "last_discard": 3}))
	var started := false
	for i in 40:
		await create_timer(0.02).timeout
		if space.last_player.playing:
			started = true
			break
	check(started and space.last_seat == 0, "舍牌音延迟后从自己座位发声")
	space.stop_all()
	silence(sfx)
	table.queue_free()
	await process_frame
	print("Spatial audio failures: ", failures)
	quit(failures)
