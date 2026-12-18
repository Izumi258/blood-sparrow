shader_type canvas_item;
render_mode unshaded;

// Compatibility 下用血罐投影控制清晰区域，保留透明玻璃及液柱。
uniform sampler2D scene : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec2 center;
uniform vec2 radius;
uniform float amount;
uniform float blur;
uniform float danger;

void fragment() {
	vec2 d = abs(SCREEN_UV - center) / radius;
	float edge = smoothstep(0.83, 2.25, length(d * d)) * amount;
	vec3 c = textureLod(scene, SCREEN_UV, edge * blur).rgb;
	c *= 1.0 - edge * vec3(0.42, 0.45, 0.46);
	COLOR = vec4(mix(c, vec3(0.26, 0.015, 0.02), edge * danger), 1.0);
}
