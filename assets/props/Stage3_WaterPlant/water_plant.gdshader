shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://assets/cartoon/prop_metal.gdshaderinc"
#include "res://assets/props/Stage3_TexasFair/texas_prop_toon.gdshaderinc"

// UV.x selects the finish and UV.y holds the shade under each fitting.
uniform float corrosion : hint_range(0.0, 1.0) = 0.0;
uniform bool use_tint = false;
uniform bool pipe_rust = false;
uniform vec4 toy_color = vec4(0.0);

varying flat int finish;
varying vec3 skin;
varying vec3 surface_normal;
varying vec3 object_point;
varying float seam_distance;
varying float occlusion;

const int PAINT = 1;
const int STEEL = 2;
const int BRASS = 3;
const int GLASS = 6;
const int CAST = 7;
const int STRIPE = 8;

void vertex() {
	finish = int(round(UV.x));
	occlusion = UV.y;
	skin = display_palette(COLOR.rgb);
	if ((finish == PAINT || finish == STRIPE) && use_tint && INSTANCE_CUSTOM.a > 0.5) {
		skin = display_palette(INSTANCE_CUSTOM.rgb);
	} else if (finish == STRIPE && toy_color.a > 0.5) {
		skin = display_palette(toy_color.rgb);
	}
	// Runs may be tens of metres long but under a metre in diameter.
	// Inverse transpose for orthogonal (rotated and scaled) instances.
	mat3 axes = mat3(MODEL_MATRIX);
	vec3 squared = vec3(dot(axes[0], axes[0]), dot(axes[1], axes[1]), dot(axes[2], axes[2]));
	surface_normal = normalize(axes * (NORMAL / max(squared, vec3(0.000001))));
	object_point = VERTEX;
	if (pipe_rust) {
		// Metric coordinates keep the chips the same size on a 30 m run
		// and on a short elbow. Each joint has a different grain.
		object_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		seam_distance = (0.5 - abs(VERTEX.y)) * sqrt(squared.y);
	}
}

float random_cell(vec3 v) {
	vec3 q = fract(v * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.zxy + 31.32);
	return fract((q.x + q.y) * q.z);
}

float mottling(vec3 point) {
	vec3 v = floor(point);
	vec3 f = fract(point);
	f = f * f * (3.0 - 2.0 * f);
	vec2 x = vec2(0.0, 1.0);
	return mix(mix(mix(random_cell(v), random_cell(v + x.yxx), f.x),
			mix(random_cell(v + x.xyx), random_cell(v + x.yyx), f.x), f.y),
		mix(mix(random_cell(v + x.xxy), random_cell(v + x.yxy), f.x),
			mix(random_cell(v + x.xyy), random_cell(v + x.yyy), f.x), f.y), f.z);
}

void fragment() {
	vec3 n = normalize(surface_normal);
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	vec3 base = skin;
	float metal = float(finish == STEEL || finish == BRASS || finish == CAST);
	// Only the tintable enamel belongs to the painted pipework.
	// Fixed print colours (0), rubber (4), vinyl (5), and glass are matte.
	if (finish == PAINT) {
		metal = PROP_METAL_PAINT;
	}
	if (pipe_rust && (finish == PAINT || finish == STEEL || finish == BRASS)) {
		vec3 p = object_point;
		// Stagger the pits to break up the grid. Fade subpixel flecks out
		// before they shimmer when the player runs alongside the main.
		float detail = 1.0 - smoothstep(0.009, 0.034, length(fwidth(p)));
		float flecks = mix(0.5, random_cell(floor(p * 59.0 + p.yzx * 24.0)), detail);
		float patch = mottling(p * vec3(2.9, 1.8, 2.9));
		float seam = 1.0 - smoothstep(0.0, 0.29, max(0.0, seam_distance));
		float grain = patch + (flecks - 0.5) * 0.174 + 0.096 * seam - 0.045 * n.y;
		float worn = smoothstep(0.711, 0.773, grain);
		vec3 rust = mix(vec3(0.41, 0.18, 0.09), vec3(0.90, 0.48, 0.20),
			smoothstep(0.70, 0.95, grain)) * (0.85 + flecks * 0.21);
		base = mix(base, display_palette(rust), worn * 0.97);
		metal *= 1.0 - worn;
	}
	if (finish == CAST && corrosion > 0.0) {
		// Rust is in object space so the pits follow the moving spokes.
		float patch = mottling(object_point * 3.7 + vec3(1.4, 0.8, 4.2));
		float pits = mottling(object_point * 22.0);
		float grain = patch * 0.74 + pits * 0.26;
		// Clear just the quarter under each dab of oil. Both dabs and
		// oxide turn with the wheel, including on a restored snapshot.
		vec2 radial = normalize(object_point.xy + vec2(0.00001));
		vec2 quadrants = vec2(radial.y - radial.x, radial.x + radial.y) * 0.7071;
		float wet = -1.0;
		if (corrosion < 0.875) { wet = quadrants.x; }
		if (corrosion < 0.625) { wet = max(wet, quadrants.y); }
		if (corrosion < 0.375) { wet = max(wet, -quadrants.x); }
		float oxide = smoothstep(0.14, 0.235, grain) *
				(1.0 - smoothstep(0.65, 0.77, wet + (grain - 0.5) * 0.37));
		vec3 rust = mix(vec3(0.445, 0.19, 0.101), vec3(0.78, 0.36, 0.155),
			smoothstep(0.22, 0.71, grain));
		rust = mix(rust, vec3(0.91, 0.52, 0.24), smoothstep(0.63, 0.82, grain));
		rust *= 0.88 + 0.14 * smoothstep(0.17, 0.55, pits);
		base = mix(base, display_palette(rust), oxide);
		metal *= 1.0 - oxide;
	}
	vec3 paint = base_paint(base);
	// Give rounded toys the same broad light and shade planes as the scenery.
	float plane = dot(n, vec3(-0.46, 0.79, 0.40));
	paint *= 0.91 + 0.07 * smoothstep(-0.18, -0.06, plane) + 0.07 * smoothstep(0.45, 0.56, plane);
	if (metal > 0.0) {
		paint = mix(paint, prop_metal(paint, n, dot(NORMAL, VIEW)), metal);
	}
	ALBEDO = paint * occlusion;
	ROUGHNESS = mix(1.0, PROP_METAL_ROUGHNESS, metal);
	EMISSION = ALBEDO * 0.27;
	if (finish == GLASS) {
		EMISSION += paint * 0.18;
	}
}

void light() {
	float band = fair_sun_band(max(dot(NORMAL, LIGHT), 0.0));
	float lit = smoothstep(0.14, 0.82, ATTENUATION);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * band * lit / PI;
}
