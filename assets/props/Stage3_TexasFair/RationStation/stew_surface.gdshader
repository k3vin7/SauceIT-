shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

varying vec2 surface_position;

float seed(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	surface_position = VERTEX.xz;
}

void fragment() {
	vec2 flow = surface_position * 11.0;
	vec2 cell = floor(flow);
	float random = seed(cell);
	float age = fract(TIME * (0.56 + random * 0.6) + random * 12.0);
	vec2 center = vec2(0.30 + 0.4 * random, 0.33 + 0.34 * seed(cell + 1.7));
	float bubble = length(fract(flow) - center);
	float rim = 1.0 - smoothstep(0.017, 0.043, abs(bubble - (0.045 + 0.25 * age)));
	rim *= smoothstep(0.0, 0.22, age) * (1.0 - smoothstep(0.62, 1.0, age));
	float simmer = sin(surface_position.x * 12.0 + TIME * 1.65)
		* sin(surface_position.y * 17.0 - TIME * 1.1);
	vec3 broth = vec3(0.69, 0.34, 0.15) + 0.023 * simmer;
	ALBEDO = mix(broth, vec3(0.91, 0.62, 0.31), rim * 0.55);
	ROUGHNESS = 0.63;
	EMISSION = ALBEDO * 0.10;
}
