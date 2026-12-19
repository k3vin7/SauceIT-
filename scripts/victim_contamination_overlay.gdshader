shader_type spatial;
render_mode blend_mix, depth_draw_opaque;

// Sauce on a festival-goer lying in the street, drawn over their own materials.
//
// **Projected straight down from the top of the box they lie in.** The sauce
// lands on the fallen mesh -- see `TomatinaVictimCorpse` -- and
// is always recorded on that box's top face, whatever side the strand came in
// from. A body lying flat is seen from above, so a top-down projection puts the
// stain on the back, the arms and the legs wherever they are; the sides of a
// limb take the same stain as its top, which reads as sauce running down it.
// Undersides are left clean.
uniform sampler2D mask_texture : filter_linear, repeat_disable, hint_default_black;
uniform vec4 mayo_color : source_color = vec4(1.0, 0.941, 0.659, 1.0);
// World space to the box's own space: centre at the origin, top face at +y.
uniform mat4 world_to_box;
uniform vec3 box_size = vec3(1.65, 0.48, 2.15);
// Half a single splat's worth, normalised -- see the enemy overlay.
// A body that stands or runs is seen from in front and from behind, and has no
// underside against the ground: the stain is drawn on both.
uniform bool both_sides = false;
// View-space depth bias in metres for materials that draw after the stain.
uniform float lift = 0.0;
uniform sampler2D contour_texture : filter_linear, repeat_disable, hint_default_black;

#include "res://scripts/sauce_finish.gdshaderinc"
#include "res://scripts/sauce_toon.gdshaderinc"
#include "res://scripts/body_sauce_mask.gdshaderinc"
#include "res://scripts/ketchup_surface.gdshaderinc"

varying vec3 box_position;
varying vec3 box_normal;
varying float ketchup_gloss;

void vertex() {
	box_position = (world_to_box * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	box_normal = (world_to_box * MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// Split normals on low-poly faces would pull their shared edges apart.
	// Keep the original screen footprint and borrow only the nearer depth.
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec4 nearer = clip + PROJECTION_MATRIX[2] * lift;
	if (lift > 0.0 && nearer.w > 0.0) {
		clip.z = (nearer.z / nearer.w) * clip.w;
	}
	POSITION = clip;
}

// The top face's grid: u along +x, v along -z, cell (0,0) at the (-u, -v)
// corner -- the same layout `ContaminableObject` paints it in.
vec2 top_uv(vec3 at) {
	return vec2(at.x / box_size.x + 0.5, -at.z / box_size.z + 0.5);
}

void fragment() {
	if (!both_sides && normalize(box_normal).y < -0.2) {
		discard;
	}
	vec2 uv = top_uv(box_position);
	vec2 grains = sauce_grain_position(box_position);
	vec2 grain_footprint = fwidth(grains);
	float coverage = texture(mask_texture, uv).r;
	float contour = stain_contour(contour_texture, uv);
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 || contour < 0.50) {
		discard;
	}
	ivec2 size = textureSize(mask_texture, 0);
	int kind = int(sauce_mask_sample(mask_texture, uv, size, false));
	ketchup_gloss = 0.0;
	if (kind == 2) {
		ALBEDO = ketchup_albedo(box_position, contour, coverage) * KETCHUP_COATING_GAIN;
		EMISSION = ALBEDO * KETCHUP_COATING_EMISSION;
		ROUGHNESS = ketchup_roughness(contour);
		SPECULAR = KETCHUP_COATING_SPECULAR;
		ketchup_gloss = contour;
	} else {
		vec3 pigment = sauce_coating_detail(sauce_coating_pigment(kind, mayo_color.rgb), kind, grains, grain_footprint);
		ALBEDO = pigment;
		EMISSION = ALBEDO * 0.28;
		ROUGHNESS = sauce_coating_roughness(kind, 0.79);
	}
	METALLIC = 0.0;
}

// Toon bands, as the village kit is lit, and a little of the sauce's own colour
// in the shadow so a stain on the dark side still reads.
void light() {
	if (ketchup_gloss > 0.0) {
		vec2 response = ketchup_light(NORMAL, LIGHT, VIEW, ketchup_gloss);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * response.x;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * response.y;
	} else {
		DIFFUSE_LIGHT += sauce_toon_light(NORMAL, LIGHT, ATTENUATION, LIGHT_COLOR, ALBEDO);
	}
}
