extends Node3D

# 5×7 点阵示数管，字形取早期终端风格；每个字符只合并一次网格。
const CC := 100
const NAMES := ["REI","KURO"]
const AMBER := Color("ff922e")
# 满血 12 点，每点 100 cc；分母为抽到该量即判负的致死血量。
const LIMIT := 12*CC
# 屏幕内布局：名字缩到左上角，名字与示数之间压一道横线，示数按分数上下排。
const NAME_WIDTH := 0.0092
const NAME_PITCH := 0.0116
const NAME_X := -0.0548
const NAME_Y := 0.0315
const RULE_Y := 0.0195
const DIGIT_WIDTH := 0.0135
const DIGIT_PITCH := 0.0175
const NUMERATOR_Y := 0.0005
const BAR_Y := -0.0145
const DENOMINATOR_Y := -0.0295
const JITTER_TIME := 0.14
# 点阵网格：5 列 7 行，单点近似方形，整字高约 1.8 个单位，与旧管位高度一致。
const COL := 0.21
const ROW := 0.30
const DOT := 0.16
const DOT_H := 0.18
const DOTS := {
	"0":["01110","10001","10011","10101","11001","10001","01110"],
	"1":["00100","01100","00100","00100","00100","00100","01110"],
	"2":["01110","10001","00001","00010","00100","01000","11111"],
	"3":["11111","00010","00100","00010","00001","10001","01110"],
	"4":["00010","00110","01010","10010","11111","00010","00010"],
	"5":["11111","10000","11110","00001","00001","10001","01110"],
	"6":["00110","01000","10000","11110","10001","10001","01110"],
	"7":["11111","00001","00010","00100","01000","01000","01000"],
	"8":["01110","10001","10001","01110","10001","10001","01110"],
	"9":["01110","10001","10001","01111","00001","00010","01100"],
	"K":["10001","10010","10100","11000","10100","10010","10001"],
	"U":["10001","10001","10001","10001","10001","10001","01110"],
	"R":["11110","10001","10001","11110","10100","10010","10001"],
	"O":["01110","10001","10001","10001","10001","10001","01110"],
	"E":["11111","10000","10000","11110","10000","10000","11111"],
	"I":["01110","00100","00100","00100","00100","00100","01110"],
	"c":["00000","00000","01110","10000","10000","10001","01110"],
}
static var cache := {}
var digits := []
# 名字字母与屏幕分隔线单独留引用，便于回归检查左对齐、字高与画线位置。
var marks := []
var rules := []
# 示数整体挂在 Numerals 下，显示变化时整块轻微抖动，模拟 CRT 信号不稳。
var numerals := Node3D.new()
var scanline: MeshInstance3D
var jitter := 0.0
var light := StandardMaterial3D.new()
var seat: int
var level := -1.0
var amount := -1
var target := -1
var animation: Tween
var compressor: Node3D
var hoses := []
var running := false
var lamp: MeshInstance3D


static func glyph(key: String) -> ArrayMesh:
	if cache.has(key):
		return cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = DOTS[key]
	for r in rows.size():
		var row: String = rows[r]
		for c in row.length():
			if row[c] == "0":
				continue
			var cx: float = (c-2)*COL
			var cy: float = (3-r)*ROW
			for p in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
				st.add_vertex(Vector3(cx+p.x*DOT*0.5,cy+p.y*DOT_H*0.5,0))
	cache[key] = st.commit()
	return cache[key]


func letter(key: String, x: float, y: float, width: float, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = glyph(key)
	part.material_override = light
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = Vector3(x,y,0.001)
	part.scale = Vector3(width,width*0.91,1)
	(parent if parent != null else self).add_child(part)
	return part


## 屏幕上的分隔线：名字区与示数区之间、分数线上各一条，沿用示数管的同色发光材质。
func rule(y: float, width: float) -> MeshInstance3D:
	var bar := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width,0.0011,0.0006)
	bar.mesh = mesh
	bar.material_override = light
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.position = Vector3(0,y,0.001)
	add_child(bar)
	rules.append(bar)
	return bar


func setup(index: int) -> void:
	seat = index
	name = NAMES[seat]
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.cull_mode = BaseMaterial3D.CULL_DISABLED
	light.albedo_color = AMBER
	var caption: String = NAMES[seat]
	for i in caption.length():
		marks.append(letter(caption[i],NAME_X+i*NAME_PITCH,NAME_Y,NAME_WIDTH))
	rule(RULE_Y,0.120)
	numerals.name = "Numerals"
	add_child(numerals)
	# 分数：分子是已经抽出的血量，分母是让本局结束的致死血量。
	for i in 4:
		digits.append(letter("0",(i-1.5)*DIGIT_PITCH,NUMERATOR_Y,DIGIT_WIDTH,numerals))
	rule(BAR_Y,0.072)
	for i in 4:
		digits.append(letter(str(LIMIT)[i],(i-1.5)*DIGIT_PITCH,DENOMINATOR_Y,DIGIT_WIDTH,numerals))
	for i in 2:
		letter("c",0.0428+i*0.0080,DENOMINATOR_Y,0.0064,numerals)
	# CRT 扫描线压在字形前方，只压暗细线，不遮挡读数。
	var quad := QuadMesh.new()
	quad.size = Vector2(0.125,0.086)
	scanline = MeshInstance3D.new()
	scanline.mesh = quad
	var crt := ShaderMaterial.new()
	crt.shader = preload("res://demo/crt.gdshader")
	scanline.material_override = crt
	scanline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scanline.position = Vector3(0,0,0.0018)
	add_child(scanline)
	sync(12,true)


## 显示变化时整块示数短暂抖动，幅度控制在半个点宽以内，只做 CRT 信号不稳的暗示。
func _process(delta: float) -> void:
	if jitter <= 0.0:
		return
	jitter -= delta
	if jitter <= 0.0:
		numerals.position = Vector3.ZERO
		scan_noise(false)
		return
	numerals.position = Vector3(randf_range(-0.0018,0.0018),randf_range(-0.0006,0.0006),0)


## 抖动时把扫描线压得更重一点，像信号不稳时横纹突然变明显。
func scan_noise(on: bool) -> void:
	if scanline == null:
		return
	(scanline.material_override as ShaderMaterial).set_shader_parameter("strength",0.46 if on else 0.30)


func sync(life: int, snap := false) -> void:
	var drawn := clampi(12-life,0,12)
	if target == drawn and not snap:
		return
	target = drawn
	if animation:
		animation.kill()
	if snap or level < 0:
		fill(drawn)
	else:
		animation = create_tween()
		animation.tween_method(fill,level,float(drawn),0.45)


func fill(value: float) -> void:
	level = value
	var cc := roundi(value*CC)
	if cc == amount:
		return
	var first := amount < 0
	amount = cc
	var text := "%04d" % amount
	for i in 4:
		digits[i].mesh = glyph(text[i])
	# 初次上电只显示初始值，不抖动；此后每次读数变化都触发一次短抖动。
	if not first:
		jitter = JITTER_TIME
		scan_noise(true)


func pulse(strength: float) -> void:
	light.albedo_color = AMBER.lerp(Color("ffdf77"),strength)


func flow(width: float, t := 0.0) -> void:
	running = width > 0
	lamp.visible = running
	compressor.position.y = 0.004*width*sin(t*TAU*9)
	pulse(width*0.54)
	for hose in hoses:
		hose.material_override.set_shader_parameter("flow",width)
		hose.material_override.set_shader_parameter("progress",t)
