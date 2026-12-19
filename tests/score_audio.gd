extends SceneTree

const Sfx = preload("res://audio/sfx.gd")
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var sfx := Sfx.new()
	if "--original-audio" in OS.get_cmdline_user_args():
		check(sfx.original_audio,"preview switch")
	sfx.original_audio = true
	root.add_child(sfx)
	for voice in Sfx.CALL_PACKS:
		check(sfx.set_call_voice(voice),"voice "+voice)
		for action in Sfx.CALL_ACTIONS:
			sfx.play_call(action)
			check(sfx.last_call == action and sfx.call_streams[voice][action].get_length() > 0,voice+" "+action)
	sfx.call_streams.clear()
	sfx.play_call("ron")
	check(sfx.last_key == "win","synthesized win")
	sfx.music_on()
	check(sfx.music != null and sfx.music.playing and sfx.music_path == Sfx.BGM_PATH,"start on default soundtrack")
	# 立直换曲固定用本地旧曲目：先淡出再换流淡入，等淡出结束才真正换成新曲。
	sfx.riichi_music()
	await create_timer(Sfx.MUSIC_FADE + 0.35).timeout
	var stake := sfx.music.stream as AudioStreamMP3
	check(sfx.riichi_active and sfx.music_path == Sfx.RIICHI_BGM_PATH,"riichi switches to old track")
	check(stake != null and stake.loop and stake.get_length() > 60.0,"riichi mp3 loops")
	check(sfx.music.playing and sfx.music.bus == &"Music","playing on Music")
	sfx.restore_music()
	await create_timer(Sfx.MUSIC_FADE * 2.0 + 0.35).timeout
	var felt := sfx.music.stream as AudioStreamOggVorbis
	check(felt != null and felt.loop and absf(felt.get_length() - 60.0) < 0.02,"loop length")
	check(not sfx.riichi_active and sfx.music_path == Sfx.BGM_PATH,"round transition")
	check(sfx.music.playing,"restored music plays")
	# 和牌：音乐渐渐消失并停住，下一小局开局从原进度接着播。
	sfx.settle_music()
	check(sfx.music_settled,"settlement fade starts")
	await create_timer(Sfx.MUSIC_SETTLE_FADE + 0.35).timeout
	check(not sfx.music.playing,"settled music stops")
	sfx.restore_music()
	await create_timer(Sfx.MUSIC_FADE + 0.35).timeout
	check(sfx.music.playing and not sfx.music_settled and sfx.music_path == Sfx.BGM_PATH,"resumes next round")
	check(sfx.music.get_playback_position() > 0.05,"resumes from where it stopped")
	sfx.set_muted(true)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")),"mute")
	sfx.set_muted(false)
	sfx.original_audio = false
	check(sfx._bgm_stream("res://missing.mp3") is AudioStreamOggVorbis,"missing local music")
	sfx.queue_free()
	await process_frame
	if "--original-audio" in OS.get_cmdline_user_args():
		var scene = load("res://demo/table.tscn").instantiate()
		scene.settings_path = ""
		scene.playtest = preload("res://rules/playtest.gd").new("")
		root.add_child(scene)
		check(scene.sfx.call_voice == "hisa" and scene.sfx.has_call_voice(),"default voice")
		var deadline := Time.get_ticks_msec() + 15000
		while scene.ceremony_active and Time.get_ticks_msec() < deadline:
			await create_timer(0.1).timeout
		check(not scene.ceremony_active,"起牌结束后恢复语音切换")
		for voice in ["kai","sakurai","hisa"]:
			scene.cycle_call_voice()
			check(scene.sfx.call_voice == voice,"V "+voice)
		scene.sfx.call_streams.clear()
		scene.refresh()
		scene.settings_dialog()
		var voice: Button = scene.pause_dialog.find_child("VoiceButton", true, false) as Button
		check(voice != null and voice.disabled, "试玩包不显示缺失语音包")
		scene.pause_dialog.hide()
		await process_frame
		var prior: String = scene.notice_text
		scene.cycle_call_voice()
		check(scene.notice_text == prior, "无语音包时 V 不显示虚假切换提示")
		scene.queue_free()
		await process_frame
	print("Score audio failures: ",failures)
	quit(failures)
