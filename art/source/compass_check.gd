extends SceneTree

# Godot 4.5.1 --path . --script res://art/source/compass_check.gd
func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var desk = preload("res://demo/desk.gd").new()
	root.add_child(desk)
	await process_frame
	var dial = desk.compass
	desk.camera.fov = 34
	desk.camera.position = Vector3(0.055, 0.135, 0.190)
	desk.camera.look_at(Vector3(0, 0.007, 0))
	var folder := "res://.work/plate/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for seat in [0, 1, 0]:
		dial.set_dealer(seat)
		dial.show_remaining(36 if seat == 0 else 13)
		var material = dial.face.material_override
		var panel: Image = material.albedo_texture.get_image()
		assert(panel.get_size() == Vector2i(70, 70))
		for i in 2:
			var east: bool = i == seat
			var wind = dial.winds[i]
			assert(wind.text == ("東" if east else "南"))
			assert(wind.modulate == Color("0d0e11" if east else "dcd6c4"))
			assert(is_equal_approx(wind.position.z, 0.0467 if i == 0 else -0.0467))
			assert((panel.get_pixel(35, 59 if i == 0 else 10).r > 0.65) == east)
		dial.set_dealer(seat)
		assert(material == dial.face.material_override)
		if DisplayServer.get_name() != "headless":
			for frame in 6:
				await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var result := image.save_png(folder + ("near.png" if seat == 0 else "far.png"))
			assert(result == OK)
	print("PASS compass: 0 -> 1 -> 0")
	quit()
