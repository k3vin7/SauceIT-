shader_type spatial;

#include "res://assets/cartoon/prop_metal.gdshaderinc"
#include "res://assets/props/Stage3_TexasFair/texas_prop_toon.gdshaderinc"

// These two batches originally use vertex-coloured StandardMaterial3D.
// Keep the fabric, wooden slats, lettering and food on that lighting model.
uniform bool sauce_counter = false;
varying flat int hardware;

void vertex() {
	if (sauce_counter) {
		// Packed Stage3_SauceRack and Stage3_SaucePumps: brass, steel, lip.
		int key = prop_swatch(COLOR.rgb);
		hardware = int(key == 0xe3a451 || key == 0x738787 || key == 0xccd3c3);
		COLOR.rgb = display_palette(COLOR.rgb);
	} else {
		hardware = int(round(COLOR.a * 255.0)) == PROP_METAL ? 1 : 0;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = sauce_counter ? 0.87 : 0.92;
	SPECULAR = 0.5;
	if (hardware == 1) {
		vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
		ALBEDO = prop_metal(COLOR.rgb, n, dot(NORMAL, VIEW));
		ROUGHNESS = PROP_METAL_ROUGHNESS;
		SPECULAR = 0.0;
	}
}
