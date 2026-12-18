shader_type spatial;
render_mode cull_disabled;
uniform float flow;
uniform float progress;
void fragment() {
	float band = smoothstep(0.85,0.94,fract(UV.x*96.0));
	vec3 rubber = mix(vec3(0.24,0.075,0.046),vec3(0.115,0.11,0.092),UV.y);
	ALBEDO = rubber*(1.0-0.32*band);
	ROUGHNESS = 0.42;
	EMISSION = vec3(0.55,0.035,0.006)*flow*smoothstep(0.4,1.0,sin(UV.x*52.0+progress*45.0));
}
