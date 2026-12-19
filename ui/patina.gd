extends ColorRect

@export var title_view := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://ui/patina.gdshader")
	mat.set_shader_parameter("title_view",title_view)
	material = mat
