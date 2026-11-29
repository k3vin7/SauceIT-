shader_type canvas_item;
render_mode unshaded;

varying vec4 tint;

float noise_at(vec2 point) {
	return fract(sin(dot(point, vec2(23.7, 91.3))) * 43758.5453);
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	float tick = floor(TIME * 30.0);
	float scan = 0.86 + 0.14 * sin(UV.y * 182.0 - TIME * 6.0);
	float pulse = step(0.89, fract(TIME / 2.7));
	float band = floor(UV.y * 18.0);
	float jitter = (noise_at(vec2(band, tick)) - 0.5) * 0.11 * pulse;
	vec2 sample_uv = UV + vec2(jitter, 0.0);
	vec4 portrait = texture(TEXTURE, sample_uv);
	float ghost = texture(TEXTURE, sample_uv + vec2(0.018, 0.0)).a * pulse;
	float spark = step(0.89, noise_at(vec2(band + 2.0, tick))) * pulse;
	vec3 signal_color = mix(portrait.rgb * scan, vec3(0.74, 1.0, 1.0), spark * 0.42);
	float alpha = max(portrait.a, ghost * 0.30) * (0.94 + noise_at(vec2(tick, 0.0)) * 0.06);
	COLOR = vec4(signal_color, alpha) * tint;
}
