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
	check(sfx.call_streams.is_empty(),"no local voices")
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
	print("Score audio failures: ",failures)
	quit(failures)
