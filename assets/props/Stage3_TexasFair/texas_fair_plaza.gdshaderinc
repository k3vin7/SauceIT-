// The monument and the two approaches meet on one paved surface.
// All widths below are in world metres.
float stone_edge(float distance_to_edge, float aa) {
	return 1.0 - smoothstep(-aa, aa, distance_to_edge);
}

// Fold each fifth of the disk about the star tip. The halves of the
// brass points catch the light differently, like the relief on the banners.
vec3 lone_star(vec2 p, vec3 bed, float aa) {
	float r = length(p);
	float angle = r > 0.0001 ? atan(p.x, -p.y) : 0.0;
	float wedge = mod(angle + PI / 5.0, TAU / 5.0) - PI / 5.0;
	float edge = r * sin(abs(wedge) + PI / 10.0) - 0.309;
	vec3 brass = vec3(233.0, 176.0, 89.0);
	vec3 points = mix(brass, vec3(255.0, 233.0, 177.0), smoothstep(-aa, aa, wedge * r));
	vec3 slate = vec3(61.0, 81.0, 94.0);
	vec3 disk = mix(vec3(101.0, 72.0, 53.0), brass, stone_edge(r - 1.27, aa));
	disk = mix(disk, slate, stone_edge(r - 1.18, aa));
	disk = mix(disk, points, stone_edge(edge, aa));
	return mix(bed, disk, stone_edge(r - 1.32, aa));
}

vec3 plaza_floor(vec2 plan, vec2 delta, float pixel_width) {
	float r = length(delta);
	float aa = clamp(pixel_width * 0.5, 0.001, 0.24);
	float detail = 1.0 - smoothstep(0.05, 0.26, pixel_width);
	vec3 sandstone = vec3(212.0, 179.0, 155.0);
	vec3 color = sandstone;
	float shade = painted_floor_shade(plan, pixel_width);
	if (r < 20.6 - aa && r > 11.8 + aa) {
		// Diagonal basket weave. Each square contains two fired bricks.
		vec2 q = vec2(delta.x + delta.y, delta.y - delta.x) * (0.707107 / 0.58);
		bool turned = mod(floor(q.x) + floor(q.y), 2.0) > 0.5;
		vec2 courses = (turned ? q.yx : q) * vec2(1.0, 2.0);
		float firing = hash(floor(courses) + float(turned) * 37.0);
		color = mix(vec3(166.0, 92.0, 67.0), vec3(208.0, 141.0, 101.0),
			mix(0.5, firing, detail * 0.70));
		float mortar = joint_mask(courses, vec2(0.58, 0.29), vec2(pixel_width), 0.009);
		shade *= 1.0 - 0.21 * mortar * detail;
	} else {
		// Radial limestone blocks, edged with narrow courses of darker clay.
		float angle = r > 0.0001 ? atan(delta.x, delta.y) : 0.0;
		float turns = angle / TAU;
		bool outer = r > 20.0;
		float offset = outer ? r - 22.8 : r - 10.1;
		float span = outer ? 2.2 : 1.7;
		float row = (offset + span) * 6.0 / (span * 2.0);
		float count = outer ? 112.0 : 56.0;
		vec2 courses = vec2(turns * count + 0.5 * mod(floor(row), 2.0), row);
		color = vec3(225.0, 196.0, 153.0);
		color *= 1.0 + (hash(floor(courses)) - 0.5) * 0.065 * detail;
		float margin = span - abs(offset);
		color = mix(color, vec3(130.0, 76.0, 52.0), stone_edge(margin - 0.51, aa));
		color = mix(color, vec3(247.0, 214.0, 151.0), stone_edge(abs(margin - 0.29) - 0.09, aa));
		vec3 adjacent = r > 22.8 ? sandstone : vec3(187.0, 116.5, 84.0);
		color = mix(color, adjacent, stone_edge(margin, aa));
		vec2 block_size = vec2(TAU * r / count, span / 3.0);
		float mortar = joint_mask(courses, block_size, vec2(pixel_width), 0.012);
		if (outer && abs(offset) < 1.6) {
			// Sixteen inlaid roundels, with every star facing into the court.
			float arc = mod(angle + PI / 16.0, TAU / 16.0) - PI / 16.0;
			vec2 p = vec2(sin(arc), cos(arc)) * r - vec2(0.0, 22.8);
			color = lone_star(p, color, aa);
			mortar *= smoothstep(1.29, 1.33, length(p));
		}
		shade *= 1.0 - 0.26 * mortar * detail;
	}
	return base_paint(display_palette(color / 255.0)) * shade;
}

// Two slim clay and limestone courses lead into the radial stonework.
// The portal thresholds share a continuous inside aisle without crossing bars.
vec3 promenade_floor(vec2 plan, vec2 footprint, float pixel_width) {
	vec2 delta = plan - vec2(0.0, 200.0);
	float r = length(delta);
	if (r <= 25.0) {
		return plaza_floor(plan, delta, pixel_width);
	}
	float aa = clamp(pixel_width * 0.5, 0.002, 0.16);
	vec3 sand = vec3(215.0, 184.0, 153.0);
	float x = abs(plan.x);
	float z = plan.y;
	float border;
	if (z < 135.0) {
		float cross_aisle = abs(z - 120.0) - 3.1;
		float entrance = max(x - 5.5, 120.0 - z);
		float rear = max(abs(x - 15.0) - 3.1, z - 120.0);
		border = min(cross_aisle, min(entrance, rear));
		sand = vec3(223.0, 193.0, 156.0);
	} else {
		float flare = 2.0 * (1.0 - smoothstep(25.0, 36.0, r));
		border = x - (z < 200.0 ? 5.5 : 6.4) - flare;
	}
	vec3 center = sand + vec3(6.0, 4.0, 2.0);
	vec3 color = mix(sand, center, stone_edge(border, aa));
	float seam = abs(border);
	color = mix(color, vec3(170.0, 110.0, 76.0), stone_edge(seam - 0.188, aa));
	color = mix(color, vec3(241.0, 210.0, 156.0), stone_edge(seam - 0.087, aa));
	float finish = paving_finish(plan, footprint, false);
	return base_paint(display_palette(color / 255.0)) * finish;
}
