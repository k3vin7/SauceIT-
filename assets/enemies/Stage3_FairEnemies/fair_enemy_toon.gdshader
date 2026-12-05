shader_type spatial;
render_mode specular_disabled, cull_disabled;

uniform bool vertex_pigment = true;
uniform vec4 rim_color : source_color = vec4(0.64, 0.95, 1.0, 1.0);

void fragment() {
	vec3 pigment = vertex_pigment ? COLOR.rgb : vec3(1.0);
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float rim = 1.0 - smoothstep(0.12, 0.44, facing);
	ALBEDO = pigment * 0.85;
	EMISSION = pigment * 0.28 + vec3(0.02) + rim_color.rgb * rim * 0.70;
	ROUGHNESS = 1.0;
}

void light() {
	float facing = max(dot(NORMAL, LIGHT), 0.0);
	float bands = 0.18 * step(0.08, facing)
		+ 0.27 * step(0.34, facing)
		+ 0.35 * step(0.67, facing);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * bands * ATTENUATION / PI;
}
