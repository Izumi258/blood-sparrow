extends Node3D

# 一格 SVG 坐标为 1 mm。绘制在固定尺寸桌心，不随视口改变。
# 盘体是真有厚度的方块，厚度取麻将牌厚的一半，图案与文字都落在盘面上。
const SIDE := 0.140
const THICK := 0.00825
# 参考自动麻将机的中央面板：深炭灰盖板、浅色圆窗、四角螺钉与四枚彩色指示灯。
const RIM := Color("232529")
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
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="140" height="140">'
	svg += '<defs><linearGradient id="p" x1="0" y1="0" x2=".25" y2="1">'
	svg += '<stop offset="0" stop-color="#34373d"/><stop offset=".55" stop-color="#272930"/>'
	svg += '<stop offset="1" stop-color="#191a1e"/></linearGradient></defs>'
	svg += '<rect x=".5" y=".5" width="139" height="139" rx="9" fill="url(#p)" stroke="#4a4d55" stroke-width="1"/>'
	svg += '<rect x="4.5" y="4.5" width="131" height="131" rx="7" fill="none" stroke="#101114" stroke-width="1.4"/>'
	for corner in [[12,12],[128,12],[12,128],[128,128]]:
		svg += '<circle cx="%d" cy="%d" r="2.4" fill="#4f535b" stroke="#141519" stroke-width=".7"/>' % corner
		svg += '<path d="M%.1f %.1fH%.1fM%d %.1fV%.1f" stroke="#191b1f" stroke-width=".8"/>' % [
			corner[0]-1.5, corner[1], corner[0]+1.5, corner[0], corner[1]-1.5, corner[1]+1.5]
	svg += '<circle cx="70" cy="70" r="31" fill="#0c0d10"/>'
	svg += '<circle cx="70" cy="70" r="29" fill="#a9a69f"/>'
	svg += '<circle cx="70" cy="70" r="27" fill="#e6e3db"/>'
	svg += '<circle cx="70" cy="70" r="27" fill="none" stroke="#8b8881" stroke-width=".8"/>'
	svg += '<circle cx="70" cy="70" r="21" fill="none" stroke="#bcb9b1" stroke-width=".7"/>'
	# 四枚指示灯按风位摆放；SVG 上方对应远端，所以颜色按 [2,1,0,3] 取。
	var tints := ["#b73a31", "#3358c4", "#d95d73", "#3b3f47"]
	var slots := [2, 1, 0, 3]
	for k in 4:
		svg += '<g transform="rotate(%d 70 70)"><rect x="55" y="14.5" width="30" height="13" rx="6.5" fill="%s" stroke="#101114" stroke-width="1"/>' % [90*k, tints[slots[k]]]
		svg += '<rect x="58" y="18.5" width="6" height="4" rx="2" fill="#f4f2ec" opacity=".62"/>'
		svg += '<circle cx="81" cy="21" r="1.7" fill="#f4f2ec" opacity=".5"/></g>'
	# 右下角小铭牌，呼应参考图边缘的品牌条。
	svg += '<rect x="112" y="118" width="16" height="3" rx="1.5" fill="#c2bfb8" opacity=".8"/>'
	svg += '<rect x="112" y="113" width="7" height="2.4" rx="1.2" fill="#c2bfb8" opacity=".55"/>'
	svg += '</svg>'
	var image := Image.new()
	var error := image.load_svg_from_string(svg, 6)
	assert(error == OK)
	image.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.roughness = 0.45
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
		wind.position = Vector3(0,THICK+0.0004,0.0485).rotated(Vector3.UP, PI/2*i)
		wind.font_size = 64
		wind.pixel_size = 0.00019
		wind.outline_size = 2
		add_child(wind)
		winds.append(wind)
	digits.rotation.x = -PI/2
	digits.position = Vector3(0,THICK+0.0004,0)
	digits.font_size = 64
	digits.pixel_size = 0.00030
	digits.modulate = Color("1b1d21")
	add_child(digits)


func set_dealer(seat: int) -> void:
	# 双人规则中，对坐两席为东、南。侧面仅保留未使用的两个风位。
	for i in 4:
		var wind: Label3D = winds[i]
		wind.text = ["東" if seat==0 else "南","西","南" if seat==0 else "東","北"][i]
		wind.modulate = Color("ffd166") if wind.text=="東" else Color("f0efe9")
