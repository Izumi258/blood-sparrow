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
# 我方侧带格子约 74×48 毫米，模型放大 1.7 倍，占满格子且不碰牌山与封存牌；
# 对手仍是远端 52 毫米间距的横排，只放大 1.2 倍，避免相邻模型重叠。
const ITEM_SCALE := 1.7
const OPPONENT_SCALE := 1.2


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
	for i in Items.KEYS.size():
		var model := Node3D.new()
		add_child(model)
		model.name = Items.KEYS[i]
		model.position = desk.sockets[i] + Vector3(0,0,-0.006)
		model.scale = Vector3.ONE * ITEM_SCALE
		build(model,Items.KEYS[i])
		models.append(model)
		# 对手道具是对称的一份实体，摆在自己那侧的同样三格里，库存公开。
		var far := Node3D.new()
		add_child(far)
		far.name = "Opponent_" + Items.KEYS[i]
		far.position = desk.opponent_sockets[i] + Vector3(0,0,0.006)
		far.scale = Vector3.ONE * OPPONENT_SCALE
		build(far,Items.KEYS[i])
		opponent_models.append(far)


func sync(view: Dictionary, enabled: bool) -> void:
	visible = enabled
	for i in models.size():
		var guarding: bool = Items.KEYS[i]==Items.AMULET and view.amulet[0]
		models[i].visible = enabled and (view.items[i]>0 or guarding)
	var counts: Array = view.get("other_items", [])
	var amulets: Array = view.get("amulet", [false, false])
	for i in opponent_models.size():
		# 生效中的护身符库存归零后仍保留模型，和己方一致。
		var active: bool = Items.KEYS[i]==Items.AMULET and amulets[1] == true
		var count: int = int(counts[i]) if i < counts.size() else 0
		opponent_models[i].visible = enabled and (count > 0 or active)


func decorate(node: Button, i: int, view: Dictionary) -> void:
	var active: bool = Items.KEYS[i]==Items.AMULET and view.amulet[0]
	var count := "×%d" % view.items[i] if view.items[i]>0 else ""
	node.text = ("护" if active else "") + count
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
