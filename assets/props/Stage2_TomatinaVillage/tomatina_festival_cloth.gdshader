shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

void vertex() {
	// UV.y is zero on the support ropes. A slow gust travels along the street
	// while the free hems flutter and rise with the changing wind.
	float d = VERTEX.x * 0.62 + VERTEX.z * 0.39;
	float gust = 0.58 + 0.32 * sin(TIME * 0.83 - d * 0.28) + 0.1 * sin(TIME * 1.74 + d);
	float sway = sin(TIME * 3.1 + d - UV.y * 1.35);
	float ripple = sin(TIME * 6.7 - UV.y * 3.5 + VERTEX.z * 0.71);
	float wind = (sway * 0.23 + ripple * 0.075) * gust * UV.y * UV.y;
	VERTEX += NORMAL * wind;
	VERTEX.y += wind * wind * 0.62;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	EMISSION = COLOR.rgb * 0.12;
}
