shader_type spatial;
render_mode specular_disabled;

uniform vec4 pigment : source_color = vec4(1.0);
uniform float stem_offset = 0.0;
uniform bool range_hover = false;

void vertex() {
	if (range_hover) {
		float offset = mod(dot(MODEL_MATRIX[3].xz, vec2(1.17, 0.83)), TAU);
		float phase = TIME * 2.35 + offset;
		float turn = TIME * 1.55 + offset;
		mat2 yaw = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		mat2 tilt = mat2(vec2(0.95, 0.312), vec2(-0.312, 0.95));
		VERTEX.y += stem_offset;
		VERTEX.xy = tilt * VERTEX.xy;
		VERTEX.xz = yaw * VERTEX.xz;
		NORMAL.xy = tilt * NORMAL.xy;
		NORMAL.xz = yaw * NORMAL.xz;
		VERTEX.y += 0.37 + sin(phase) * 0.11 - stem_offset;
	}
}

void fragment() {
	float edge = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	ALBEDO = pigment.rgb * 0.77;
	EMISSION = pigment.rgb * 0.44 + vec3(0.28, 0.20, 0.12) * smoothstep(0.39, 0.87, edge);
	ROUGHNESS = 1.0;
}
