shader_type spatial;

// CRT 扫描线：细密的水平暗线压在示数管前方，只轻微压暗，不遮挡读数。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float lines = 72.0;
uniform float strength : hint_range(0.0, 1.0) = 0.3;

void fragment() {
	float band = fract(UV.y * lines);
	ALBEDO = vec3(0.0);
	ALPHA = (1.0 - step(0.4, band)) * strength;
}
