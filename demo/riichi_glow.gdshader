shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// 候选牌轮廓光：壳略大于牌体，菲涅尔让光只落在牌体边缘；
// 牌面中心透明，不遮字形、不压赤五与红蓝配色，也不影响非候选牌。
uniform vec4 glow_color : source_color = vec4(1.0, 0.78, 0.30, 1.0);
uniform float strength = 1.0;

void vertex() {
	VERTEX += NORMAL * 0.0015;
}

void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float pulse = 0.75 + 0.25 * sin(TIME * 4.18879);
	ALBEDO = glow_color.rgb;
	ALPHA = clamp(rim * 2.0, 0.0, 1.0) * pulse * strength;
}
