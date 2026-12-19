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
	for seconds in [60,40,60]:
		if seconds == 40:
			sfx.riichi_music()
		else:
			sfx.restore_music()
		if sfx.music == null:
			push_error("missing soundtrack")
			quit(1)
			return
		var song := sfx.music.stream as AudioStreamOggVorbis
		check(song != null and song.loop and absf(song.get_length()-seconds)<0.02,"loop length")
		check(sfx.music.playing and sfx.music.bus == &"Music","playing on Music")
		check(sfx.riichi_active == (seconds == 40),"round transition")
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
		for node in scene.layer.get_children():
			if node is Button:
				check(not node.text.begins_with("语音 "),"试玩包不显示缺失语音包")
		var prior: String = scene.notice_text
		scene.cycle_call_voice()
		check(scene.notice_text == prior,"无语音包时 V 不显示虚假切换提示")
		scene.queue_free()
		await process_frame
	print("Score audio failures: ",failures)
	quit(failures)
