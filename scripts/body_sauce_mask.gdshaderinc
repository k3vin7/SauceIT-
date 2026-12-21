ivec2 sauce_mask_cell(ivec2 cell, ivec2 size, bool wrap_x) {
	int x = wrap_x ? (cell.x + size.x) % size.x : clamp(cell.x, 0, size.x - 1);
	return ivec2(x, clamp(cell.y, 0, size.y - 1));
}

float sauce_mask_byte(sampler2D mask, ivec2 cell) {
	return floor(texelFetch(mask, cell, 0).r * 255.0 + 0.5);
}

float sauce_cell_kind(float packed) {
	float tag = mod(packed, 4.0);
	return tag == 3.0 ? 2.0 + floor(packed * 0.25) : tag;
}

// An empty cell can borrow only from the three other taps of the filtered mask.
float sauce_mask_kind(sampler2D mask, vec2 at, ivec2 size, bool wrap_x, float own) {
	if (own >= 4.0) {
		return sauce_cell_kind(own);
	}
	ivec2 base = ivec2(floor(at - 0.5));
	ivec2 cell = ivec2(floor(at));
	ivec2 offset = ivec2(1) - 2 * (cell - base);
	float horizontal = sauce_mask_byte(mask, sauce_mask_cell(cell + ivec2(offset.x, 0), size, wrap_x));
	float vertical = sauce_mask_byte(mask, sauce_mask_cell(cell + ivec2(0, offset.y), size, wrap_x));
	float diagonal = sauce_mask_byte(mask, sauce_mask_cell(cell + offset, size, wrap_x));
	vec2 fraction = abs(fract(at) - 0.5);
	float horizontal_weight = horizontal * fraction.x * (1.0 - fraction.y);
	float vertical_weight = vertical * fraction.y * (1.0 - fraction.x);
	float diagonal_weight = diagonal * fraction.x * fraction.y;
	float best = horizontal_weight >= vertical_weight ? horizontal : vertical;
	if (diagonal_weight > max(horizontal_weight, vertical_weight)) {
		best = diagonal;
	}
	return sauce_cell_kind(best);
}

float sauce_mask_sample(sampler2D mask, vec2 uv, ivec2 size, bool wrap_x) {
	vec2 at = uv * vec2(size);
	float own = sauce_mask_byte(mask, sauce_mask_cell(ivec2(floor(at)), size, wrap_x));
	return sauce_mask_kind(mask, at, size, wrap_x, own);
}

// Blend the sauce colours between texel centres instead of switching colour
// at the square edge of a gameplay cell. Empty neighbours contribute no hue.
vec3 sauce_mask_blend(sampler2D mask, vec2 at, ivec2 size, out vec4 samples, out vec4 weight,
		out vec3 drink) {
	vec2 sample_pos = at - 0.5;
	ivec2 base = ivec2(floor(sample_pos));
	vec2 blend = fract(sample_pos);
	samples = vec4(
		sauce_mask_byte(mask, sauce_mask_cell(base, size, false)),
		sauce_mask_byte(mask, sauce_mask_cell(base + ivec2(1, 0), size, false)),
		sauce_mask_byte(mask, sauce_mask_cell(base + ivec2(0, 1), size, false)),
		sauce_mask_byte(mask, sauce_mask_cell(base + ivec2(1, 1), size, false)));
	weight = vec4((1.0 - blend.x) * (1.0 - blend.y), blend.x * (1.0 - blend.y),
		(1.0 - blend.x) * blend.y, blend.x * blend.y) * step(vec4(4.0), samples);
	vec4 kinds = mod(samples, 4.0);
	float mustard = dot(weight, 1.0 - step(vec4(0.5), abs(kinds - 1.0)));
	float ketchup = dot(weight, 1.0 - step(vec4(0.5), abs(kinds - 2.0)));
	float total = dot(weight, vec4(1.0));
	vec4 milk = weight * step(vec4(2.5), kinds);
	float milk_total = dot(milk, vec4(1.0));
	drink = vec3(0.0);
	if (milk_total > 0.0) drink = drink_blend(samples, milk / total);
	return total > 0.0 ? vec3(max(0.0, total - mustard - ketchup - milk_total), mustard, ketchup) / total
		: vec3(1.0, 0.0, 0.0);
}
