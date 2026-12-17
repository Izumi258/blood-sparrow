extends SceneTree
# 实桌校样：复用试玩机位摆放第三稿牌面，只截图，不触碰对局与存档。
const Desk = preload("res://demo/desk.gd")
const IDS = [80,84,100,104,0,44,61,72,8,25]
const OUT = "res://.work/tile28-v03/"

func _initialize():
	call_deferred("run")

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var desk := Desk.new()
	root.add_child(desk)
	# 试玩背景由独立画布层提供，校样没有该层，改回单色便于评审。
	for node in desk.get_children():
		if node is WorldEnvironment:
			node.environment.background_mode = Environment.BG_COLOR
	# 近排立牌、中排与远排平放，对应实机手牌和两条牌河的投影尺寸。
	for j in IDS.size():
		var x := (j-4.5)*0.0215
		desk.upright(IDS[j], x, 0.255)
		desk.flat(IDS[j], x, 0.105)
		desk.flat(IDS[j], x, -0.165)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	assert(frame.get_size()==Vector2i(1280,720))
	assert(frame.save_png(OUT+"desk.png")==OK)
	print("PASS 10 faces, upright near row and two flat rows at 1280x720")
	quit()
