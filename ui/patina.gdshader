shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform bool title_view = false;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 grid = title_view ? vec2(640.,360.) : vec2(853.,480.);
	vec2 cell = floor(uv*grid);
	// Only the room is downsampled. Preserve full resolution below the far rail.
	float wall = title_view ? 1.0 : 1.0-smoothstep(0.24,0.295,uv.y);
	vec3 c = textureLod(scene,mix(uv,(cell+0.5)/grid,wall),0.).rgb;
	float noise = fract(52.982 * fract(dot(cell, vec2(0.06711,0.005838))))-.5;
	vec2 dist = uv - (title_view ? vec2(.69,.34) : vec2(.5,.57));
	float edge = smoothstep(.28,.76,length(dist));
	float bright = smoothstep(.44,.81,max(c.r,max(c.g,c.b)));
	c *= 1.0 - edge * mix(.46,.1,bright);
	c = max(vec3(0.),c-vec3(.017,.02,.021)) * vec3(1.05,1.025,1.);
	float steps = mix(42.,25.,wall);
	c = floor(c*steps+.5+noise*mix(.63,1.35,wall))/steps;
	if (title_view) {
		float mask = (1.-smoothstep(.24,.56,uv.x))*.97;
		c = mix(c,vec3(.042,.052,.048)+noise*.023,mask);
		c *= 1.-.72*smoothstep(.70,.98,uv.y);
	}
	// 牌面与计数器保持原采样、原色阶，避免细线断开。
	vec3 original = textureLod(scene,uv,0.).rgb;
	COLOR = vec4(mix(original,c,title_view ? 1. : wall),1.);
}
