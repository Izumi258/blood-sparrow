extends SceneTree

const DIR := "res://assets/models/characters/hands/"
const POSES := ["relax", "open", "grip", "pinch", "pinch_large", "hold"]
var errors := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func run() -> void:
	for side in ["L", "R"]:
		var scene: PackedScene = load(DIR + "Hand_Nails_low_%s.gltf" % side)
		check(scene != null, "%s 手模可加载" % side)
		var hand: Node3D = scene.instantiate()
		root.add_child(hand)
		var skeleton: Skeleton3D = hand.find_child("Skeleton3D", true, false)
		check(skeleton != null, "%s 手模含 Skeleton3D" % side)
		check(skeleton.get_bone_count() == 26, "%s 手模 26 根骨骼" % side)
		check(skeleton.find_bone("Wrist_" + side) >= 0, "%s 腕骨命名" % side)
		for finger in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			check(skeleton.find_bone(finger + "_Tip_" + side) >= 0, "%s %s 指尖骨骼" % [side, finger])
		var mesh: MeshInstance3D = hand.find_child("mesh_*", true, false)
		check(mesh != null and mesh.mesh.get_surface_count() == 1, "%s 单面片手模" % side)
		var bounds := mesh.get_aabb().size
		check(bounds.z > 0.19 and bounds.z < 0.23, "%s 手长约 21 厘米" % side)
		var player := AnimationPlayer.new()
		hand.add_child(player)
		var library := AnimationLibrary.new()
		for key in POSES:
			var anim: Animation = load(DIR + "pose_%s_%s.res" % [key, side])
			check(anim != null and anim.get_track_count() == 19, "%s %s 手型 19 条骨骼轨" % [side, key])
			for t in anim.get_track_count():
				var path := str(anim.track_get_path(t)).split(":")
				check(hand.get_node_or_null(NodePath(path[0])) != null, "%s %s 轨道路径有效" % [side, key])
			library.add_animation(key, anim)
		player.add_animation_library("", library)
		var tip := skeleton.find_bone("Index_Tip_" + side)
		player.play("open", 0.0)
		await process_frame
		await process_frame
		var opened := skeleton.get_bone_global_pose(tip).origin
		player.play("pinch", 0.0)
		await process_frame
		await process_frame
		var pinched := skeleton.get_bone_global_pose(tip).origin
		check(opened.distance_to(pinched) > 0.03, "%s 抓握手型弯曲食指" % side)
		hand.queue_free()
	var demo: Node3D = load("res://demo/hands.tscn").instantiate()
	root.add_child(demo)
	await process_frame
	check(demo.hands.size() == 3, "演示场景三只手")
	for entry in demo.hands:
		var arm: Node3D = entry[0]
		check(arm.find_child("Skeleton3D", true, false) != null, "每只手使用骨骼手模")
		check(entry[1] is AnimationPlayer, "每只手带手型播放器")
	demo.pose(0, Vector3.ZERO, 1.0, 0.0, 0.0)
	check(demo.hands[0][1].current_animation == "pinch", "抓取用捏合手型")
	demo.pose(0, Vector3.ZERO, 0.0, 0.0, 0.0)
	check(demo.hands[0][1].current_animation == "relax", "空手用放松手型")
	demo.pose(0, Vector3.ZERO, 0.0, 0.0, 0.0, 1.0)
	check(demo.hands[0][1].current_animation == "open", "推牌用张开手型")
	if DisplayServer.get_name() != "headless":
		demo.paused = true
		for t in [0.6, 1.5, 2.6, 3.2, 4.7, 6.3, 6.9]:
			demo.clock = t
			demo.sample(t)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.work/shots/hand_model_%04d.png" % int(t * 100))
	demo.queue_free()
	await process_frame
	print("Hand model failures: ", errors)
	quit(errors)
