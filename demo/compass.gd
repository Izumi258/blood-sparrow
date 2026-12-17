extends Node3D

# 一格 SVG 坐标为 1 mm。绘制在固定尺寸桌心，不随视口改变。
# 盘体是真有厚度的方块，厚度取麻将牌厚的一半，图案与文字都落在盘面上。
const SIDE := 0.140
const THICK := 0.00825
const RIM := Color("16232e")
var plate := MeshInstance3D.new()
var face := MeshInstance3D.new()
var digits := Label3D.new()
var winds := []


func _ready() -> void:
	var body := BoxMesh.new()
	body.size = Vector3(SIDE, THICK, SIDE)
	plate.mesh = body
	var edge := StandardMaterial3D.new()
	edge.albedo_color = RIM
	edge.roughness = 0.62
	plate.material_override = edge
	plate.position.y = THICK * 0.5
	add_child(plate)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * SIDE
	face.mesh = plane
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="140" height="140"><rect width="140" height="140" rx="5" fill="#579eab"/><circle cx="70" cy="70" r="26" fill="#102334"/>'
	for i in 4:
		svg += '<g transform="rotate(%d 70 70)"><rect x="33" width="74" height="19" rx="4" fill="#101422"/><rect x="35" y="2" width="70" height="15" rx="3" fill="#202733" stroke="#788385"/><path d="M43 58Q57 57 57 41A13 13 0 0 1 83 41Q83 57 97 58L83 70H57Z" fill="#102334"/></g>' % (90*i)
	for i in 2:
		svg += '<g transform="rotate(%d 70 70)"><rect x="92" y="30" width="25" height="12" rx="1" transform="rotate(-45 104 36)" fill="#132032"/></g>' % (180*i)
	svg += '<circle cx="70" cy="70" r="15" fill="none" stroke="#73b3bd" stroke-width=".6"/>'
	for i in 8:
		svg += '<path transform="rotate(%d 70 70)" d="M67 65L70 %dL73 65L70 70Z" fill="#87cbd1" stroke="#16394d" stroke-width=".6"/>' % [45*i,54 if i%2==0 else 60]
	var image := Image.new()
	var error := image.load_svg_from_string(svg + "</svg>", 6)
	assert(error == OK)
	image.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.roughness = 0.75
	face.material_override = mat
	face.position.y = THICK + 0.0002
	add_child(face)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","SimHei"])
	for i in 4:
		var wind := Label3D.new()
		wind.font = font
		wind.rotation.x = -PI/2
		wind.rotate_y(PI/2*i)
		wind.position = Vector3(0,THICK+0.0004,0.030).rotated(Vector3.UP, PI/2*i)
		wind.font_size = 64
		wind.pixel_size = 0.00025
		wind.outline_size = 2
		add_child(wind)
		winds.append(wind)
	digits.rotation.x = -PI/2
	digits.position = Vector3(0,THICK+0.0004,-0.060)
	digits.font_size = 64
	digits.pixel_size = 0.00034
	digits.modulate = Color("ff6552")
	add_child(digits)


func set_dealer(seat: int) -> void:
	# 双人规则中，对坐两席为东、南。侧面仅保留未使用的两个风位。
	for i in 4:
		var wind: Label3D = winds[i]
		wind.text = ["東" if seat==0 else "南","西","南" if seat==0 else "東","北"][i]
		wind.modulate = Color("fe6251") if wind.text=="東" else Color("e0e9dd")
