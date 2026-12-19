extends Node3D

# 七段数码管，加斜段和竖中线供姓名使用。每个字符只画一次网格。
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
const BARS := [
	[0,2,1,2],[1,2,1,1],[1,1,1,0],[0,0,1,0],[0,0,0,1],[0,1,0,2],[0,1,1,1],
	[0,1,1,2],[0,1,1,0],[0.5,2,0.5,0]
]
const GLYPHS := {
	"0":"abcdef","1":"bc","2":"abdeg","3":"abcdg","4":"bcfg","5":"acdfg",
	"6":"acdefg","7":"abc","8":"abcdefg","9":"abcdfg","c":"deg",
	"K":"efhi","U":"bcdef","R":"abefgi","O":"abcdef","E":"adefg","I":"adj"
}
static var cache := {}
var digits := []
# 名字字母与屏幕分隔线单独留引用，便于回归检查左对齐、字高与画线位置。
var marks := []
var rules := []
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
	for ch in GLYPHS[key]:
		var bar: Array = BARS[ch.unicode_at(0)-97]
		var a := Vector2(bar[0],bar[1])
		var b := Vector2(bar[2],bar[3])
		var u := (b-a).normalized()
		var n := u.orthogonal()*0.098
		var points := [a+u*0.03,a+u*0.135+n,b-u*0.135+n,b-u*0.03,b-u*0.135-n,a+u*0.135-n]
		for i in [0,1,5,1,2,5,5,2,4,4,2,3]:
			st.add_vertex(Vector3(points[i].x-0.5,points[i].y-1,0))
	cache[key] = st.commit()
	return cache[key]


func letter(key: String, x: float, y: float, width: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = glyph(key)
	part.material_override = light
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = Vector3(x,y,0.001)
	part.scale = Vector3(width,width*0.91,1)
	add_child(part)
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
	# 分数：分子是已经抽出的血量，分母是让本局结束的致死血量。
	for i in 4:
		digits.append(letter("0",(i-1.5)*DIGIT_PITCH,NUMERATOR_Y,DIGIT_WIDTH))
	rule(BAR_Y,0.072)
	for i in 4:
		digits.append(letter(str(LIMIT)[i],(i-1.5)*DIGIT_PITCH,DENOMINATOR_Y,DIGIT_WIDTH))
	for i in 2:
		letter("c",0.0428+i*0.0080,DENOMINATOR_Y,0.0064)
	sync(12,true)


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
	amount = cc
	var text := "%04d" % amount
	for i in 4:
		digits[i].mesh = glyph(text[i])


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
