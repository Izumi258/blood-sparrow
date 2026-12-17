shader_type spatial;
// PS1 木框：48 格像素的粗木纹，压到 10 级棕色，近看就是一块块色阶。
void fragment() {
	vec2 cell = floor(UV * vec2(48.0));
	float noise = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float plank = step(0.5, fract(UV.y * 6.0 + noise * 0.12));
	vec3 wood = mix(vec3(0.13, 0.085, 0.055), vec3(0.28, 0.18, 0.11), 0.15 + plank * 0.6);
	ALBEDO = floor(wood * 10.0) / 10.0;
	ROUGHNESS = 0.95;
}
