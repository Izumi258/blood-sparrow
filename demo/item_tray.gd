extends Node3D

# 桌毡上的微缩道具。尺寸以毫米书写，模型仅创建一次，库存来自玩家视图。
const Items = preload("res://rules/items.gd")
const BRASS := Color("c99253")
const EBONY := Color("211919")
const RED := Color("ab2724")
const BONE := Color("e8dbbc")
const STEEL := Color("90aba1")
var models: Array[Node3D] = []
var opponent_models: Array[Node3D] = []
var materials := {}
# 双方格子同为 48 毫米见方，模型统一放大 1.7 倍，占满格子且不碰牌山与封存牌。
const ITEM_SCALE := 1.7
const OPPONENT_SCALE := 1.7


func part(root: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	if not materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = 0.38 if color in [BRASS,STEEL] else 0.04
		mat.roughness = 0.56 if color in [BRASS, STEEL] else 0.81
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		materials[color] = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = materials[color]
	node.position = at * 0.001
	root.add_child(node)
	return node


func block(root: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size * 0.001
	return part(root, shape, at, color)


func disk(root: Node3D, at: Vector3, radius: float, height: float, color: Color) -> void:
	var shape := CylinderMesh.new()
	shape.radial_segments = 10
	shape.rings = 1
	shape.top_radius = radius * 0.001
	shape.bottom_radius = shape.top_radius
	shape.height = height * 0.001
	part(root, shape, at, color)


func build(root: Node3D, key: StringName) -> void:
	match key:
		Items.GLASSES:
			for side in [-1,1]:
				var x: int = side*11
				block(root,Vector3(x,1,-8),Vector3(20,2,2),BRASS)
				disk(root,Vector3(x,3,1),9.5,2,BRASS)
				disk(root,Vector3(x,4.2,1),7.8,0.6,Color("427574"))
				block(root,Vector3(x-2,4.8,-1),Vector3(2,0.6,9),BONE).rotation.y = -0.65
			block(root,Vector3(0,3,0),Vector3(6,2,2),BRASS)
		Items.BRONZE:
			block(root,Vector3(8,2,0),Vector3(24,4,5),BRASS)
			disk(root,Vector3(-8,2,0),12,4,BRASS)
			disk(root,Vector3(-8,4.5,0),10,1,STEEL)
			block(root,Vector3(-10,5.3,-1),Vector3(3,0.5,13),BONE).rotation.y = 0.6
			disk(root,Vector3(18,2,0),4,4,BRASS)
		Items.RADIO:
			block(root,Vector3(0,5,0),Vector3(36,10,18),Color("81422a"))
			block(root,Vector3(0,10,0),Vector3(33,1,16),EBONY)
			for i in 5:
				block(root,Vector3(-14+i*3,11,0),Vector3(1.6,1,12),BRASS)
			block(root,Vector3(8,11,-4),Vector3(12,1,4),Color("ffab48"))
			block(root,Vector3(10,11.6,-4),Vector3(1,0.3,4),RED)
			for x in [5,12]:
				disk(root,Vector3(x,11,4),2.5,2,STEEL)
		Items.MAGNET:
			for x in [-10,10]:
				block(root,Vector3(x,3,0),Vector3(7,6,16),RED)
				block(root,Vector3(x,3,10),Vector3(7,6,5),STEEL)
			block(root,Vector3(0,3,-8),Vector3(27,6,7),RED)
			for x in [-10,10]:
				block(root,Vector3(x,6.1,5),Vector3(7,0.4,1.5),EBONY)
		Items.AMULET:
			block(root,Vector3(0,2,0),Vector3(28,4,21),RED)
			block(root,Vector3(0,4.3,0),Vector3(24,0.6,17),Color("892022"))
			block(root,Vector3(0,5,0),Vector3(10,1,10),BRASS).rotation.y = PI/4
			block(root,Vector3(0,5.7,0),Vector3(4,1,4),RED)
			for z in [-7,7]:
				block(root,Vector3(0,4.9,z),Vector3(22,0.5,1),BRASS)
			for x in [-14,14]:
				disk(root,Vector3(x,4,0),3,2,BONE)
		Items.BANDAGE:
			root.add_child(preload("res://demo/amber_vial.gd").new())


func mount(desk) -> void:
	desk.add_child(self)
	# 每格只摆一件道具：同种道具有多件时依次占用后面的空格，槽位数即单方携带上限。
	for i in desk.sockets.size():
		var slot := Node3D.new()
		add_child(slot)
		slot.name = "Slot_%d" % i
		slot.position = desk.sockets[i] + Vector3(0,0,0.004)
		slot.scale = Vector3.ONE * ITEM_SCALE
		slot.visible = false
		slot.set_meta("key", &"")
		models.append(slot)
		# 对手道具是对称的一份实体：转 180° 面向对手，偏移取镜像值，视觉上与本方完全一致。
		var far := Node3D.new()
		add_child(far)
		far.name = "Opponent_%d" % i
		far.rotation.y = PI
		far.position = desk.opponent_sockets[i] + Vector3(0,0,-0.004)
		far.scale = Vector3.ONE * OPPONENT_SCALE
		far.visible = false
		far.set_meta("key", &"")
		opponent_models.append(far)


# 按件展开库存：同种道具重复时依次填进后续空格；生效中的护身符用完库存也占一格。
func spread(counts: Array, active_amulet: bool, capacity: int) -> Array:
	var out: Array = []
	for k in Items.KEYS.size():
		var n: int = int(counts[k]) if k < counts.size() else 0
		for _copy in n:
			out.append(Items.KEYS[k])
	if active_amulet:
		out.append(Items.AMULET)
	return out.slice(0,capacity)


func key_at(i: int) -> StringName:
	return models[i].get_meta("key", &"")


# 槽内道具变化时才重建模型，避免每次刷新都重新搭一遍。
func fill(slot: Node3D, key: StringName) -> void:
	if slot.get_meta("key", &"") == key:
		return
	for child in slot.get_children():
		slot.remove_child(child)
		child.queue_free()
	slot.set_meta("key", key)
	slot.visible = key != &""
	if key != &"":
		var model := Node3D.new()
		slot.add_child(model)
		build(model,key)


func sync(view: Dictionary, enabled: bool) -> void:
	visible = enabled
	var own := spread(view.get("items", []), view.amulet[0], models.size())
	for i in models.size():
		fill(models[i], own[i] if i < own.size() else &"")
	# 生效中的护身符库存归零后仍保留模型，和己方一致。
	var other := spread(view.get("other_items", []), view.amulet[1], opponent_models.size())
	for i in opponent_models.size():
		fill(opponent_models[i], other[i] if i < other.size() else &"")


func decorate(node: Button, i: int, view: Dictionary) -> void:
	# 一格一件，数量不再写成 ×N；只有生效中的那件护身符带「护」字，库存护符不带。
	var active := false
	if view.amulet[0]:
		for j in range(models.size()-1,-1,-1):
			if key_at(j) == Items.AMULET:
				active = j == i
				break
	node.text = "护" if active else ""
	node.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	node.add_theme_font_size_override("font_size",13)
	node.add_theme_color_override("font_disabled_color",BONE if active else Color("a79884"))
	node.add_theme_color_override("font_color",Color("ffd67a"))
	node.add_theme_color_override("font_hover_color",Color.WHITE)
	for state in ["normal","hover","pressed","disabled"]:
		var style := StyleBoxFlat.new()
		style.content_margin_right = 4
		style.content_margin_top = 18
		style.bg_color = Color("edbb6026") if state in ["hover","pressed"] else Color.TRANSPARENT
		style.border_color = BRASS
		style.border_width_bottom = 2 if state in ["hover","pressed"] else 0
		node.add_theme_stylebox_override(state,style)
