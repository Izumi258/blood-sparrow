extends SceneTree

const Sfx = preload("res://audio/sfx.gd")
var failures := 0
var checks := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)


func run() -> void:
	# 立直音乐：切换、恢复、缺音乐播放器时安全。
	var sfx := Sfx.new()
	root.add_child(sfx)
	sfx.music_on()
	var normal_size: int = sfx.music.stream.data.size()
	sfx.riichi_music()
	check(sfx.riichi_active, "立直后进入立直音乐状态")
	# 换曲先淡出再换流，等淡出结束再看实际曲目。
	await create_timer(Sfx.MUSIC_FADE + 0.3).timeout
	check(sfx.music.stream.data.size() != normal_size, "立直后换成 Raise or Fold")
	sfx.restore_music()
	await create_timer(Sfx.MUSIC_FADE * 2.0 + 0.3).timeout
	check(not sfx.riichi_active and sfx.music.stream.data.size() == normal_size, "新小局恢复默认 BGM")
	var silent := Sfx.new()
	root.add_child(silent)
	silent.riichi_music()
	check(not silent.riichi_active, "未开音乐时立直音乐安全跳过")
	silent.free()
	sfx.free()
	# 开始菜单：标题、两个按钮、与局内相同的 BGM 正在播放。
	var menu = load("res://ui/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	var labels: Array = []
	var buttons: Array = []
	for node in menu.find_children("*", "Label", true, false):
		labels.append(node.text)
	for node in menu.find_children("*", "Button", true, false):
		buttons.append(node.text)
	check("血  雀" in labels, "菜单标题")
	check("开始对局" in buttons and "退出" in buttons, "开始对局与退出按钮")
	check(menu.sfx.music != null and menu.sfx.music.playing, "菜单播放与局内相同的 BGM")
	check(menu.sfx.music.stream.data.size() == normal_size, "菜单 BGM 与对局同曲")
	print("Menu checks: %d, failures: %d" % [checks, failures])
	if failures:
		quit(1)
		return
	current_scene = menu
	for button in menu.find_children("*", "Button", true, false):
		if button.text == "退出":
			button.pressed.emit()
			break
	create_timer(1.0).timeout.connect(func():
		push_error("菜单退出超时")
		quit(1)
	)
