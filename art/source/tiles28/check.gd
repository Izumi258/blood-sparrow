extends SceneTree
const Tile = preload("res://assets/models/mahjong/tile28.gd")
const Rules = preload("res://rules/tiles.gd")

func _initialize():
	call_deferred("run")

func run():
	var ref = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/mahjong/tile28.json"))
	var counts := {}
	var tile := Tile.new()
	assert(tile.mesh.get_aabb().size.is_equal_approx(Vector3(.021,.028,.0165)))
	assert(tile.mesh.get_aabb().position.is_equal_approx(Vector3(-.0105,0,-.00825)))
	assert(tile.mesh.get_surface_count() == 2)
	var body := tile.get_active_material(1-Tile.front) as StandardMaterial3D
	for s in 2:
		var surface_material := tile.mesh.surface_get_material(s) as StandardMaterial3D
		var tex = surface_material.albedo_texture
		assert(tex != null and tex.get_size() == Vector2(1024,672))
		assert(surface_material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST)
	for i in Rules.COUNT:
		var k := Tile.slot(i)
		assert(k == int(ref.ids[i]))
		assert(ref.names[k] == ("赤" if Rules.red(i) else "") + Rules.face(i))
		counts[k] = counts.get(k,0)+1
		tile.set_tile(i)
		var face_material := tile.get_active_material(Tile.front) as StandardMaterial3D
		assert(face_material.albedo_color == body.albedo_color)
		assert(face_material.roughness == body.roughness)
		assert(face_material.metallic_specular == body.metallic_specular)
		assert(not face_material.emission_enabled)
		var off = face_material.uv1_offset
		assert(off == Vector3(k%8/8.0,(k>>3)/4.0,0))
		assert(face_material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST)
	assert(counts.size()==29 and Tile.slot(-1)==24)
	for k in counts:
		assert(counts[k] == (1 if k>=27 else (3 if k in [6,15] else 4)))
	tile.free()
	print("PASS 108 IDs, 29 faces, atlas, dimensions, pivot")
	if DisplayServer.get_name()=="headless":
		quit()
		return
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = .169
	camera.position = Vector3(0,.035,.30)
	camera.rotation.x = -.116
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("244b37")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = .37
	root.add_child(camera)
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-32,-30,0)
	lamp.light_energy = .68
	root.add_child(lamp)
	var ids = [80,84,88,92,96,100,104,0,4,-1,
		44,48,52,56,60,61,64,68,72,76,
		8,12,16,20,24,25,28,32,36,40,
		-1,-1,-1,0,80,104,44,8]
	for i in ids.size():
		var obj = Tile.new(ids[i])
		root.add_child(obj)
		obj.position = Vector3((i%10-4.5)*.0234,.044-floor(i/10.0)*.036,0)
		if i==9: obj.rotation.y = PI
		if i>=30:
			obj.rotation.y = [PI,PI-.56,PI/2,-.52,-.52,-.52,-.52,-.52][i-30]
			obj.position.y -= .008
			obj.position.x = (i-33.5)*.029
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://proof.png")
	for node in root.get_children():
		if node is MeshInstance3D:
			node.queue_free()
	camera.size = .205
	camera.position = Vector3(.085,.32,.26)
	camera.look_at(Vector3(0,.016,0))
	var felt := MeshInstance3D.new()
	felt.mesh = PlaneMesh.new()
	felt.material_override = StandardMaterial3D.new()
	felt.material_override.albedo_color = Color("214538")
	felt.material_override.roughness = 1.0
	root.add_child(felt)
	camera.environment.ambient_light_energy = .32
	lamp.light_energy = .49
	lamp.shadow_enabled = true
	lamp.shadow_bias = .015
	lamp.shadow_normal_bias = .25
	lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	lamp.directional_shadow_max_distance = .8
	lamp.rotation_degrees = Vector3(-52,-35,0)
	for row in 3:
		var stacks := 7 if row == 2 else 9
		for j in stacks:
			for level in 2:
				var up := row == 2 and j == 4 and level == 1
				var piece = Tile.new(8 if up else -1)
				root.add_child(piece)
				piece.rotation.x = -PI/2 if up else PI/2
				piece.position = Vector3((j-(stacks-1)*.5)*.02125,
					(level+.5)*.0165,(row-1)*.061 + (.014 if up else -.014))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://wall.png")
	quit()
