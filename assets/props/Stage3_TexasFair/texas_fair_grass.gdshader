shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform vec4 woodland_tint : source_color = vec4(0.40, 0.47, 0.31, 1.0);
uniform float woodland_blend = 0.0;
uniform float wind_strength = 1.0;
uniform float coverage_distance = 0.0;
uniform sampler2D ground_weights : filter_linear, repeat_disable;
varying vec3 bent_world_position;
varying float blade_height;
varying float blade_gust;

void vertex() {
	vec3 rest = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	blade_height = UV.x;
	float wave = sin(dot(rest.xz, vec2(0.061, 0.039)) - TIME * 1.88);
	float flutter = sin(dot(rest.xz, vec2(0.38, -0.24)) + TIME * 2.91);
	float bend = blade_height * blade_height * wind_strength;
	if (coverage_distance > 0.0) {
		float fade = 1.0 - smoothstep(coverage_distance - 14.0, coverage_distance,
			distance(rest.xz, CAMERA_POSITION_WORLD.xz));
		VERTEX *= fade;
		bend *= fade;
	}
	blade_gust = 0.17 + wave * 0.20 + flutter * 0.071;
	VERTEX.xz += bend * vec2(blade_gust, blade_gust * 0.48 + flutter * 0.047);
	VERTEX.y -= bend * abs(blade_gust) * 0.19;
	bent_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The alpha channel stores distance to the curb as [24,255] over 1.8 m.
	// Sample the wind-bent location so a blade cannot sway through the stone.
	vec2 uv = (bent_world_position.xz + vec2(960.0, 672.0)) / vec2(1920.0, 1344.0);
	if (bent_world_position.y < 1.4 && all(greaterThanEqual(uv, vec2(0.0)))
			&& all(lessThan(uv, vec2(1.0))) && texture(ground_weights, uv).a < 109.0 / 255.0) {
		discard;
	}
	float tip = smoothstep(0.0, 1.0, blade_height);
	vec3 tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		tint = mix(tint / 12.92, pow((tint + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), tint));
	}
	vec3 color = mix(tint, woodland_tint.rgb, woodland_blend * step(0.002, COLOR.a));
	color *= mix(0.75, 1.11, tip) * (1.0 + 0.07 * blade_gust * blade_height);
	ALBEDO = color;
	ROUGHNESS = 1.0;
	EMISSION = color * 0.25;
}

void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float light_band = 0.25 + 0.56 * smoothstep(0.08, 0.48, facing);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * light_band * smoothstep(0.14, 0.82, ATTENUATION) / PI;
}
