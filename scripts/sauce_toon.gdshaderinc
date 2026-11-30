float sauce_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// The village kit's toon bands (tomatina_toon.gdshader), for a material that
// is all sauce: `DIFFUSE_LIGHT += sauce_toon_light(NORMAL, LIGHT, ATTENUATION,
// LIGHT_COLOR, ALBEDO);` in its `light()`.
vec3 sauce_toon_light(vec3 normal, vec3 light, float attenuation, vec3 light_color, vec3 albedo) {
	float facing = max(dot(normal, light), 0.0);
	float band = 0.30 * step(0.06, facing) + 0.28 * step(0.38, facing) + 0.26 * step(0.72, facing);
	float lit = smoothstep(0.18, 0.72, attenuation);
	return albedo * light_color * band * lit / PI;
}
