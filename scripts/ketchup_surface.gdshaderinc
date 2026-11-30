uniform vec4 ketchup_thin_color : source_color = vec4(0.79, 0.31, 0.20, 1.0);
uniform vec4 ketchup_pooled_color : source_color = vec4(0.52, 0.105, 0.075, 1.0);
uniform vec4 mayo_splat_color : source_color = vec4(0.99, 0.968, 0.902, 1.0);
uniform vec4 mayo_splat_pooled : source_color = vec4(0.90, 0.865, 0.788, 1.0);
uniform vec4 mustard_splat_color : source_color = vec4(0.95, 0.69, 0.20, 1.0);
uniform vec4 mustard_splat_pooled : source_color = vec4(0.85, 0.59, 0.16, 1.0);

// Vertical and curved surfaces get less direct light than a paved floor.
const float KETCHUP_COATING_GAIN = 0.74;
const float KETCHUP_COATING_EMISSION = 0.26;
const float KETCHUP_COATING_SPECULAR = 0.20;

float ketchup_roughness(float fill) {
	return mix(0.48, 0.30, fill);
}

vec2 ketchup_light(vec3 normal, vec3 light, vec3 view, float fill) {
	float facing = max(dot(normal, light), 0.0);
	vec3 half_direction = normalize(light + view);
	float highlight = pow(max(dot(normal, half_direction), 0.0), 36.0);
	return facing * vec2(1.0, highlight * fill * 0.10) / PI;
}

// Four bilinear taps reconstruct a cubic B-spline in the transition band.
vec4 stain_cubic_weights(float t) {
	float s = 1.0 - t;
	return vec4(s * s * s, 4.0 - 6.0 * t * t + 3.0 * t * t * t,
		4.0 - 6.0 * s * s + 3.0 * s * s * s, t * t * t) / 6.0;
}

float stain_contour(sampler2D field, vec2 uv) {
	float linear_value = texture(field, uv).r;
	float width = clamp(fwidth(linear_value) * 0.72, 0.005, 0.15);
	if (linear_value <= 0.12 || linear_value >= 0.88) {
		return step(0.5, linear_value);
	}
	vec2 size = vec2(textureSize(field, 0));
	vec2 sample_pos = uv * size - 0.5;
	vec2 base = floor(sample_pos);
	vec2 offset = fract(sample_pos);
	vec4 wx = stain_cubic_weights(offset.x);
	vec4 wy = stain_cubic_weights(offset.y);
	vec2 low_weight = vec2(wx.x + wx.y, wy.x + wy.y);
	vec2 high_weight = vec2(wx.z + wx.w, wy.z + wy.w);
	vec2 low = (base - 0.5 + vec2(wx.y, wy.y) / low_weight) / size;
	vec2 high = (base + 1.5 + vec2(wx.w, wy.w) / high_weight) / size;
	float a = texture(field, low).r * low_weight.x + texture(field, vec2(high.x, low.y)).r * high_weight.x;
	float b = texture(field, vec2(low.x, high.y)).r * low_weight.x + texture(field, high).r * high_weight.x;
	return smoothstep(0.5 - width, 0.5 + width, a * low_weight.y + b * high_weight.y);
}

float ketchup_noise(vec2 position) {
	vec2 cell = floor(position);
	vec2 within = smoothstep(vec2(0.0), vec2(1.0), fract(position));
	float lower = mix(sauce_hash(cell), sauce_hash(cell + vec2(1.0, 0.0)), within.x);
	float upper = mix(sauce_hash(cell + vec2(0.0, 1.0)), sauce_hash(cell + 1.0), within.x);
	return mix(lower, upper, within.y);
}

// A thinner, warmer edge surrounds the thicker tomato paste. Subtle variation
// stays attached to the surface in world space or in the character's rest pose.
vec3 ketchup_albedo(vec3 position, float fill, float packed_coverage) {
	vec2 field = position.xz + position.y * vec2(0.47, -0.86);
	float pulp = ketchup_noise(field * 7.0);
	float thickness = packed_coverage * 255.0;
	float pooled = smoothstep(5.5, 23.0, thickness);
	vec3 paste = mix(sauce_pigment(2), ketchup_pooled_color.rgb, mix(pulp * 0.34, 0.82, pooled));
	float thin = (1.0 - smoothstep(3.0, 6.0, thickness)) * 0.55;
	return mix(paste, ketchup_thin_color.rgb, max(thin, (1.0 - fill) * 0.55));
}

vec3 sauce_splat_albedo(vec3 position, float fill, float coverage, vec3 sauces,
		float ketchup_gain, float coat_gain) {
	vec3 color = vec3(0.0);
	if (sauces.z > 0.0) {
		color += sauces.z * ketchup_albedo(position, fill, coverage) * ketchup_gain;
	}
	if (sauces.x + sauces.y > 0.0) {
		vec2 field = position.xz + position.y * vec2(0.47, -0.86);
		float texture_grain = ketchup_noise(field * 7.0);
		float layers = coverage * 63.75;
		float buildup = layers / (layers + 3.0);
		float depth = mix(texture_grain * 0.30, 0.72, buildup);
		vec3 light = sauces.x * mayo_splat_color.rgb + sauces.y * mustard_splat_color.rgb;
		vec3 thick = sauces.x * mayo_splat_pooled.rgb + sauces.y * mustard_splat_pooled.rgb;
		vec3 paste = mix(light, thick, depth);
		float rim = (1.0 - fill) * 0.48;
		color += mix(paste, light, rim) * coat_gain;
	}
	return color;
}
