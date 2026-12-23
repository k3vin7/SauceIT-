// Ground and sun textures share the original fair's world XZ extent.
const vec2 GROUND_ORIGIN = vec2(-960.0, -672.0);
const vec2 GROUND_SIZE = vec2(1920.0, 1344.0);
const vec2 FAIR_SUN_UV = vec2(0.367, -0.690) / GROUND_SIZE;

// The remaining park and entrance use their original world coordinates.
vec2 fair_baked_uv(vec2 plan) {
	return (plan - GROUND_ORIGIN) / GROUND_SIZE;
}
