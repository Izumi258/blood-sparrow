extends Node3D

# 一格 SVG 坐标为 1 mm。绘制在固定尺寸桌心，不随视口改变。
# 盘体是真有厚度的方块，厚度取麻将牌厚的一半，图案与文字都落在盘面上。
const SIDE := 0.140
const THICK := 0.00825
# 参考自动麻将机的中央面板：深炭灰盖板、浅色圆窗、四角螺钉与彩色指示灯。
const RIM := Color("232529")
# 余牌数用七段数码管画在圆窗里，暗霓虹橙；a–g 是标准段序。
const SEGMENTS := {
	0: "abcdef", 1: "bc", 2: "abged", 3: "abgcd", 4: "fgbc",
	5: "afgcd", 6: "afgedc", 7: "abc", 8: "abcdefg", 9: "abcdfg"}
const SEG_LAYOUT := {
	"a": [Vector2(0, 0.0095), Vector2(0.011, 0.0021)],
	"b": [Vector2(0.0055, 0.00475), Vector2(0.0021, 0.0095)],
	"c": [Vector2(0.0055, -0.00475), Vector2(0.0021, 0.0095)],
	"d": [Vector2(0, -0.0095), Vector2(0.011, 0.0021)],
	"e": [Vector2(-0.0055, -0.00475), Vector2(0.0021, 0.0095)],
	"f": [Vector2(-0.0055, 0.00475), Vector2(0.0021, 0.0095)],
	"g": [Vector2(0, 0), Vector2(0.0098, 0.0020)]}
var plate := MeshInstance3D.new()
var face := MeshInstance3D.new()
var display := Node3D.new()
var digits := []
var digit_nodes := []
var winds := []
var _lit: StandardMaterial3D
var _off: StandardMaterial3D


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
	svg += '<stop offset="1" stop-color="#191a1e"/></linearGradient>'
	svg += '<radialGradient id="lamp" cx="50%" cy="50%" r="62%">'
	svg += '<stop offset="0" stop-color="#ffe9a8"/><stop offset=".55" stop-color="#e2b64e"/>'
	svg += '<stop offset="1" stop-color="#9d7a2b"/></radialGradient></defs>'
	svg += '<rect x=".5" y=".5" width="139" height="139" rx="9" fill="url(#p)" stroke="#4a4d55" stroke-width="1"/>'
	svg += '<rect x="4.5" y="4.5" width="131" height="131" rx="7" fill="none" stroke="#101114" stroke-width="1.4"/>'
	for corner in [[12,12],[128,12],[12,128],[128,128]]:
		svg += '<circle cx="%d" cy="%d" r="2.4" fill="#4f535b" stroke="#141519" stroke-width=".7"/>' % corner
		svg += '<path d="M%.1f %.1fH%.1fM%d %.1fV%.1f" stroke="#191b1f" stroke-width=".8"/>' % [
			corner[0]-1.5, corner[1], corner[0]+1.5, corner[0], corner[1]-1.5, corner[1]+1.5]
	svg += '<circle cx="70" cy="70" r="31" fill="#0b0c0e"/>'
	svg += '<circle cx="70" cy="70" r="31" fill="none" stroke="#33373d" stroke-width=".8"/>'
	# 双人规则只用对坐两席：两块黄灯背光板，隔着灰色亚克力从下往上照，字是黑的。
	for k in [0, 2]:
		svg += '<g transform="rotate(%d 70 70)"><rect x="52" y="11.5" width="36" height="19" rx="5" fill="#e8bd58" opacity=".16"/>' % (90*k)
		svg += '<rect x="55" y="14.5" width="30" height="13" rx="3" fill="#111316"/>'
		svg += '<rect x="56.2" y="15.7" width="27.6" height="10.6" rx="2.4" fill="url(#lamp)"/>'
		svg += '<rect x="56.2" y="15.7" width="27.6" height="10.6" rx="2.4" fill="#9a9b9e" opacity=".36"/>'
		svg += '<rect x="56.2" y="15.7" width="27.6" height="10.6" rx="2.4" fill="none" stroke="#0d0e11" stroke-width=".8"/></g>'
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
	# 让黄灯板透出一点自发光，像灯箱从亚克力底下打上来。
	mat.emission_enabled = true
	mat.emission_texture = mat.albedo_texture
	mat.emission_energy_multiplier = 0.35
	face.material_override = mat
	face.position.y = THICK + 0.0002
	add_child(face)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","SimHei"])
	for i in 2:
		var wind := Label3D.new()
		wind.font = font
		wind.rotation.x = -PI/2
		wind.rotate_y(PI*i)
		wind.position = Vector3(0,THICK+0.0004,0.0485).rotated(Vector3.UP, PI*i)
		wind.font_size = 64
		wind.pixel_size = 0.000155
		wind.outline_size = 0
		wind.modulate = Color("16171a")
		add_child(wind)
		winds.append(wind)
	_build_display()
	show_remaining(0)


# 两枚七段数码管平躺在圆窗里，正面朝近座；不亮时也留一点段影，像真的数码屏。
func _build_display() -> void:
	_lit = StandardMaterial3D.new()
	_lit.albedo_color = Color("4a1e0a")
	_lit.emission_enabled = true
	_lit.emission = Color("ff7a2c")
	_lit.emission_energy_multiplier = 0.8
	_lit.roughness = 0.35
	_off = StandardMaterial3D.new()
	_off.albedo_color = Color("241508")
	_off.roughness = 0.6
	for slot in 2:
		var digit := Node3D.new()
		digit.rotation.x = -PI/2
		digit.position = Vector3((slot - 0.5) * 0.0194, THICK + 0.0006, 0)
		digits.append(_segments(digit, 1.4))
		digit_nodes.append(digit)
		display.add_child(digit)
	add_child(display)


func _segments(parent: Node3D, scale: float) -> Array:
	var segs := []
	for name in "abcdefg":
		var part := MeshInstance3D.new()
		var box := BoxMesh.new()
		var layout: Array = SEG_LAYOUT[name]
		box.size = Vector3(layout[1].x * scale, layout[1].y * scale, 0.0005)
		part.mesh = box
		part.position = Vector3(layout[0].x * scale, layout[0].y * scale, 0)
		part.material_override = _off
		part.set_meta("lit", _lit)
		part.set_meta("off", _off)
		parent.add_child(part)
		segs.append(part)
	return segs


func show_remaining(value: int) -> void:
	var shown := clampi(value, 0, 99)
	var leading := shown >= 10
	_paint_digit(0, shown / 10 if leading else -1)
	_paint_digit(1, shown % 10)
	# 只剩个位时把数字挪到圆窗正中，避免偏在右半边。
	digit_nodes[0].position.x = -0.0097
	digit_nodes[1].position.x = 0.0097 if leading else 0.0


func _paint_digit(slot: int, value: int) -> void:
	var on: String = SEGMENTS.get(value, "")
	var segs: Array = digits[slot]
	for i in 7:
		segs[i].material_override = segs[i].get_meta("lit") if on.contains("abcdefg"[i]) else segs[i].get_meta("off")


func set_dealer(seat: int) -> void:
	# 双人规则只有对坐两席：近座与对座相对显示东、南，黑字压在黄灯板上。
	winds[0].text = "東" if seat == 0 else "南"
	winds[1].text = "南" if seat == 0 else "東"
