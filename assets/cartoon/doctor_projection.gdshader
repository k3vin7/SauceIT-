shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, world_vertex_coords;

// Both passes use identical screen rows. The second draws only the displaced
// strips, so long triangles never pull a sleeve or the glasses out of shape.
uniform bool displaced = false;
uniform float interference : hint_range(0.0, 1.0) = 0.0;

varying flat float burst;
varying flat float tick;

float noise_at(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	tick = floor(TIME * 26.0);
	float id = floor(TIME / 3.7);
	float age = mod(TIME, 3.7) - (0.45 + 2.4 * noise_at(vec2(id, 5.)));
	float pulse = step(0., age) * (1. - smoothstep(.08, .23, age));
	burst = max(pulse, interference);
	if (displaced) {
		float side = noise_at(vec2(tick, 17.)) < .5 ? -1. : 1.;
		float shift = side * (.026 + .053 * noise_at(vec2(tick, 9.))) * burst;
		VERTEX += INV_VIEW_MATRIX[0].xyz * shift;
		if (burst < .01) {
			VERTEX = vec3(0.);
		}
	}
}

void fragment() {
	vec2 px = FRAGCOORD.xy;
	float row = floor(px.y / 7.);
	float broken = noise_at(vec2(row, tick));
	bool tear = burst > .01 && broken < .21 * burst;
	if (tear != displaced) {
		discard;
	}

	vec3 pigment = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		pigment = mix(pigment / 12.92, pow((pigment + .055) / 1.055, vec3(2.4)), step(vec3(.04045), pigment));
	}
	float line = .5 + .5 * sin(px.y * TAU / 4.0 + TIME * 4.2);
	float sweep = 1. - smoothstep(0., .065, abs(fract(px.y / 435. + TIME * .43) - .5));
	float rim = pow(1. - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0., 1.), 2.);
	float grain = noise_at(floor(px / vec2(2., 1.)) + vec2(7., 11.) * tick) - .5;
	float light = smoothstep(.38, .75, pigment.g);
	float glow = (.38 * rim + .19 * sweep) * light;
	float flicker = (noise_at(vec2(tick, 3.)) - .5) * .13 * burst;
	vec3 color = pigment * (1.02 - .24 * line * line + flicker + grain * (.065 + .38 * burst));
	color += vec3(.65, 1., 1.) * glow;
	if (displaced) {
		color = mix(color, vec3(.72, 1., 1.), .26 * burst);
	}
	ALBEDO = color;
}
