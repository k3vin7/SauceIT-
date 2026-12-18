// Ground and sun textures share the original fair's world XZ extent.
const vec2 GROUND_ORIGIN = vec2(-960.0, -672.0);
const vec2 GROUND_SIZE = vec2(1920.0, 1344.0);
const vec2 FAIR_SUN_UV = vec2(0.367, -0.690) / GROUND_SIZE;

// Invert texas_fair_layout.gd's district translations inside their new
// footprints. Match texas_fair_sectors.gd along the livestock boundary.
vec2 fair_baked_uv(vec2 plan) {
	vec2 source = plan;
	bool west = plan.y >= -133.0 && (plan.y > 50.0 || plan.x < -249.0 || plan.x < plan.y - 170.0);
	if (plan.x >= -346.0 && plan.x <= -188.0 && plan.y >= -91.5 && plan.y < 11.5) {
		source -= vec2(314.0, 70.0);
	} else if (west && plan.x <= -141.0 && (plan.x < -211.0 || plan.y > 50.0)) {
		source -= vec2(174.0, 25.0);
	} else if (plan.x >= 89.0 && plan.y > 38.0) {
		// The central plaza and its retained eastern entrance stay in place.
		bool plaza = plan.x <= 90.0 && plan.y >= 50.0 && plan.y < 165.0;
		bool entry = plan.x <= 110.0 && plan.y > 65.0 && plan.y < 205.0;
		if (!plaza && !entry) {
			source.x += 246.0;
		}
	}
	return (source - GROUND_ORIGIN) / GROUND_SIZE;
}
