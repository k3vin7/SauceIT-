// The surface tag lives in the alpha byte on hardware in mixed batches.
const int PROP_METAL = 25;

// Keep detailed props on the same palette and sun steps as the fairground.
vec3 display_palette(vec3 swatch) {
	if (!OUTPUT_IS_SRGB) {
		return mix(swatch / 12.92, pow((swatch + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), swatch));
	}
	return swatch;
}

vec3 base_paint(vec3 swatch) {
	float brightness = dot(swatch, vec3(0.2126, 0.7152, 0.0722));
	return mix(swatch, vec3(brightness), 0.17) * 0.61 + vec3(0.021, 0.018, 0.016);
}

float fair_sun_band(float facing) {
	return 0.17 * step(0.04, facing) + 0.30 * step(0.32, facing)
		+ 0.44 * step(0.63, facing);
}
