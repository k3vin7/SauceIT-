shader_type spatial;

uniform vec4 base_color : source_color = vec4(0.35, 0.30, 0.24, 1.0);
uniform vec4 tomato : source_color = vec4(0.67, 0.19, 0.09, 1.0);
uniform bool existing_stain = true;
uniform int zone = 0; // Shirt, trousers, skin.
uniform float pattern = 0.0;
varying vec3 model_position;

void vertex() {
	model_position = VERTEX;
}

float blot(vec2 point, vec2 centre, vec2 scale, float irregularity) {
	vec2 p = (point - centre) / scale;
	float edge = length(p) + 0.15 * sin(p.x * 8.0 + p.y * 7.0 + irregularity)
		+ 0.10 * sin(p.x * 14.0 - p.y * 10.0);
	return 1.0 - smoothstep(0.75, 1.08, edge);
}

void fragment() {
	vec2 point = model_position.xy;
	float x = sin(pattern) * 0.22;
	float stain;
	if (zone == 2) {
		float side = sin(pattern) < 0.0 ? -1.0 : 1.0;
		vec2 cheek = vec2(side * (0.24 + abs(x) * 0.45), 1.87 + cos(pattern) * 0.075);
		float smear = blot(point, cheek, vec2(0.092, 0.052), pattern);
		smear = max(smear, blot(point, cheek + vec2(side * 0.055, 0.068), vec2(0.025, 0.021), pattern));
		float arm = blot(point, vec2(-side * 0.51, 1.10 + cos(pattern) * 0.08), vec2(0.062, 0.086), pattern);
		stain = max(smear * smoothstep(0.16, 0.32, model_position.z),
			arm * smoothstep(-0.06, 0.12, model_position.z)) * 0.67;
	} else {
		float y = (zone == 0 ? 1.19 : 0.64) + cos(pattern * 1.3) * 0.10;
		float smear = blot(point, vec2(x, y), vec2(0.14, 0.115), pattern);
		smear = max(smear, blot(point, vec2(x + 0.16, y + 0.10), vec2(0.048, 0.067), pattern + 1.0) * 0.78);
		smear = max(smear, blot(point, vec2(x - 0.10, y - 0.17), vec2(0.067, 0.032), pattern + 3.0) * 0.72);
		stain = smear * smoothstep(0.015, 0.21, model_position.z) * 0.89;
	}
	if (!existing_stain) {
		stain = 0.0;
	}
	ALBEDO = mix(base_color.rgb, tomato.rgb, stain);
	ROUGHNESS = mix(0.93, 0.66, stain);
}
