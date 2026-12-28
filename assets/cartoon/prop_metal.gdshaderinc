// Shared opaque prop finish. Work on the local toon palette before lighting
// so a steel fitting follows the same light and shadow as its surroundings.
// The broad shoulder tints the paint slightly. No probe, glint or emission.
const float PROP_METAL_ROUGHNESS = 0.78;
const float PROP_METAL_PAINT = 0.58;

vec3 prop_metal(vec3 paint, vec3 world_n, float view_cosine) {
	// A broad, mostly fixed highlight follows the plane of the metal.
	// The camera changes the edge of the band just a little.
	float facing = clamp(abs(view_cosine), 0.0, 1.0);
	float edge = 1.0 - smoothstep(0.025, 0.28, facing);
	float plane = dot(world_n, vec3(-0.46, 0.79, 0.40));
	float sun = smoothstep(-0.28, -0.04, plane) + smoothstep(0.25, 0.50, plane);
	float roll = 0.65 * plane + 0.35 * facing;
	float shoulder = smoothstep(0.47, 0.59, roll) * (1.0 - smoothstep(0.70, 0.88, roll));
	// Reserve headroom for pale chrome and gold in direct sun. Scale the
	// channels together so a bright coloured cap keeps its hue.
	float peak = max(paint.r, max(paint.g, paint.b));
	float excess = max(peak - 0.44, 0.0);
	paint *= (peak - excess + excess / (1.0 + 3.4 * excess)) / max(peak, 0.0001);
	vec3 shade = paint * (0.80 + sun * 0.14 - edge * 0.10);
	vec3 tint = mix(vec3(0.79, 0.87, 0.95), paint, 0.30);
	return mix(shade, tint, shoulder * 0.23 + 0.045 * smoothstep(-0.15, 0.52, world_n.y));
}

// Imported single-surface props store flat, byte-quantized palette entries.
// Compare the original vertex bytes before any gamma, sky or stain adjustment.
int prop_swatch(vec3 rgb) {
	ivec3 bytes = ivec3(round(rgb * 255.0));
	return (bytes.r << 16) | (bytes.g << 8) | bytes.b;
}
