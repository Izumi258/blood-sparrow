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
var _east := -1


func _ready() -> void:
	# 低多边形盘体：底边 140 毫米见方，顶面向内收 4 毫米做成一圈 45° 倒角，
	# 面数只有 10 个三角形，侧壁随视角出现硬折面。
	plate.mesh = _build_plate()
	var edge := StandardMaterial3D.new()
	edge.albedo_color = RIM
	edge.roughness = 0.8
	edge.cull_mode = BaseMaterial3D.CULL_DISABLED
	plate.material_override = edge
	plate.position.y = THICK * 0.5
	add_child(plate)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (SIDE - 0.008)
	face.mesh = plane
	face.position.y = THICK + 0.0002
	add_child(face)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","SimHei"])
	for i in 2:
		var wind := Label3D.new()
		wind.font = font
		wind.rotation.x = -PI/2
		wind.rotate_y(PI*i)
		# 面板贴图按 132 毫米铺开，风位中心折算回盘面坐标是 46.7 毫米。
		wind.position = Vector3(0,THICK+0.0004,0.0467).rotated(Vector3.UP, PI*i)
		wind.font_size = 36
		wind.pixel_size = 0.00033
		wind.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		wind.outline_size = 0
		wind.modulate = Color("0d0e11")
		add_child(wind)
		winds.append(wind)
	set_dealer(0)
	_build_display()
	show_remaining(0)


# 面板贴图按东家座位重建：只有东那侧亮黄灯背光板，另一侧只留暗色面板，
# 黑字压在黄灯上、浅米字压在暗板上，远看也能一眼找到东。
func _paint_face(east: int) -> void:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="140" height="140">'
	# 全部用平涂色块，不用渐变：既符合 PS1 的少色阶，也避开 ThorVG 缩小时渐变出的色带。
	svg += '<rect x=".5" y=".5" width="139" height="139" rx="9" fill="#26282e" stroke="#4a4d55" stroke-width="1"/>'
	svg += '<rect x="4.5" y="4.5" width="131" height="131" rx="7" fill="none" stroke="#101114" stroke-width="1.4"/>'
	for corner in [[12,12],[128,12],[12,128],[128,128]]:
		svg += '<circle cx="%d" cy="%d" r="2.4" fill="#4f535b" stroke="#141519" stroke-width=".7"/>' % corner
		svg += '<path d="M%.1f %.1fH%.1fM%d %.1fV%.1f" stroke="#191b1f" stroke-width=".8"/>' % [
			corner[0]-1.5, corner[1], corner[0]+1.5, corner[0], corner[1]-1.5, corner[1]+1.5]
	svg += '<circle cx="70" cy="70" r="31" fill="#0b0c0e"/>'
	svg += '<circle cx="70" cy="70" r="31" fill="none" stroke="#33373d" stroke-width=".8"/>'
	for k in 2:
		# 贴图的 V 轴与盘面 Z 轴相反：SVG 顶部的 k=0 面板落在远侧，k=1 落在近侧。
		var lit := k == 1 - east
		svg += '<g transform="rotate(%d 70 70)">' % (180*k)
		if lit:
			svg += '<rect x="51" y="11" width="38" height="20" rx="5" fill="#e8bd58" opacity=".18"/>'
		svg += '<rect x="52.5" y="12" width="35" height="17" rx="4" fill="#111316"/>'
		svg += '<rect x="54.5" y="14" width="31" height="13" rx="3" fill="%s"/>' % ("#e2bd5c" if lit else "#191c21")
		if lit:
			svg += '<rect x="58" y="16.5" width="24" height="7.2" rx="2" fill="#f2d789"/>'
			svg += '<rect x="54.5" y="14" width="31" height="13" rx="3" fill="#9a9b9e" opacity=".28"/>'
		svg += '<rect x="54.5" y="14" width="31" height="13" rx="3" fill="none" stroke="#0d0e11" stroke-width=".8"/></g>'
	# 右下角小铭牌，呼应参考图边缘的品牌条。
	svg += '<rect x="112" y="118" width="16" height="3" rx="1.5" fill="#c2bfb8" opacity=".8"/>'
	svg += '<rect x="112" y="113" width="7" height="2.4" rx="1.2" fill="#c2bfb8" opacity=".55"/>'
	svg += '</svg>'
	var image := Image.new()
	var error := image.load_svg_from_string(svg, 1)
	assert(error == OK)
	# 先用 1 毫米 1 像素渲染，再最近邻缩到 70×70；缩完把颜色压到 16 级，模拟 PS1 的少色阶。
	image.resize(70, 70, Image.INTERPOLATE_NEAREST)
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			image.set_pixel(x, y, Color(floorf(c.r * 16.0) / 16.0, floorf(c.g * 16.0) / 16.0,
				floorf(c.b * 16.0) / 16.0, c.a))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.roughness = 0.92
	face.material_override = mat


# 10 个三角形的倒角盘体：底面 140 见方，顶面收进 4 毫米，四圈斜面就是 PS1 的硬折角。
func _build_plate() -> ArrayMesh:
	var h := THICK * 0.5
	var outer := SIDE * 0.5
	var inner := outer - 0.004
	var bottom := [Vector3(-outer,-h,-outer), Vector3(outer,-h,-outer),
		Vector3(outer,-h,outer), Vector3(-outer,-h,outer)]
	var top := [Vector3(-inner,h,-inner), Vector3(inner,h,-inner),
		Vector3(inner,h,inner), Vector3(-inner,h,inner)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, bottom, Vector3.DOWN)
	_quad(st, top, Vector3.UP)
	for k in 4:
		var edge: Vector3 = bottom[(k + 1) % 4] - bottom[k]
		var side := Vector3(edge.z, 0, -edge.x).normalized()
		_quad(st, [bottom[k], bottom[(k + 1) % 4], top[(k + 1) % 4], top[k]],
			(side * (outer - inner) + Vector3.UP * THICK).normalized())
	return st.commit()


func _quad(st: SurfaceTool, pts: Array, normal: Vector3) -> void:
	for tri in [[0,1,2],[0,2,3]]:
		for index in tri:
			st.set_normal(normal)
			st.add_vertex(pts[index])


# 两枚七段数码管平躺在圆窗里，正面朝近座；不亮时也留一点段影，像真的数码屏。
func _build_display() -> void:
	_lit = StandardMaterial3D.new()
	_lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lit.albedo_color = Color("ff7a2c")
	_lit.roughness = 1.0
	_off = StandardMaterial3D.new()
	_off.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_off.albedo_color = Color("3a2210")
	_off.roughness = 1.0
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
	# 双人规则只有对坐两席：只有东那侧亮黄灯背光板，南只留暗板与浅色字。
	var east := 0 if seat == 0 else 1
	if east == _east:
		return
	_east = east
	winds[0].text = "東" if east == 0 else "南"
	winds[1].text = "南" if east == 0 else "東"
	winds[0].modulate = Color("0d0e11") if east == 0 else Color("dcd6c4")
	winds[1].modulate = Color("0d0e11") if east == 1 else Color("dcd6c4")
	_paint_face(east)
